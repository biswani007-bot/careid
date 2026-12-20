import { FcmService } from '../infrastructure/fcm.service';
import { NotificationQueueWorkerService } from '../application/use-cases/notification-queue-worker.service';

describe('FcmService (Persistent DeviceToken Storage)', () => {
  it('persists, queries, and revokes device tokens in PostgreSQL', async () => {
    const db = {
      deviceToken: {
        upsert: jest.fn().mockResolvedValue({}),
        findMany: jest.fn().mockResolvedValue([{ token: 'tok-abc-123' }]),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
    } as any;

    const svc = new FcmService(db);
    await svc.registerDeviceToken('user-1', 'tok-abc-123', 'android');
    expect(db.deviceToken.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { token: 'tok-abc-123' },
        create: expect.objectContaining({ userId: 'user-1', platform: 'ANDROID', isActive: true }),
      }),
    );

    const tokens = await svc.getDeviceTokens('user-1');
    expect(tokens).toEqual(['tok-abc-123']);

    await svc.unregisterDeviceToken('user-1', 'tok-abc-123');
    expect(db.deviceToken.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({ userId: 'user-1', token: 'tok-abc-123', isActive: true }),
        data: expect.objectContaining({ isActive: false }),
      }),
    );
  });
});

describe('NotificationQueueWorkerService (SKIP LOCKED, Consent, Retries)', () => {
  function makeWorker(opts: {
    claimed: any[];
    notifs: any[];
    pref?: any;
    fcmResult?: any;
  }) {
    const queueUpdates: any[] = [];
    const notifUpdates: any[] = [];
    const db = {
      $transaction: jest.fn().mockImplementation(async (fn: any) =>
        fn({
          $queryRaw: jest.fn().mockResolvedValue(opts.claimed),
          notificationQueue: { updateMany: jest.fn().mockResolvedValue({ count: opts.claimed.length }) },
          notification: { findMany: jest.fn().mockResolvedValue(opts.notifs) },
        }),
      ),
      notificationPreference: {
        findFirst: jest.fn().mockResolvedValue(opts.pref ?? null),
      },
      notificationQueue: {
        update: jest.fn().mockImplementation(async (args: any) => { queueUpdates.push(args); return args; }),
      },
      notification: {
        update: jest.fn().mockImplementation(async (args: any) => { notifUpdates.push(args); return args; }),
      },
    } as any;

    const fcm = {
      sendPushNotificationWithResult: jest.fn().mockResolvedValue(
        opts.fcmResult ?? { status: 'DELIVERED', attemptedTokens: 1, successCount: 1, failureCount: 0 },
      ),
    } as any;

    return { worker: new NotificationQueueWorkerService(db, fcm), queueUpdates, notifUpdates, fcm };
  }

  it('skips soft-deleted/invalidated reminders so obsolete ETAs are never sent', async () => {
    const { worker, queueUpdates, fcm } = makeWorker({
      claimed: [{ id: 'q-1', notification_id: 'n-1', attempt: 1 }],
      notifs: [{ id: 'n-1', recipientUserId: 'u-1', title: 'Old', message: 'Old', channel: 'IN_APP', metadata: null, isDeleted: true }],
    });
    const res = await worker.processDueBatch(10);
    expect(res.skippedInvalidated).toBe(1);
    expect(fcm.sendPushNotificationWithResult).not.toHaveBeenCalled();
    expect(queueUpdates[0].data.lastError).toBe('SKIPPED_INVALIDATED_OR_DELETED');
  });

  it('respects disabled notification consent', async () => {
    const { worker, queueUpdates, fcm } = makeWorker({
      claimed: [{ id: 'q-1', notification_id: 'n-1', attempt: 1 }],
      notifs: [{ id: 'n-1', recipientUserId: 'u-1', title: 'Reminder', message: 'Soon', channel: 'IN_APP', metadata: null, isDeleted: false }],
      pref: { inAppEnabled: false, pushEnabled: false },
    });
    const res = await worker.processDueBatch(10);
    expect(res.skippedConsent).toBe(1);
    expect(fcm.sendPushNotificationWithResult).not.toHaveBeenCalled();
    expect(queueUpdates[0].data.lastError).toBe('SKIPPED_CONSENT_DISABLED');
  });

  it('marks DELIVERED when FCM accepts a valid push notification', async () => {
    const { worker, queueUpdates, notifUpdates } = makeWorker({
      claimed: [{ id: 'q-1', notification_id: 'n-1', attempt: 1 }],
      notifs: [{ id: 'n-1', recipientUserId: 'u-1', title: 'Reminder', message: '15m left', channel: 'IN_APP', metadata: null, isDeleted: false }],
    });
    const res = await worker.processDueBatch(10);
    expect(res.sent).toBe(1);
    expect(queueUpdates[0].data.status).toBe('DELIVERED');
    expect(notifUpdates[0].data.status).toBe('DELIVERED');
  });

  it('retries transient FCM failures with backoff and permanently fails after max attempts', async () => {
    const r1 = makeWorker({
      claimed: [{ id: 'q-1', notification_id: 'n-1', attempt: 1 }],
      notifs: [{ id: 'n-1', recipientUserId: 'u-1', title: 'Reminder', message: '15m', channel: 'IN_APP', metadata: null, isDeleted: false }],
      fcmResult: { status: 'FAILED', attemptedTokens: 1, successCount: 0, failureCount: 1, reason: 'Transient error' },
    });
    const res1 = await r1.worker.processDueBatch(10);
    expect(res1.retried).toBe(1);
    expect(r1.queueUpdates[0].data).toMatchObject({ status: 'QUEUED', attempt: 2 });

    const r3 = makeWorker({
      claimed: [{ id: 'q-1', notification_id: 'n-1', attempt: 3 }],
      notifs: [{ id: 'n-1', recipientUserId: 'u-1', title: 'Reminder', message: '15m', channel: 'IN_APP', metadata: null, isDeleted: false }],
      fcmResult: { status: 'FAILED', attemptedTokens: 1, successCount: 0, failureCount: 1, reason: 'Permanent error' },
    });
    const res3 = await r3.worker.processDueBatch(10);
    expect(res3.failedPermanent).toBe(1);
    expect(r3.queueUpdates[0].data.status).toBe('FAILED');
    expect(r3.notifUpdates[0].data.status).toBe('FAILED');
  });
});
