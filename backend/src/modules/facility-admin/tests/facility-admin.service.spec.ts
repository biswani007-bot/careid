import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { FacilityAdminService } from '../facility-admin.service';

function makePrismaMock(overrides: Record<string, any> = {}) {
  const facilityA = {
    id: 'fac-a',
    name: 'Facility Alpha',
    facilityCode: 'FAC-A',
    facilityType: 'HOSPITAL',
    city: 'Austin',
    state: 'TX',
    timezone: 'America/Chicago',
    billingCurrency: 'USD',
    verificationStatus: 'VERIFIED',
    adminLoginEmail: 'admin@alpha.org',
    isDeleted: false,
    departments: [],
    licenses: [],
    accreditations: [],
    documents: [],
  };
  return {
    user: {
      findUnique: jest.fn().mockResolvedValue({
        id: 'user-fa-1',
        email: 'admin@alpha.org',
        phone: 'fa:admin@alpha.org',
        status: 'ACTIVE',
      }),
    },
    facility: {
      findFirst: jest.fn().mockResolvedValue(facilityA),
      update: jest.fn().mockImplementation(async ({ data }) => ({ ...facilityA, ...data })),
    },
    facilityAuditLog: { create: jest.fn().mockResolvedValue({}) },
    doctorFacility: {
      count: jest.fn().mockResolvedValue(2),
      findFirst: jest.fn().mockResolvedValue(null),
      findMany: jest.fn().mockResolvedValue([]),
    },
    appointment: {
      findMany: jest.fn().mockResolvedValue([]),
      count: jest.fn().mockResolvedValue(0),
      findFirst: jest.fn().mockResolvedValue(null),
    },
    doctorScheduleSlot: {
      findMany: jest.fn().mockResolvedValue([]),
    },
    ...overrides,
  };
}

