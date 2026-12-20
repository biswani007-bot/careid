import { BadRequestException, ConflictException, ForbiddenException } from '@nestjs/common';
import { calculateQueueEtas, QueueEngineService } from '../application/use-cases/queue-engine.service';
import { QueueAdvisoryService } from '../application/use-cases/queue-advisory.service';
import { computeDynamicReminderTime } from '../application/use-cases/queue-notification.service';

describe('calculateQueueEtas (Deterministic Queue Engine)', () => {
  const windowStart = new Date('2026-12-20T09:00:00.000Z');
  const windowEnd = new Date('2026-12-20T10:00:00.000Z');

  it('computes sequential ETA ranges with variance buffers', () => {
    const res = calculateQueueEtas({
      windowStartUtc: windowStart,
      windowEndUtc: windowEnd,
      nowUtc: new Date('2026-12-20T08:50:00.000Z'),
      entries: [
        { id: 'a', queueNumber: 1, currentPosition: 1, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 12 },
        { id: 'b', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 8 },
        { id: 'c', queueNumber: 3, currentPosition: 3, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 20 },
      ],
    });

    expect(res).toHaveLength(3);
    expect(res[0]).toMatchObject({ id: 'a', currentPosition: 1, patientsAhead: 0, extendsBeyondWindow: false });
    expect(res[0].etaStartUtc.toISOString()).toBe('2026-12-20T09:00:00.000Z');
    expect(res[0].etaEndUtc.toISOString()).toBe('2026-12-20T09:17:00.000Z'); // 12 + 5 buffer

    expect(res[1]).toMatchObject({ id: 'b', currentPosition: 2, patientsAhead: 1, extendsBeyondWindow: false });
    expect(res[1].etaStartUtc.toISOString()).toBe('2026-12-20T09:12:00.000Z');
    expect(res[1].etaEndUtc.toISOString()).toBe('2026-12-20T09:25:00.000Z'); // 8 + 5 buffer

    expect(res[2]).toMatchObject({ id: 'c', currentPosition: 3, patientsAhead: 2, extendsBeyondWindow: false });
    expect(res[2].etaStartUtc.toISOString()).toBe('2026-12-20T09:20:00.000Z');
    expect(res[2].etaEndUtc.toISOString()).toBe('2026-12-20T09:48:00.000Z'); // 20 + 8 buffer
  });

  it('skips break intervals and applies doctor delay offsets', () => {
    const res = calculateQueueEtas({
      windowStartUtc: windowStart,
      windowEndUtc: new Date('2026-12-20T11:00:00.000Z'),
      nowUtc: new Date('2026-12-20T08:55:00.000Z'),
      delayMinutes: 10,
      breaks: [
        { startUtc: new Date('2026-12-20T09:15:00.000Z'), endUtc: new Date('2026-12-20T09:30:00.000Z') },
      ],
      entries: [
        { id: 'a', queueNumber: 1, currentPosition: 1, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 12 },
      ],
    });

    // Starts at 09:00 + 10 = 09:10; 12 min would overlap 09:15-09:30 break -> jumps to 09:30
    expect(res[0].etaStartUtc.toISOString()).toBe('2026-12-20T09:30:00.000Z');
    expect(res[0].etaEndUtc.toISOString()).toBe('2026-12-20T09:47:00.000Z');
  });

  it('flags extendsBeyondWindow when ETAs spill past configured window end', () => {
    const res = calculateQueueEtas({
      windowStartUtc: windowStart,
      windowEndUtc: new Date('2026-12-20T09:30:00.000Z'),
      nowUtc: windowStart,
      entries: [
        { id: 'a', queueNumber: 1, currentPosition: 1, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 20 },
        { id: 'b', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 20 },
      ],
    });
    expect(res[1].extendsBeyondWindow).toBe(true);
  });

  it('never moves locked entries during priority recalculation', () => {
    const res = calculateQueueEtas({
      windowStartUtc: windowStart,
      windowEndUtc: windowEnd,
      nowUtc: windowStart,
      entries: [
        { id: 'locked-1', queueNumber: 1, currentPosition: 1, isPositionLocked: true, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 10 },
        { id: 'routine-2', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 10 },
        { id: 'prio-3', queueNumber: 3, currentPosition: 3, isPositionLocked: false, priorityLevel: 'DOCTOR_PRIORITY', status: 'SCHEDULED', durationMinutes: 10 },
      ],
    });
    expect(res.map((r) => r.id)).toEqual(['locked-1', 'prio-3', 'routine-2']);
  });

  it('protects routine patients from starvation once displaced cap is reached', () => {
    const res = calculateQueueEtas({
      windowStartUtc: windowStart,
      windowEndUtc: windowEnd,
      nowUtc: windowStart,
      maxStarvationDisplacements: 2,
      entries: [
        { id: 'starved-routine', queueNumber: 1, currentPosition: 1, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 10, displacedCount: 2 },
        { id: 'prio-new', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'DOCTOR_PRIORITY', status: 'SCHEDULED', durationMinutes: 10 },
      ],
    });
    expect(res.map((r) => r.id)).toEqual(['starved-routine', 'prio-new']);
  });

  it('propagates remaining time of an active IN_PROGRESS consultation', () => {
    const now = new Date('2026-12-20T09:10:00.000Z');
    const res = calculateQueueEtas({
      windowStartUtc: windowStart,
      windowEndUtc: windowEnd,
      nowUtc: now,
      entries: [
        {
          id: 'active',
          queueNumber: 1,
          currentPosition: 1,
          isPositionLocked: false,
          priorityLevel: 'ROUTINE',
          status: 'IN_PROGRESS',
          durationMinutes: 20,
          consultationStartAt: new Date('2026-12-20T09:05:00.000Z'), // expected end 09:25
        },
        { id: 'next', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 12 },
      ],
    });
    expect(res[1].etaStartUtc.toISOString()).toBe('2026-12-20T09:25:00.000Z');
  });

  it('excludes completed, cancelled, and no-show entries from active ETA sequence', () => {
    const res = calculateQueueEtas({
      windowStartUtc: windowStart,
      windowEndUtc: windowEnd,
      nowUtc: windowStart,
      entries: [
        { id: 'done', queueNumber: 1, currentPosition: 1, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'COMPLETED', durationMinutes: 12 },
        { id: 'canc', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'CANCELLED', durationMinutes: 12 },
        { id: 'live', queueNumber: 3, currentPosition: 3, isPositionLocked: false, priorityLevel: 'ROUTINE', status: 'SCHEDULED', durationMinutes: 12 },
      ],
    });
    expect(res).toHaveLength(1);
    expect(res[0]).toMatchObject({ id: 'live', currentPosition: 1, patientsAhead: 0 });
  });
});

