import {
  WebSocketGateway,
  WebSocketServer,
  SubscribeMessage,
  OnGatewayConnection,
  OnGatewayDisconnect,
  ConnectedSocket,
  MessageBody,
} from '@nestjs/websockets';
import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { Server, Socket } from 'socket.io';
import { ChatService } from './chat.service';
import { FcmService } from '@modules/notifications/infrastructure/fcm.service';

@WebSocketGateway({ namespace: '/chat', cors: true })
export class ChatGateway implements OnGatewayConnection, OnGatewayDisconnect {
  @WebSocketServer()
  server!: Server;

  private readonly logger = new Logger(ChatGateway.name);
  private readonly onlineUsers = new Map<string, Set<string>>();

  constructor(
    private readonly jwtService: JwtService,
    private readonly configService: ConfigService,
    private readonly chatService: ChatService,
    private readonly fcmService: FcmService,
  ) {}

  async handleConnection(client: Socket): Promise<void> {
    try {
      const token = this.extractToken(client);
      if (!token) {
        client.disconnect(true);
        return;
      }

      const secret =
        this.configService.get<string>('JWT_SECRET') ||
        'hvapi_default_secret_key';
      const payload = this.jwtService.verify<Record<string, any>>(token, {
        secret,
      });

      const userId = payload?.sub || payload?.userId || payload?.id;
      if (!userId || typeof userId !== 'string') {
        client.disconnect(true);
        return;
      }

      client.data.userId = userId;
      let sockets = this.onlineUsers.get(userId);
      if (!sockets) {
        sockets = new Set<string>();
        this.onlineUsers.set(userId, sockets);
      }
      sockets.add(client.id);

      await client.join(`user:${userId}`);
    } catch (error) {
      this.logger.warn(
        `WebSocket auth failed for socket ${client.id}: ${(error as Error).message}`,
      );
      client.disconnect(true);
    }
  }

  handleDisconnect(client: Socket): void {
    const userId = client.data?.userId as string | undefined;
    if (!userId) return;

    const sockets = this.onlineUsers.get(userId);
    if (sockets) {
      sockets.delete(client.id);
      if (sockets.size === 0) {
        this.onlineUsers.delete(userId);
      }
    }
  }

  @SubscribeMessage('join_conversation')
  async handleJoinConversation(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { conversationId: string },
  ) {
    const userId = client.data?.userId as string | undefined;
    if (!userId || !payload?.conversationId) {
      return { error: 'Unauthorized or invalid conversationId' };
    }

    try {
      const unreadCount = await this.chatService.getUnreadCount(
        payload.conversationId,
        userId,
      );
      await client.join(`conversation:${payload.conversationId}`);

      return {
        joined: true,
        conversationId: payload.conversationId,
        unreadCount,
      };
    } catch (error) {
      return {
        error:
          error instanceof Error
            ? error.message
            : 'Forbidden: Not authorized for this conversation',
      };
    }
  }

  async emitNewMessage(
    conversationId: string,
    message: unknown,
    recipientUserId?: string,
    recipientUnreadCount?: number,
  ) {
    if (!this.server) return;
    this.server.to(`conversation:${conversationId}`).emit('new_message', message);

    if (recipientUserId) {
      this.server.to(`user:${recipientUserId}`).emit('unread_count', {
        conversationId,
        unreadCount: recipientUnreadCount ?? 0,
      });

      if (!this.isUserOnline(recipientUserId)) {
        await this.fcmService.sendPushNotification(
          recipientUserId,
          'New message',
          'New message',
          { conversationId },
        );
      }
    }
  }

  emitMessagesRead(
    conversationIds: string[],
    readerUserId: string,
    readAt: string,
    totalUnreadCount?: number,
  ) {
    if (!this.server || conversationIds.length === 0) return;
    const uniqueIds = Array.from(new Set(conversationIds));
    for (const cid of uniqueIds) {
      this.server.to(`conversation:${cid}`).emit('messages_read', {
        conversationId: cid,
        readerUserId,
        readAt,
      });
    }

    this.server.to(`user:${readerUserId}`).emit('unread_count', {
      conversationId: uniqueIds[0],
      unreadCount: 0,
      ...(typeof totalUnreadCount === 'number' ? { totalUnreadCount } : {}),
    });
  }

  @SubscribeMessage('send_message')
  async handleSendMessage(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    payload: {
      conversationId: string;
      content: string;
      attachmentId?: string;
    },
  ) {
    const userId = client.data?.userId as string | undefined;
    if (!userId || !payload?.conversationId || !payload?.content) {
      return { error: 'Invalid message payload' };
    }

    const { message, recipientUserId, recipientUnreadCount } =
      await this.chatService.sendMessage(
        payload.conversationId,
        userId,
        payload.content,
        payload.attachmentId,
      );

    this.server
      .to(`conversation:${payload.conversationId}`)
      .emit('new_message', message);

    this.server.to(`user:${recipientUserId}`).emit('unread_count', {
      conversationId: payload.conversationId,
      unreadCount: recipientUnreadCount,
    });

    if (!this.isUserOnline(recipientUserId)) {
      await this.fcmService.sendPushNotification(
        recipientUserId,
        'New message',
        'New message',
        { conversationId: payload.conversationId },
      );
    }

    return { sent: true, message };
  }

  @SubscribeMessage('mark_read')
  async handleMarkRead(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { conversationId: string },
  ) {
    const userId = client.data?.userId as string | undefined;
    if (!userId || !payload?.conversationId) {
      return { error: 'Invalid payload' };
    }

    const result = await this.chatService.markAsRead(
      payload.conversationId,
      userId,
    );

    this.server
      .to(`conversation:${payload.conversationId}`)
      .emit('messages_read', {
        conversationId: payload.conversationId,
        readerUserId: userId,
        readAt: result.readAt,
      });

    this.server.to(`user:${userId}`).emit('unread_count', {
      conversationId: payload.conversationId,
      unreadCount: 0,
    });

    return { ok: true, count: result.count };
  }

  private isUserOnline(userId: string): boolean {
    const sockets = this.onlineUsers.get(userId);
    return Boolean(sockets && sockets.size > 0);
  }

  private extractToken(client: Socket): string | null {
    const authToken = client.handshake.auth?.token;
    if (typeof authToken === 'string' && authToken.trim()) {
      return authToken.replace(/^Bearer\s+/i, '').trim();
    }

    const authHeader = client.handshake.headers?.authorization;
    if (typeof authHeader === 'string' && authHeader.trim()) {
      return authHeader.replace(/^Bearer\s+/i, '').trim();
    }

    const queryToken = client.handshake.query?.token;
    if (typeof queryToken === 'string' && queryToken.trim()) {
      return queryToken.replace(/^Bearer\s+/i, '').trim();
    }

    return null;
  }
}