describe('FacilityAdminService — RBAC & Facility Isolation', () => {
  it('resolves assigned facility strictly from authenticated user email', async () => {
    const prisma = makePrismaMock();
    const svc = new FacilityAdminService(prisma as any);
    const me = await svc.getMe('user-fa-1');
    expect(me.facility.id).toBe('fac-a');
    expect(prisma.facility.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          adminLoginEmail: { equals: 'admin@alpha.org', mode: 'insensitive' },
        }),
      }),
    );
  });

  it('rejects access when authenticated user has no assigned facility', async () => {
    const prisma = makePrismaMock({
      facility: { findFirst: jest.fn().mockResolvedValue(null) },
    });
    const svc = new FacilityAdminService(prisma as any);
    await expect(svc.getDashboard('user-fa-1')).rejects.toThrow(ForbiddenException);
  });

  it('blocks viewing doctor not mapped to authenticated facility (cross-facility isolation)', async () => {
    const prisma = makePrismaMock();
    const svc = new FacilityAdminService(prisma as any);
    await expect(svc.getDoctorDetail('user-fa-1', 'doc-from-fac-b')).rejects.toThrow(NotFoundException);
    await expect(svc.getDoctorSchedule('user-fa-1', 'doc-from-fac-b', 'week')).rejects.toThrow(NotFoundException);
  });

  it('blocks Facility Admin from modifying Super Admin governance fields', async () => {
    const prisma = makePrismaMock();
    const svc = new FacilityAdminService(prisma as any);
    for (const payload of [
      { verificationStatus: 'VERIFIED' },
      { facilityCode: 'HACK-01' },
      { adminLoginEmail: 'other@evil.com' },
      { isDeleted: true },
    ]) {
      await expect(svc.updateOwnFacility('user-fa-1', payload)).rejects.toThrow(ForbiddenException);
    }
    expect(prisma.facility.update).not.toHaveBeenCalled();
  });

  it('computes real facility-scoped dashboard stats from database appointments', async () => {
    const today = new Date();
    const todayUtc = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate(), 10));
    const prisma = makePrismaMock({
      appointment: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'a1', patientProfileId: 'p1', doctorProfileId: 'd1', appointmentDate: todayUtc, status: 'COMPLETED' },
          { id: 'a2', patientProfileId: 'p2', doctorProfileId: 'd1', appointmentDate: todayUtc, status: 'CONFIRMED' },
          { id: 'a3', patientProfileId: 'p1', doctorProfileId: 'd2', appointmentDate: todayUtc, status: 'CANCELLED' },
        ]),
        count: jest.fn().mockResolvedValue(3),
      },
    });
    const svc = new FacilityAdminService(prisma as any);
    const res = await svc.getDashboard('user-fa-1');

    expect(res.stats.totalMappedDoctors).toBe(2);
    expect(res.stats.totalPatients).toBe(2);
    expect(res.stats.totalAppointments).toBe(3);
    expect(res.stats.todaysAppointments).toBe(3);
    expect(res.stats.completedAppointments).toBe(1);
    expect(res.stats.upcomingAppointments).toBe(1);
    expect(res.stats.cancelledAppointments).toBe(1);
  });

  it('returns read-only schedule scoped to mapped doctor and assigned facility', async () => {
    const prisma = makePrismaMock({
      doctorFacility: {
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue({
          doctor: { id: 'd1', fullName: 'Dr. A' },
        }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      doctorScheduleSlot: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 's1',
            startTime: new Date('2026-12-28T09:00:00.000Z'),
            endTime: new Date('2026-12-28T09:30:00.000Z'),
            isBooked: true,
          },
        ]),
      },
    });
    const svc = new FacilityAdminService(prisma as any);
    const schedule = await svc.getDoctorSchedule('user-fa-1', 'd1', 'day', '2026-12-28');
    expect(schedule.readOnly).toBe(true);
    expect(schedule.slots).toHaveLength(1);
    expect(schedule.slots[0].status).toBe('BOOKED');
  });

  it('uses real GeneratedSlot and LeaveBlock records when available', async () => {
    const prisma = makePrismaMock({
      doctorFacility: {
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue({
          doctor: { id: 'd1', fullName: 'Dr. A' },
        }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      schedule: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'sch-1', title: 'Morning Clinic', timezone: 'America/New_York', slotDurationMinutes: 30 },
        ]),
      },
      generatedSlot: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'gs-1',
            slotDate: new Date('2026-12-28T00:00:00.000Z'),
            startTime: '09:00',
            endTime: '09:30',
            durationMinutes: 30,
            slotMode: 'CONSULTATION_WINDOW',
            maxCapacity: 5,
            bookedCount: 2,
            status: 'AVAILABLE',
          },
        ]),
      },
      leaveBlock: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'lb-1',
            leaveType: 'VACATION',
            startDate: new Date('2026-12-29T00:00:00.000Z'),
            endDate: new Date('2026-12-30T00:00:00.000Z'),
            reason: 'Annual leave',
          },
        ]),
      },
      scheduleException: { findMany: jest.fn().mockResolvedValue([]) },
    });
    const svc = new FacilityAdminService(prisma as any);
    const sched = await svc.getDoctorSchedule('user-fa-1', 'd1', 'week', '2026-12-28');
    expect(sched.timezone).toBe('America/New_York');
    expect(sched.slots[0].slotMode).toBe('CONSULTATION_WINDOW');
    expect(sched.slots[0].bookedCount).toBe(2);
    expect(sched.unavailablePeriods).toHaveLength(1);
    expect(sched.unavailablePeriods[0].type).toBe('LEAVE');
  });

  it('blocks accessing chat conversations outside assigned facility', async () => {
    const prisma = makePrismaMock({
      conversation: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
    });
    const svc = new FacilityAdminService(prisma as any);
    await expect(svc.getChatMessages('user-fa-1', 'conv-other-fac')).rejects.toThrow(NotFoundException);
    await expect(svc.sendChatMessage('user-fa-1', 'conv-other-fac', 'hi')).rejects.toThrow(NotFoundException);
  });

  it('blocks replying to support tickets owned by another user/facility', async () => {
    const prisma = makePrismaMock();
    const supportMock: any = {
      getTicketById: jest.fn().mockResolvedValue({ id: 'tkt-1', userId: 'other-user' }),
      addReply: jest.fn(),
    };
    const svc = new FacilityAdminService(prisma as any, supportMock);
    await expect(svc.replySupportTicket('user-fa-1', 'tkt-1', 'hello')).rejects.toThrow(NotFoundException);
    expect(supportMock.addReply).not.toHaveBeenCalled();
  });
});