describe('QueueEngineService (Booking Guards, Capacity & Privacy)', () => {
  function createMockDb(slotOverrides: any = {}) {
    const slot = {
      id: 'slot-1',
      scheduleId: 'sched-1',
      slotDate: new Date('2026-12-20T00:00:00.000Z'),
      startTime: '09:00',
      endTime: '11:00',
      slotMode: 'CONSULTATION_WINDOW',
      maxCapacity: 10,
      bookedCount: 10,
      delayMinutes: 0,
      status: 'AVAILABLE',
      queueStatus: 'NOT_STARTED',
      schedule: { id: 'sched-1', doctorProfileId: 'doc-1', facilityId: 'fac-1', timezone: 'UTC', workingHours: [] },
      ...slotOverrides,
    };

    const tx = {
      $executeRaw: jest.fn().mockResolvedValue(1),
      generatedSlot: {
        findUnique: jest.fn().mockResolvedValue(slot),
        update: jest.fn().mockResolvedValue(slot),
      },
      appointment: {
        aggregate: jest.fn().mockResolvedValue({ _max: { queueNumber: 10 } }),
        create: jest.fn().mockImplementation(async ({ data }: any) => ({ id: 'appt-new', ...data })),
        findMany: jest.fn().mockResolvedValue([]),
        findUnique: jest.fn().mockImplementation(async ({ where }: any) => ({
          id: where.id,
          slotId: 'slot-1',
          queueNumber: 11,
          currentPosition: 11,
          status: 'SCHEDULED',
          etaStartUtc: new Date('2026-12-20T10:30:00.000Z'),
          etaEndUtc: new Date('2026-12-20T10:47:00.000Z'),
          queueVersion: 1,
        })),
        update: jest.fn().mockResolvedValue({}),
      },
      queueAuditEvent: {
        create: jest.fn().mockResolvedValue({}),
      },
    };

    return {
      patientProfile: { findFirst: jest.fn().mockResolvedValue({ id: 'pat-1' }) },
      appointment: {
        findFirst: jest.fn().mockResolvedValue(null),
        findUnique: jest.fn().mockResolvedValue({
          id: 'appt-1',
          patientProfileId: 'pat-1',
          slotId: 'slot-1',
          queueNumber: 2,
          currentPosition: 2,
          status: 'SCHEDULED',
          etaStartUtc: new Date('2026-12-20T09:12:00.000Z'),
          etaEndUtc: new Date('2026-12-20T09:29:00.000Z'),
          queueVersion: 3,
          isDeleted: false,
        }),
      },
      generatedSlot: { findUnique: jest.fn().mockResolvedValue(slot) },
      $transaction: jest.fn().mockImplementation(async (fn: any) => fn(tx)),
    } as any;
  }

  it('rejects the 11th booking when consultation window capacity is 10', async () => {
    const service = new QueueEngineService(createMockDb({ maxCapacity: 10, bookedCount: 10 }));
    await expect(
      service.bookConsultationWindow({ userId: 'u-1', roles: ['PATIENT'] }, { slotId: 'slot-1' }),
    ).rejects.toThrow(ConflictException);
  });

  it('rejects specifying both familyMemberId and petId on the same booking', async () => {
    const service = new QueueEngineService(createMockDb({ bookedCount: 0 }));
    await expect(
      service.bookConsultationWindow(
        { userId: 'u-1', roles: ['PATIENT'] },
        { slotId: 'slot-1', familyMemberId: 'fam-1', petId: 'pet-1' },
      ),
    ).rejects.toThrow(BadRequestException);
  });

  it('rejects patient status access for another patient appointment', async () => {
    const db = createMockDb();
    db.patientProfile.findFirst.mockResolvedValue(null);
    const service = new QueueEngineService(db);
    await expect(
      service.getPatientQueueStatus({ userId: 'other-user', roles: ['PATIENT'] }, 'appt-1'),
    ).rejects.toThrow(ForbiddenException);
  });

  it('returns privacy-safe patient queue view without other patients PHI', async () => {
    const service = new QueueEngineService(createMockDb());
    const status = await service.getPatientQueueStatus({ userId: 'u-1', roles: ['PATIENT'] }, 'appt-1');
    expect(status.queueNumber).toBe(2);
    expect(status.patientsAhead).toBe(1);
    expect(status.estimatedRangeDisclaimer).toContain('Estimated consultation time range');
    expect((status as any).patientName).toBeUndefined();
    expect((status as any).entries).toBeUndefined();
  });
});

