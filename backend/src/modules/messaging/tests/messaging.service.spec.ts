import { Test, TestingModule } from '@nestjs/testing';
import { NotFoundException } from '@nestjs/common';
import { MessagingService } from '../messaging.service';
import { MessagingRepository } from '../messaging.repository';
import { ChatGateway } from '../chat.gateway';

describe('MessagingService (Phase 22)', () => {
  let service: MessagingService;
  let repo: jest.Mocked<MessagingRepository>;

  const mockDoctorProfile = {
    id: 'doc-prof-1',
    userId: 'user-doc-1',
    user: { firstName: 'Gregory', lastName: 'House' },
  };

  const mockPatientProfile = {
    id: 'pat-prof-1',
    userId: 'user-pat-1',
    firstName: 'John',
    lastName: 'Doe',
  };

  const mockConversation = {
    id: 'conv-001',
    patientProfileId: 'pat-prof-1',
    doctorId: 'doc-prof-1',
    facilityId: null,
    subject: 'Post-Op Follow-up Question',
    lastMessageAt: new Date('2026-11-14T10:00:00Z'),
    createdAt: new Date('2026-11-14T10:00:00Z'),
    patientProfile: mockPatientProfile,
    doctorProfile: mockDoctorProfile,
    messages: [
      {
        id: 'msg-001',
        conversationId: 'conv-001',
        senderUserId: 'user-pat-1',
        senderRole: 'PATIENT',
        content: 'Is it normal to feel slight tenderness on day 2?',
        attachmentId: null,
        isRead: false,
        readAt: null,
        createdAt: new Date('2026-11-14T10:00:00Z'),
      },
    ],
  };

  beforeEach(async () => {
    const mockRepo: Partial<jest.Mocked<MessagingRepository>> = {
      findDoctorProfile: jest.fn(),
      findPatientProfile: jest.fn(),
      createConversation: jest.fn(),
      findConversationById: jest.fn(),
      findConversationsForUser: jest.fn(),
      createMessage: jest.fn(),
      findMessagesByConversation: jest.fn(),
      markMessagesRead: jest.fn(),
      getUnreadCount: jest.fn(),
      getUserTemplates: jest.fn(),
      saveUserTemplates: jest.fn(),
      getAdminOversight: jest.fn(),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        MessagingService,
        { provide: MessagingRepository, useValue: mockRepo },
      ],
    }).compile();

    service = module.get<MessagingService>(MessagingService);
    repo = module.get(MessagingRepository) as jest.Mocked<MessagingRepository>;
  });

  describe('createConversation', () => {
    it('should create conversation from doctor to patient', async () => {
      repo.findDoctorProfile.mockResolvedValue(mockDoctorProfile as any);
      repo.findPatientProfile.mockResolvedValue(mockPatientProfile as any);
      repo.createConversation.mockResolvedValue({ id: 'conv-001' } as any);
      repo.findConversationById.mockResolvedValue(mockConversation as any);

      const res = await service.createConversation('user-doc-1', {
        participantId: 'pat-prof-1',
        subject: 'Post-Op Follow-up Question',
      }, ['DOCTOR']);

      expect(res.id).toBe('conv-001');
      expect(res.doctorId).toBe('doc-prof-1');
      expect(res.patientProfileId).toBe('pat-prof-1');
    });

    it('should reject conversation creation without clinical relationship or consent', async () => {
      repo.findDoctorProfile.mockResolvedValue({ id: 'doc-prof-1', userId: 'user-doc-1' } as any);
      repo.findPatientProfile.mockResolvedValue({ id: 'pat-prof-1', userId: 'user-pat-1' } as any);
      (repo as any).verifyClinicalChatAccess = jest.fn().mockResolvedValue(false);

      await expect(
        service.createConversation('user-doc-1', { participantId: 'pat-prof-1' }, ['DOCTOR']),
      ).rejects.toThrow('Clinical relationship or active patient consent is required');
    });

    it('should reuse existing conversation instead of creating duplicate', async () => {
      repo.findDoctorProfile.mockResolvedValue({ id: 'doc-prof-1', userId: 'user-doc-1' } as any);
      repo.findPatientProfile.mockResolvedValue({ id: 'pat-prof-1', userId: 'user-pat-1' } as any);
      (repo as any).verifyClinicalChatAccess = jest.fn().mockResolvedValue(true);
      (repo as any).findExistingConversation = jest.fn().mockResolvedValue(mockConversation as any);
      repo.findConversationById.mockResolvedValue(mockConversation as any);
      (repo as any).getUnreadCountsByConversation = jest.fn().mockResolvedValue({ 'conv-001': 2 });

      const res = await service.createConversation('user-doc-1', { participantId: 'pat-prof-1' }, ['DOCTOR']);
      expect(res.id).toBe('conv-001');
      expect(res.unreadCount).toBe(2);
      expect(repo.createConversation).not.toHaveBeenCalled();
    });
  });

  describe('sendMessage', () => {
    it('should send direct message with correct senderRole', async () => {
      repo.findConversationById.mockResolvedValue(mockConversation as any);
      repo.createMessage.mockResolvedValue({
        id: 'msg-002',
        conversationId: 'conv-001',
        senderUserId: 'user-doc-1',
        senderRole: 'DOCTOR',
        content: 'Tenderness is completely expected for 48 hours. Take prescribed analgesics.',
        attachmentId: null,
        isRead: false,
        readAt: null,
        createdAt: new Date(),
      } as any);

      const res = await service.sendMessage('conv-001', 'user-doc-1', {
        content: 'Tenderness is completely expected for 48 hours. Take prescribed analgesics.',
      }, ['DOCTOR']);

      expect(res.id).toBe('msg-002');
      expect(res.senderRole).toBe('DOCTOR');
      expect(repo.createMessage).toHaveBeenCalled();
    });

    it('should deduplicate retries with the same clientMessageId', async () => {
      const createdMsg = {
        id: 'msg-idem-1',
        conversationId: 'conv-001',
        senderUserId: 'user-doc-1',
        senderRole: 'DOCTOR',
        content: 'Take 1 tablet daily',
        attachmentId: null,
        isRead: false,
        readAt: null,
        createdAt: new Date(),
      };
      repo.findConversationById.mockResolvedValue(mockConversation as any);
      (repo as any).findRecentIdenticalMessage = jest.fn().mockResolvedValue(null);
      (repo as any).findMessageById = jest.fn().mockResolvedValue(createdMsg);
      repo.createMessage.mockResolvedValue(createdMsg as any);

      const first = await service.sendMessage('conv-001', 'user-doc-1', {
        content: 'Take 1 tablet daily',
        clientMessageId: 'client-uuid-123',
      }, ['DOCTOR']);
      const second = await service.sendMessage('conv-001', 'user-doc-1', {
        content: 'Take 1 tablet daily',
        clientMessageId: 'client-uuid-123',
      }, ['DOCTOR']);

      expect(first.id).toBe('msg-idem-1');
      expect(second.id).toBe('msg-idem-1');
      expect(repo.createMessage).toHaveBeenCalledTimes(1);
    });
  });

  describe('unread count and markAsRead', () => {
    it('should return unread count for user', async () => {
      repo.getUnreadCount.mockResolvedValue(3);
      const res = await service.getUnreadCount('user-doc-1');
      expect(res.unreadCount).toBe(3);
    });

    it('should mark messages as read', async () => {
      repo.findConversationById.mockResolvedValue(mockConversation as any);
      repo.markMessagesRead.mockResolvedValue(1 as any);
      const res = await service.markAsRead('conv-001', 'user-doc-1');
      expect(res.success).toBe(true);
    });

    it('should throw ForbiddenException if user is not a participant', async () => {
      repo.findConversationById.mockResolvedValue(mockConversation as any);
      await expect(service.getConversationById('conv-001', 'unrelated-user')).rejects.toThrow('Access denied');
      await expect(service.getMessages('conv-001', 'unrelated-user')).rejects.toThrow('Access denied');
      await expect(service.sendMessage('conv-001', 'unrelated-user', { content: 'hi' })).rejects.toThrow('Access denied');
      await expect(service.markAsRead('conv-001', 'unrelated-user')).rejects.toThrow('Access denied');
    });
  });

  describe('CR-07 Response Templates', () => {
    it('should return default templates when none saved', async () => {
      repo.getUserTemplates.mockResolvedValue([]);
      const templates = await service.getTemplates('user-doc-1');
      expect(templates.length).toBeGreaterThan(0);
      expect(templates[0].title).toBe('Appointment Confirmation');
    });

    it('should save and return custom template', async () => {
      repo.getUserTemplates.mockResolvedValue([]);
      repo.saveUserTemplates.mockResolvedValue([] as any);
      const created = await service.createTemplate('user-doc-1', {
        title: 'Post-Op Follow-up',
        content: 'Please remember to change dressing daily.',
      });
      expect(created.title).toBe('Post-Op Follow-up');
      expect(repo.saveUserTemplates).toHaveBeenCalled();
    });
  });

  describe('CR-07 Admin Office Chat Oversight', () => {
    it('should return oversight metrics and conversation metadata', async () => {
      repo.getAdminOversight.mockResolvedValue({
        totalConversations: 12,
        totalMessages: 25,
        activeChannels: 5,
        complianceStatus: 'HIPAA_COMPLIANT_METADATA_ONLY',
        conversations: [
          {
            id: 'conv-001',
            patientName: 'John Doe',
            doctorName: 'Dr. Gregory House',
            subject: 'Post-Op Follow-up',
            messageCount: 5,
          },
        ],
      } as any);

      const oversight = await service.getAdminOversight();
      expect(oversight.totalConversations).toBe(12);
      expect(oversight.totalMessages).toBe(25);
      expect(oversight.complianceStatus).toBe('HIPAA_COMPLIANT_METADATA_ONLY');
      expect(oversight.conversations.length).toBe(1);
    });
  });

  describe('Inbox Consolidation', () => {
    it('should consolidate duplicate legacy conversations for the same doctor-patient pair', async () => {
      const olderConv = {
        ...mockConversation,
        id: 'conv-old',
        subject: 'Adversarial Audit Thread 179551',
        lastMessageAt: new Date('2026-12-01T10:00:00Z'),
        messages: [
          {
            id: 'msg-old',
            conversationId: 'conv-old',
            senderUserId: 'user-pat-1',
            senderRole: 'PATIENT',
            content: 'Older message',
            isRead: false,
            createdAt: new Date('2026-12-01T10:00:00Z'),
          },
        ],
      };
      const newerConv = {
        ...mockConversation,
        id: 'conv-new',
        subject: 'Automated CR-07 Follow-Up',
        lastMessageAt: new Date('2026-12-06T10:00:00Z'),
        messages: [
          {
            id: 'msg-new',
            conversationId: 'conv-new',
            senderUserId: 'user-pat-1',
            senderRole: 'PATIENT',
            content: 'Latest message',
            isRead: false,
            createdAt: new Date('2026-12-06T10:00:00Z'),
          },
        ],
      };
      repo.findConversationsForUser.mockResolvedValue([olderConv, newerConv] as any);
      (repo as any).getUnreadCountsByConversation = jest.fn().mockResolvedValue({
        'conv-old': 1,
        'conv-new': 2,
      });

      const list = await service.getConversations('user-doc-1');
      expect(list.length).toBe(1);
      expect(list[0].id).toBe('conv-new');
      expect(list[0].unreadCount).toBe(3);
      expect(list[0].lastMessage?.content).toBe('Latest message');
      expect(list[0].subject).toBe('Clinical Consultation');
    });
  });

  describe('Read Receipts & Unread Synchronization', () => {
    it('should mark consolidated pair threads as read, return updated unreadCount, and emit messages_read', async () => {
      const mockGateway = {
        emitMessagesRead: jest.fn(),
        emitNewMessage: jest.fn(),
      } as unknown as jest.Mocked<ChatGateway>;

      const serviceWithGateway = new MessagingService(repo, mockGateway);

      repo.findConversationById.mockResolvedValue(mockConversation as any);
      (repo as any).findConversationIdsByPair = jest.fn().mockResolvedValue(['conv-001', 'conv-old']);
      (repo as any).markMessagesReadForConversations = jest.fn().mockResolvedValue({ count: 3 });
      repo.getUnreadCount.mockResolvedValue(0);

      const res = await serviceWithGateway.markAsRead('conv-001', 'user-doc-1');

      expect(res.success).toBe(true);
      expect(res.updatedCount).toBe(3);
      expect(res.unreadCount).toBe(0);
      expect(typeof res.readAt).toBe('string');
      expect((repo as any).markMessagesReadForConversations).toHaveBeenCalledWith(
        ['conv-001', 'conv-old'],
        'user-doc-1',
      );
      expect(mockGateway.emitMessagesRead).toHaveBeenCalledWith(
        ['conv-001', 'conv-old'],
        'user-doc-1',
        res.readAt,
        0,
      );
    });

    it('should be idempotent when markAsRead is called repeatedly with 0 unread messages', async () => {
      repo.findConversationById.mockResolvedValue(mockConversation as any);
      repo.markMessagesRead.mockResolvedValue({ count: 0 } as any);
      repo.getUnreadCount.mockResolvedValue(2);

      const res = await service.markAsRead('conv-001', 'user-doc-1');

      expect(res.success).toBe(true);
      expect(res.updatedCount).toBe(0);
      expect(res.unreadCount).toBe(2);
    });
  });
});

