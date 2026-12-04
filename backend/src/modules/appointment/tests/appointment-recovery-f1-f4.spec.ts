import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { AppointmentService } from '../application/use-cases/appointment.service';
import { AppointmentRepository } from '../infrastructure/database/appointment.repository';
import { AppointmentStatus, AppointmentType } from '../domain/entities/appointment.entity';
import { CancelAppointmentDto, RescheduleAppointmentDto } from '../presentation/dto/appointment.dto';
import { ValidationPipe } from '@nestjs/common';

describe('AppointmentService — F1–F4 Real-Data Recovery, Cancel/Reschedule & IDOR Hardening', () => {
  let service: AppointmentService;
  let mockRepo: any;
  let mockDb: any;
  let mockNotificationService: any;
  let mockDoctorAccessService: any;
  let mockLogger: any;

  const basePatientProfile = {
    id: 'pat-prof-1',
    userId: 'user-pat-1',
    firstName: 'John',
    lastName: 'Doe',
    patientNumber: 'MRN-2026-001',
    gender: 'MALE',
    dateOfBirth: new Date('1990-05-15T00:00:00.000Z'),
    bloodGroup: 'O+',
    photoUrl: '/api/v1/patients/me/photo/file/patient-pat-prof-1-1700000000-abcd.jpg',
    knownAllergies: ['Latex'],
    chronicConditions: ['Hypertension'],
    disabilities: [],
    user: { phone: '+16505551111', email: 'john@example.com' },
    emergencyContact: { id: 'ec-1', name: 'Jane Doe', relationship: 'Spouse', phone: '+16505552222' },
    insurancePolicies: [
      {
        id: 'pol-1',
        providerName: 'State Life Insurance',
        policyNumber: 'POL-99887766',
        verificationStatus: 'VERIFIED',
        status: 'ACTIVE',
        isPrimary: true,
      },
    ],
  };

  const baseDoctorProfile = {
    id: 'doc-prof-1',
    userId: 'user-doc-1',
    fullName: 'Dr. Alice Smith',
    primarySpecialization: 'Cardiology',
    clinicalPracticeType: 'HUMAN_HEALTHCARE',
    verificationStatus: 'VERIFIED',
    isDeleted: false,
  };

  const baseFacility = {
    id: 'fac-1',
    name: 'CareID Medical Center',
    streetAddress: '100 Main St',
    city: 'New York',
    state: 'NY',
    pinCode: '10001',
    country: 'USA',
    phone: '+12125550000',
    timezone: 'America/New_York',
  };

  const makeAppointmentEntity = (overrides: any = {}) => ({
    id: 'appt-1',
    appointmentNumber: 'APT-20300515-0001',
    patientProfileId: 'pat-prof-1',
    doctorProfileId: 'doc-prof-1',
    facilityId: 'fac-1',
    facilityRoomId: 'room-1',
    scheduleId: 'sched-1',
    slotId: 'slot-1',
    appointmentDate: new Date('2030-05-15T00:00:00.000Z'),
    startTime: '10:00',
    endTime: '10:30',
    durationMinutes: 30,
    timezone: 'America/New_York',
    type: AppointmentType.IN_PERSON,
    status: AppointmentStatus.SCHEDULED,
    bookingSource: 'DIRECT',
    referralId: null,
    referral: null,
    reason: 'Chest pain follow-up',
    notes: null,
    bookedBy: 'user-pat-1',
    cancelledAt: null,
    cancellationReason: null,
    cancelledBy: null,
    rescheduledFromId: null,
    isDeleted: false,
    createdAt: new Date('2026-12-01T10:00:00.000Z'),
    updatedAt: new Date('2026-12-01T10:00:00.000Z'),
    patientProfile: basePatientProfile,
    doctorProfile: baseDoctorProfile,
    facility: baseFacility,
    facilityRoom: {
      id: 'room-1',
      roomNumber: '204',
      roomName: 'Cardio Suite B',
      floor: '2',
      wing: 'East',
      roomCategory: 'CONSULTATION_ROOM',
    },
    ...overrides,
  });

  beforeEach(() => {
    mockRepo = {
      create: jest.fn().mockImplementation(async (data) => makeAppointmentEntity(data)),
      findById: jest.fn().mockImplementation(async () => makeAppointmentEntity()),
      findMany: jest.fn().mockImplementation(async () => ({ items: [makeAppointmentEntity()], total: 1 })),
      update: jest.fn().mockImplementation(async (_id, data) => makeAppointmentEntity(data)),
      checkDoctorConflict: jest.fn().mockResolvedValue(false),
      checkPatientConflict: jest.fn().mockResolvedValue(false),
      findPatientProfileByUserId: jest.fn().mockResolvedValue(basePatientProfile),
      findPatientProfileById: jest.fn().mockResolvedValue(basePatientProfile),
      findDoctorProfileByUserId: jest.fn().mockResolvedValue(baseDoctorProfile),
      findDoctorProfileById: jest.fn().mockResolvedValue(baseDoctorProfile),
      findFacilityById: jest.fn().mockResolvedValue(baseFacility),
      findSlotById: jest.fn().mockResolvedValue({
        id: 'slot-1',
        scheduleId: 'sched-1',
        slotDate: new Date('2030-05-15T00:00:00.000Z'),
        startTime: '10:00',
        endTime: '10:30',
        durationMinutes: 30,
        status: 'AVAILABLE',
      }),
      updateSlotStatus: jest.fn().mockResolvedValue(undefined),
      reserveSlotAtomic: jest.fn().mockResolvedValue(true),
      generateNextAppointmentNumber: jest.fn().mockResolvedValue('APT-20300515-0001'),
    };

    mockDb = {
      appointmentPolicy: {
        findFirst: jest.fn().mockResolvedValue({
          minNoticeHoursCancel: 24,
          minNoticeHoursReschedule: 12,
        }),
      },
      patientReferral: {
        findFirst: jest.fn(),
        update: jest.fn().mockResolvedValue({}),
      },
      referralStatusHistory: {
        create: jest.fn().mockResolvedValue({}),
      },
      facilityRoom: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'room-1',
          facilityId: 'fac-1',
          roomNumber: '204',
        }),
      },
      schedule: {
        findUnique: jest.fn().mockResolvedValue({
          doctorProfileId: 'doc-prof-1',
          timezone: 'America/New_York',
          facilityId: 'fac-1',
        }),
        findFirst: jest.fn().mockResolvedValue({ timezone: 'America/New_York' }),
      },
      doctorFacility: {
        findFirst: jest.fn().mockResolvedValue({ facility: { timezone: 'America/New_York' } }),
      },
      doctorProfile: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'ref-doc-1',
          userId: 'user-ref-doc-1',
          fullName: 'Dr. Referring Physician',
          primarySpecialization: 'Internal Medicine',
        }),
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'ref-doc-1',
            userId: 'user-ref-doc-1',
            fullName: 'Dr. Referring Physician',
            primarySpecialization: 'Internal Medicine',
          },
        ]),
      },
      medicalAttachment: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'att-1',
            fileName: 'ecg-report.pdf',
            originalName: 'ecg-report.pdf',
            category: 'LAB_RESULT',
            mimeType: 'application/pdf',
            fileSize: 2048,
            storageUrl: '/api/v1/attachments/file/ecg-report.pdf',
          },
        ]),
      },
      safetyHoldRecord: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      staffProfile: {
        findUnique: jest.fn().mockResolvedValue({
          primaryFacilityId: 'fac-1',
          secondaryFacilityId: null,
        }),
      },
    };

    mockNotificationService = {
      createNotification: jest.fn().mockResolvedValue({ id: 'notif-1' }),
    };

    mockDoctorAccessService = {
      getAuthorizedVaultRecordsForAppointment: jest.fn().mockResolvedValue({
        authorized: true,
        sharedCount: 1,
        records: [
          {
            id: 'rec-1',
            title: 'Cardiology Echo Report',
            recordType: 'DIAGNOSTIC',
            recordedAt: '2026-11-20T10:00:00.000Z',
            summary: 'Normal EF',
            attachmentCount: 1,
          },
        ],
      }),
    };

    mockLogger = { log: jest.fn(), warn: jest.fn(), error: jest.fn() };

    service = new AppointmentService(
      mockRepo,
      mockLogger,
      mockDb,
      undefined,
      mockNotificationService,
      mockDoctorAccessService,
    );
  });

  describe('F1 — Booking Source, Referral Validation & Timezone Resolution', () => {
    it('sets bookingSource=DIRECT and resolves facility timezone when referralId and slotId are omitted', async () => {
      const res = await service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-prof-1',
        facilityId: 'fac-1',
        appointmentDate: '2030-05-15',
        startTime: '10:00',
        durationMinutes: 30,
      });

      expect(mockRepo.create).toHaveBeenCalledWith(
        expect.objectContaining({
          bookingSource: 'DIRECT',
          referralId: null,
          timezone: 'America/New_York',
        }),
      );
      expect(res.bookingSource).toBe('DIRECT');
      expect(res.referral).toBeNull();
    });

    it('validates and links referralId when booking via referral', async () => {
      mockDb.patientReferral.findFirst.mockResolvedValue({
        id: 'ref-1',
        referralNumber: 'REF-2030-001',
        patientId: 'pat-prof-1',
        referringDoctorId: 'ref-doc-1',
        receivingDoctorId: 'doc-prof-1',
        status: 'ACCEPTED',
        isDeleted: false,
      });
      mockRepo.create.mockImplementation(async (data: any) =>
        makeAppointmentEntity({
          ...data,
          bookingSource: 'REFERRAL',
          referralId: 'ref-1',
          referral: {
            id: 'ref-1',
            referralNumber: 'REF-2030-001',
            status: 'ACCEPTED',
            priority: 'URGENT',
            reasonForReferral: 'Palpitations',
            specialtyRequired: 'Cardiology',
            referringDoctorId: 'ref-doc-1',
            createdAt: new Date('2026-11-25T09:00:00.000Z'),
            isDeleted: false,
            attachments: [{ id: 'ra-1', attachmentId: 'att-1' }],
          },
        }),
      );

      const res = await service.bookAppointment('user-doc-1', ['DOCTOR'], {
        patientProfileId: 'pat-prof-1',
        doctorProfileId: 'doc-prof-1',
        facilityId: 'fac-1',
        facilityRoomId: 'room-1',
        referralId: 'ref-1',
        appointmentDate: '2030-05-15',
        startTime: '10:00',
      });

      expect(res.bookingSource).toBe('REFERRAL');
      expect(res.referral).toBeDefined();
      expect(res.referral?.referringDoctor?.fullName).toBe('Dr. Referring Physician');
      expect(res.referral?.attachments).toHaveLength(1);
    });

    it('rejects booking with a referral belonging to another patient', async () => {
      mockDb.patientReferral.findFirst.mockResolvedValue({
        id: 'ref-other',
        patientId: 'other-pat-id',
        status: 'ACCEPTED',
        isDeleted: false,
      });

      await expect(
        service.bookAppointment('user-pat-1', ['PATIENT'], {
          doctorProfileId: 'doc-prof-1',
          referralId: 'ref-other',
          appointmentDate: '2030-05-15',
          startTime: '10:00',
        }),
      ).rejects.toThrow(ForbiddenException);
    });
  });

  describe('F2 — Authoritative DTO Mapping & Vault Record Consent Scoping', () => {
    it('maps all authoritative appointment, patient, clinicalAlerts, insuranceSummary, and vault fields', async () => {
      const res = await service.getAppointmentById('user-doc-1', ['DOCTOR'], 'appt-1');

      expect(res.startAtUtc).toBe('2030-05-15T14:00:00.000Z'); // 10:00 EDT -> 14:00 UTC
      expect(res.endAtUtc).toBe('2030-05-15T14:30:00.000Z');
      expect(res.appointmentType).toBe(AppointmentType.IN_PERSON);
      expect(res.isVirtual).toBe(false);
      expect(res.reasonForVisit).toBe('Chest pain follow-up');
      expect(res.referral).toBeNull();
      expect(res.facilityRoom?.roomNumber).toBe('204');
      expect(res.patient?.fullName).toBe('John Doe');
      expect(res.patient?.emergencyContact?.phone).toBe('+16505552222');
      expect(res.patient?.insuranceSummary?.policyNumberMasked).toBe('••••7766');
      expect(res.clinicalAlerts).toEqual(
        expect.arrayContaining([
          expect.objectContaining({ category: 'ALLERGY', label: 'Latex' }),
          expect.objectContaining({ category: 'CONDITION', label: 'Hypertension' }),
        ]),
      );
      expect(res.preAuthorizedVaultRecords).toEqual(
        expect.objectContaining({ authorized: true, sharedCount: 1 }),
      );
    });

    it('immediately returns empty preAuthorizedVaultRecords when appointment is CANCELLED or NO_SHOW', async () => {
      mockRepo.findById.mockResolvedValueOnce(
        makeAppointmentEntity({ status: AppointmentStatus.NO_SHOW }),
      );

      const res = await service.getAppointmentById('user-doc-1', ['DOCTOR'], 'appt-1');
      expect(res.preAuthorizedVaultRecords).toEqual({
        authorized: false,
        sharedCount: 0,
        records: [],
      });
      expect(mockDoctorAccessService.getAuthorizedVaultRecordsForAppointment).not.toHaveBeenCalled();
    });
  });

  describe('F3 — Cancel, Reschedule, Notification & Return Referral', () => {
    it('validates CancelAppointmentDto and RescheduleAppointmentDto cleanly via ValidationPipe', async () => {
      const pipe = new ValidationPipe({
        whitelist: true,
        transform: true,
        forbidNonWhitelisted: true,
      });

      const cancelDto = await pipe.transform(
        { cancellationReason: 'Patient conflict', remarks: 'Will rebook', returnReferral: true },
        { type: 'body', metatype: CancelAppointmentDto },
      );
      expect(cancelDto.returnReferral).toBe(true);
      expect(cancelDto.remarks).toBe('Will rebook');

      const rescheduleDto = await pipe.transform(
        { newDate: '2030-06-01', newStartTime: '11:00', durationMinutes: 45 },
        { type: 'body', metatype: RescheduleAppointmentDto },
      );
      expect(rescheduleDto.newDate).toBe('2030-06-01');
      expect(rescheduleDto.durationMinutes).toBe(45);
    });

    it('rejects returnReferral=true on a DIRECT appointment without cancelling', async () => {
      await expect(
        service.cancelAppointment('user-doc-1', ['DOCTOR'], 'appt-1', {
          cancellationReason: 'Not appropriate specialty',
          returnReferral: true,
        }),
      ).rejects.toThrow(BadRequestException);

      expect(mockRepo.update).not.toHaveBeenCalled();
      expect(mockRepo.updateSlotStatus).not.toHaveBeenCalled();
    });

    it('executes returnReferral=true on a REFERRAL appointment and returns { appointment, dispatchStatus }', async () => {
      mockRepo.findById.mockResolvedValue(
        makeAppointmentEntity({
          bookingSource: 'REFERRAL',
          referralId: 'ref-1',
          referral: {
            id: 'ref-1',
            referralNumber: 'REF-2030-001',
            status: 'ACCEPTED',
            referringDoctorId: 'ref-doc-1',
            createdAt: new Date(),
            isDeleted: false,
            attachments: [],
          },
        }),
      );
      mockDb.patientReferral.findFirst.mockResolvedValue({
        id: 'ref-1',
        referralNumber: 'REF-2030-001',
        status: 'ACCEPTED',
        referringDoctorId: 'ref-doc-1',
        isDeleted: false,
      });

      const res = await service.cancelAppointment('user-doc-1', ['DOCTOR'], 'appt-1', {
        cancellationReason: 'Requires surgical review first',
        remarks: 'Returning to PCP',
        returnReferral: true,
      });

      expect(res.dispatchStatus.appointmentCancelled).toBe(true);
      expect(res.dispatchStatus.slotReleased).toBe(true);
      expect(res.dispatchStatus.patientNotified).toBe(true);
      expect(res.dispatchStatus.referralReturned).toBe(true);
      expect(res.dispatchStatus.returnedReferralId).toBe('ref-1');
      expect(mockDb.patientReferral.update).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { id: 'ref-1' },
          data: expect.objectContaining({ status: 'RETURNED', returnReason: 'Returning to PCP' }),
        }),
      );
      expect(mockDb.referralStatusHistory.create).toHaveBeenCalled();
      expect(mockNotificationService.createNotification).toHaveBeenCalledTimes(2);
    });

    it('blocks patient cancellation within notice window using appointment timezone while allowing doctor override', async () => {
      const soon = new Date(Date.now() + 2 * 60 * 60 * 1000);
      const dateStr = soon.toISOString().split('T')[0];
      const hh = String(soon.getUTCHours()).padStart(2, '0');
      const mm = String(soon.getUTCMinutes()).padStart(2, '0');

      mockRepo.findById.mockResolvedValue(
        makeAppointmentEntity({
          appointmentDate: new Date(`${dateStr}T00:00:00.000Z`),
          startTime: `${hh}:${mm}`,
          timezone: 'UTC',
        }),
      );

      await expect(
        service.cancelAppointment('user-pat-1', ['PATIENT'], 'appt-1', {
          cancellationReason: 'Last minute',
        }),
      ).rejects.toThrow(BadRequestException);

      const docRes = await service.cancelAppointment('user-doc-1', ['DOCTOR'], 'appt-1', {
        cancellationReason: 'Emergency coverage override',
      });
      expect(docRes.dispatchStatus.appointmentCancelled).toBe(true);
    });

    it('rejects cancellation of NO_SHOW appointment', async () => {
      mockRepo.findById.mockResolvedValueOnce(
        makeAppointmentEntity({ status: AppointmentStatus.NO_SHOW }),
      );
      await expect(
        service.cancelAppointment('user-doc-1', ['DOCTOR'], 'appt-1', {
          cancellationReason: 'Already no show',
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('persists durationMinutes and emits notification on rescheduleAppointment, and allows transition out of RESCHEDULED', async () => {
      const rescheduled = await service.rescheduleAppointment('user-doc-1', ['DOCTOR'], 'appt-1', {
        newDate: '2030-06-01',
        newStartTime: '14:00',
        durationMinutes: 45,
        reason: 'Extended consult needed',
      });

      expect(mockRepo.update).toHaveBeenCalledWith(
        'appt-1',
        expect.objectContaining({
          startTime: '14:00',
          endTime: '14:45',
          durationMinutes: 45,
          status: AppointmentStatus.RESCHEDULED,
        }),
      );
      expect(mockNotificationService.createNotification).toHaveBeenCalledWith(
        'user-doc-1',
        expect.objectContaining({ recipientUserId: 'user-pat-1', title: 'Appointment Rescheduled' }),
      );
      expect(rescheduled).toBeDefined();

      mockRepo.findById.mockResolvedValueOnce(
        makeAppointmentEntity({ status: AppointmentStatus.RESCHEDULED }),
      );
      const confirmed = await service.updateAppointmentStatus('user-doc-1', ['DOCTOR'], 'appt-1', {
        status: AppointmentStatus.CONFIRMED,
      });
      expect(confirmed).toBeDefined();
    });
  });

  describe('F4 — Appointment IDOR Ownership Enforcement', () => {
    it('rejects unrelated doctor and unknown roles across appointment, readiness, check-in, cath-lab, and QR endpoints', async () => {
      mockRepo.findDoctorProfileByUserId.mockResolvedValue({ id: 'other-doc', userId: 'user-other-doc' });

      await expect(service.getAppointmentById('user-other-doc', ['DOCTOR'], 'appt-1')).rejects.toThrow(ForbiddenException);
      await expect(
        service.cancelAppointment('user-other-doc', ['DOCTOR'], 'appt-1', { cancellationReason: 'Hijack' }),
      ).rejects.toThrow(ForbiddenException);
      await expect(
        service.rescheduleAppointment('user-other-doc', ['DOCTOR'], 'appt-1', { newDate: '2030-06-01', newStartTime: '11:00' }),
      ).rejects.toThrow(ForbiddenException);
      await expect(service.getReadiness('appt-1', 'user-other-doc', ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(service.updateReadiness('user-other-doc', 'appt-1', {}, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(service.checkIn('user-other-doc', 'appt-1', {}, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(service.getCathLabChecklist('appt-1', 'user-other-doc', ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(service.updateCathLabChecklist('user-other-doc', 'appt-1', {}, ['DOCTOR'])).rejects.toThrow(ForbiddenException);

      // Unknown role without trailing permission fails closed
      await expect(service.getAppointments('user-unknown', ['GUEST'], {})).rejects.toThrow(ForbiddenException);
      await expect(service.getAppointmentById('user-unknown', ['GUEST'], 'appt-1')).rejects.toThrow(ForbiddenException);
    });
  });

  describe('M1 — Appointment Facility Fallback & Subject Consistency', () => {
    it('books appointment cleanly without facilityId using doctorFacility.doctorId', async () => {
      mockDb.doctorFacility.findFirst.mockResolvedValue({
        facilityId: 'fac-1',
        facility: { timezone: 'America/New_York' },
      });

      const booked = await service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-prof-1',
        appointmentDate: '2030-05-15',
        startTime: '10:00',
        durationMinutes: 30,
      });

      expect(booked).toBeDefined();
      expect(mockDb.doctorFacility.findFirst).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({ doctorId: 'doc-prof-1' }),
        }),
      );
      expect(mockRepo.create).toHaveBeenCalledWith(
        expect.objectContaining({
          facilityId: null,
          familyMemberId: null,
          recipientType: 'SELF',
          timezone: 'America/New_York',
        }),
      );
    });

    it('rejects SELF recipientType combined with a non-null familyMemberId with BadRequestException', async () => {
      await expect(
        service.bookAppointment('user-pat-1', ['PATIENT'], {
          doctorProfileId: 'doc-prof-1',
          appointmentDate: '2030-05-15',
          startTime: '10:00',
          recipientType: 'SELF',
          familyMemberId: 'fm-1',
        } as any),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('M1 Iteration 2 — GET /appointments* Clinical Subject Validation & Isolation (Bug #2)', () => {
    const ownedFmId = '11111111-1111-4111-8111-111111111111';
    const foreignFmId = '22222222-2222-4222-8222-222222222222';
    const archivedFmId = '33333333-3333-4333-8333-333333333333';

    beforeEach(() => {
      mockDb.patientProfile = {
        findUnique: jest.fn().mockResolvedValue(basePatientProfile),
      };
      mockDb.familyMember = {
        findMany: jest.fn().mockResolvedValue([{ id: ownedFmId }, { id: archivedFmId }]),
        findUnique: jest.fn().mockImplementation(async ({ where }: any) => {
          if (where.id === ownedFmId) {
            return {
              id: ownedFmId,
              patientProfileId: 'pat-prof-1',
              fullName: 'Alpha Child',
              relationship: 'CHILD',
              status: 'ACTIVE',
              archivedAt: null,
            };
          }
          if (where.id === foreignFmId) {
            return {
              id: foreignFmId,
              patientProfileId: 'other-pat-prof',
              fullName: 'Foreign Child',
              relationship: 'CHILD',
              status: 'ACTIVE',
              archivedAt: null,
            };
          }
          if (where.id === archivedFmId) {
            return {
              id: archivedFmId,
              patientProfileId: 'pat-prof-1',
              fullName: 'Archived Child',
              relationship: 'CHILD',
              status: 'ARCHIVED',
              archivedAt: new Date('2026-11-01T00:00:00Z'),
            };
          }
          return null;
        }),
      };
      mockDb.appointment = {
        findFirst: jest.fn().mockResolvedValue(null),
      };
      mockDb.consentRecord = {
        findFirst: jest.fn().mockResolvedValue(null),
      };
      mockDb.securityConsentRecord = {
        findFirst: jest.fn().mockResolvedValue(null),
      };
      mockDb.recordShareGrant = {
        findFirst: jest.fn().mockResolvedValue(null),
      };
    });

    it('rejects all 5 adversarial subject probes on patient GET /appointments and /appointments/patient/my-appointments', async () => {
      await expect(
        service.getMyAppointmentsForPatient('user-pat-1', {
          recipientType: 'SELF',
          familyMemberId: ownedFmId,
        } as any),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.getMyAppointmentsForPatient('user-pat-1', {
          recipientType: 'FAMILY_MEMBER',
        } as any),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.getMyAppointmentsForPatient('user-pat-1', {
          familyMemberId: foreignFmId,
        } as any),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.getMyAppointmentsForPatient('user-pat-1', {
          familyMemberId: archivedFmId,
        } as any),
      ).rejects.toThrow(NotFoundException);

      await expect(
        service.getMyAppointmentsForPatient('user-pat-1', {
          familyMemberId: 'not-a-uuid',
        } as any),
      ).rejects.toThrow(NotFoundException);
    });

    it('rejects adversarial subject probes on doctor GET /appointments/doctor/my-appointments', async () => {
      await expect(
        service.getMyAppointmentsForDoctor('user-doc-1', {
          recipientType: 'SELF',
          familyMemberId: ownedFmId,
        } as any),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.getMyAppointmentsForDoctor('user-doc-1', {
          recipientType: 'FAMILY_MEMBER',
        } as any),
      ).rejects.toThrow(BadRequestException);

      await expect(
        service.getMyAppointmentsForDoctor('user-doc-1', {
          familyMemberId: foreignFmId,
        } as any),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        service.getMyAppointmentsForDoctor('user-doc-1', {
          familyMemberId: archivedFmId,
        } as any),
      ).rejects.toThrow(NotFoundException);

      await expect(
        service.getMyAppointmentsForDoctor('user-doc-1', {
          familyMemberId: 'not-a-uuid',
        } as any),
      ).rejects.toThrow(NotFoundException);
    });

    it('scopes valid SELF and owned FAMILY_MEMBER queries cleanly', async () => {
      await service.getMyAppointmentsForPatient('user-pat-1', { recipientType: 'SELF' } as any);
      expect(mockRepo.findMany).toHaveBeenCalledWith(
        expect.objectContaining({ recipientType: 'SELF', familyMemberId: null }),
        1,
        20,
      );

      await service.getMyAppointmentsForPatient('user-pat-1', { familyMemberId: ownedFmId } as any);
      expect(mockRepo.findMany).toHaveBeenCalledWith(
        expect.objectContaining({ recipientType: 'FAMILY_MEMBER', familyMemberId: ownedFmId }),
        1,
        20,
      );
    });

    it('AppointmentRepository.findMany never overwrites recipientType=SELF with familyMemberId', async () => {
      const findManyDb = {
        appointment: {
          findMany: jest.fn().mockResolvedValue([]),
          count: jest.fn().mockResolvedValue(0),
        },
      };
      const repo = new AppointmentRepository(findManyDb as any);
      await repo.findMany({ recipientType: 'SELF', familyMemberId: ownedFmId } as any, 1, 20);
      expect(findManyDb.appointment.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({ familyMemberId: null }),
        }),
      );
    });
  });
});
