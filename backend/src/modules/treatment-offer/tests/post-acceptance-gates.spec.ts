import { BadRequestException, ConflictException } from '@nestjs/common';
import { ClearanceService } from '../../clearance/clearance.service';
import { AppointmentService } from '../../appointment/application/use-cases/appointment.service';
import { TreatmentOfferService } from '../application/use-cases/treatment-offer.service';

describe('Post-Treatment Offer Gates & Scheduling Constraints', () => {
  describe('TreatmentOfferService.recordClinicalHandoff', () => {
    it('rejects clinical handoff when offer is DISPATCHED, PATIENT_REVIEWING, DECLINED, or EXPIRED', async () => {
      for (const status of ['DRAFT', 'DISPATCHED', 'PATIENT_REVIEWING', 'DECLINED', 'EXPIRED', 'CANCELLED']) {
        const mockRepo: any = {
          findOfferById: jest.fn().mockResolvedValue({
            id: 'offer-1',
            offerNumber: 'TO-1',
            status,
            doctorProfileId: 'doc-1',
            patientProfileId: 'pat-1',
            validUntil: new Date(Date.now() + 86400000),
            history: [],
          }),
        };
        const mockDb: any = {
          doctorProfile: { findUnique: jest.fn().mockResolvedValue({ id: 'doc-1', fullName: 'Dr. Test', verificationStatus: 'VERIFIED' }) },
        };
        const svc = new TreatmentOfferService(mockRepo, mockDb);
        await expect(
          svc.recordClinicalHandoff('user-doc-1', 'offer-1', { handoffNotes: 'Ready' }, ['DOCTOR']),
        ).rejects.toThrow(BadRequestException);
      }
    });

    it('records clinical handoff when offer is RATIFIED_ACCEPTED and not expired', async () => {
      const history: any[] = [];
      const offer = {
        id: 'offer-1',
        offerNumber: 'TO-1',
        status: 'RATIFIED_ACCEPTED',
        doctorProfileId: 'doc-1',
        patientProfileId: 'pat-1',
        clinicalIndication: 'Test procedure',
        validUntil: new Date(Date.now() + 86400000),
        history,
      };
      const mockRepo: any = {
        findOfferById: jest.fn().mockResolvedValue(offer),
      };
      const mockDb: any = {
        doctorProfile: { findUnique: jest.fn().mockResolvedValue({ id: 'doc-1', fullName: 'Dr. Test', verificationStatus: 'VERIFIED' }) },
        treatmentOfferHistory: {
          create: jest.fn().mockImplementation(async ({ data }: any) => {
            const entry = { ...data, createdAt: new Date() };
            history.unshift(entry);
            return entry;
          }),
        },
      };
      const svc = new TreatmentOfferService(mockRepo, mockDb);
      const res = await svc.recordClinicalHandoff('user-doc-1', 'offer-1', { handoffNotes: 'Team briefed' }, ['DOCTOR']);
      expect(res.handoffRecorded).toBe(true);
      expect(res.handoffStatus).toBe('RECORDED');
      expect(res.handoffNotes).toBe('Team briefed');
    });
  });

  describe('ClearanceService gates & financing verification', () => {
    it('rejects updateOfferClearance before patient acceptance', async () => {
      const mockDb: any = {
        treatmentOffer: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'offer-1',
            status: 'PATIENT_REVIEWING',
            procedures: [],
          }),
        },
      };
      const svc = new ClearanceService(mockDb);
      await expect(
        svc.updateOfferClearance('user-doc-1', 'offer-1', { requirementCode: 'REQ-LAB-METABOLIC', status: 'CLEARED' }, ['DOCTOR']),
      ).rejects.toThrow(BadRequestException);
    });

    it('keeps REQ-FINANCIAL PENDING when financing application is pending partner approval', async () => {
      const mockDb: any = {
        treatmentOffer: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'offer-1',
            offerNumber: 'TO-1',
            version: 1,
            status: 'RATIFIED_ACCEPTED',
            patientProfileId: 'pat-1',
            facilityId: 'fac-1',
            financingEligible: true,
            recommendedTenureMonths: 12,
            clinicalIndication: 'Angio',
            procedures: [{ category: 'CARDIOLOGY' }],
            patient: { firstName: 'Jane' },
            financingApplications: [{ status: 'PENDING' }],
          }),
        },
        clearancePolicy: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'pol-1',
            name: 'Default Policy',
            version: 1,
            procedureCategory: 'CARDIOLOGY',
            schedulingPrerequisites: ['REQ-FINANCIAL'],
            items: [
              {
                requirementId: 'req-fin',
                isMandatory: true,
                sortOrder: 1,
                requiredSpecialties: [],
                requirement: {
                  id: 'req-fin',
                  code: 'REQ-FINANCIAL',
                  name: 'Financial Clearance',
                  description: 'Verified financing or payment',
                  category: 'FINANCIAL',
                  requiredEvidenceType: 'FINANCING',
                  reviewerRole: 'STAFF',
                },
              },
            ],
          }),
        },
        treatmentOfferClearanceRecord: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'clr-1',
            decisions: [
              { requirementId: 'req-fin', status: 'PENDING', specialty: null },
            ],
          }),
          update: jest.fn().mockResolvedValue({}),
        },
        laboratoryReport: { findMany: jest.fn().mockResolvedValue([]) },
        safetyHoldRecord: { findMany: jest.fn().mockResolvedValue([]) },
      };

      const svc = new ClearanceService(mockDb);
      const clearance = await svc.getOfferClearance('user-doc-1', 'offer-1', ['DOCTOR']);
      expect(clearance.overallStatus).toBe('PENDING');
      expect(clearance.requirements[0].status).toBe('PENDING');
      await expect(svc.validateOfferReadinessForBooking('offer-1')).rejects.toThrow(BadRequestException);
    });
  });

  describe('AppointmentService.bookAppointment treatmentOffer gates & conflict check', () => {
    it('rejects booking when treatmentOfferId is not RATIFIED_ACCEPTED', async () => {
      const mockRepo: any = {
        findDoctorProfileById: jest.fn().mockResolvedValue({ id: 'doc-1', userId: 'u-doc-1', verificationStatus: 'VERIFIED', isDeleted: false }),
        findPatientProfileById: jest.fn().mockResolvedValue({ id: 'pat-1', userId: 'u-pat-1' }),
      };
      const mockDb: any = {
        treatmentOffer: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'offer-1',
            status: 'PATIENT_REVIEWING',
            patientProfileId: 'pat-1',
            doctorProfileId: 'doc-1',
            validUntil: new Date(Date.now() + 86400000),
            procedures: [],
          }),
        },
      };
      const mockLogger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn() };
      const svc = new AppointmentService(mockRepo, mockLogger, mockDb);
      await expect(
        svc.bookAppointment('u-doc-1', ['DOCTOR'], {
          doctorProfileId: 'doc-1',
          patientProfileId: 'pat-1',
          appointmentDate: new Date(Date.now() + 86400000).toISOString().split('T')[0],
          startTime: '10:00',
          treatmentOfferId: 'offer-1',
        } as any),
      ).rejects.toThrow(BadRequestException);
    });

    it('rejects overlapping doctor booking inside transaction', async () => {
      const mockRepo: any = {
        findDoctorProfileById: jest.fn().mockResolvedValue({ id: 'doc-1', userId: 'u-doc-1', verificationStatus: 'VERIFIED', isDeleted: false }),
        findPatientProfileById: jest.fn().mockResolvedValue({ id: 'pat-1', userId: 'u-pat-1' }),
        generateNextAppointmentNumber: jest.fn().mockResolvedValue('APT-TEST-1'),
      };
      const mockDb: any = {
        treatmentOffer: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'offer-1',
            status: 'RATIFIED_ACCEPTED',
            patientProfileId: 'pat-1',
            doctorProfileId: 'doc-1',
            facilityId: 'fac-1',
            validUntil: new Date(Date.now() + 86400000),
            procedures: [],
          }),
        },
        facility: { findUnique: jest.fn().mockResolvedValue({ id: 'fac-1', timezone: 'UTC' }) },
        $transaction: jest.fn().mockImplementation(async (fn: any) => {
          const tx = {
            $executeRaw: jest.fn().mockResolvedValue(1),
            appointment: {
              findFirst: jest.fn().mockResolvedValue({ id: 'existing-appt' }),
            },
          };
          return fn(tx);
        }),
      };
      mockRepo.findFacilityById = jest.fn().mockResolvedValue({ id: 'fac-1', timezone: 'UTC' });
      const mockClearance: any = {
        validateOfferReadinessForBooking: jest.fn().mockResolvedValue({ isEligible: true }),
      };
      const mockLogger: any = { log: jest.fn(), warn: jest.fn(), error: jest.fn() };
      const svc = new AppointmentService(mockRepo, mockLogger, mockDb, mockClearance);
      await expect(
        svc.bookAppointment('u-doc-1', ['DOCTOR'], {
          doctorProfileId: 'doc-1',
          patientProfileId: 'pat-1',
          appointmentDate: new Date(Date.now() + 86400000).toISOString().split('T')[0],
          startTime: '10:00',
          treatmentOfferId: 'offer-1',
        } as any),
      ).rejects.toThrow(ConflictException);
    });
  });
});
