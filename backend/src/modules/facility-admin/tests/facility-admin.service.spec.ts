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
    const chicagoTodayStr = new Intl.DateTimeFormat('en-CA', {
      timeZone: 'America/Chicago',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(new Date());
    const todayInFacilityTz = new Date(`${chicagoTodayStr}T10:00:00.000Z`);
    const prisma = makePrismaMock({
      doctorFacility: {
        count: jest.fn().mockResolvedValue(2),
        findFirst: jest.fn().mockResolvedValue(null),
        findMany: jest.fn().mockResolvedValue([
          { doctor: { id: 'd1', fullName: 'Dr. One', providerIdentifier: 'D1', primarySpecialization: 'Cardiology', clinicalPracticeType: 'HUMAN_HEALTHCARE', profilePhotoUrl: null, verificationStatus: 'VERIFIED' } },
          { doctor: { id: 'd2', fullName: 'Dr. Two', providerIdentifier: 'D2', primarySpecialization: 'Internal Medicine', clinicalPracticeType: 'HUMAN_HEALTHCARE', profilePhotoUrl: null, verificationStatus: 'VERIFIED' } },
        ]),
      },
      appointment: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'a1', patientProfileId: 'p1', doctorProfileId: 'd1', appointmentDate: todayInFacilityTz, status: 'COMPLETED' },
          { id: 'a2', patientProfileId: 'p2', doctorProfileId: 'd1', appointmentDate: todayInFacilityTz, status: 'CONFIRMED' },
          { id: 'a3', patientProfileId: 'p1', doctorProfileId: 'd2', appointmentDate: todayInFacilityTz, status: 'CANCELLED' },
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

  it('includes both HUMAN and VETERINARY mapped doctors and NULL-facility appointments while excluding other facilities and soft-deleted rows', async () => {
    const findManyAppts = jest.fn().mockResolvedValue([
      {
        id: 'a-metro',
        patientProfileId: 'p1',
        doctorProfileId: 'doc-human',
        appointmentDate: new Date('2026-12-28T00:00:00.000Z'),
        status: 'COMPLETED',
      },
      {
        id: 'a-null-vet',
        patientProfileId: 'p2',
        doctorProfileId: 'doc-vet',
        appointmentDate: new Date('2026-12-28T00:00:00.000Z'),
        status: 'SCHEDULED',
      },
    ]);
    const prisma = makePrismaMock({
      facility: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'fac-a',
          name: 'Metro General Hospital',
          facilityCode: 'FAC-METRO-001',
          timezone: 'America/New_York',
          verificationStatus: 'VERIFIED',
          adminLoginEmail: 'admin@alpha.org',
          isDeleted: false,
        }),
      },
      doctorFacility: {
        count: jest.fn().mockResolvedValue(2),
        findFirst: jest.fn().mockResolvedValue(null),
        findMany: jest.fn().mockResolvedValue([
          {
            doctor: {
              id: 'doc-human',
              fullName: 'Dr. Human',
              providerIdentifier: 'DOC-1',
              primarySpecialization: 'Cardiology',
              clinicalPracticeType: 'HUMAN_HEALTHCARE',
              profilePhotoUrl: null,
              verificationStatus: 'VERIFIED',
            },
          },
          {
            doctor: {
              id: 'doc-vet',
              fullName: 'Dr. Vet',
              providerIdentifier: 'DOC-2',
              primarySpecialization: 'Veterinary Medicine',
              clinicalPracticeType: 'VETERINARY_MEDICINE',
              profilePhotoUrl: null,
              verificationStatus: 'VERIFIED',
            },
          },
        ]),
      },
      appointment: {
        findMany: findManyAppts,
        count: jest.fn().mockResolvedValue(2),
        findFirst: jest.fn().mockResolvedValue(null),
      },
      pet: {
        findMany: jest.fn().mockResolvedValue([{ id: 'pet-1', name: 'Rrrr' }]),
      },
    });

    const svc = new FacilityAdminService(prisma as any);
    const res = await svc.getDashboard('user-fa-1');

    // Verify shared scope filter enforces isDeleted=false and OR([facilityId, {facilityId:null, doctorProfileId in mapped}])
    expect(findManyAppts).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          isDeleted: false,
          OR: [
            { facilityId: 'fac-a' },
            { facilityId: null, doctorProfileId: { in: ['doc-human', 'doc-vet'] } },
          ],
        },
      }),
    );

    // Recent appointments sorted by createdAt desc + deterministic id desc
    expect(findManyAppts).toHaveBeenCalledWith(
      expect.objectContaining({
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      }),
    );

    expect(res.facility.timezone).toBe('America/New_York');
    expect(res.stats.totalMappedDoctors).toBe(2);
    expect(res.stats.totalAppointments).toBe(2);
    expect(res.stats.completedAppointments).toBe(1);
    expect(res.stats.totalPatients).toBe(2);
    expect(res.doctorActivity).toHaveLength(2);
    expect(res.doctorActivity.find((d) => d.doctorId === 'doc-vet')?.clinicalPracticeType).toBe('VETERINARY_MEDICINE');
    expect(res.doctorActivity.find((d) => d.doctorId === 'doc-vet')?.totalAppointments).toBe(1);
  });

  it('computes facility timezone today boundaries correctly for America/New_York vs UTC', () => {
    const prisma = makePrismaMock();
    const svc = new FacilityAdminService(prisma as any);
    // 2026-12-29 04:00:00 UTC is 2026-12-28 23:00:00 EST (America/New_York)
    const refUtc = new Date('2026-12-29T04:00:00.000Z');
    const ny = (svc as any).getFacilityTodayBounds('America/New_York', refUtc);
    const utc = (svc as any).getFacilityTodayBounds('UTC', refUtc);
    expect(ny.todayKey).toBe('2026-12-28');
    expect(utc.todayKey).toBe('2026-12-29');
    expect(ny.start.toISOString()).toBe('2026-12-28T00:00:00.000Z');
    expect(ny.end.toISOString()).toBe('2026-12-29T00:00:00.000Z');
  });

  it('deduplicates appointments and keeps facility isolation when mappedDoctorIds is empty', async () => {
    const findManyAppts = jest.fn().mockResolvedValue([
      {
        id: 'dup-1',
        patientProfileId: 'p1',
        doctorProfileId: 'd1',
        appointmentDate: new Date('2026-12-28T00:00:00.000Z'),
        status: 'IN_PROGRESS',
      },
      {
        id: 'dup-1',
        patientProfileId: 'p1',
        doctorProfileId: 'd1',
        appointmentDate: new Date('2026-12-28T00:00:00.000Z'),
        status: 'IN_PROGRESS',
      },
    ]);
    const prisma = makePrismaMock({
      doctorFacility: {
        count: jest.fn().mockResolvedValue(0),
        findFirst: jest.fn().mockResolvedValue(null),
        findMany: jest.fn().mockResolvedValue([]),
      },
      appointment: {
        findMany: findManyAppts,
        count: jest.fn().mockResolvedValue(0),
        findFirst: jest.fn().mockResolvedValue(null),
      },
    });
    const svc = new FacilityAdminService(prisma as any);
    const res = await svc.getDashboard('user-fa-1');

    expect(findManyAppts).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { isDeleted: false, OR: [{ facilityId: 'fac-a' }] },
      }),
    );
    expect(res.stats.totalAppointments).toBe(1);
    expect(res.stats.inProgressAppointments).toBe(1);
  });

  it('returns authenticated Facility Admin photo URLs for local patient/family/pet photos and preserves external URLs', async () => {
    const prisma = makePrismaMock({
      doctorFacility: {
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue(null),
        findMany: jest.fn().mockResolvedValue([{ doctorId: 'd1' }]),
      },
      appointment: {
        findMany: jest.fn().mockResolvedValue([{ patientProfileId: 'p1' }]),
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue({ id: 'a1' }),
      },
      patientProfile: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'p1',
            userId: 'u1',
            patientNumber: 'PAT-1',
            firstName: 'John',
            lastName: 'Smith',
            gender: 'MALE',
            dateOfBirth: new Date('1990-01-01T00:00:00.000Z'),
            bloodGroup: 'O+',
            photoUrl: '/api/v1/patients/me/photo/file/patient-p1-123.png',
            photoKey: 'uploads/photos/patient-p1-123.png',
            createdAt: new Date('2026-01-01T00:00:00.000Z'),
            user: { email: 'john@example.com', phone: '+15550001' },
            familyMembers: [
              { id: 'fm1', fullName: 'Jane Smith', relationship: 'SPOUSE', phone: '+15550002', dateOfBirth: null, photoKey: 'fm1-uuid.jpg', status: 'ACTIVE' },
            ],
          },
          {
            id: 'p2',
            userId: 'u2',
            patientNumber: 'PAT-2',
            firstName: 'Alex',
            lastName: 'Morgan',
            gender: 'FEMALE',
            dateOfBirth: null,
            bloodGroup: null,
            photoUrl: 'https://images.unsplash.com/photo-1234',
            photoKey: 'alex.jpg',
            createdAt: new Date('2026-01-01T00:00:00.000Z'),
            user: { email: 'alex@example.com', phone: '+15550003' },
            familyMembers: [],
          },
        ]),
      },
      pet: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'pet1', ownerUserId: 'u1', name: 'Rex', species: 'Dog', breed: 'Labrador', gender: 'M', age: 3, dob: null, photoKey: null },
        ]),
      },
    });
    const svc = new FacilityAdminService(prisma as any);
    const patients = await svc.getPatients('user-fa-1');

    expect(patients[0].photoUrl).toBe('/api/v1/facility-admin/patients/MAIN_PATIENT/p1/photo');
    expect(patients[0].familyMembers[0].photoUrl).toBe('/api/v1/facility-admin/patients/FAMILY_MEMBER/fm1/photo');
    expect(patients[0].pets[0].photoUrl).toBeNull();
    expect(patients[1].photoUrl).toBe('https://images.unsplash.com/photo-1234');
  });

  it('rejects cross-facility subject photo requests', async () => {
    const prisma = makePrismaMock({
      doctorFacility: {
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue(null),
        findMany: jest.fn().mockResolvedValue([{ doctorId: 'd1' }]),
      },
      appointment: {
        findMany: jest.fn().mockResolvedValue([{ patientProfileId: 'p1' }]),
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue(null),
      },
    });
    const svc = new FacilityAdminService(prisma as any);
    await expect(svc.getSubjectPhoto('user-fa-1', 'MAIN_PATIENT', 'other-fac-patient')).rejects.toThrow(NotFoundException);
  });

  it('maps health records into hierarchical categories and strictly isolates main patient records', async () => {
    const medFindMany = jest.fn().mockResolvedValue([
      { id: 'm1', title: 'Annual Physical', sourceType: 'Uploaded by Patient', status: 'FINAL', createdAt: new Date('2026-12-10T00:00:00.000Z') },
    ]);
    const prisma = makePrismaMock({
      doctorFacility: {
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue(null),
        findMany: jest.fn().mockResolvedValue([{ doctorId: 'd1' }]),
      },
      appointment: {
        findMany: jest.fn().mockResolvedValue([{ patientProfileId: 'p1' }]),
        count: jest.fn().mockResolvedValue(1),
        findFirst: jest.fn().mockResolvedValue({ id: 'a1' }),
      },
      patientProfile: {
        findUnique: jest.fn().mockResolvedValue({ firstName: 'John', lastName: 'Smith' }),
      },
      medicalRecord: { findMany: medFindMany },
      laboratoryReport: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'l1', laboratoryName: 'Quest Diagnostics', specimenType: 'Blood', sourceType: 'LAB', status: 'FINAL', reportedDate: new Date('2026-12-11T00:00:00.000Z'), createdAt: new Date('2026-12-11T00:00:00.000Z') },
        ]),
      },
      prescription: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'r1', title: 'Amoxicillin 500mg', diagnosis: 'Infection', status: 'ACTIVE', prescribedAt: new Date('2026-12-12T00:00:00.000Z'), createdAt: new Date('2026-12-12T00:00:00.000Z') },
        ]),
      },
      vaccinationRecord: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'v1', doseNumber: 1, status: 'COMPLETED', facilityName: 'Metro', administeredDate: new Date('2026-12-13T00:00:00.000Z'), createdAt: new Date('2026-12-13T00:00:00.000Z'), vaccine: { name: 'Influenza' } },
        ]),
      },
      dentalRecord: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'd1', procedureName: 'Scaling', toothNumber: '14', status: 'COMPLETED', treatmentDate: new Date('2026-12-14T00:00:00.000Z'), createdAt: new Date('2026-12-14T00:00:00.000Z') },
        ]),
      },
      visionRecord: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'vr1', clinicalNotes: '20/20', recommendations: 'Annual checkup', status: 'FINAL', examinationDate: new Date('2026-12-15T00:00:00.000Z'), createdAt: new Date('2026-12-15T00:00:00.000Z') },
        ]),
      },
    });
    const svc = new FacilityAdminService(prisma as any);
    const records = await svc.getHealthRecords('user-fa-1', 'MAIN_PATIENT', 'p1');

    expect(medFindMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { patientProfileId: 'p1', familyMemberId: null, petId: null, isDeleted: false },
      }),
    );
    expect(records).toHaveLength(6);
    expect(records.some((r: any) => r.category === 'MEDICAL' && r.subcategory === 'LAB_REPORT')).toBe(true);
    expect(records.some((r: any) => r.category === 'MEDICAL' && r.subcategory === 'PRESCRIPTION')).toBe(true);
    expect(records.some((r: any) => r.category === 'MEDICAL' && r.subcategory === 'IMMUNIZATION')).toBe(true);
    expect(records.some((r: any) => r.category === 'DENTAL')).toBe(true);
    expect(records.some((r: any) => r.category === 'VISION')).toBe(true);
  });
});