describe('QueueAdvisoryService (Optional Gemini Fallback)', () => {
  it('returns deterministic fallback when GEMINI_API_KEY is absent', async () => {
    const prev = process.env.GEMINI_API_KEY;
    delete process.env.GEMINI_API_KEY;
    try {
      const svc = new QueueAdvisoryService();
      const advisory = await svc.getOperationalAdvisory({
        waitingCount: 4,
        completedCount: 2,
        delayMinutes: 10,
        averageDurationMinutes: 12,
        extendsBeyondWindow: false,
      });
      expect(advisory.source).toBe('DETERMINISTIC_FALLBACK');
      expect(advisory.estimatedClearMinutes).toBe(58);
      expect(advisory.delaySummary).toContain('10 min');
    } finally {
      if (prev !== undefined) process.env.GEMINI_API_KEY = prev;
    }
  });
});

describe('computeDynamicReminderTime (Dynamic 15-min Reminders)', () => {
  it('schedules reminder 15 minutes before latest estimated start', () => {
    const eta = new Date('2026-12-20T10:30:00.000Z');
    const now = new Date('2026-12-20T09:00:00.000Z');
    const res = computeDynamicReminderTime(eta, now);
    expect(res.isInsideWindow).toBe(false);
    expect(res.reminderAt?.toISOString()).toBe('2026-12-20T10:15:00.000Z');
  });

  it('flags patients already inside the 15-minute window for turn-approaching alert', () => {
    const eta = new Date('2026-12-20T10:10:00.000Z');
    const now = new Date('2026-12-20T10:00:00.000Z');
    const res = computeDynamicReminderTime(eta, now);
    expect(res.isInsideWindow).toBe(true);
    expect(res.reminderAt).toBeNull();
  });
});

