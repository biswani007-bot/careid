import {
  calculateCompletedAgeOnDate,
  DEFAULT_SENIOR_AGE_THRESHOLD,
  isSeniorEligibleOnDate,
} from '../application/utils/senior-eligibility.util';
import { QueueAdvisoryService } from '../application/use-cases/queue-advisory.service';
import { QueueEngineService } from '../application/use-cases/queue-engine.service';

describe('Automatic Senior Priority (Age 60+)', () => {
  describe('senior-eligibility.util', () => {
    const consultDate = '2026-12-20';

    it('uses default threshold of 60', () => {
      expect(DEFAULT_SENIOR_AGE_THRESHOLD).toBe(60);
    });

    it.each([
      ['2001-12-20', 25, false],
      ['1986-12-20', 40, false],
      ['1967-12-20', 59, false],
      ['1966-12-21', 59, false], // Birthday tomorrow
      ['1966-12-20', 60, true], // Birthday today (exactly 60)
      ['1961-06-15', 65, true],
      ['1956-01-01', 70, true],
    ])('DOB %s on 2026-12-20 -> age %i, eligible=%s', (dob, expectedAge, expectedEligible) => {
      expect(calculateCompletedAgeOnDate(dob, consultDate, 'UTC')).toBe(expectedAge);
      expect(isSeniorEligibleOnDate(dob, consultDate, 'UTC')).toBe(expectedEligible);
    });

    it('handles leap-year birthdays (Feb 29) accurately', () => {
      // Born 1964-02-29: in leap year 2024 turns 60 on Feb 29
      expect(isSeniorEligibleOnDate('1964-02-29', '2024-02-28', 'UTC')).toBe(false);
      expect(isSeniorEligibleOnDate('1964-02-29', '2024-02-29', 'UTC')).toBe(true);
      // Born 1966? Use 1968-02-29 in non-leap year 2028? Use 1965 -> not leap.
      // Born 1964-02-29 in non-leap year 2025: Feb 28 is 60, Mar 1 is 61
      expect(calculateCompletedAgeOnDate('1964-02-29', '2025-02-28', 'UTC')).toBe(60);
      expect(calculateCompletedAgeOnDate('1964-02-29', '2025-03-01', 'UTC')).toBe(61);
    });

    it('uses facility timezone for consultation date boundary', () => {
      // 2026-12-20T02:00:00Z is still 2026-12-19 in America/New_York (-5h)
      // but already 2026-12-20 in Asia/Kolkata (+5:30h)
      const instant = new Date('2026-12-20T02:00:00.000Z');
      expect(isSeniorEligibleOnDate('1966-12-20', instant, 'America/New_York')).toBe(false);
      expect(isSeniorEligibleOnDate('1966-12-20', instant, 'Asia/Kolkata')).toBe(true);
    });

    it('returns null / false for missing, invalid, or future DOBs', () => {
      expect(isSeniorEligibleOnDate(null, consultDate, 'UTC')).toBe(false);
      expect(isSeniorEligibleOnDate(undefined, consultDate, 'UTC')).toBe(false);
      expect(isSeniorEligibleOnDate('not-a-date', consultDate, 'UTC')).toBe(false);
      expect(isSeniorEligibleOnDate('2026-02-30', consultDate, 'UTC')).toBe(false);
      expect(isSeniorEligibleOnDate('2030-01-01', consultDate, 'UTC')).toBe(false);
    });
  });

  describe('QueueEngineService server-side derivation & ordering', () => {
    function buildInMemoryQueueDb(opts: {
      queueMode?: 'MANUAL' | 'AUTONOMOUS';
      priorityPolicy?: Record<string, any> | null;
      profiles: Record<string, { id: string; userId: string; dateOfBirth: Date | null }>;
    }) {
      const slot: any = {
        id: 'slot-1',
        scheduleId: 'sched-1',
        slotDate: new Date('2026-12-20T00:00:00.000Z'),
        startTime: '09:00',
        endTime: '12:00',
        slotMode: 'CONSULTATION_WINDOW',
        queueMode: opts.queueMode || 'MANUAL',
        priorityPolicy: opts.priorityPolicy ?? null,
        maxCapacity: 10,
        bookedCount: 0,
        delayMinutes: 0,
        status: 'AVAILABLE',
        schedule: {
          id: 'sched-1',
          doctorProfileId: 'doc-1',
          facilityId: 'fac-1',
          timezone: 'UTC',
          workingHours: [],
        },
      };

      const appointments: any[] = [];
      const auditEvents: any[] = [];
      let idSeq = 1;

      const sortAppts = (list: any[]) =>
        [...list].sort((a, b) => {
          const posDiff = (a.currentPosition ?? 999) - (b.currentPosition ?? 999);
          if (posDiff !== 0) return posDiff;
          const qDiff = (a.queueNumber ?? 999) - (b.queueNumber ?? 999);
          if (qDiff !== 0) return qDiff;
          return a.createdAt.getTime() - b.createdAt.getTime();
        });

      const db: any = {
        slot,
        appointments,
        auditEvents,
        $executeRaw: jest.fn().mockResolvedValue(1),
        $transaction: jest.fn().mockImplementation(async (fn: any) => fn(db)),
        doctorProfile: {
          findFirst: jest.fn().mockResolvedValue({ id: 'doc-1', verificationStatus: 'VERIFIED' }),
        },
        patientProfile: {
          findFirst: jest.fn().mockImplementation(async ({ where }: any) => {
            const p = Object.values(opts.profiles).find(
              (x) =>
                (where.id ? x.id === where.id : true) &&
                (where.userId ? x.userId === where.userId : true),
            );
            return p || null;
          }),
          findUnique: jest.fn().mockImplementation(async ({ where }: any) => {
            return opts.profiles[where.id] || null;
          }),
        },
        generatedSlot: {
          findUnique: jest.fn().mockImplementation(async () => ({ ...slot })),
          update: jest.fn().mockImplementation(async ({ data }: any) => {
            Object.assign(slot, data);
            return { ...slot };
          }),
        },
        appointment: {
          aggregate: jest.fn().mockImplementation(async () => ({
            _max: {
              queueNumber: appointments.reduce((m, a) => Math.max(m, a.queueNumber || 0), 0),
            },
          })),
          findFirst: jest.fn().mockResolvedValue(null),
          findUnique: jest.fn().mockImplementation(async ({ where }: any) => {
            const found = appointments.find((a) => a.id === where.id);
            return found ? { ...found } : null;
          }),
          findMany: jest.fn().mockImplementation(async () =>
            sortAppts(appointments.filter((a) => !a.isDeleted)).map((a) => ({ ...a })),
          ),
          create: jest.fn().mockImplementation(async ({ data }: any) => {
            const row = {
              id: `appt-${idSeq++}`,
              isDeleted: false,
              queueVersion: 0,
              displacedCount: 0,
              createdAt: new Date(Date.UTC(2026, 11, 20, 8, idSeq, 0)),
              ...data,
            };
            appointments.push(row);
            return { ...row };
          }),
          update: jest.fn().mockImplementation(async ({ where, data }: any) => {
            const found = appointments.find((a) => a.id === where.id);
            if (found) Object.assign(found, data);
            return found ? { ...found } : null;
          }),
        },
        queueAuditEvent: {
          create: jest.fn().mockImplementation(async ({ data }: any) => {
            auditEvents.push(data);
            return data;
          }),
        },
      };
      return db;
    }

    it('derives C(70) -> D(65) -> A(25) -> B(35) -> E(40) automatically in MANUAL mode (default prod config)', async () => {
      const profiles = {
        A: { id: 'A', userId: 'u-A', dateOfBirth: new Date('2001-12-20T00:00:00.000Z') }, // 25
        B: { id: 'B', userId: 'u-B', dateOfBirth: new Date('1991-12-20T00:00:00.000Z') }, // 35
        C: { id: 'C', userId: 'u-C', dateOfBirth: new Date('1956-12-20T00:00:00.000Z') }, // 70
        D: { id: 'D', userId: 'u-D', dateOfBirth: new Date('1961-12-20T00:00:00.000Z') }, // 65
        E: { id: 'E', userId: 'u-E', dateOfBirth: new Date('1986-12-20T00:00:00.000Z') }, // 40
      };
      const db = buildInMemoryQueueDb({ queueMode: 'MANUAL', priorityPolicy: null, profiles });
      const svc = new QueueEngineService(db, undefined, undefined, new QueueAdvisoryService());

      // Client tries to spoof A as senior=true and C as senior=false — server must ignore both!
      await svc.bookConsultationWindow({ userId: 'u-A', roles: ['PATIENT'] }, { slotId: 'slot-1', seniorEligible: true });
      await svc.bookConsultationWindow({ userId: 'u-B', roles: ['PATIENT'] }, { slotId: 'slot-1' });
      await svc.bookConsultationWindow({ userId: 'u-C', roles: ['PATIENT'] }, { slotId: 'slot-1', seniorEligible: false });
      await svc.bookConsultationWindow({ userId: 'u-D', roles: ['PATIENT'] }, { slotId: 'slot-1' });
      await svc.bookConsultationWindow({ userId: 'u-E', roles: ['PATIENT'] }, { slotId: 'slot-1' });

      const byPatient = Object.fromEntries(db.appointments.map((a: any) => [a.patientProfileId, a]));

      // Permanent booking queue numbers remain FIFO (1..5)
      expect(byPatient.A.queueNumber).toBe(1);
      expect(byPatient.B.queueNumber).toBe(2);
      expect(byPatient.C.queueNumber).toBe(3);
      expect(byPatient.D.queueNumber).toBe(4);
      expect(byPatient.E.queueNumber).toBe(5);

      // Server-derived seniorEligible ignores client spoofing
      expect(byPatient.A.seniorEligible).toBe(false);
      expect(byPatient.B.seniorEligible).toBe(false);
      expect(byPatient.C.seniorEligible).toBe(true);
      expect(byPatient.D.seniorEligible).toBe(true);
      expect(byPatient.E.seniorEligible).toBe(false);

      // Actual queue ordering: C -> D -> A -> B -> E
      const ordered = [...db.appointments]
        .sort((x: any, y: any) => x.currentPosition - y.currentPosition)
        .map((a: any) => a.patientProfileId);
      expect(ordered).toEqual(['C', 'D', 'A', 'B', 'E']);

      // Audit logs use SENIOR_PRIORITY_REORDER (not AUTONOMOUS_REORDER) in MANUAL mode
      expect(db.auditEvents.some((e: any) => e.action === 'SENIOR_PRIORITY_REORDER')).toBe(true);
      expect(db.auditEvents.some((e: any) => e.action === 'AUTONOMOUS_REORDER')).toBe(false);
    });

    it('also orders C -> D -> A -> B -> E in AUTONOMOUS mode with AUTONOMOUS_REORDER audit events', async () => {
      const profiles = {
        A: { id: 'A', userId: 'u-A', dateOfBirth: new Date('2001-12-20T00:00:00.000Z') },
        B: { id: 'B', userId: 'u-B', dateOfBirth: new Date('1991-12-20T00:00:00.000Z') },
        C: { id: 'C', userId: 'u-C', dateOfBirth: new Date('1956-12-20T00:00:00.000Z') },
        D: { id: 'D', userId: 'u-D', dateOfBirth: new Date('1961-12-20T00:00:00.000Z') },
        E: { id: 'E', userId: 'u-E', dateOfBirth: new Date('1986-12-20T00:00:00.000Z') },
      };
      const db = buildInMemoryQueueDb({ queueMode: 'AUTONOMOUS', priorityPolicy: null, profiles });
      const svc = new QueueEngineService(db, undefined, undefined, new QueueAdvisoryService());

      for (const id of ['A', 'B', 'C', 'D', 'E']) {
        await svc.bookConsultationWindow({ userId: `u-${id}`, roles: ['PATIENT'] }, { slotId: 'slot-1' });
      }

      const ordered = [...db.appointments]
        .sort((x: any, y: any) => x.currentPosition - y.currentPosition)
        .map((a: any) => a.patientProfileId);
      expect(ordered).toEqual(['C', 'D', 'A', 'B', 'E']);
      expect(db.auditEvents.some((e: any) => e.action === 'AUTONOMOUS_REORDER')).toBe(true);
    });

    it('never borrows booking account holder DOB for FAMILY_MEMBER or PET bookings', async () => {
      const profiles = {
        seniorAccount: {
          id: 'seniorAccount',
          userId: 'u-senior',
          dateOfBirth: new Date('1950-01-01T00:00:00.000Z'), // 76 years old
        },
      };
      const db = buildInMemoryQueueDb({ queueMode: 'MANUAL', priorityPolicy: null, profiles });
      const svc = new QueueEngineService(db, undefined, undefined, new QueueAdvisoryService());

      await svc.bookConsultationWindow(
        { userId: 'u-senior', roles: ['PATIENT'] },
        { slotId: 'slot-1', recipientType: 'FAMILY_MEMBER', familyMemberId: 'fm-1', seniorEligible: true },
      );
      await svc.bookConsultationWindow(
        { userId: 'u-senior', roles: ['PATIENT'] },
        { slotId: 'slot-1', recipientType: 'PET', petId: 'pet-1', seniorEligible: true },
      );

      expect(db.appointments[0].seniorEligible).toBe(false);
      expect(db.appointments[1].seniorEligible).toBe(false);
    });

    it('derives seniorEligible server-side on walk-in bookings', async () => {
      const profiles = {
        young: { id: 'young', userId: 'u-y', dateOfBirth: new Date('1967-12-20T00:00:00.000Z') }, // 59
        senior: { id: 'senior', userId: 'u-s', dateOfBirth: new Date('1966-12-20T00:00:00.000Z') }, // 60
      };
      const db = buildInMemoryQueueDb({ queueMode: 'MANUAL', priorityPolicy: null, profiles });
      const svc = new QueueEngineService(db, undefined, undefined, new QueueAdvisoryService());

      await svc.addWalkIn(
        { userId: 'doc-u', roles: ['DOCTOR'] },
        'slot-1',
        { patientProfileId: 'young', seniorEligible: true },
      );
      await svc.addWalkIn(
        { userId: 'doc-u', roles: ['DOCTOR'] },
        'slot-1',
        { patientProfileId: 'senior', seniorEligible: false },
      );

      const byPatient = Object.fromEntries(db.appointments.map((a: any) => [a.patientProfileId, a]));
      expect(byPatient.young.seniorEligible).toBe(false);
      expect(byPatient.senior.seniorEligible).toBe(true);
      expect(byPatient.senior.currentPosition).toBe(1);
      expect(byPatient.young.currentPosition).toBe(2);
    });

    it('does not reorder for accessibility or follow-up in MANUAL mode, preserving MANUAL contract', async () => {
      const profiles = {
        routine: { id: 'routine', userId: 'u-r', dateOfBirth: new Date('1995-01-01T00:00:00.000Z') },
        access: { id: 'access', userId: 'u-a', dateOfBirth: new Date('1995-01-01T00:00:00.000Z') },
        follow: { id: 'follow', userId: 'u-f', dateOfBirth: new Date('1995-01-01T00:00:00.000Z') },
      };
      const db = buildInMemoryQueueDb({
        queueMode: 'MANUAL',
        priorityPolicy: {
          enableSeniorPriority: true,
          enableAccessibilityPriority: true,
          enableFollowUpOptimization: true,
        },
        profiles,
      });
      const svc = new QueueEngineService(db, undefined, undefined, new QueueAdvisoryService());

      await svc.bookConsultationWindow({ userId: 'u-r', roles: ['PATIENT'] }, { slotId: 'slot-1' });
      await svc.bookConsultationWindow({ userId: 'u-a', roles: ['PATIENT'] }, { slotId: 'slot-1', accessibilityFlag: true });
      await svc.bookConsultationWindow({ userId: 'u-f', roles: ['PATIENT'] }, { slotId: 'slot-1', visitCategory: 'FOLLOW_UP' });

      const ordered = [...db.appointments]
        .sort((x: any, y: any) => x.currentPosition - y.currentPosition)
        .map((a: any) => a.patientProfileId);
      expect(ordered).toEqual(['routine', 'access', 'follow']);
    });

    it('respects explicit enableSeniorPriority: false opt-out', async () => {
      const profiles = {
        young: { id: 'young', userId: 'u-y', dateOfBirth: new Date('2000-01-01T00:00:00.000Z') },
        senior: { id: 'senior', userId: 'u-s', dateOfBirth: new Date('1950-01-01T00:00:00.000Z') },
      };
      const db = buildInMemoryQueueDb({
        queueMode: 'MANUAL',
        priorityPolicy: { enableSeniorPriority: false },
        profiles,
      });
      const svc = new QueueEngineService(db, undefined, undefined, new QueueAdvisoryService());

      await svc.bookConsultationWindow({ userId: 'u-y', roles: ['PATIENT'] }, { slotId: 'slot-1' });
      await svc.bookConsultationWindow({ userId: 'u-s', roles: ['PATIENT'] }, { slotId: 'slot-1' });

      const byPatient = Object.fromEntries(db.appointments.map((a: any) => [a.patientProfileId, a]));
      // Eligibility is still accurately recorded, but reordering stays off when explicitly disabled
      expect(byPatient.senior.seniorEligible).toBe(true);
      expect(byPatient.young.currentPosition).toBe(1);
      expect(byPatient.senior.currentPosition).toBe(2);
    });

    it('never moves IN_PROGRESS consultations or doctor-locked positions', async () => {
      const profiles = {
        active: { id: 'active', userId: 'u-act', dateOfBirth: new Date('2000-01-01T00:00:00.000Z') },
        locked: { id: 'locked', userId: 'u-lck', dateOfBirth: new Date('2000-01-01T00:00:00.000Z') },
        senior: { id: 'senior', userId: 'u-sen', dateOfBirth: new Date('1955-01-01T00:00:00.000Z') },
      };
      const db = buildInMemoryQueueDb({ queueMode: 'MANUAL', priorityPolicy: null, profiles });
      const svc = new QueueEngineService(db, undefined, undefined, new QueueAdvisoryService());

      await svc.bookConsultationWindow({ userId: 'u-act', roles: ['PATIENT'] }, { slotId: 'slot-1' });
      await svc.bookConsultationWindow({ userId: 'u-lck', roles: ['PATIENT'] }, { slotId: 'slot-1' });

      // Mark first IN_PROGRESS and second locked
      db.appointments[0].status = 'IN_PROGRESS';
      db.appointments[1].isPositionLocked = true;

      await svc.bookConsultationWindow({ userId: 'u-sen', roles: ['PATIENT'] }, { slotId: 'slot-1' });

      const byPatient = Object.fromEntries(db.appointments.map((a: any) => [a.patientProfileId, a]));
      expect(byPatient.active.currentPosition).toBe(1);
      expect(byPatient.locked.currentPosition).toBe(2);
      expect(byPatient.senior.currentPosition).toBe(3);
    });
  });
});
