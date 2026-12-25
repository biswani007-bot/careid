import { ForbiddenException, BadRequestException } from '@nestjs/common';
import { AppointmentService } from '../application/use-cases/appointment.service';
import { QueueEngineService } from '../../schedule/application/use-cases/queue-engine.service';

describe('FAMILY_MEMBER 60+ Priority & Doctor Bulk Day Cancellation', () => {
  describe('QueueEngineService.resolveAuthoritativeSeniorEligibility (FAMILY_MEMBER)', () => {
    const createEngine = () =>
      new QueueEngineService({} as any, {} as any, {} as any, {} as any);

    it('returns true when 25yo account holder books for 70yo father (FAMILY_MEMBER)', async () => {
      const engine = createEngine();
      const tx = {
        patientProfile: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'acct-1',
            dateOfBirth: new Date('2001-01-01'), // age 25
          }),
        },
        familyMember: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'fm-father',
            patientProfileId: 'acct-1',
            dateOfBirth: new Date('1956-01-01'), // age 70
            status: 'ACTIVE',
          }),
        },
      };

      const eligible = await (engine as any).resolveAuthoritativeSeniorEligibility(tx, {
        recipientType: 'FAMILY_MEMBER',
        patientProfileId: 'acct-1',
        familyMemberId: 'fm-father',
        consultationDate: '2026-12-20',
        timeZone: 'UTC',
        seniorAgeThreshold: 60,
      });

      expect(eligible).toBe(true);
      expect(tx.patientProfile.findFirst).not.toHaveBeenCalled();
    });

    it('returns false when 70yo account holder books for 25yo dependent (FAMILY_MEMBER)', async () => {
      const engine = createEngine();
      const tx = {
        patientProfile: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'acct-senior',
            dateOfBirth: new Date('1956-01-01'), // age 70
          }),
        },
        familyMember: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'fm-child',
            patientProfileId: 'acct-senior',
            dateOfBirth: new Date('2001-01-01'), // age 25
            status: 'ACTIVE',
          }),
        },
      };

      const eligible = await (engine as any).resolveAuthoritativeSeniorEligibility(tx, {
        recipientType: 'FAMILY_MEMBER',
        patientProfileId: 'acct-senior',
        familyMemberId: 'fm-child',
        consultationDate: '2026-12-20',
        timeZone: 'UTC',
        seniorAgeThreshold: 60,
      });

      expect(eligible).toBe(false);
    });

    it('returns false when family member belongs to another patient profile (isolation)', async () => {
      const engine = createEngine();
      const tx = {
        familyMember: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'fm-other',
            patientProfileId: 'other-acct',
            dateOfBirth: new Date('1940-01-01'),
            status: 'ACTIVE',
          }),
        },
      };

      const eligible = await (engine as any).resolveAuthoritativeSeniorEligibility(tx, {
        recipientType: 'FAMILY_MEMBER',
        patientProfileId: 'acct-1',
        familyMemberId: 'fm-other',
        consultationDate: '2026-12-20',
        timeZone: 'UTC',
        seniorAgeThreshold: 60,
      });

      expect(eligible).toBe(false);
    });
  });

  describe('AppointmentService.cancelDayAppointments', () => {
    const buildHarness = (appointments: any[], opts?: { doctor?: any }) => {
      const callOrder: string[] = [];
      const updateMany = jest.fn().mockImplementation(async () => {
        callOrder.push('tx.appointment.updateMany');
        return { count: 1 };
      });
      const slotUpdateMany = jest.fn().mockImplementation(async () => {
        callOrder.push('tx.generatedSlot.updateMany');
        return { count: 4 };
      });
      const auditCreate = jest.fn().mockImplementation(async () => {
        callOrder.push('tx.auditLog.create');
        return { id: 'audit-1' };
      });
      const createNotification = jest.fn().mockImplementation(async () => {
        callOrder.push('notification.create');
        return { id: 'notif-1' };
      });

      const db: any = {
        doctorProfile: {
          findFirst: jest.fn().mockResolvedValue(
            opts && 'doctor' in opts
              ? opts.doctor
              : { id: 'doc-1', userId: 'user-doc-1', fullName: 'Victor Van Doom' },
          ),
        },
        appointment: {
          findMany: jest.fn().mockResolvedValue(appointments),
        },
        $transaction: jest.fn().mockImplementation(async (cb: any) => {
          callOrder.push('tx.start');
          const res = await cb({
            appointment: { updateMany },
            generatedSlot: { updateMany: slotUpdateMany },
            auditLog: { create: auditCreate },
          });
          callOrder.push('tx.commit');
          return res;
        }),
      };

      const logger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn() };
      const notifSvc: any = { createNotification };
      const svc = new AppointmentService(
        {} as any,
        logger,
        db,
        undefined,
        notifSvc,
      );

      return { svc, db, updateMany, slotUpdateMany, auditCreate, createNotification, callOrder };
    };

    it('rejects non-doctor callers with ForbiddenException', async () => {
      const { svc } = buildHarness([], { doctor: null });
      await expect(
        svc.cancelDayAppointments('patient-user', ['PATIENT'], {
          date: '2026-12-21',
          cancellationReason: 'Physician Availability / Emergency',
        }),
      ).rejects.toThrow(ForbiddenException);
    });

    it('rejects invalid date format with BadRequestException', async () => {
      const { svc } = buildHarness([]);
      await expect(
        svc.cancelDayAppointments('user-doc-1', ['DOCTOR'], {
          date: '21-12-2026',
          cancellationReason: 'Physician Availability / Emergency',
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('dryRun returns exact counts without mutating DB or notifying patients', async () => {
      const appts = [
        { id: 'a1', status: 'SCHEDULED', startTime: '09:00', patientProfile: { id: 'p1', userId: 'u1' } },
        { id: 'a2', status: 'CONFIRMED', startTime: '09:30', patientProfile: { id: 'p2', userId: 'u2' } },
        { id: 'a3', status: 'IN_PROGRESS', startTime: '10:00', patientProfile: { id: 'p3', userId: 'u3' } },
        { id: 'a4', status: 'COMPLETED', startTime: '08:00', patientProfile: { id: 'p4', userId: 'u4' } },
        { id: 'a5', status: 'CANCELLED', startTime: '08:30', patientProfile: { id: 'p5', userId: 'u5' } },
      ];
      const { svc, db, createNotification } = buildHarness(appts);

      const res = await svc.cancelDayAppointments('user-doc-1', ['DOCTOR'], {
        date: '2026-12-21',
        cancellationReason: 'Emergency Clinical Duty',
        dryRun: true,
      });

      expect(res.dryRun).toBe(true);
      expect(res.eligibleCount).toBe(2);
      expect(res.protectedInProgressCount).toBe(1);
      expect(res.skippedCount).toBe(2);
      expect(res.cancelledCount).toBe(0);
      expect(db.$transaction).not.toHaveBeenCalled();
      expect(createNotification).not.toHaveBeenCalled();
    });

    it('cancels 50 eligible appointments atomically, protects IN_PROGRESS, blocks slots, and notifies after commit', async () => {
      const appts = Array.from({ length: 50 }, (_, idx) => ({
        id: `appt-${idx + 1}`,
        status: idx % 2 === 0 ? 'SCHEDULED' : 'CONFIRMED',
        startTime: `${String(Math.floor(idx / 4) + 8).padStart(2, '0')}:${String((idx % 4) * 15).padStart(2, '0')}`,
        appointmentDate: new Date('2026-12-21T00:00:00.000Z'),
        patientProfile: { id: `p-${idx + 1}`, userId: `u-${idx + 1}` },
      }));
      appts.push({
        id: 'appt-in-progress',
        status: 'IN_PROGRESS',
        startTime: '08:00',
        appointmentDate: new Date('2026-12-21T00:00:00.000Z'),
        patientProfile: { id: 'p-ip', userId: 'u-ip' },
      });

      const { svc, updateMany, slotUpdateMany, auditCreate, createNotification, callOrder } = buildHarness(appts);
      const res = await svc.cancelDayAppointments('user-doc-1', ['DOCTOR'], {
        date: '2026-12-21',
        cancellationReason: 'Physician Availability / Emergency',
        remarks: 'Urgent hospital emergency',
        dryRun: false,
      });

      expect(res.cancelledCount).toBe(50);
      expect(res.protectedInProgressCount).toBe(1);
      expect(res.slotsBlockedCount).toBe(4);
      expect(res.notificationsQueued).toBe(50);
      expect(slotUpdateMany).toHaveBeenCalledTimes(1);
      expect(auditCreate).toHaveBeenCalledTimes(1);
      expect(createNotification).toHaveBeenCalledTimes(50);

      // Regression check: only valid Prisma AppointmentStatus enum values (never CHECKED_IN)
      const firstCallArgs = updateMany.mock.calls[0][0];
      expect(firstCallArgs.where.status.in).toEqual(['SCHEDULED', 'CONFIRMED', 'RESCHEDULED']);
      expect(firstCallArgs.where.status.in).not.toContain('CHECKED_IN');

      // Notifications must happen strictly AFTER transaction commit
      const commitIdx = callOrder.indexOf('tx.commit');
      const firstNotifIdx = callOrder.indexOf('notification.create');
      expect(commitIdx).toBeGreaterThan(-1);
      expect(firstNotifIdx).toBeGreaterThan(commitIdx);
    });

    it('strictly isolates selected date (2026-12-21) and doctor ownership (A/B/C/D/E)', async () => {
      const store = [
        { id: 'A', doctorProfileId: 'doc-1', appointmentDate: new Date('2026-12-20T09:00:00.000Z'), status: 'SCHEDULED', isDeleted: false, patientProfile: { id: 'pA', userId: 'uA' } },
        { id: 'B', doctorProfileId: 'doc-1', appointmentDate: new Date('2026-12-21T00:00:00.000Z'), status: 'SCHEDULED', isDeleted: false, patientProfile: { id: 'pB', userId: 'uB' } },
        { id: 'C', doctorProfileId: 'doc-1', appointmentDate: new Date('2026-12-21T23:59:59.000Z'), status: 'CONFIRMED', isDeleted: false, patientProfile: { id: 'pC', userId: 'uC' } },
        { id: 'D', doctorProfileId: 'doc-1', appointmentDate: new Date('2026-12-22T00:00:00.000Z'), status: 'SCHEDULED', isDeleted: false, patientProfile: { id: 'pD', userId: 'uD' } },
        { id: 'E', doctorProfileId: 'doc-2', appointmentDate: new Date('2026-12-21T10:00:00.000Z'), status: 'SCHEDULED', isDeleted: false, patientProfile: { id: 'pE', userId: 'uE' } },
      ];

      const logger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn() };
      const createNotification = jest.fn().mockResolvedValue({ id: 'n-1' });
      const db: any = {
        doctorProfile: {
          findFirst: jest.fn().mockResolvedValue({ id: 'doc-1', userId: 'user-doc-1', fullName: 'Doctor One' }),
        },
        appointment: {
          findMany: jest.fn().mockImplementation(async ({ where }: any) =>
            store.filter(
              (a) =>
                a.doctorProfileId === where.doctorProfileId &&
                a.isDeleted === where.isDeleted &&
                a.appointmentDate >= where.appointmentDate.gte &&
                a.appointmentDate <= where.appointmentDate.lte,
            ),
          ),
        },
        $transaction: jest.fn().mockImplementation(async (cb: any) =>
          cb({
            appointment: {
              updateMany: jest.fn().mockImplementation(async ({ where, data }: any) => {
                const match = store.find(
                  (a) =>
                    a.id === where.id &&
                    a.doctorProfileId === where.doctorProfileId &&
                    where.status.in.includes(a.status),
                );
                if (match) {
                  match.status = data.status;
                  return { count: 1 };
                }
                return { count: 0 };
              }),
            },
            generatedSlot: { updateMany: jest.fn().mockResolvedValue({ count: 0 }) },
            auditLog: { create: jest.fn().mockResolvedValue({ id: 'audit' }) },
          }),
        ),
      };

      const svc = new AppointmentService({} as any, logger, db, undefined, { createNotification } as any);
      const res = await svc.cancelDayAppointments('user-doc-1', ['DOCTOR'], {
        date: '2026-12-21',
        cancellationReason: 'Physician Availability / Emergency',
        dryRun: false,
      });

      expect(res.cancelledCount).toBe(2);
      expect(store.find((a) => a.id === 'A')?.status).toBe('SCHEDULED');
      expect(store.find((a) => a.id === 'B')?.status).toBe('CANCELLED');
      expect(store.find((a) => a.id === 'C')?.status).toBe('CANCELLED');
      expect(store.find((a) => a.id === 'D')?.status).toBe('SCHEDULED');
      expect(store.find((a) => a.id === 'E')?.status).toBe('SCHEDULED');
      expect(createNotification).toHaveBeenCalledTimes(2);
    });
  });
});
