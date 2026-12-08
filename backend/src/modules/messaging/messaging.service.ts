import {
  Injectable,
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  Optional,
  Inject,
  forwardRef,
} from '@nestjs/common';
import { randomUUID } from 'crypto';
import { MessagingRepository } from './messaging.repository';
import { ChatGateway } from './chat.gateway';
import {
  CreateConversationDto,
  SendMessageDto,
  ConversationResponseDto,
  DirectMessageResponseDto,
  ChatTemplateDto,
  UpdateChatTemplateDto,
  ChatTemplateResponseDto,
} from './dto/messaging.dto';

@Injectable()
export class MessagingService {
  private readonly idempotencyCache = new Map<
    string,
    { messageId: string; expiresAt: number }
  >();

  constructor(
    private readonly repo: MessagingRepository,
    @Optional()
    @Inject(forwardRef(() => ChatGateway))
    private readonly chatGateway?: ChatGateway,
  ) {}

  private mapMessage(m: any): DirectMessageResponseDto {
    return {
      id: m.id,
      conversationId: m.conversationId,
      senderUserId: m.senderUserId,
      senderRole: m.senderRole,
      content: m.content,
      attachmentId: m.attachmentId || undefined,
      isRead: m.isRead,
      readAt: m.readAt ? (m.readAt instanceof Date ? m.readAt.toISOString() : new Date(m.readAt).toISOString()) : undefined,
      createdAt: m.createdAt instanceof Date ? m.createdAt.toISOString() : new Date(m.createdAt).toISOString(),
    };
  }

  private sanitizeInboxSubject(subject?: string | null): string | undefined {
    const trimmed = subject?.trim();
    if (!trimmed) return undefined;
    if (/^(adversarial\s+audit\s+thread|automated\s+cr-\d+|e2e\s+)/i.test(trimmed)) {
      return 'Clinical Consultation';
    }
    return trimmed;
  }

  private mapConversation(c: any, unreadCount = 0): ConversationResponseDto {
    const patientName = c.patientProfile
      ? `${c.patientProfile.firstName || ''} ${c.patientProfile.lastName || ''}`.trim()
      : undefined;

    const docUser = c.doctorProfile?.user;
    const doctorName = docUser
      ? `Dr. ${docUser.firstName || ''} ${docUser.lastName || ''}`.trim()
      : undefined;

    const lastMsg = c.messages && c.messages.length > 0 ? this.mapMessage(c.messages[0]) : undefined;

    return {
      id: c.id,
      patientProfileId: c.patientProfileId,
      patientName,
      doctorId: c.doctorId,
      doctorName,
      facilityId: c.facilityId || undefined,
      subject: this.sanitizeInboxSubject(c.subject),
      lastMessageAt: c.lastMessageAt instanceof Date ? c.lastMessageAt.toISOString() : new Date(c.lastMessageAt).toISOString(),
      createdAt: c.createdAt instanceof Date ? c.createdAt.toISOString() : new Date(c.createdAt).toISOString(),
      lastMessage: lastMsg,
      unreadCount,
    };
  }

  async getConversations(userId: string): Promise<ConversationResponseDto[]> {
    const list = await this.repo.findConversationsForUser(userId);
    const unreadByConv =
      list.length > 0 && typeof this.repo.getUnreadCountsByConversation === 'function'
        ? await this.repo.getUnreadCountsByConversation(
            list.map((c) => c.id),
            userId,
          )
        : {};

    // Consolidate legacy duplicate conversations by (patientProfileId, doctorId) pair
    // without deleting or mutating historical DB rows.
    const groups = new Map<string, any[]>();
    for (const c of list) {
      const key = `${c.patientProfileId}:${c.doctorId}`;
      const arr = groups.get(key) || [];
      arr.push(c);
      groups.set(key, arr);
    }

    const consolidated: ConversationResponseDto[] = [];
    for (const group of groups.values()) {
      const sorted = [...group].sort((a, b) => {
        const aTime = new Date(a.lastMessageAt || a.createdAt).getTime();
        const bTime = new Date(b.lastMessageAt || b.createdAt).getTime();
        return bTime - aTime;
      });
      const primary = sorted[0];
      const totalUnread = group.reduce(
        (sum, item) => sum + (unreadByConv[item.id] ?? 0),
        0,
      );

      let latestMsgRaw = primary.messages?.[0];
      for (const item of group) {
        const candidate = item.messages?.[0];
        if (!candidate) continue;
        if (
          !latestMsgRaw ||
          new Date(candidate.createdAt).getTime() >
            new Date(latestMsgRaw.createdAt).getTime()
        ) {
          latestMsgRaw = candidate;
        }
      }

      const mapped = this.mapConversation(
        {
          ...primary,
          messages: latestMsgRaw ? [latestMsgRaw] : [],
        },
        totalUnread,
      );
      consolidated.push(mapped);
    }

    consolidated.sort(
      (a, b) =>
        new Date(b.lastMessageAt).getTime() -
        new Date(a.lastMessageAt).getTime(),
    );
    return consolidated;
  }

