import { BadRequestException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { DoctorConsultationService } from '../application/use-cases/doctor-consultation.service';

describe('DoctorConsultationService', () => {
  let service: DoctorConsultationService;
  let mockDb: any;

  const humanDoctor = {
    id: 'doc-human-1',
    userId: 'user-doc-1',
    clinicalPracticeType: 'HUMAN_HEALTHCARE',
    verificationStatus: 'VERIFIED',
    isDeleted: false,
    user: { status: 'ACTIVE' },
  };

  const vetDoctor = {
    id: 'doc-vet-1',
    userId: 'user-vet-1',
    clinicalPracticeType: 'VETERINARY_MEDICINE',
    verificationStatus: 'VERIFIED',
    isDeleted: false,
    user: { status: 'ACTIVE' },
  };

  beforeEach(() => {
    mockDb = {
      doctorProfile: {
        findUnique: jest.fn(),
        findFirst: jest.fn(),
      },
      facility: {
        findFirst: jest.fn(),
      },
      doctorConsultationService: {
        findMany: jest.fn(),
        findFirst: jest.fn(),
        create: jest.fn(),
        update: jest.fn(),
      },
    };
    service = new DoctorConsultationService(mockDb);
  });

  it('creates a consultation service with doctor practiceType and formatted decimal price', async () => {
    mockDb.doctorProfile.findUnique.mockResolvedValue(humanDoctor);
    mockDb.doctorConsultationService.create.mockResolvedValue({
      id: 'svc-1',
      doctorProfileId: 'doc-human-1',
      facilityId: null,
      name: 'Cardiology Initial',
      consultationType: 'IN_PERSON',
      durationMinutes: 30,
      price: 150.5,
      currency: 'USD',
      practiceType: 'HUMAN_HEALTHCARE',
      description: 'Initial consult',
      isActive: true,
      createdAt: new Date(),
      updatedAt: new Date(),
    });

    const result = await service.createForDoctorUser('user-doc-1', {
      name: 'Cardiology Initial',
      consultationType: 'IN_PERSON',
      durationMinutes: 30,
      price: 150.5,
      currency: 'usd',
      description: 'Initial consult',
    });

    expect(result.price).toBe(150.5);
    expect(result.currency).toBe('USD');
    expect(result.practiceType).toBe('HUMAN_HEALTHCARE');
    expect(mockDb.doctorConsultationService.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          doctorProfileId: 'doc-human-1',
          practiceType: 'HUMAN_HEALTHCARE',
          currency: 'USD',
          price: 150.5,
        }),
      }),
    );
  });

  it('derives VETERINARY_MEDICINE practiceType when created by a veterinarian', async () => {
    mockDb.doctorProfile.findUnique.mockResolvedValue(vetDoctor);
    mockDb.doctorConsultationService.create.mockResolvedValue({
      id: 'svc-vet-1',
      doctorProfileId: 'doc-vet-1',
      name: 'Canine Wellness Exam',
      consultationType: 'IN_PERSON',
      durationMinutes: 25,
      price: 85,
      currency: 'USD',
      practiceType: 'VETERINARY_MEDICINE',
      isActive: true,
      createdAt: new Date(),
      updatedAt: new Date(),
    });

    const res = await service.createForDoctorUser('user-vet-1', {
      name: 'Canine Wellness Exam',
      consultationType: 'IN_PERSON',
      durationMinutes: 25,
      price: 85,
    });

    expect(res.practiceType).toBe('VETERINARY_MEDICINE');
  });

  it('rejects invalid duration or negative price', async () => {
    mockDb.doctorProfile.findUnique.mockResolvedValue(humanDoctor);

    await expect(
      service.createForDoctorUser('user-doc-1', {
        name: 'Too Short',
        consultationType: 'IN_PERSON',
        durationMinutes: 2,
        price: 50,
      }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      service.createForDoctorUser('user-doc-1', {
        name: 'Negative',
        consultationType: 'IN_PERSON',
        durationMinutes: 20,
        price: -10,
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('forbids another doctor from updating a service they do not own', async () => {
    mockDb.doctorConsultationService.findFirst.mockResolvedValue({
      id: 'svc-1',
      doctorProfileId: 'doc-human-1',
      doctor: { userId: 'user-doc-1' },
    });

    await expect(
      service.updateService(
        'svc-1',
        { price: 200 },
        { userId: 'other-user', roles: ['DOCTOR'] },
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('returns only active services to patients and hides unverified doctors', async () => {
    mockDb.doctorProfile.findFirst.mockResolvedValue(humanDoctor);
    mockDb.doctorConsultationService.findMany.mockResolvedValue([]);

    await service.getServicesForDoctor(
      'doc-human-1',
      { userId: 'patient-1', roles: ['PATIENT'] },
      true,
    );

    expect(mockDb.doctorConsultationService.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({ isActive: true }),
      }),
    );

    mockDb.doctorProfile.findFirst.mockResolvedValue({
      ...humanDoctor,
      verificationStatus: 'PENDING',
    });

    await expect(
      service.getServicesForDoctor('doc-human-1', {
        userId: 'patient-1',
        roles: ['PATIENT'],
      }),
    ).rejects.toThrow(NotFoundException);
  });
});
