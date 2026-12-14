import { BadRequestException, ConflictException } from '@nestjs/common';
import { AppointmentService } from '../application/use-cases/appointment.service';
import { AppointmentType } from '../domain/entities/appointment.entity';

describe('AppointmentService - Consultation Service & Security', () => {
  let service: AppointmentService;
  let mockRepo: any;
  let mockDb: any;
  let mockLogger: any;

  const futureDateStr = '2030-05-15';

  beforeEach(() => {
    mockRepo = {
      findPatientProfileByUserId: jest.fn().mockResolvedValue({ id: 'pat-1' }),
      findPatientProfileById: jest.fn().mockResolvedValue({ id: 'pat-1' }),
      findDoctorProfileById: jest.fn().mockResolvedValue({
        id: 'doc-1',
        verificationStatus: 'VERIFIED',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        isDeleted: false,
      }),
      findFacilityById: jest.fn().mockResolvedValue({ id: 'fac-1' }),
      findSlotById: jest.fn().mockResolvedValue({
        id: 'slot-1',
        scheduleId: 'sched-1',
        slotDate: new Date(`${futureDateStr}T00:00:00.000Z`),
        startTime: '10:00',
        endTime: '10:30',
        durationMinutes: 30,
        status: 'AVAILABLE',
      }),
      reserveSlotAtomic: jest.fn().mockResolvedValue(true),
      updateSlotStatus: jest.fn().mockResolvedValue(undefined),
      checkDoctorConflict: jest.fn().mockResolvedValue(false),
      checkPatientConflict: jest.fn().mockResolvedValue(false),
      generateNextAppointmentNumber: jest.fn().mockResolvedValue('APT-2030-0001'),
      create: jest.fn().mockImplementation(async (data) => ({
        id: 'apt-1',
        ...data,
        createdAt: new Date(),
        updatedAt: new Date(),
      })),
    };

    mockDb = {
      doctorConsultationService: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'svc-1',
          doctorProfileId: 'doc-1',
          facilityId: 'fac-1',
          name: 'Cardiology Follow-Up',
          consultationType: 'FOLLOW_UP',
          durationMinutes: 25,
          price: 95.5,
          currency: 'PKR',
          practiceType: 'HUMAN_HEALTHCARE',
          description: 'Review lab results',
          isActive: true,
          isDeleted: false,
        }),
      },
      schedule: {
        findUnique: jest.fn().mockResolvedValue({
          timezone: 'Asia/Karachi',
          facilityId: 'fac-1',
        }),
      },
    };

    mockLogger = { log: jest.fn(), warn: jest.fn(), error: jest.fn() };
    service = new AppointmentService(mockRepo, mockLogger, mockDb);
  });

  it('snapshots server-side consultation service price, currency, duration, and timezone', async () => {
    const res = await service.bookAppointment('user-pat-1', ['PATIENT'], {
      doctorProfileId: 'doc-1',
      consultationServiceId: 'svc-1',
      slotId: 'slot-1',
      appointmentDate: futureDateStr,
      startTime: '10:00',
      durationMinutes: 99, // client attempt to spoof duration should be ignored
      type: AppointmentType.IN_PERSON, // overridden by service consultationType
    });

    expect(res.consultationServiceId).toBe('svc-1');
    expect(res.bookedPrice).toBe(95.5);
    expect(res.bookedCurrency).toBe('PKR');
    expect(res.bookedServiceName).toBe('Cardiology Follow-Up');
    expect(res.durationMinutes).toBe(25);
    expect(res.timezone).toBe('Asia/Karachi');
  });

  it('rejects inactive consultation service', async () => {
    mockDb.doctorConsultationService.findFirst.mockResolvedValue({
      id: 'svc-1',
      doctorProfileId: 'doc-1',
      isActive: false,
      isDeleted: false,
    });

    await expect(
      service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-1',
        consultationServiceId: 'svc-1',
        appointmentDate: futureDateStr,
        startTime: '10:00',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('rejects veterinary booking for human patient without pet workflow', async () => {
    mockRepo.findDoctorProfileById.mockResolvedValue({
      id: 'doc-vet-1',
      verificationStatus: 'VERIFIED',
      clinicalPracticeType: 'VETERINARY_MEDICINE',
      primarySpecialization: 'Veterinary Medicine',
      isDeleted: false,
    });

    await expect(
      service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-vet-1',
        appointmentDate: futureDateStr,
        startTime: '10:00',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it.each([
    { user: { status: 'INACTIVE' }, registrationExpiryDate: null },
    { user: { status: 'ACTIVE' }, registrationExpiryDate: new Date(0) },
  ])('rejects ineligible veterinary profiles before changing booking state (%j)', async (eligibility) => {
    mockRepo.findDoctorProfileById.mockResolvedValue({
      id: 'doc-vet-1',
      verificationStatus: 'VERIFIED',
      clinicalPracticeType: 'VETERINARY_MEDICINE',
      isDeleted: false,
      ...eligibility,
    });

    await expect(service.bookAppointment('user-pat-1', ['PATIENT'], {
      doctorProfileId: 'doc-vet-1',
      petId: 'pet-1',
      slotId: 'slot-1',
      appointmentDate: futureDateStr,
      startTime: '10:00',
    })).rejects.toThrow('An active, verified veterinarian with a current registration is required');
    expect(mockRepo.reserveSlotAtomic).not.toHaveBeenCalled();
    expect(mockRepo.create).not.toHaveBeenCalled();
  });

  it('rejects expired/past slots', async () => {
    mockRepo.findSlotById.mockResolvedValue({
      id: 'slot-past',
      scheduleId: 'sched-1',
      slotDate: new Date('2020-01-01T00:00:00.000Z'),
      startTime: '09:00',
      endTime: '09:30',
      durationMinutes: 30,
      status: 'AVAILABLE',
    });

    await expect(
      service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-1',
        slotId: 'slot-past',
        appointmentDate: '2020-01-01',
        startTime: '09:00',
      }),
    ).rejects.toThrow(BadRequestException);
    expect(mockRepo.reserveSlotAtomic).not.toHaveBeenCalled();
  });

  it('rejects booking a slot that belongs to another doctor without reserving it', async () => {
    mockDb.schedule.findUnique.mockResolvedValue({
      doctorProfileId: 'doc-other',
      timezone: 'America/New_York',
      facilityId: 'fac-1',
    });

    await expect(
      service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-1',
        slotId: 'slot-1',
        appointmentDate: futureDateStr,
        startTime: '10:00',
      }),
    ).rejects.toThrow(BadRequestException);
    expect(mockRepo.reserveSlotAtomic).not.toHaveBeenCalled();
  });

  it('rejects booking when slot duration is shorter than consultation service duration', async () => {
    mockDb.doctorConsultationService.findFirst.mockResolvedValue({
      id: 'svc-60',
      doctorProfileId: 'doc-1',
      name: 'Extended Consult',
      consultationType: 'IN_PERSON',
      durationMinutes: 60,
      price: 200,
      currency: 'USD',
      practiceType: 'HUMAN_HEALTHCARE',
      isActive: true,
    });
    mockRepo.findSlotById.mockResolvedValue({
      id: 'slot-30',
      scheduleId: 'sched-1',
      slotDate: new Date(futureDateStr),
      startTime: '10:00',
      endTime: '10:30',
      durationMinutes: 30,
      status: 'AVAILABLE',
    });

    await expect(
      service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-1',
        consultationServiceId: 'svc-60',
        slotId: 'slot-30',
        appointmentDate: futureDateStr,
        startTime: '10:00',
      }),
    ).rejects.toThrow(BadRequestException);
    expect(mockRepo.reserveSlotAtomic).not.toHaveBeenCalled();
  });

  it('prevents double booking when slot reservation fails', async () => {
    mockRepo.reserveSlotAtomic.mockResolvedValue(false);

    await expect(
      service.bookAppointment('user-pat-1', ['PATIENT'], {
        doctorProfileId: 'doc-1',
        slotId: 'slot-1',
        appointmentDate: futureDateStr,
        startTime: '10:00',
      }),
    ).rejects.toThrow(ConflictException);
  });
});
