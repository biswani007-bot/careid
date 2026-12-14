import { BadRequestException, ConflictException, ForbiddenException } from '@nestjs/common';
import { AppointmentStatus } from '@prisma/client';
import { PetService } from '../application/use-cases/pet.service';
import { AppointmentService } from '../../appointment/application/use-cases/appointment.service';

describe('Veterinary Consultation & Immunization Lifecycle', () => {
  const vetUserId = 'vet-user-1';
  const vetProfile = {
    id: 'vet-prof-1',
    userId: vetUserId,
    fullName: 'Dr. Biswann Prhan',
    clinicalPracticeType: 'VETERINARY_MEDICINE',
    verificationStatus: 'VERIFIED',
  };
  const pet = {
    id: 'pet-1',
    ownerUserId: 'owner-1',
    name: 'Luna Vet E2E',
    species: 'DOG',
    vaccinations: [],
    clinicalRecords: [],
    createdAt: new Date(),
    updatedAt: new Date(),
  };

  describe('PetService — Encounter & Vaccination provenance/linkage', () => {
    function makeService(overrides?: { db?: any; repo?: any }) {
      const repo = overrides?.repo ?? {
        findPetById: jest.fn().mockResolvedValue(pet),
        findPetsForVeterinarian: jest.fn().mockResolvedValue({ data: [pet], total: 1 }),
        hasVeterinaryPetAccess: jest.fn().mockResolvedValue(true),
        addClinicalRecord: jest.fn().mockImplementation(async (petId, data) => ({
          id: 'rec-new-1',
          petId,
          ...data,
          createdAt: new Date('2026-12-14T10:00:00Z'),
        })),
        addVaccination: jest.fn().mockImplementation(async (petId, data) => ({
          id: 'vax-new-1',
          petId,
          ...data,
          createdAt: new Date('2026-12-14T10:00:00Z'),
        })),
      };
      const db = overrides?.db ?? {
        doctorProfile: {
          findFirst: jest.fn().mockResolvedValue(vetProfile),
        },
        appointment: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'apt-1',
            petId: 'pet-1',
            doctorProfileId: 'vet-prof-1',
            status: AppointmentStatus.IN_PROGRESS,
          }),
        },
        petClinicalRecord: {
          findUnique: jest.fn().mockResolvedValue(null),
        },
        petVaccination: {
          findFirst: jest.fn().mockResolvedValue(null),
        },
      };
      return { service: new PetService(repo as any, db as any), repo, db };
    }

    it('creates an appointment-linked clinical encounter and prevents duplicate per appointment', async () => {
      const { service, db } = makeService();
      const created = await service.addClinicalRecord('pet-1', vetUserId, ['VETERINARIAN'], {
        diagnosis: 'Healthy exam',
        treatmentPlan: 'Routine care',
        weightKg: 14.2,
        temperatureC: 38.6,
        appointmentId: 'apt-1',
      });
      expect(created.appointmentId).toBe('apt-1');
      expect(created.doctorName).toBe('Dr. Biswann Prhan');

      // Simulate duplicate encounter for same appointmentId
      db.petClinicalRecord.findUnique.mockResolvedValueOnce({ id: 'rec-new-1' });
      await expect(
        service.addClinicalRecord('pet-1', vetUserId, ['VETERINARIAN'], {
          diagnosis: 'Duplicate exam',
          appointmentId: 'apt-1',
        }),
      ).rejects.toThrow(ConflictException);
    });

    it('rejects clinical encounter for wrong pet or completed appointment', async () => {
      const { service, db } = makeService();
      db.appointment.findFirst.mockResolvedValueOnce({
        id: 'apt-other-pet',
        petId: 'pet-2',
        doctorProfileId: 'vet-prof-1',
        status: AppointmentStatus.IN_PROGRESS,
      });
      await expect(
        service.addClinicalRecord('pet-1', vetUserId, ['VETERINARIAN'], {
          diagnosis: 'Mismatch',
          appointmentId: 'apt-other-pet',
        }),
      ).rejects.toThrow(BadRequestException);

      db.appointment.findFirst.mockResolvedValueOnce({
        id: 'apt-done',
        petId: 'pet-1',
        doctorProfileId: 'vet-prof-1',
        status: AppointmentStatus.COMPLETED,
      });
      await expect(
        service.addClinicalRecord('pet-1', vetUserId, ['VETERINARIAN'], {
          diagnosis: 'Late edit',
          appointmentId: 'apt-done',
        }),
      ).rejects.toThrow(BadRequestException);
    });

    it('sets DOCTOR_RECORDED provenance from auth for vets and OWNER_REPORTED for owners (no impersonation)', async () => {
      const { service } = makeService();
      const vetVax = await service.addVaccination(
        'pet-1',
        vetUserId,
        ['VETERINARIAN'],
        {
          vaccineName: 'Rabies',
          administeredDate: '2026-12-14',
          dose: '1 mL SC',
          batchNumber: 'RAB-2026-A',
          veterinarian: 'Spoofed Name',
          appointmentId: 'apt-1',
        },
        true,
      );
      expect(vetVax.source).toBe('DOCTOR_RECORDED');
      expect(vetVax.doctorId).toBe(vetUserId);
      expect(vetVax.veterinarian).toBe('Dr. Biswann Prhan');
      expect(vetVax.dose).toBe('1 mL SC');

      const ownerVax = await service.addVaccination(
        'pet-1',
        'owner-1',
        ['PATIENT'],
        {
          vaccineName: 'DHPP',
          administeredDate: '2026-12-10',
          veterinarian: 'Fake Dr. Impersonator',
        },
        false,
      );
      expect(ownerVax.source).toBe('OWNER_REPORTED');
      expect(ownerVax.doctorId).toBeUndefined();
      expect(ownerVax.veterinarian).toBeUndefined();
    });

    it('rejects exact duplicate vaccination submission on same date/batch', async () => {
      const { service, db } = makeService();
      db.petVaccination.findFirst.mockResolvedValueOnce({ id: 'vax-existing' });
      await expect(
        service.addVaccination(
          'pet-1',
          vetUserId,
          ['VETERINARIAN'],
          {
            vaccineName: 'Rabies',
            administeredDate: '2026-12-14',
            batchNumber: 'RAB-2026-A',
          },
          true,
        ),
      ).rejects.toThrow(ConflictException);
    });
  });

  describe('AppointmentService — Veterinary Start & Complete Consultation', () => {
    function makeApptService(appt: any, doctor: any, linkedEncounter: any = null) {
      const repo = {
        findById: jest.fn().mockResolvedValue(appt),
        findDoctorProfileByUserId: jest.fn().mockResolvedValue(doctor),
      };
      const db = {
        appointment: {
          update: jest.fn().mockImplementation(async ({ data }) => ({ ...appt, ...data })),
        },
        petClinicalRecord: {
          findUnique: jest.fn().mockResolvedValue(linkedEncounter),
          findFirst: jest.fn().mockResolvedValue(linkedEncounter),
        },
      };
      const service = new AppointmentService(repo as any, { log: jest.fn(), warn: jest.fn(), error: jest.fn() } as any, db as any);
      jest.spyOn(service as any, 'enrichAppointmentResponse').mockImplementation(async (a: any) => a);
      return { service, db };
    }

    it('assigned verified vet starts scheduled pet appointment -> IN_PROGRESS without QR', async () => {
      const { service, db } = makeApptService(
        { id: 'apt-1', petId: 'pet-1', patientProfileId: 'pp-1', doctorProfileId: 'vet-prof-1', status: AppointmentStatus.SCHEDULED },
        vetProfile,
      );
      const res = await service.startVisit(vetUserId, 'apt-1', ['VETERINARIAN']);
      expect(res.status).toBe(AppointmentStatus.IN_PROGRESS);
      expect(db.appointment.update).toHaveBeenCalledWith({
        where: { id: 'apt-1' },
        data: { status: AppointmentStatus.IN_PROGRESS },
      });
    });

    it('rejects unassigned vet and human doctor starting pet consultation', async () => {
      const { service: s1 } = makeApptService(
        { id: 'apt-1', petId: 'pet-1', doctorProfileId: 'vet-prof-1', status: AppointmentStatus.SCHEDULED },
        { ...vetProfile, id: 'vet-other' },
      );
      await expect(s1.startVisit('other-user', 'apt-1', ['VETERINARIAN'])).rejects.toThrow(ForbiddenException);

      const { service: s2 } = makeApptService(
        { id: 'apt-1', petId: 'pet-1', doctorProfileId: 'vet-prof-1', status: AppointmentStatus.SCHEDULED },
        { ...vetProfile, clinicalPracticeType: 'HUMAN_HEALTHCARE' },
      );
      await expect(s2.startVisit(vetUserId, 'apt-1', ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    });

    it('rejects cancelling/completed restart and requires linked encounter before completing', async () => {
      const { service: sCancelled } = makeApptService(
        { id: 'apt-1', petId: 'pet-1', doctorProfileId: 'vet-prof-1', status: AppointmentStatus.CANCELLED },
        vetProfile,
      );
      await expect(sCancelled.startVisit(vetUserId, 'apt-1', ['VETERINARIAN'])).rejects.toThrow(BadRequestException);

      const { service: sNoEnc } = makeApptService(
        { id: 'apt-1', petId: 'pet-1', doctorProfileId: 'vet-prof-1', status: AppointmentStatus.IN_PROGRESS },
        vetProfile,
        null,
      );
      await expect(sNoEnc.completeDocumentedConsultation(vetUserId, 'apt-1', ['VETERINARIAN'])).rejects.toThrow(BadRequestException);

      const { service: sWithEnc, db } = makeApptService(
        { id: 'apt-1', petId: 'pet-1', doctorProfileId: 'vet-prof-1', status: AppointmentStatus.IN_PROGRESS },
        vetProfile,
        { id: 'rec-1' },
      );
      const completed = await sWithEnc.completeDocumentedConsultation(vetUserId, 'apt-1', ['VETERINARIAN']);
      expect(completed.status).toBe(AppointmentStatus.COMPLETED);
      expect(db.appointment.update).toHaveBeenCalledWith({
        where: { id: 'apt-1' },
        data: { status: AppointmentStatus.COMPLETED },
      });
    });
  });
});
