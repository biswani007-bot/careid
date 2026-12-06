import {
  Injectable,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';

export interface AuthorizedConversation {
  conversationId: string;
  senderRole: 'DOCTOR' | 'PATIENT';
  recipientUserId: string;
}

@Injectable()
export class ChatService {
  constructor(private readonly prisma: DatabaseService) {}

  async authorizeConversationAccess(
    conversationId: string,
    userId: string,
  ): Promise<AuthorizedConversation> {
    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      include: {
        patientProfile: { select: { userId: true } },
        doctorProfile: { select: { userId: true } },
      },
    });

    if (!conversation) {
      throw new NotFoundException('Conversation not found');
    }

    const isDoctor = conversation.doctorProfile.userId === userId;
    const isPatient = conversation.patientProfile.userId === userId;

    if (!isDoctor && !isPatient) {
      throw new ForbiddenException(
        'Not authorized to access this conversation',
      );
    }

    return {
      conversationId: conversation.id,
      senderRole: isDoctor ? 'DOCTOR' : 'PATIENT',
      recipientUserId: isDoctor
        ? conversation.patientProfile.userId
        : conversation.doctorProfile.userId,
    };
  }

  async sendMessage(
    conversationId: string,
    senderUserId: string,
    content: string,
    attachmentId?: string,
  ) {
    const auth = await this.authorizeConversationAccess(
      conversationId,
      senderUserId,
    );

    const [message] = await this.prisma.$transaction([
      this.prisma.directMessage.create({
        data: {
          conversationId,
          senderUserId,
          senderRole: auth.senderRole,
          content,
          attachmentId: attachmentId ?? null,
        },
      }),
      this.prisma.conversation.update({
        where: { id: conversationId },
        data: { lastMessageAt: new Date() },
      }),
    ]);

    const recipientUnreadCount = await this.prisma.directMessage.count({
      where: {
        conversationId,
        senderUserId: { not: auth.recipientUserId },
        isRead: false,
      },
    });

    return {
      message,
      recipientUserId: auth.recipientUserId,
      recipientUnreadCount,
    };
  }

  async markAsRead(conversationId: string, readerUserId: string) {
    const auth = await this.authorizeConversationAccess(
      conversationId,
      readerUserId,
    );

    const readAt = new Date();
    const result = await this.prisma.directMessage.updateMany({
      where: {
        conversationId,
        senderUserId: { not: readerUserId },
        isRead: false,
      },
      data: {
        isRead: true,
        readAt,
      },
    });

    return {
      count: result.count,
      conversationId,
      readerUserId,
      recipientUserId: auth.recipientUserId,
      readAt,
    };
  }

  async getUnreadCount(
    conversationId: string,
    userId: string,
  ): Promise<number> {
    await this.authorizeConversationAccess(conversationId, userId);
    return this.prisma.directMessage.count({
      where: {
        conversationId,
        senderUserId: { not: userId },
        isRead: false,
      },
    });
  }
}
