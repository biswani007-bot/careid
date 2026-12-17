import { Test, TestingModule } from '@nestjs/testing';
import { NotFoundException, ForbiddenException, BadRequestException, ConflictException, ValidationPipe } from '@nestjs/common';
import { PrescriptionService } from '../prescription.service';
import { PrescriptionRepository } from '../prescription.repository';
import { DrugInteractionService } from '../drug-interaction.service';
import { CreatePrescriptionDto } from '../dto/prescription.dto';

describe('PrescriptionService (Phase 22)', () => {
  let service: PrescriptionService;
  let repo: jest.Mocked<PrescriptionRepository>;
  let interactionService: DrugInteractionService;

  const mockPatient = {
    id: 'pat-123',
    userId: 'user-pat-123',
  };

  const mockPrescription = {
    id: 'rx-001',
    patientProfileId: 'pat-123',
    doctorId: 'doc-456',
    doctorName: 'Dr. Jane Smith',
    diagnosisCode: 'J02.9',
    status: 'ACTIVE',
    discontinueReason: null,
    notes: 'Take full course',
    prescribedAt: new Date('2026-11-14T10:00:00Z'),
    createdAt: new Date('2026-11-14T10:00:00Z'),
    updatedAt: new Date('2026-11-14T10:00:00Z'),
    items: [
      {
        id: 'rx-item-1',
        prescriptionId: 'rx-001',
        drugName: 'Amoxicillin',
        dosage: '500mg',
        form: 'Capsule',
        route: 'ORAL',
        frequency: 'TID',
        durationDays: 7,
        instructions: 'Take after meals',
      },
    ],
    refills: [],
  };

  beforeEach(async () => {
    const mockRepo: Partial<jest.Mocked<PrescriptionRepository>> = {
      findPatientProfile: jest.fn(),
      findDoctorProfileByUserId: jest.fn(),
      create: jest.fn(),
      findById: jest.fn(),
      findByPatient: jest.fn(),
      findLegacyMedicalReportPrescriptions: jest.fn().mockResolvedValue([]),
      findLegacyMedicalReportById: jest.fn().mockResolvedValue(null),
      findByDoctorAndIdempotencyKey: jest.fn().mockResolvedValue(null),
      discontinue: jest.fn(),
      addRefill: jest.fn(),
      getSubjectScreeningData: jest.fn().mockResolvedValue({ allergies: [], currentMedicationNames: [], missingData: [] }),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        PrescriptionService,
        DrugInteractionService,
        { provide: PrescriptionRepository, useValue: mockRepo },
      ],
    }).compile();

    service = module.get<PrescriptionService>(PrescriptionService);
    repo = module.get(PrescriptionRepository) as jest.Mocked<PrescriptionRepository>;
    repo.findDoctorProfileByUserId.mockResolvedValue({ id: 'doc-456' } as any);
    interactionService = module.get<DrugInteractionService>(DrugInteractionService);
  });

  describe('RX-08 strict doctor-client contract', () => {
    const patientId = '11111111-1111-4111-8111-111111111111';
    const familyA = '22222222-2222-4222-8222-222222222222';
    const familyB = '33333333-3333-4333-8333-333333333333';
    const appointmentId = '44444444-4444-4444-8444-444444444444';
    const encounterId = '55555555-5555-4555-8555-555555555555';
    const pipe = new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true });
    const parse = (body: object): Promise<CreatePrescriptionDto> => pipe.transform(body, { type: 'body', metatype: CreatePrescriptionDto });
    const item = { drugName: 'Synthetic item', dosage: 'TEST ONLY', form: 'Tablet', route: 'ORAL', frequency: 'TEST ONLY', durationDays: 1 };
    const body = (member: string | null, app = false) => ({
      recipientType: member ? 'FAMILY_MEMBER' : 'SELF', clinicalSubjectType: member ? 'FAMILY_MEMBER' : 'SELF',
      clinicalSubjectId: member ?? patientId, bookingAccountId: patientId, ...(member ? { familyMemberId: member } : {}),
      appointmentId, ...(app ? { encounterId, items: [item] } : { medications: [{ name: item.drugName, dosage: item.dosage, frequency: item.frequency, duration: '1 day' }] }),
      idempotencyKey: app ? 'rx_123_abc' : 'rx-123-abc', status: 'ACTIVE',
    });
    const scoped = (member: string | null) => {
      const scope = {
        resolvePrescriptionContext: jest.fn().mockResolvedValue({ familyMemberId: member, appointmentId }),
        resolveSubjectScope: jest.fn().mockResolvedValue({ familyMemberId: member, recipientType: member ? 'FAMILY_MEMBER' : 'SELF' }),
        verifySubjectConsentForClinician: jest.fn(),
      };
      const svc = new PrescriptionService(repo, interactionService, undefined, { verifyAccess: jest.fn().mockResolvedValue(undefined) } as any, scope as any);
      repo.findPatientProfile.mockResolvedValue({ ...mockPatient, id: patientId } as any);
      repo.findDoctorProfileByUserId.mockResolvedValue({ id: 'doc-456' } as any);
      return { svc, scope };
    };
    it('permits unissued draft but rejects incomplete screening for issuance', async () => {
      const { svc } = scoped(familyA);
      repo.getSubjectScreeningData.mockResolvedValue({ allergies: [], currentMedicationNames: [], missingData: ['ALLERGY_HISTORY_NOT_DOCUMENTED'] } as any);
      repo.create.mockResolvedValue({ ...mockPrescription, status: 'DRAFT', isVerified: false, patientProfileId: patientId, familyMemberId: familyA } as any);
      await expect(svc.createForPatient('user-doc', patientId, await parse({ ...body(familyA), status: 'DRAFT' }), ['DOCTOR'])).resolves.toMatchObject({ status: 'DRAFT', isVerified: false });
      repo.create.mockClear();
      await expect(svc.createForPatient('user-doc', patientId, await parse(body(familyA)), ['DOCTOR'])).rejects.toThrow(BadRequestException);
      expect(repo.create).not.toHaveBeenCalled();
    });
    it('allows active issuance when only historical MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED is flagged, but still blocks MAJOR allergy conflicts', async () => {
      const { svc } = scoped(null);
      repo.getSubjectScreeningData.mockResolvedValue({
        allergies: ['Penicillin allergy'],
        currentMedicationNames: ['Atorvastatin'],
        missingData: ['MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED'],
      } as any);
      repo.create.mockResolvedValue({ ...mockPrescription, status: 'ACTIVE', isVerified: true, patientProfileId: patientId, familyMemberId: null } as any);
      await expect(svc.createForPatient('user-doc', patientId, await parse(body(null)), ['DOCTOR'])).resolves.toMatchObject({ status: 'ACTIVE', isVerified: true });

      repo.create.mockClear();
      const majorDto = await parse({
        ...body(null),
        items: [{ drugName: 'Amoxicillin', dosage: '500mg', form: 'Capsule', route: 'ORAL', frequency: 'BID', durationDays: 7 }],
      });
      await expect(svc.createForPatient('user-doc', patientId, majorDto, ['DOCTOR'])).rejects.toThrow(/Allergy contraindication: Amoxicillin/);
      expect(repo.create).not.toHaveBeenCalled();
    });
    it('supports first-time patients with confirmed negative or unknown history while enforcing current-visit allergy conflicts', async () => {
      const { svc } = scoped(null);
      repo.getSubjectScreeningData.mockResolvedValue({
        allergies: [],
        currentMedicationNames: [],
        allergyDocumented: false,
        allergyNegativeConfirmed: false,
        hasHistoricalMedications: false,
        missingData: ['ALLERGY_HISTORY_NOT_DOCUMENTED'],
      } as any);

      // 1. Confirmed negative allergy history (NKDA) in current consultation -> issuable
      const nkdaCheck = await svc.checkInteractions('user-doc', {
        patientProfileId: patientId,
        recipientType: 'SELF',
        clinicalSubjectId: patientId,
        appointmentId,
        allergyStatus: 'ASSESSED_NONE',
        medications: [item],
      }, ['DOCTOR']);
      expect(nkdaCheck.issuable).toBe(true);
      expect(nkdaCheck.allergyHistoryState).toBe('ASSESSED_NEGATIVE');

      // 2. Unknown history -> accurately represented as UNKNOWN and issuable
      const unknownCheck = await svc.checkInteractions('user-doc', {
        patientProfileId: patientId,
        recipientType: 'SELF',
        clinicalSubjectId: patientId,
        appointmentId,
        allergyStatus: 'UNKNOWN',
        medicationHistoryStatus: 'UNKNOWN',
        medications: [item],
      }, ['DOCTOR']);
      expect(unknownCheck.issuable).toBe(true);
      expect(unknownCheck.allergyHistoryState).toBe('UNKNOWN');
      expect(unknownCheck.medicationHistoryState).toBe('UNKNOWN');

      // 3. Current-visit allergy (Penicillin) + Amoxicillin -> MAJOR conflict blocks issuance
      const unsafeDto = await parse({
        ...body(null),
        allergyStatus: 'ASSESSED_PRESENT',
        assessedAllergies: ['Penicillin'],
        items: [{ drugName: 'Amoxicillin', dosage: '500mg', form: 'Capsule', route: 'ORAL', frequency: 'BID', durationDays: 7 }],
      });
      await expect(svc.createForPatient('user-doc', patientId, unsafeDto, ['DOCTOR'])).rejects.toThrow(/Allergy contraindication: Amoxicillin/);
      expect(repo.create).not.toHaveBeenCalled();
    });
    it.each([[null, false], [familyA, false], [null, true], [familyB, true]] as const)('accepts actual create shape: member=%s app=%s', async (member, app) => {
      const { svc, scope } = scoped(member);
      repo.create.mockResolvedValue({ ...mockPrescription, patientProfileId: patientId, familyMemberId: member } as any);
      const dto = await parse(body(member, app));
      const result = await svc.createForPatient('user-doc', patientId, dto, ['DOCTOR']);
      expect(result.familyMemberId).toBe(member);
      expect(repo.create).toHaveBeenCalledWith(expect.objectContaining({ patientProfileId: patientId, familyMemberId: member, idempotencyKey: dto.idempotencyKey, encounterId: app ? encounterId : null }));
      expect(scope.verifySubjectConsentForClinician).toHaveBeenCalledWith('user-doc', patientId, ['DOCTOR'], member);
    });
    it('preserves legacy context-only SELF and rejects missing context', async () => {
      const { svc } = scoped(null);
      repo.create.mockResolvedValue({ ...mockPrescription, patientProfileId: patientId, familyMemberId: null } as any);
      await expect(svc.createForPatient('user-doc', patientId, await parse({ appointmentId, items: [item] }), ['DOCTOR'])).resolves.toMatchObject({ familyMemberId: null });
      await expect(svc.createForPatient('user-doc', patientId, await parse({ items: [item] }), ['DOCTOR'])).rejects.toThrow(BadRequestException);
    });
    it('rejects conflicting aliases, booking accounts and clinical subject IDs', async () => {
      const { svc } = scoped(familyA);
      await expect(svc.createForPatient('user-doc', patientId, await parse({ ...body(familyA), clinicalSubjectType: 'SELF' }), ['DOCTOR'])).rejects.toThrow(BadRequestException);
      await expect(svc.createForPatient('user-doc', patientId, await parse({ ...body(familyA), bookingAccountId: familyB }), ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(svc.createForPatient('user-doc', patientId, await parse({ ...body(familyA), clinicalSubjectId: patientId }), ['DOCTOR'])).rejects.toThrow(BadRequestException);
      await expect(svc.createForPatient('user-doc', patientId, await parse({ ...body(familyA), clinicalSubjectId: familyB }), ['DOCTOR'])).rejects.toThrow(BadRequestException);
      expect(repo.create).not.toHaveBeenCalled();
    });
    it('does not bypass subject authorization or DTO whitelist', async () => {
      const { svc, scope } = scoped(familyA);
      scope.verifySubjectConsentForClinician.mockRejectedValue(new ForbiddenException('Denied'));
      await expect(svc.createForPatient('user-doc', patientId, await parse(body(familyA)), ['DOCTOR'])).rejects.toThrow(ForbiddenException);
      await expect(parse({ ...body(familyA), unrelatedField: 'unsupported' })).rejects.toThrow(BadRequestException);
      await expect(parse({ ...body(familyA), idempotencyKey: '' })).rejects.toThrow(BadRequestException);
      expect(repo.create).not.toHaveBeenCalled();
    });
    it('replays identical requests but rejects different content or ownership under the same key', async () => {
      const { svc } = scoped(familyA);
      const dto = await parse(body(familyA, true));
      const persisted = { ...mockPrescription, patientProfileId: patientId, familyMemberId: familyA, appointmentId, encounterId, idempotencyKey: dto.idempotencyKey, diagnosisCode: null, notes: null, items: [item] };
      repo.findByDoctorAndIdempotencyKey.mockResolvedValue(persisted as any);
      await expect(svc.createForPatient('user-doc', patientId, dto, ['DOCTOR'])).resolves.toMatchObject({ id: mockPrescription.id, familyMemberId: familyA });
      await expect(svc.createForPatient('user-doc', patientId, { ...dto, items: [{ ...item, dosage: 'Different synthetic value' }] }, ['DOCTOR'])).rejects.toThrow(ConflictException);
      repo.findByDoctorAndIdempotencyKey.mockResolvedValue({ ...persisted, familyMemberId: familyB } as any);
      await expect(svc.createForPatient('user-doc', patientId, dto, ['DOCTOR'])).rejects.toThrow(ConflictException);
      expect(repo.create).not.toHaveBeenCalled();
    });
    it('handles a concurrent duplicate-key insert without creating another prescription', async () => {
      const { svc } = scoped(null);
      const dto = await parse(body(null, true));
      const persisted = { ...mockPrescription, patientProfileId: patientId, familyMemberId: null, appointmentId, encounterId, idempotencyKey: dto.idempotencyKey, diagnosisCode: null, notes: null, items: [item] };
      repo.findByDoctorAndIdempotencyKey.mockResolvedValueOnce(null).mockResolvedValueOnce(persisted as any);
      repo.create.mockRejectedValueOnce({ code: 'P2002' });
      await expect(svc.createForPatient('user-doc', patientId, dto, ['DOCTOR'])).resolves.toMatchObject({ id: mockPrescription.id });
      expect(repo.create).toHaveBeenCalledTimes(1);
    });
  });

  describe('createForPatient', () => {
    it('persists drafts as unverified and does not enable pickup reminders', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      repo.findDoctorProfileByUserId.mockResolvedValue({ id: 'doc-456' } as any);
      repo.create.mockResolvedValue({ ...mockPrescription, status: 'DRAFT', isVerified: true } as any);
      const response = await service.createForPatient('user-doc', 'pat-123', {
        recipientType: 'SELF', status: 'DRAFT', pickupReminderEnabled: true,
        items: [{ drugName: 'Synthetic', dosage: 'Synthetic', form: 'Tablet', frequency: 'Synthetic', durationDays: 1 }],
      }, ['DOCTOR']);
      expect(repo.create).toHaveBeenCalledWith(expect.objectContaining({ status: 'DRAFT', isVerified: false }));
      expect(response).toMatchObject({ status: 'DRAFT', isVerified: false, verificationStatus: 'UNVERIFIED' });
    });
    it('should throw ForbiddenException if user is not DOCTOR or ADMIN', async () => {
      await expect(
        service.createForPatient('user-patient', 'pat-123', {
          items: [{ drugName: 'Amoxicillin', dosage: '500mg', form: 'Capsule', frequency: 'TID', durationDays: 7 }],
        }, ['PATIENT']),
      ).rejects.toThrow(ForbiddenException);
    });

    it('should throw BadRequestException if no items provided', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      await expect(
        service.createForPatient('user-doc', 'pat-123', {
          items: [],
        }, ['DOCTOR']),
      ).rejects.toThrow(BadRequestException);
    });

    it('should create an unissued draft and return formatted DTO', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      repo.findDoctorProfileByUserId.mockResolvedValue({ id: 'doc-456', fullName: 'Dr. Jane Smith' } as any);
      repo.create.mockResolvedValue({ ...mockPrescription, status: 'DRAFT', isVerified: false } as any);

      const res = await service.createForPatient('user-doc', 'pat-123', {
        recipientType: 'SELF',
        status: 'DRAFT',
        diagnosisCode: 'J02.9',
        items: [{ drugName: 'Amoxicillin', dosage: '500mg', form: 'Capsule', frequency: 'TID', durationDays: 7 }],
      }, ['DOCTOR']);

      expect(res.id).toBe('rx-001');
      expect(res.items).toHaveLength(1);
      expect(res.status).toBe('DRAFT');
      expect(repo.create).toHaveBeenCalled();
      expect(repo.create).toHaveBeenCalledWith(expect.objectContaining({ familyMemberId: null }));
      expect(res.ownershipStatus).toBe('UNSCOPED_LEGACY');
      expect(res.isAmbiguousOwnership).toBe(true);
    });

    it('rejects unspecified ownership without authoritative context', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      await expect(service.createForPatient('user-doc', 'pat-123', { items: [] }, ['DOCTOR']))
        .rejects.toThrow('explicit clinical subject');
      expect(repo.create).not.toHaveBeenCalled();
    });

    it.each([null, 'family-a', 'family-b'])('derives and persists context ownership for %s', async (familyMemberId) => {
      const scope = {
        resolvePrescriptionContext: jest.fn().mockResolvedValue({ familyMemberId, appointmentId: 'appointment' }),
        resolveSubjectScope: jest.fn().mockResolvedValue({ familyMemberId, recipientType: familyMemberId ? 'FAMILY_MEMBER' : 'SELF' }),
        verifySubjectConsentForClinician: jest.fn(),
      };
      const scopedService = new PrescriptionService(repo, interactionService, undefined, { verifyAccess: jest.fn().mockResolvedValue(undefined) } as any, scope as any);
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      repo.create.mockResolvedValue({ ...mockPrescription, familyMemberId } as any);
      const res = await scopedService.createForPatient('user-doc', 'pat-123', {
        encounterId: 'encounter', items: mockPrescription.items,
      }, ['DOCTOR']);
      expect(repo.create).toHaveBeenCalledWith(expect.objectContaining({ patientProfileId: 'pat-123', familyMemberId, appointmentId: 'appointment', encounterId: 'encounter' }));
      expect(res.familyMemberId).toBe(familyMemberId);
    });

    it('rejects conflicting resolved family ownership before persistence', async () => {
      const scope = {
        resolvePrescriptionContext: jest.fn().mockResolvedValue({ familyMemberId: 'family-a' }),
        resolveSubjectScope: jest.fn().mockResolvedValue({ familyMemberId: 'family-b', recipientType: 'FAMILY_MEMBER' }),
      };
      const scopedService = new PrescriptionService(repo, interactionService, undefined, undefined, scope as any);
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      await expect(scopedService.createForPatient('user-doc', 'pat-123', {
        encounterId: 'encounter', recipientType: 'FAMILY_MEMBER', familyMemberId: 'family-b', items: mockPrescription.items,
      }, ['DOCTOR'])).rejects.toThrow('clinical subject mismatch');
      expect(repo.create).not.toHaveBeenCalled();
    });
  });

  describe('discontinue & refill', () => {
    it('should discontinue prescription with documented reason', async () => {
      repo.findById.mockResolvedValue(mockPrescription as any);
      repo.discontinue.mockResolvedValue({
        ...mockPrescription,
        status: 'DISCONTINUED',
        discontinueReason: 'Adverse GI distress reported',
      } as any);

      const res = await service.discontinue('rx-001', { reason: 'Adverse GI distress reported' }, 'user-doc', ['DOCTOR']);
      expect(res.status).toBe('DISCONTINUED');
      expect(res.discontinueReason).toBe('Adverse GI distress reported');
    });

    it('should issue refill with auto-incremented refill number', async () => {
      repo.findById.mockResolvedValue(mockPrescription as any);
      repo.addRefill.mockResolvedValue({
        ...mockPrescription,
        refills: [
          {
            id: 'refill-1',
            prescriptionId: 'rx-001',
            refillDate: new Date('2026-11-21T10:00:00Z'),
            refillNumber: 1,
            notes: 'Dispensed 30 capsules',
          },
        ],
      } as any);

      const res = await service.addRefill('rx-001', { notes: 'Dispensed 30 capsules' }, 'user-doc', ['DOCTOR']);
      expect(res.refills).toHaveLength(1);
      expect(res.refills[0].refillNumber).toBe(1);
    });
  });

  describe('prescription retrieval ownership', () => {
    it('keeps uploaded and archived historical documents visible but excludes legacy drafts from patient list and detail', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      repo.findByPatient.mockResolvedValue([]);
      const legacy = ['DRAFT', 'UPLOADED', 'VERIFIED', 'ARCHIVED'].map(status => ({ ...mockPrescription, id: `legacy-${status}`, status, familyMemberId: null }));
      repo.findLegacyMedicalReportPrescriptions.mockResolvedValue(legacy as any);
      repo.findLegacyMedicalReportById.mockResolvedValue(legacy[0] as any);
      const patient = await service.getPatientPrescriptions('user-pat-123', 'pat-123', ['PATIENT']);
      expect(patient.map(r => r.status)).toEqual(['UPLOADED', 'VERIFIED', 'ARCHIVED']);
      await expect(service.getById('legacy-DRAFT', 'user-pat-123', ['PATIENT'])).rejects.toThrow(NotFoundException);
      await expect(service.getById('legacy-DRAFT', 'user-doc-123', ['DOCTOR'])).resolves.toMatchObject({ status: 'DRAFT' });
    });
    it.each([null, 'family-a', 'family-b'])('uses exact patient and member scope %s in Prisma', async (memberId) => {
      const findMany = jest.fn().mockResolvedValue([]);
      const repository = new PrescriptionRepository({ prescription: { findMany } } as any);
      await repository.findByPatient('pat-123', memberId);
      expect(findMany).toHaveBeenCalledWith(expect.objectContaining({ where: { patientProfileId: 'pat-123', familyMemberId: memberId } }));
    });

    it('marks SELF as verified only with matching persisted encounter ownership', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      repo.findByPatient.mockResolvedValue([
        { ...mockPrescription, familyMemberId: null, encounter: { medicalRecord: { patientProfileId: 'pat-123', familyMemberId: null, isDeleted: false } } },
        { ...mockPrescription, id: 'historical', familyMemberId: null },
      ] as any);
      const result = await service.getPatientPrescriptions('user-pat-123', 'pat-123', ['PATIENT']);
      expect(result.map(r => [r.id, r.ownershipStatus, r.isAmbiguousOwnership])).toEqual([
        ['rx-001', 'SELF_VERIFIED', false], ['historical', 'UNSCOPED_LEGACY', true],
      ]);
    });

    it('hides unissued DRAFT prescriptions from patients while keeping them visible to clinicians', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      repo.findByPatient.mockResolvedValue([
        { ...mockPrescription, id: 'rx-draft', status: 'DRAFT', isVerified: false, familyMemberId: null },
        { ...mockPrescription, id: 'rx-active', status: 'ACTIVE', isVerified: true, familyMemberId: null },
      ] as any);

      const patientResult = await service.getPatientPrescriptions('user-pat-123', 'pat-123', ['PATIENT']);
      expect(patientResult.map((r) => r.id)).toEqual(['rx-active']);

      const doctorResult = await service.getPatientPrescriptions('user-doc-123', 'pat-123', ['DOCTOR']);
      expect(doctorResult.map((r) => r.id)).toEqual(['rx-draft', 'rx-active']);
    });

    it('hides unissued DRAFT prescriptions from patients on getById / preview and blocks draft refills', async () => {
      repo.findPatientProfile.mockResolvedValue(mockPatient as any);
      repo.findById.mockResolvedValue({ ...mockPrescription, id: 'rx-draft', status: 'DRAFT', isVerified: false } as any);

      await expect(service.getById('rx-draft', 'user-pat-123', ['PATIENT'])).rejects.toThrow('not found');
      await expect(service.getPreview('rx-draft', 'user-pat-123', ['PATIENT'])).rejects.toThrow('not found');
      await expect(service.getById('rx-draft', 'user-doc-123', ['DOCTOR'])).resolves.toMatchObject({ id: 'rx-draft', status: 'DRAFT' });
      await expect(service.addRefill('rx-draft', { notes: 'test' } as any, 'user-pat-123', ['PATIENT'])).rejects.toThrow('unissued draft');
    });
  });

  describe('Bug #19: Authoritative reminderStatus mapping', () => {
    it('returns ACTIVE when uncollected and reminderSchedule is ACTIVE + enabled=true', () => {
      const dto = (service as any).mapDto({
        ...mockPrescription,
        reminderSchedule: { status: 'ACTIVE', enabled: true, intervalHours: 4, collectedAt: null },
      });
      expect(dto.collected).toBe(false);
      expect(dto.pickupReminderEnabled).toBe(true);
      expect(dto.reminderStatus).toBe('ACTIVE');
    });

    it('returns DISABLED when uncollected and reminderSchedule is PAUSED + enabled=false', () => {
      const dto = (service as any).mapDto({
        ...mockPrescription,
        reminderSchedule: { status: 'PAUSED', enabled: false, intervalHours: 4, collectedAt: null },
      });
      expect(dto.collected).toBe(false);
      expect(dto.pickupReminderEnabled).toBe(false);
      expect(dto.reminderStatus).toBe('DISABLED');
    });

    it('returns NOT_CONFIGURED without fabricating enabled/suppressed when reminderSchedule and trailer are missing', () => {
      const dto = (service as any).mapDto({
        ...mockPrescription,
        notes: 'Take with food',
        reminderSchedule: null,
      });
      expect(dto.collected).toBeUndefined();
      expect(dto.pickupReminderEnabled).toBeUndefined();
      expect(dto.reminderStatus).toBe('NOT_CONFIGURED');
    });

    it('returns SUPPRESSED when reminderSchedule is CANCELLED with collectedAt', () => {
      const now = new Date('2026-12-15T10:00:00.000Z');
      const dto = (service as any).mapDto({
        ...mockPrescription,
        reminderSchedule: { status: 'CANCELLED', enabled: false, intervalHours: 4, collectedAt: now },
      });
      expect(dto.collected).toBe(true);
      expect(dto.pickupReminderEnabled).toBe(false);
      expect(dto.reminderStatus).toBe('SUPPRESSED');
    });

    it('returns DISABLED when uncollected [PICKUP_REMINDER] trailer has enabled=false', () => {
      const dto = (service as any).mapDto({
        ...mockPrescription,
        notes: 'Take daily\n[PICKUP_REMINDER]:{"enabled":false,"hours":4,"collected":false}',
        reminderSchedule: null,
      });
      expect(dto.collected).toBe(false);
      expect(dto.pickupReminderEnabled).toBe(false);
      expect(dto.reminderStatus).toBe('DISABLED');
    });

    it('returns NOT_CONFIGURED safely on malformed [PICKUP_REMINDER] trailer JSON', () => {
      const dto = (service as any).mapDto({
        ...mockPrescription,
        notes: 'Take daily\n[PICKUP_REMINDER]:{bad-json',
        reminderSchedule: null,
      });
      expect(dto.collected).toBe(false);
      expect(dto.pickupReminderEnabled).toBeUndefined();
      expect(dto.reminderStatus).toBe('NOT_CONFIGURED');
    });

    it('returns SUPPRESSED without falsely marking collected=true when schedule is CANCELLED without collectedAt', () => {
      const dto = (service as any).mapDto({
        ...mockPrescription,
        reminderSchedule: { status: 'CANCELLED', enabled: false, intervalHours: 4, collectedAt: null },
      });
      expect(dto.collected).toBe(false);
      expect(dto.pickupReminderEnabled).toBe(false);
      expect(dto.reminderStatus).toBe('SUPPRESSED');
    });
  });
});
