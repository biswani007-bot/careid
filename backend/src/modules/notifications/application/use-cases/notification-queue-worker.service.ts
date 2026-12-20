import { Injectable, Logger, OnModuleDestroy, OnModuleInit, Optional } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { FcmService } from '../../infrastructure/fcm.service';

export interface ClaimedQueueRow {
  queueId: string;
  notificationId: string;
  attempt: number;
  recipientUserId: string | null;
  title: string;
  message: string;
  channel: string;
  metadata: string | null;
  isDeleted: boolean;
}

export interface WorkerTickResult {
  claimed: number;
  sent: number;
  skippedInvalidated: number;
  skippedConsent: number;
  retried: number;
  failedPermanent: number;
}

const MAX_ATTEMPTS = 3;
const LEASE_TTL_MS = 2 * 60_000;
const POLL_INTERVAL_MS = 30_000;
const BACKOFF_MS = [60_000, 300_000, 900_000];

/**
 * Concurrency-safe background worker consuming `public.notification_queues`.
 * - Claims due rows using PostgreSQL `FOR UPDATE SKIP LOCKED`.
 * - Immediately commits & releases the DB transaction BEFORE any network call.
 * - Recovers crashed-worker leases older than 2 minutes automatically.
 * - Skips soft-deleted/invalidated reminders so obsolete ETAs are never sent.
 * - Respects `NotificationPreference` (`inAppEnabled` / `pushEnabled`).
 * - Applies bounded retries with exponential backoff (`MAX_ATTEMPTS = 3`).
 */
