import { Injectable, Optional } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';

export interface ReminderRescheduleInput {
  appointmentId: string;
  userId: string;
  etaStartUtc: Date;
  queueNumber: number;
  delayMinutes?: number;
  nowUtc?: Date;
}

/**
 * Pure helper computing dynamic reminder timing:
 *   reminderAt = latestEstimatedStart - 15 minutes
 * Returns null if the appointment is already inside or past the 15-minute window
 * (in which case callers should trigger a "turn approaching" notification instead of a delayed reminder).
 */
export function computeDynamicReminderTime(etaStartUtc: Date, nowUtc: Date = new Date()): {
  reminderAt: Date | null;
  isInsideWindow: boolean;
} {
  const targetMs = etaStartUtc.getTime() - 15 * 60_000;
  if (targetMs <= nowUtc.getTime()) {
    return { reminderAt: null, isInsideWindow: true };
  }
  return { reminderAt: new Date(targetMs), isInsideWindow: false };
}

/**
 * Persistent dynamic notification & reminder scheduler reusing CareID's existing
 * `notifications` and `notification_queues` tables (no external broker required).
 */
@Injectable()
export class QueueNotificationService {
  constructor(@Optional() private readonly db?: DatabaseService) {}

  async rescheduleDynamicReminder(input: ReminderRescheduleInput): Promise<{
    action: 'SCHEDULED' | 'TURN_APPROACHING_SENT' | 'SKIPPED_CONSENT' | 'SKIPPED_NO_DB';
    scheduledFor?: Date;
  }> {
    if (!this.db) return { action: 'SKIPPED_NO_DB' };
    const now = input.nowUtc ?? new Date();
    const { reminderAt, isInsideWindow } = computeDynamicReminderTime(input.etaStartUtc, now);
    const dedupeTag = `QUEUE_REMINDER:${input.appointmentId}`;

    // Respect notification consent/preferences
    const pref = await (this.db as any).notificationPreference?.findFirst?.({
      where: { userId: input.userId },
      select: { inAppEnabled: true },
    });
    if (pref && pref.inAppEnabled === false) {
      return { action: 'SKIPPED_CONSENT' };
    }

    // Soft-delete (invalidate) any stale pending reminders for this appointment to prevent duplicate delivery
    await (this.db as any).notification?.updateMany?.({
      where: {
        recipientUserId: input.userId,
        status: { in: ['PENDING', 'QUEUED'] },
        isDeleted: false,
        metadata: { contains: dedupeTag },
      },
      data: { isDeleted: true, deletedAt: now },
    });

    if (isInsideWindow) {
      const notif = await (this.db as any).notification?.create?.({
        data: {
          recipientUserId: input.userId,
          title: 'Your turn is approaching',
          message: `Queue #${input.queueNumber} is coming up shortly. Please be ready.`,
          notificationType: 'PATIENT',
          priority: 'HIGH',
          channel: 'IN_APP',
          status: 'PENDING',
          scheduledAt: now,
          metadata: JSON.stringify({
            dedupeKey: `${dedupeTag}:TURN_APPROACHING`,
            appointmentId: input.appointmentId,
            queueNumber: input.queueNumber,
            delayMinutes: input.delayMinutes ?? 0,
            etaStartUtc: input.etaStartUtc.toISOString(),
          }),
        },
      });
      if (notif?.id && (this.db as any).notificationQueue?.create) {
        await (this.db as any).notificationQueue.create({
          data: {
            notificationId: notif.id,
            status: 'QUEUED',
            nextRetryAt: now,
          },
        });
      }
      return { action: 'TURN_APPROACHING_SENT' };
    }

    const notif = await (this.db as any).notification?.create?.({
      data: {
        recipientUserId: input.userId,
        title: 'Upcoming Consultation Reminder',
        message: `Queue #${input.queueNumber} is estimated to begin in about 15 minutes.`,
        notificationType: 'PATIENT',
        priority: 'NORMAL',
        channel: 'IN_APP',
        status: 'PENDING',
        scheduledAt: reminderAt!,
        metadata: JSON.stringify({
          dedupeKey: dedupeTag,
          appointmentId: input.appointmentId,
          queueNumber: input.queueNumber,
          delayMinutes: input.delayMinutes ?? 0,
          etaStartUtc: input.etaStartUtc.toISOString(),
          scheduledFor: reminderAt!.toISOString(),
        }),
      },
    });

    if (notif?.id && (this.db as any).notificationQueue?.create) {
      await (this.db as any).notificationQueue.create({
        data: {
          notificationId: notif.id,
          status: 'QUEUED',
          nextRetryAt: reminderAt!,
        },
      });
    }

    return { action: 'SCHEDULED', scheduledFor: reminderAt! };
  }
}
