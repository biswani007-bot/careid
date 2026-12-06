import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { DatabaseService } from '@database/database.service';
import { ChatService } from '../chat.service';
import { FcmService } from '../../notifications/infrastructure/fcm.service';
import * as fs from 'fs';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';

jest.mock('fs', () => ({
  ...jest.requireActual('fs'),
  existsSync: jest.fn(),
  readFileSync: jest.fn(),
}));

jest.mock('firebase-admin/app', () => ({
  cert: jest.fn((v) => v),
  getApps: jest.fn(() => []),
  initializeApp: jest.fn(),
}));

jest.mock('firebase-admin/messaging', () => ({
  getMessaging: jest.fn(),
}));

describe('ChatService & FcmService', () => {
  let chatService: ChatService;
  let prismaMock: {
    conversation: {
      findUnique: jest.Mock;
      update: jest.Mock;
    };
    directMessage: {
      create: jest.Mock;
      count: jest.Mock;
      updateMany: jest.Mock;
    };
    $transaction: jest.Mock;
  };

  beforeEach(async () => {
    prismaMock = {
      conversation: {
        findUnique: jest.fn(),
        update: jest.fn(),
      },
      directMessage: {
        create: jest.fn(),
        count: jest.fn(),
        updateMany: jest.fn(),
      },
      $transaction: jest.fn((ops: Promise<unknown>[]) => Promise.all(ops)),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        ChatService,
        { provide: DatabaseService, useValue: prismaMock },
      ],
    }).compile();

    chatService = module.get<ChatService>(ChatService);
  });

  describe('authorizeConversationAccess', () => {
    it('throws NotFoundException when conversation does not exist', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue(null);

      await expect(
        chatService.authorizeConversationAccess('conv-missing', 'user-1'),
      ).rejects.toThrow(NotFoundException);
    });

    it('throws ForbiddenException when user is not a participant', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-1',
        patientProfile: { userId: 'patient-user-1' },
        doctorProfile: { userId: 'doctor-user-1' },
      });

      await expect(
        chatService.authorizeConversationAccess('conv-1', 'intruder-user'),
      ).rejects.toThrow(ForbiddenException);
    });

    it('authorizes doctor and returns DOCTOR role with patient recipientUserId', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-1',
        patientProfile: { userId: 'patient-user-1' },
        doctorProfile: { userId: 'doctor-user-1' },
      });

      const res = await chatService.authorizeConversationAccess(
        'conv-1',
        'doctor-user-1',
      );
      expect(res).toEqual({
        conversationId: 'conv-1',
        senderRole: 'DOCTOR',
        recipientUserId: 'patient-user-1',
      });
    });

    it('authorizes patient and returns PATIENT role with doctor recipientUserId', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-1',
        patientProfile: { userId: 'patient-user-1' },
        doctorProfile: { userId: 'doctor-user-1' },
      });

      const res = await chatService.authorizeConversationAccess(
        'conv-1',
        'patient-user-1',
      );
      expect(res).toEqual({
        conversationId: 'conv-1',
        senderRole: 'PATIENT',
        recipientUserId: 'doctor-user-1',
      });
    });
  });

  describe('SELF / FAMILY_MEMBER isolation', () => {
    it('isolates SELF profile conversation from FAMILY_MEMBER user', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-self',
        patientProfile: { userId: 'user-self-1', profileType: 'SELF' },
        doctorProfile: { userId: 'doctor-user-1' },
      });

      await expect(
        chatService.authorizeConversationAccess('conv-self', 'user-family-1'),
      ).rejects.toThrow(ForbiddenException);
    });

    it('isolates FAMILY_MEMBER profile conversation from SELF user', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-family',
        patientProfile: {
          userId: 'user-family-1',
          profileType: 'FAMILY_MEMBER',
        },
        doctorProfile: { userId: 'doctor-user-1' },
      });

      await expect(
        chatService.authorizeConversationAccess('conv-family', 'user-self-1'),
      ).rejects.toThrow(ForbiddenException);
    });
  });

  describe('sendMessage', () => {
    it('persists message in transaction and returns recipient unread count', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-1',
        patientProfile: { userId: 'patient-user-1' },
        doctorProfile: { userId: 'doctor-user-1' },
      });

      const createdMessage = {
        id: 'msg-1',
        conversationId: 'conv-1',
        senderUserId: 'doctor-user-1',
        senderRole: 'DOCTOR',
        content: 'Take rest and hydrate.',
        attachmentId: null,
      };
      prismaMock.directMessage.create.mockResolvedValue(createdMessage);
      prismaMock.conversation.update.mockResolvedValue({ id: 'conv-1' });
      prismaMock.directMessage.count.mockResolvedValue(3);

      const result = await chatService.sendMessage(
        'conv-1',
        'doctor-user-1',
        'Take rest and hydrate.',
      );

      expect(prismaMock.$transaction).toHaveBeenCalledTimes(1);
      expect(prismaMock.directMessage.create).toHaveBeenCalledWith({
        data: {
          conversationId: 'conv-1',
          senderUserId: 'doctor-user-1',
          senderRole: 'DOCTOR',
          content: 'Take rest and hydrate.',
          attachmentId: null,
        },
      });
      expect(result).toEqual({
        message: createdMessage,
        recipientUserId: 'patient-user-1',
        recipientUnreadCount: 3,
      });
    });
  });

  describe('getUnreadCount & markAsRead', () => {
    it('returns unread message count for authorized user', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-1',
        patientProfile: { userId: 'patient-user-1' },
        doctorProfile: { userId: 'doctor-user-1' },
      });
      prismaMock.directMessage.count.mockResolvedValue(5);

      const count = await chatService.getUnreadCount('conv-1', 'patient-user-1');

      expect(count).toBe(5);
      expect(prismaMock.directMessage.count).toHaveBeenCalledWith({
        where: {
          conversationId: 'conv-1',
          senderUserId: { not: 'patient-user-1' },
          isRead: false,
        },
      });
    });

    it('marks unread messages from other participant as read and returns receipt', async () => {
      prismaMock.conversation.findUnique.mockResolvedValue({
        id: 'conv-1',
        patientProfile: { userId: 'patient-user-1' },
        doctorProfile: { userId: 'doctor-user-1' },
      });
      prismaMock.directMessage.updateMany.mockResolvedValue({ count: 2 });

      const receipt = await chatService.markAsRead('conv-1', 'patient-user-1');

      expect(prismaMock.directMessage.updateMany).toHaveBeenCalledWith({
        where: {
          conversationId: 'conv-1',
          senderUserId: { not: 'patient-user-1' },
          isRead: false,
        },
        data: {
          isRead: true,
          readAt: expect.any(Date),
        },
      });
      expect(receipt).toMatchObject({
        count: 2,
        conversationId: 'conv-1',
        readerUserId: 'patient-user-1',
        recipientUserId: 'doctor-user-1',
      });
      expect(receipt.readAt).toBeInstanceOf(Date);
    });
  });

  describe('FcmService delivery failure handling', () => {
    let fcmService: FcmService;
    let sendEachForMulticastMock: jest.Mock;

    beforeEach(() => {
      jest.clearAllMocks();
      sendEachForMulticastMock = jest.fn();
      (getMessaging as jest.Mock).mockReturnValue({
        sendEachForMulticast: sendEachForMulticastMock,
      });
      (fs.existsSync as jest.Mock).mockReturnValue(true);
      (fs.readFileSync as jest.Mock).mockReturnValue(
        JSON.stringify({ project_id: 'careid-test' }),
      );
      (getApps as jest.Mock).mockReturnValue([]);

      fcmService = new FcmService();
      fcmService.onModuleInit();
    });

    it('is a no-op when credentials file is missing (uninitialized)', async () => {
      (fs.existsSync as jest.Mock).mockReturnValue(false);
      const uninitService = new FcmService();
      uninitService.onModuleInit();
      uninitService.registerDeviceToken('user-1', 'tok-1');

      await uninitService.sendPushNotification('user-1', 'Title', 'Body');
      expect(sendEachForMulticastMock).not.toHaveBeenCalled();
    });

    it('unregisters invalid or unregistered tokens on multicast failure', async () => {
      fcmService.registerDeviceToken('user-1', 'valid-tok');
      fcmService.registerDeviceToken('user-1', 'stale-tok');
      fcmService.registerDeviceToken('user-1', 'invalid-tok');

      sendEachForMulticastMock.mockResolvedValue({
        responses: [
          { success: true },
          {
            success: false,
            error: { code: 'messaging/registration-token-not-registered' },
          },
          {
            success: false,
            error: { code: 'messaging/invalid-registration-token' },
          },
        ],
      });

      await fcmService.sendPushNotification('user-1', 'New Message', 'Hello');

      expect(fcmService.getDeviceTokens('user-1')).toEqual(['valid-tok']);
    });

    it('catches and logs multicast transport errors without throwing', async () => {
      fcmService.registerDeviceToken('user-1', 'valid-tok');
      sendEachForMulticastMock.mockRejectedValue(new Error('FCM network error'));

      await expect(
        fcmService.sendPushNotification('user-1', 'New Message', 'Hello'),
      ).resolves.toBeUndefined();
      expect(fcmService.getDeviceTokens('user-1')).toEqual(['valid-tok']);
    });
  });
});