describe('QueueAdvisoryService (Optimization Plan & Safety Validator)', () => {
  const advisory = new QueueAdvisoryService();

  it('orders accessibility, senior, and follow-up per policy while protecting locked positions & starvation', () => {
    const plan = advisory.buildOptimizationPlan({
      queueVersion: 3,
      enableSeniorPriority: true,
      enableAccessibilityPriority: true,
      enableFollowUpOptimization: true,
      maxStarvationDisplacements: 2,
      entries: [
        { appointmentId: 'locked-1', queueNumber: 1, currentPosition: 1, isPositionLocked: true, priorityLevel: 'ROUTINE', visitCategory: 'GENERAL', seniorEligible: false, accessibilityFlag: false, displacedCount: 0, status: 'SCHEDULED' },
        { appointmentId: 'routine-2', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'ROUTINE', visitCategory: 'GENERAL', seniorEligible: false, accessibilityFlag: false, displacedCount: 0, status: 'SCHEDULED' },
        { appointmentId: 'senior-3', queueNumber: 3, currentPosition: 3, isPositionLocked: false, priorityLevel: 'ROUTINE', visitCategory: 'GENERAL', seniorEligible: true, accessibilityFlag: false, displacedCount: 0, status: 'SCHEDULED' },
        { appointmentId: 'access-4', queueNumber: 4, currentPosition: 4, isPositionLocked: false, priorityLevel: 'ROUTINE', visitCategory: 'GENERAL', seniorEligible: false, accessibilityFlag: true, displacedCount: 0, status: 'SCHEDULED' },
        { appointmentId: 'starved-5', queueNumber: 5, currentPosition: 5, isPositionLocked: false, priorityLevel: 'ROUTINE', visitCategory: 'GENERAL', seniorEligible: false, accessibilityFlag: false, displacedCount: 2, status: 'SCHEDULED' },
      ],
    });
    expect(plan.recommendedOrder.map((r) => r.appointmentId)).toEqual([
      'locked-1',
      'starved-5',
      'access-4',
      'senior-3',
      'routine-2',
    ]);
    expect(plan.warnings.length).toBeGreaterThan(0);
  });

  it('rejects optimization proposals that move locked entries or use stale queueVersion', () => {
    const validation = advisory.validateOptimizationPlan({
      currentQueueVersion: 5,
      expectedQueueVersion: 4,
      currentEntries: [
        { appointmentId: 'a', queueNumber: 1, currentPosition: 1, isPositionLocked: true, priorityLevel: 'ROUTINE', visitCategory: 'GENERAL', seniorEligible: false, accessibilityFlag: false, displacedCount: 0, status: 'SCHEDULED' },
        { appointmentId: 'b', queueNumber: 2, currentPosition: 2, isPositionLocked: false, priorityLevel: 'ROUTINE', visitCategory: 'GENERAL', seniorEligible: false, accessibilityFlag: false, displacedCount: 0, status: 'SCHEDULED' },
      ],
      proposedOrderedIds: ['b', 'a'],
    });
    expect(validation.valid).toBe(false);
    expect(validation.errors.some((e) => e.includes('Stale queueVersion'))).toBe(true);
    expect(validation.errors.some((e) => e.includes('locked'))).toBe(true);
  });

  it('rejects walk-in when consultation window is already at full capacity', async () => {
    const fullSlot = {
      id: 'slot-full',
      scheduleId: 'sched-1',
      slotDate: new Date('2026-12-20T00:00:00.000Z'),
      startTime: '09:00',
      endTime: '11:00',
      slotMode: 'CONSULTATION_WINDOW',
      maxCapacity: 2,
      bookedCount: 2,
      status: 'AVAILABLE',
      schedule: { id: 'sched-1', doctorProfileId: 'doc-1', facilityId: 'fac-1', timezone: 'UTC', workingHours: [] },
    };
    const db = {
      doctorProfile: { findFirst: jest.fn().mockResolvedValue({ id: 'doc-1', verificationStatus: 'VERIFIED' }) },
      generatedSlot: { findUnique: jest.fn().mockResolvedValue(fullSlot) },
      $transaction: jest.fn().mockImplementation(async (fn: any) =>
        fn({
          $executeRaw: jest.fn().mockResolvedValue(1),
          generatedSlot: { findUnique: jest.fn().mockResolvedValue(fullSlot) },
        }),
      ),
    } as any;
    const svc = new QueueEngineService(db);
    await expect(
      svc.addWalkIn({ userId: 'u-doc', roles: ['DOCTOR'] }, 'slot-full', { patientProfileId: 'pat-1' }),
    ).rejects.toThrow(ConflictException);
  });
});