@Injectable()
export class NotificationQueueWorkerService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(NotificationQueueWorkerService.name);
  private readonly workerId = `worker-${process.pid}-${Math.random().toString(36).slice(2, 8)}`;
  private timer: NodeJS.Timeout | null = null;
  private isTickRunning = false;

  constructor(
    @Optional() private readonly db?: DatabaseService,
    @Optional() private readonly fcmService?: FcmService,
  ) {}

  onModuleInit(): void {
    const isTest = process.env.NODE_ENV === 'test' || Boolean(process.env.JEST_WORKER_ID);
    const disabled = process.env.ENABLE_NOTIFICATION_WORKER === 'false';
    if (isTest || disabled || !this.db) return;

    this.timer = setInterval(() => {
      void this.processDueBatch(25);
    }, POLL_INTERVAL_MS);
    if (typeof this.timer.unref === 'function') this.timer.unref();
    this.logger.log(`NotificationQueueWorker started (${this.workerId}, interval=${POLL_INTERVAL_MS}ms).`);
  }

  onModuleDestroy(): void {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  }

  async claimDueBatch(limit = 25, nowUtc: Date = new Date()): Promise<ClaimedQueueRow[]> {
    if (!this.db) return [];
    const leaseExpiry = new Date(nowUtc.getTime() - LEASE_TTL_MS);

    return this.db.$transaction(async (tx: any) => {
      const claimed: Array<{ id: string; notification_id: string; attempt: number }> =
        await tx.$queryRaw`
          SELECT nq.id, nq.notification_id, nq.attempt
          FROM notification_queues nq
          INNER JOIN notifications n ON n.id = nq.notification_id
          WHERE nq.status = 'QUEUED'
            AND nq.next_retry_at IS NOT NULL
            AND nq.next_retry_at <= ${nowUtc}
            AND (nq.locked_at IS NULL OR nq.locked_at < ${leaseExpiry})
            AND n.metadata LIKE '%QUEUE_REMINDER:%'
          ORDER BY nq.next_retry_at ASC, nq.created_at ASC
          LIMIT ${limit}
          FOR UPDATE OF nq SKIP LOCKED
        `;

      if (!claimed || claimed.length === 0) return [];
      const ids = claimed.map((c) => c.id);

      await tx.notificationQueue.updateMany({
        where: { id: { in: ids } },
        data: { lockedAt: nowUtc, lockedBy: this.workerId },
      });

      const notifIds = claimed.map((c) => c.notification_id);
      const notifs = await tx.notification.findMany({
        where: { id: { in: notifIds } },
        select: {
          id: true,
          recipientUserId: true,
          title: true,
          message: true,
          channel: true,
          metadata: true,
          isDeleted: true,
        },
      });
      const notifById = new Map<string, any>(notifs.map((n: any) => [n.id, n]));

      return claimed.map((c) => {
        const n = notifById.get(c.notification_id);
        return {
          queueId: c.id,
          notificationId: c.notification_id,
          attempt: Number(c.attempt ?? 1),
          recipientUserId: n?.recipientUserId ?? null,
          title: n?.title ?? '',
          message: n?.message ?? '',
          channel: n?.channel ?? 'IN_APP',
          metadata: n?.metadata ?? null,
          isDeleted: !n || Boolean(n.isDeleted),
        };
      });
    });
  }

  async processDueBatch(limit = 25, nowUtc: Date = new Date()): Promise<WorkerTickResult> {
    const result: WorkerTickResult = {
      claimed: 0,
      sent: 0,
      skippedInvalidated: 0,
      skippedConsent: 0,
      retried: 0,
      failedPermanent: 0,
    };
    if (!this.db || this.isTickRunning) return result;
    this.isTickRunning = true;

    try {
      const batch = await this.claimDueBatch(limit, nowUtc);
      result.claimed = batch.length;

      for (const item of batch) {
        if (item.isDeleted) {
          await (this.db as any).notificationQueue.update({
            where: { id: item.queueId },
            data: { status: 'FAILED', lastError: 'SKIPPED_INVALIDATED_OR_DELETED', lockedAt: null, lockedBy: null },
          });
          result.skippedInvalidated++;
          continue;
        }

        const pref = item.recipientUserId
          ? await (this.db as any).notificationPreference?.findFirst?.({
              where: { userId: item.recipientUserId },
              select: { inAppEnabled: true, pushEnabled: true },
            })
          : null;

        if (pref && pref.inAppEnabled === false && pref.pushEnabled === false) {
          await (this.db as any).notificationQueue.update({
            where: { id: item.queueId },
            data: { status: 'FAILED', lastError: 'SKIPPED_CONSENT_DISABLED', lockedAt: null, lockedBy: null },
          });
          result.skippedConsent++;
          continue;
        }

        // Dispatch push outside any DB transaction when push is allowed & configured
        let deliveryStatus: 'SENT' | 'DELIVERED' | 'RETRY' = 'SENT';
        let errReason: string | null = null;

        if (
          this.fcmService &&
          item.recipientUserId &&
          (!pref || pref.pushEnabled !== false)
        ) {
          const pushRes = await this.fcmService.sendPushNotificationWithResult(
            item.recipientUserId,
            item.title,
            item.message,
            { notificationId: item.notificationId, channel: item.channel },
          );
          if (pushRes.status === 'DELIVERED') {
            deliveryStatus = 'DELIVERED';
          } else if (pushRes.status === 'FAILED') {
            deliveryStatus = 'RETRY';
            errReason = pushRes.reason || 'FCM delivery failed';
          } else {
            // In-app notification remains available even when no FCM device token is registered
            deliveryStatus = 'SENT';
          }
        }

        if (deliveryStatus === 'RETRY') {
          const nextAttempt = item.attempt + 1;
          if (nextAttempt > MAX_ATTEMPTS) {
            await (this.db as any).notificationQueue.update({
              where: { id: item.queueId },
              data: { status: 'FAILED', attempt: item.attempt, lastError: errReason, lockedAt: null, lockedBy: null },
            });
            await (this.db as any).notification.update({
              where: { id: item.notificationId },
              data: { status: 'FAILED' },
            });
            result.failedPermanent++;
          } else {
            const backoff = BACKOFF_MS[Math.min(item.attempt - 1, BACKOFF_MS.length - 1)];
            await (this.db as any).notificationQueue.update({
              where: { id: item.queueId },
              data: {
                status: 'QUEUED',
                attempt: nextAttempt,
                nextRetryAt: new Date(nowUtc.getTime() + backoff),
                lastError: errReason,
                lockedAt: null,
                lockedBy: null,
              },
            });
            result.retried++;
          }
        } else {
          await (this.db as any).notificationQueue.update({
            where: { id: item.queueId },
            data: { status: deliveryStatus, lastError: null, lockedAt: null, lockedBy: null },
          });
          await (this.db as any).notification.update({
            where: { id: item.notificationId },
            data: { status: deliveryStatus, sentAt: nowUtc },
          });
          result.sent++;
        }
      }
    } catch (error) {
      this.logger.error(`NotificationQueueWorker tick failed: ${(error as Error).message}`);
    } finally {
      this.isTickRunning = false;
    }

    return result;
  }
}
