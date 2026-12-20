import {
  ConnectedSocket,
  MessageBody,
  OnGatewayConnection,
  OnGatewayDisconnect,
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
} from '@nestjs/websockets';
import { Logger, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { Server, Socket } from 'socket.io';
import { DatabaseService } from '@database/database.service';

export type QueueRealtimeEventType =
  | 'BOOKING_CONFIRMED'
  | 'BOOKING_CANCELLED'
  | 'QUEUE_REORDERED'
  | 'ETA_CHANGED'
  | 'CONSULTATION_STARTED'
  | 'CONSULTATION_COMPLETED'
  | 'DOCTOR_DELAYED'
  | 'DOCTOR_UNAVAILABLE';

/**
 * Authorized real-time queue gateway mirroring ChatGateway (/chat).
 * - Patients join ONLY their own `appointment:<appointmentId>` room (no other patients' PHI).
 * - Doctors/Admins join ONLY authorized `queue:<slotId>` session rooms.
 * - Every emitted payload carries `queueVersion` so clients ignore stale events.
 */
@WebSocketGateway({ namespace: '/queue', cors: true })
export class QueueGateway implements OnGatewayConnection, OnGatewayDisconnect {
  @WebSocketServer()
  server!: Server;

  private readonly logger = new Logger(QueueGateway.name);

  constructor(
    @Optional() private readonly jwtService?: JwtService,
    @Optional() private readonly configService?: ConfigService,
    @Optional() private readonly db?: DatabaseService,
  ) {}

  async handleConnection(client: Socket): Promise<void> {
    try {
      const token = this.extractToken(client);
      if (!token || !this.jwtService) {
        client.disconnect(true);
        return;
      }
      const secret =
        this.configService?.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';
      const payload = this.jwtService.verify<Record<string, any>>(token, { secret });
      const userId = payload?.sub || payload?.userId || payload?.id;
      if (!userId || typeof userId !== 'string') {
        client.disconnect(true);
        return;
      }
      client.data.userId = userId;
      client.data.roles = Array.isArray(payload?.roles) ? payload.roles : [];
      await client.join(`user:${userId}`);
    } catch (error) {
      this.logger.warn(`Queue WS auth failed for ${client.id}: ${(error as Error).message}`);
      client.disconnect(true);
    }
  }

  handleDisconnect(_client: Socket): void {
    // Socket.IO automatically removes disconnected sockets from rooms.
  }

  @SubscribeMessage('join_queue_session')
  async handleJoinQueueSession(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { slotId: string },
  ) {
    const userId = client.data?.userId as string | undefined;
    const roles: string[] = (client.data?.roles || []).map((r: any) => String(r?.name ?? r).toUpperCase());
    if (!userId || !payload?.slotId || !this.db) {
      return { error: 'Unauthorized or invalid slotId' };
    }

    const isAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));
    if (!isAdmin) {
      const slot = await (this.db as any).generatedSlot.findUnique({
        where: { id: payload.slotId },
        include: { schedule: { select: { doctorProfileId: true } } },
      });
      if (!slot) return { error: 'Queue session not found' };
      const doctor = await this.db.doctorProfile.findFirst({
        where: { userId, isDeleted: false },
        select: { id: true },
      });
      if (!doctor || slot.schedule?.doctorProfileId !== doctor.id) {
        return { error: 'Forbidden: Not authorized for this queue session' };
      }
    }

    await client.join(`queue:${payload.slotId}`);
    return { joined: true, slotId: payload.slotId };
  }

  @SubscribeMessage('join_appointment_queue')
  async handleJoinAppointmentQueue(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { appointmentId: string },
  ) {
    const userId = client.data?.userId as string | undefined;
    if (!userId || !payload?.appointmentId || !this.db) {
      return { error: 'Unauthorized or invalid appointmentId' };
    }
    const appt = await this.db.appointment.findUnique({
      where: { id: payload.appointmentId },
      select: { id: true, patientProfileId: true, isDeleted: true },
    });
    if (!appt || appt.isDeleted) return { error: 'Appointment not found' };
    const ownProfile = await this.db.patientProfile.findFirst({
      where: { id: appt.patientProfileId, userId },
      select: { id: true },
    });
    if (!ownProfile) return { error: 'Forbidden: Not authorized for this appointment' };

    await client.join(`appointment:${payload.appointmentId}`);
    return { joined: true, appointmentId: payload.appointmentId };
  }

  emitSessionEvent(slotId: string, type: QueueRealtimeEventType, queueVersion: number, data?: Record<string, any>) {
    if (!this.server) return;
    this.server.to(`queue:${slotId}`).emit('queue_event', {
      type,
      slotId,
      queueVersion,
      timestamp: new Date().toISOString(),
      ...(data || {}),
    });
  }

  emitPatientAppointmentUpdate(
    appointmentId: string,
    type: QueueRealtimeEventType,
    payload: {
      queueNumber: number | null;
      currentPosition: number | null;
      patientsAhead: number;
      status: string;
      etaStartUtc: string | null;
      etaEndUtc: string | null;
      delayMinutes: number;
      queueVersion: number;
    },
  ) {
    if (!this.server) return;
    this.server.to(`appointment:${appointmentId}`).emit('patient_queue_update', {
      type,
      appointmentId,
      timestamp: new Date().toISOString(),
      ...payload,
    });
  }

  private extractToken(client: Socket): string | null {
    const authToken = client.handshake?.auth?.token;
    if (typeof authToken === 'string' && authToken.trim()) {
      return authToken.replace(/^Bearer\s+/i, '').trim();
    }
    const header = client.handshake?.headers?.authorization;
    if (typeof header === 'string' && header.trim()) {
      return header.replace(/^Bearer\s+/i, '').trim();
    }
    return null;
  }
}