  async createConversation(
    userId: string,
    dto: CreateConversationDto,
    roles: string[] = [],
  ): Promise<ConversationResponseDto> {
    const isDoctor = roles.includes('DOCTOR');
    let patientProfileId: string;
    let doctorId: string;

    if (isDoctor) {
      const docProfile = await this.repo.findDoctorProfile(userId);
      if (!docProfile) throw new NotFoundException('Doctor profile not found');
      doctorId = docProfile.id;

      const patient = await this.repo.findPatientProfile(dto.participantId);
      if (!patient) throw new NotFoundException(`Patient profile '${dto.participantId}' not found`);
      patientProfileId = patient.id;
    } else {
      const patient = await this.repo.findPatientProfile(userId);
      if (!patient) throw new NotFoundException('Patient profile not found');
      patientProfileId = patient.id;

      const doctor = await this.repo.findDoctorProfile(dto.participantId);
      if (!doctor) throw new NotFoundException(`Doctor profile '${dto.participantId}' not found`);
      doctorId = doctor.id;
    }

    if (typeof this.repo.verifyClinicalChatAccess === 'function') {
      const hasAccess = await this.repo.verifyClinicalChatAccess(
        patientProfileId,
        doctorId,
      );
      if (!hasAccess) {
        throw new ForbiddenException(
          'Clinical relationship or active patient consent is required to start a conversation',
        );
      }
    }

    let conv: any =
      typeof this.repo.findExistingConversation === 'function'
        ? await this.repo.findExistingConversation(patientProfileId, doctorId)
        : null;

    if (!conv) {
      conv = await this.repo.createConversation({
        patientProfileId,
        doctorId,
        facilityId: dto.facilityId,
        subject: dto.subject,
      });
    }

    const convId: string = conv.id;

    if (dto.initialMessage?.trim()) {
      await this.sendMessage(
        convId,
        userId,
        {
          content: dto.initialMessage,
          clientMessageId: dto.clientMessageId,
        },
        roles,
      );
    }

    const fetched = await this.repo.findConversationById(convId);
    const unreadByConv =
      typeof this.repo.getUnreadCountsByConversation === 'function'
        ? await this.repo.getUnreadCountsByConversation([convId], userId)
        : {};
    return this.mapConversation(fetched, unreadByConv[convId] ?? 0);
  }

  private validateParticipant(conv: any, userId: string): void {
    const isParticipant =
      conv.doctorProfile?.userId === userId ||
      conv.patientProfile?.userId === userId;
    if (!isParticipant) {
      throw new ForbiddenException('Access denied: You are not a participant in this conversation');
    }
  }

  async getConversationById(id: string, userId: string): Promise<ConversationResponseDto> {
    const conv = await this.repo.findConversationById(id);
    if (!conv) {
      throw new NotFoundException(`Conversation '${id}' not found`);
    }
    this.validateParticipant(conv, userId);

    const unreadByConv =
      typeof this.repo.getUnreadCountsByConversation === 'function'
        ? await this.repo.getUnreadCountsByConversation([id], userId)
        : {};
    return this.mapConversation(conv, unreadByConv[id] ?? 0);
  }

