import { ConflictException, ForbiddenException, BadRequestException } from '@nestjs/common';
import { ScheduleService } from '../application/use-cases/schedule.service';
import { SlotEngineService } from '../application/use-cases/slot-engine.service';

describe('Manual Appointment Slot Management & Coexistence', () => {
  const futureDate = '2028-06-12'; // Always in the future (Monday, dayOfWeek = 1)
  const docUser = { userId: 'user-doc-1', roles: ['DOCTOR'] };
  const otherDocUser = { userId: 'user-doc-2', roles: ['DOCTOR'] };

  function buildService(overrides: {
    txSlots?: any[];
    txAppointments?: any[];
    existingSlot?: any;
    doctorVerificationStatus?: string;
    serviceActive?: boolean;
    serviceDoctorId?: string;
    preservedSlotsAfterDelete?: any[];
  } = {}) {
    const schedule = {
      id: 'sched-1',
      ownerType: 'DOCTOR',
      doctorProfileId: 'doc-1',
      title: 'Dr. Test Schedule',
      timezone: 'America/New_York',
      slotDurationMinutes: 30,
      bufferMinutes: 0,
      maxPatientsPerSlot: 1,
      effectiveFrom: new Date('2026-01-01'),
      isActive: true,
      isDeleted: false,
      workingHours: [
        { dayOfWeek: 1, sessionType: 'MORNING', startTime: '09:00', endTime: '17:00', breakStart: '12:00', breakEnd: '13:00', isEnabled: true, createdAt: new Date() },
      ],
      exceptions: [],
      leaveBlocks: [],
    };

    const repository: any = {
      findDoctorProfileByUserId: jest.fn(async (uid: string) => {
        if (uid === 'user-doc-1') {
          return { id: 'doc-1', userId: 'user-doc-1', verificationStatus: overrides.doctorVerificationStatus ?? 'VERIFIED', isDeleted: false, clinicalPracticeType: 'HUMAN_HEALTHCARE' };
        }
        if (uid === 'user-doc-2') {
          return { id: 'doc-2', userId: 'user-doc-2', verificationStatus: 'VERIFIED', isDeleted: false, clinicalPracticeType: 'HUMAN_HEALTHCARE' };
        }
        return null;
      }),
      findSchedules: jest.fn(async () => [schedule]),
      findScheduleById: jest.fn(async (id: string) => (id === 'sched-1' ? schedule : null)),
      findHolidaysInRange: jest.fn(async () => []),
      findWorkingHours: jest.fn(async () => schedule.workingHours),
      findExceptions: jest.fn(async () => []),
      deleteSlotsByScheduleAndDate: jest.fn(async () => {}),
      bulkUpsertSlots: jest.fn(async (arr: any[]) => arr.length),
      findSlotsByScheduleAndDate: jest.fn(async () => overrides.preservedSlotsAfterDelete ?? []),
      createAuditLog: jest.fn(async () => ({})),
    };

    const txMock: any = {
      $executeRaw: jest.fn(async () => 1),
      generatedSlot: {
        findMany: jest.fn(async () => overrides.txSlots ?? []),
        create: jest.fn(async ({ data }: any) => ({
          id: 'manual-slot-1',
          ...data,
          createdAt: new Date(),
          updatedAt: new Date(),
          consultationService: {
            id: 'svc-1',
            name: 'Cardiology Follow-Up',
            consultationType: 'IN_PERSON',
            durationMinutes: 30,
            price: 150,
            currency: 'USD',
          },
          schedule: { timezone: schedule.timezone },
        })),
        update: jest.fn(async ({ data }: any) => ({
          id: 'manual-slot-1',
          scheduleId: 'sched-1',
          slotDate: data.slotDate ?? new Date(`${futureDate}T00:00:00.000Z`),
          startTime: data.startTime ?? '10:00',
          endTime: data.endTime ?? '10:30',
          durationMinutes: data.durationMinutes ?? 30,
          status: data.status ?? 'AVAILABLE',
          source: 'MANUAL',
          consultationServiceId: 'svc-1',
          notes: data.notes ?? null,
          createdAt: new Date(),
          updatedAt: new Date(),
          consultationService: {
            id: 'svc-1',
            name: 'Cardiology Follow-Up',
            consultationType: 'IN_PERSON',
            durationMinutes: 30,
            price: 150,
            currency: 'USD',
          },
          schedule: { timezone: schedule.timezone },
        })),
      },
      appointment: {
        findMany: jest.fn(async () => overrides.txAppointments ?? []),
      },
      scheduleAuditLog: {
        create: jest.fn(async () => ({})),
      },
    };

    const db: any = {
      user: {
        findUnique: jest.fn(async () => ({ id: 'user-doc-1', status: 'ACTIVE', isDeleted: false })),
      },
      doctorConsultationService: {
        findFirst: jest.fn(async () => ({
          id: 'svc-1',
          doctorProfileId: overrides.serviceDoctorId ?? 'doc-1',
          name: 'Cardiology Follow-Up',
          consultationType: 'IN_PERSON',
          durationMinutes: 30,
          price: 150,
          currency: 'USD',
          practiceType: 'HUMAN_HEALTHCARE',
          isActive: overrides.serviceActive ?? true,
          isDeleted: false,
        })),
      },
      generatedSlot: {
        findUnique: jest.fn(async () => overrides.existingSlot ?? null),
        findMany: jest.fn(async () => overrides.txSlots ?? []),
      },
      appointment: {
        findFirst: jest.fn(async () => null),
        findMany: jest.fn(async () => overrides.txAppointments ?? []),
      },
      $transaction: jest.fn(async (cb: any) => cb(txMock)),
    };

    const logger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn() };
    const slotEngine = new SlotEngineService();
    const service = new ScheduleService(repository, slotEngine, logger, db);
    return { service, repository, db, txMock, schedule };
  }

  it('creates a manual slot with source=MANUAL and consultation service metadata', async () => {
    const { service } = buildService();
    const res = await service.createManualSlot(docUser, {
      slotDate: futureDate,
      startTime: '10:00',
      consultationServiceId: 'svc-1',
      notes: 'Manual follow-up slot',
    });

    expect(res.source).toBe('MANUAL');
    expect(res.endTime).toBe('10:30');
    expect(res.durationMinutes).toBe(30);
    expect(res.consultationService?.name).toBe('Cardiology Follow-Up');
    expect(res.timezone).toBe('America/New_York');
  });

  it('rejects overlapping manual slot with 409 ConflictException', async () => {
    const { service } = buildService({
      txSlots: [{ id: 'existing-1', startTime: '10:00', endTime: '10:30', source: 'GENERATED', status: 'AVAILABLE' }],
    });

    await expect(
      service.createManualSlot(docUser, {
        slotDate: futureDate,
        startTime: '10:15',
        consultationServiceId: 'svc-1',
      }),
    ).rejects.toThrow(ConflictException);
  });

  it('rejects slot creation inside configured lunch break', async () => {
    const { service } = buildService();
    await expect(
      service.createManualSlot(docUser, {
        slotDate: futureDate,
        startTime: '12:00',
        consultationServiceId: 'svc-1',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('rejects slot creation for unverified/pending doctor', async () => {
    const { service } = buildService({ doctorVerificationStatus: 'PENDING' });
    await expect(
      service.createManualSlot(docUser, {
        slotDate: futureDate,
        startTime: '10:00',
        consultationServiceId: 'svc-1',
      }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rejects cross-doctor edit and booked-slot cancellation', async () => {
    const { service: sCross } = buildService({
      existingSlot: {
        id: 'manual-slot-1',
        scheduleId: 'sched-1',
        slotDate: new Date(`${futureDate}T00:00:00.000Z`),
        startTime: '10:00',
        endTime: '10:30',
        durationMinutes: 30,
        status: 'AVAILABLE',
        schedule: { id: 'sched-1', doctorProfileId: 'doc-1', timezone: 'America/New_York', workingHours: [], exceptions: [], leaveBlocks: [] },
      },
    });
    await expect(sCross.updateManualSlot(otherDocUser, 'manual-slot-1', { startTime: '11:00' })).rejects.toThrow(ForbiddenException);

    const { service: sBooked } = buildService({
      existingSlot: {
        id: 'manual-slot-1',
        scheduleId: 'sched-1',
        status: 'BOOKED',
        schedule: { id: 'sched-1', doctorProfileId: 'doc-1' },
      },
    });
    await expect(sBooked.cancelManualSlot(docUser, 'manual-slot-1')).rejects.toThrow(ConflictException);
  });

  it('preserves manual slots during automatic generateSlots and reports skipped conflicts', async () => {
    const manualSlot = {
      id: 'manual-slot-1',
      scheduleId: 'sched-1',
      slotDate: new Date(`${futureDate}T00:00:00.000Z`),
      startTime: '10:00',
      endTime: '10:30',
      durationMinutes: 30,
      status: 'AVAILABLE',
      source: 'MANUAL',
      createdAt: new Date(),
    };
    const { service, repository } = buildService({
      preservedSlotsAfterDelete: [manualSlot],
    });

    const result = await service.generateSlots('sched-1', { fromDate: futureDate, toDate: futureDate }, docUser);
    expect(repository.deleteSlotsByScheduleAndDate).toHaveBeenCalled();
    expect(result.skipped).toBeGreaterThanOrEqual(1);
    expect(result.conflicts).toBeGreaterThanOrEqual(1);
  });

  it('filters getDoctorAvailability by slot consultationServiceId when specified', async () => {
    const { service } = buildService({
      preservedSlotsAfterDelete: [
        {
          id: 'slot-match',
          scheduleId: 'sched-1',
          slotDate: new Date(`${futureDate}T00:00:00.000Z`),
          startTime: '09:00',
          endTime: '09:30',
          durationMinutes: 30,
          status: 'AVAILABLE',
          source: 'MANUAL',
          consultationServiceId: 'svc-1',
          createdAt: new Date(),
        },
        {
          id: 'slot-other-svc',
          scheduleId: 'sched-1',
          slotDate: new Date(`${futureDate}T00:00:00.000Z`),
          startTime: '10:00',
          endTime: '10:30',
          durationMinutes: 30,
          status: 'AVAILABLE',
          source: 'MANUAL',
          consultationServiceId: 'svc-other',
          createdAt: new Date(),
        },
      ],
    });

    const avail = await service.getDoctorAvailability('doc-1', futureDate, futureDate, 'svc-1');
    expect(avail.slots.map((s) => s.id)).toEqual(['slot-match']);
  });
});