  async getMessages(conversationId: string, userId: string): Promise<DirectMessageResponseDto[]> {
    const conv = await this.repo.findConversationById(conversationId);
    if (!conv) {
      throw new NotFoundException(`Conversation '${conversationId}' not found`);
    }
    this.validateParticipant(conv, userId);

    if (
      typeof this.repo.findConversationIdsByPair === 'function' &&
      typeof this.repo.findMessagesByConversations === 'function'
    ) {
      const pairIds = await this.repo.findConversationIdsByPair(
        conv.patientProfileId,
        conv.doctorId,
      );
      if (pairIds.length > 1) {
        const allMsgs = await this.repo.findMessagesByConversations(pairIds, 200);
        const seen = new Set<string>();
        return allMsgs
          .filter((m) => {
            if (seen.has(m.id)) return false;
            seen.add(m.id);
            return true;
          })
          .map((m) => this.mapMessage(m));
      }
    }

    const messages = await this.repo.findMessagesByConversation(conversationId);
    return messages.map((m) => this.mapMessage(m));
  }

  async sendMessage(
    conversationId: string,
    userId: string,
    dto: SendMessageDto,
    roles: string[] = [],
  ): Promise<DirectMessageResponseDto> {
    const conv = await this.repo.findConversationById(conversationId);
    if (!conv) {
      throw new NotFoundException(`Conversation '${conversationId}' not found`);
    }
    this.validateParticipant(conv, userId);

    const trimmedContent = dto.content?.trim();
    if (!trimmedContent) {
      throw new BadRequestException('Message content cannot be empty');
    }

    const clientMessageId = dto.clientMessageId?.trim();
    const idempotencyKey = clientMessageId
      ? `${conversationId}:${userId}:${clientMessageId}`
      : null;

    if (idempotencyKey) {
      const now = Date.now();
      for (const [k, entry] of this.idempotencyCache.entries()) {
        if (entry.expiresAt <= now) {
          this.idempotencyCache.delete(k);
        }
      }

      const cached = this.idempotencyCache.get(idempotencyKey);
      if (cached && typeof this.repo.findMessageById === 'function') {
        const existing = await this.repo.findMessageById(cached.messageId);
        if (existing) {
          return this.mapMessage(existing);
        }
      }

      if (typeof this.repo.findRecentIdenticalMessage === 'function') {
        const recent = await this.repo.findRecentIdenticalMessage(
          conversationId,
          userId,
          trimmedContent,
        );
        if (recent) {
          this.idempotencyCache.set(idempotencyKey, {
            messageId: recent.id,
            expiresAt: now + 5 * 60 * 1000,
          });
          return this.mapMessage(recent);
        }
      }
    }

    const isDoctor =
      roles.includes('DOCTOR') || conv.doctorProfile?.userId === userId;
    const senderRole = isDoctor ? 'DOCTOR' : 'PATIENT';

    const msg = await this.repo.createMessage({
      conversationId,
      senderUserId: userId,
      senderRole,
      content: trimmedContent,
      attachmentId: dto.attachmentId,
    });

    if (idempotencyKey) {
      this.idempotencyCache.set(idempotencyKey, {
        messageId: msg.id,
        expiresAt: Date.now() + 5 * 60 * 1000,
      });
    }

    const mapped = this.mapMessage(msg);
    const recipientUserId = isDoctor
      ? conv.patientProfile?.userId
      : conv.doctorProfile?.userId;

    if (this.chatGateway && recipientUserId) {
      const unreadByConv =
        typeof this.repo.getUnreadCountsByConversation === 'function'
          ? await this.repo.getUnreadCountsByConversation(
              [conversationId],
              recipientUserId,
            )
          : {};
      await this.chatGateway.emitNewMessage(
        conversationId,
        mapped,
        recipientUserId,
        unreadByConv[conversationId] ?? 1,
      );
    }

    return mapped;
  }

  async markAsRead(
    conversationId: string,
    userId: string,
  ): Promise<{ success: boolean; unreadCount: number; updatedCount: number; readAt: string }> {
    const conv = await this.repo.findConversationById(conversationId);
    if (!conv) {
      throw new NotFoundException(`Conversation '${conversationId}' not found`);
    }
    this.validateParticipant(conv, userId);

    let targetIds = [conversationId];
    let updateResult: { count?: number } | undefined;

    if (
      typeof this.repo.findConversationIdsByPair === 'function' &&
      typeof this.repo.markMessagesReadForConversations === 'function'
    ) {
      const pairIds = await this.repo.findConversationIdsByPair(
        conv.patientProfileId,
        conv.doctorId,
      );
      if (pairIds.length > 0) {
        targetIds = pairIds;
      }
      if (pairIds.length > 1) {
        updateResult = await this.repo.markMessagesReadForConversations(pairIds, userId);
      } else {
        updateResult = await this.repo.markMessagesRead(conversationId, userId);
      }
    } else {
      updateResult = await this.repo.markMessagesRead(conversationId, userId);
    }

    const updatedCount = typeof updateResult?.count === 'number' ? updateResult.count : 0;
    const readAt = new Date().toISOString();
    const unreadCount =
      typeof this.repo.getUnreadCount === 'function'
        ? await this.repo.getUnreadCount(userId)
        : 0;

    if (this.chatGateway) {
      this.chatGateway.emitMessagesRead(targetIds, userId, readAt, unreadCount);
    }

    return { success: true, unreadCount, updatedCount, readAt };
  }

  async getUnreadCount(userId: string): Promise<{ unreadCount: number }> {
    const count = await this.repo.getUnreadCount(userId);
    return { unreadCount: count };
  }

  // ─── CR-07 Customizable Response Templates ───────────────────────────────────

  private getDefaultTemplates(): ChatTemplateResponseDto[] {
    const now = new Date().toISOString();
    return [
      {
        id: 'tpl-default-1',
        title: 'Appointment Confirmation',
        content: 'Your appointment is confirmed for the scheduled time.',
        createdAt: now,
        updatedAt: now,
      },
      {
        id: 'tpl-default-2',
        title: 'Medication Adherence',
        content: 'Please take your prescribed medication as directed.',
        createdAt: now,
        updatedAt: now,
      },
      {
        id: 'tpl-default-3',
        title: 'Diagnostic Results Ready',
        content: 'Your test results are ready. Please come in for a follow-up.',
        createdAt: now,
        updatedAt: now,
      },
      {
        id: 'tpl-default-4',
        title: 'Request Acknowledged',
        content: 'We have received your request and will respond shortly.',
        createdAt: now,
        updatedAt: now,
      },
      {
        id: 'tpl-default-5',
        title: 'Recovery Guidance',
        content: 'Please rest and ensure adequate hydration.',
        createdAt: now,
        updatedAt: now,
      },
    ];
  }

  async getTemplates(userId: string): Promise<ChatTemplateResponseDto[]> {
    const stored = await this.repo.getUserTemplates(userId);
    if (!stored || stored.length === 0) {
      return this.getDefaultTemplates();
    }
    return stored;
  }

  async createTemplate(userId: string, dto: ChatTemplateDto): Promise<ChatTemplateResponseDto> {
    if (!dto.title?.trim() || !dto.content?.trim()) {
      throw new BadRequestException('Template title and content are required.');
    }
    const current = await this.getTemplates(userId);
    const now = new Date().toISOString();
    const newTemplate: ChatTemplateResponseDto = {
      id: randomUUID(),
      title: dto.title.trim(),
      content: dto.content.trim(),
      createdAt: now,
      updatedAt: now,
    };
    const updated = [...current, newTemplate];
    await this.repo.saveUserTemplates(userId, updated);
    return newTemplate;
  }

  async updateTemplate(
    userId: string,
    templateId: string,
    dto: UpdateChatTemplateDto,
  ): Promise<ChatTemplateResponseDto> {
    const current = await this.getTemplates(userId);
    const idx = current.findIndex((t) => t.id === templateId);
    if (idx === -1) {
      throw new NotFoundException(`Template '${templateId}' not found`);
    }
    const target = current[idx];
    const updatedTemplate: ChatTemplateResponseDto = {
      ...target,
      title: dto.title !== undefined ? dto.title.trim() : target.title,
      content: dto.content !== undefined ? dto.content.trim() : target.content,
      updatedAt: new Date().toISOString(),
    };
    current[idx] = updatedTemplate;
    await this.repo.saveUserTemplates(userId, current);
    return updatedTemplate;
  }

  async deleteTemplate(userId: string, templateId: string): Promise<{ success: boolean }> {
    const current = await this.getTemplates(userId);
    const filtered = current.filter((t) => t.id !== templateId);
    if (filtered.length === current.length) {
      throw new NotFoundException(`Template '${templateId}' not found`);
    }
    await this.repo.saveUserTemplates(userId, filtered);
    return { success: true };
  }

  // ─── CR-07 Admin Office Chat Oversight ──────────────────────────────────────

  async getAdminOversight(): Promise<any> {
    return this.repo.getAdminOversight();
  }
}


