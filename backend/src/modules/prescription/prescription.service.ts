import { Injectable, NotFoundException, ForbiddenException, BadRequestException, ConflictException, Optional } from '@nestjs/common';
import { PrescriptionRepository } from './prescription.repository';
import { DrugInteractionService } from './drug-interaction.service';
import { PrescriptionReminderService } from './prescription-reminder.service';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import {
  CreatePrescriptionDto,
  DiscontinuePrescriptionDto,
  CreateRefillDto,
  CheckDrugInteractionRequestDto,
  CheckDrugInteractionResponseDto,
  PrescriptionResponseDto,
  PrescriptionItemResponseDto,
  PrescriptionRefillResponseDto,
  PrescriptionMedicationAliasResponseDto,
} from './dto/prescription.dto';

@Injectable()
export class PrescriptionService {
  constructor(
    private readonly repo: PrescriptionRepository,
    private readonly interactionService: DrugInteractionService,
    @Optional()
    private readonly reminderService?: PrescriptionReminderService,
    @Optional()
    private readonly doctorAccessService?: DoctorPatientAccessService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

  private normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
  }

  private formatDoctorName(doctorProfile: any): string | undefined {
    if (!doctorProfile) return undefined;
    if (doctorProfile.fullName && String(doctorProfile.fullName).trim()) {
      const name = String(doctorProfile.fullName).trim();
      return /^dr\.?\s/i.test(name) ? name : `Dr. ${name}`;
    }
    const docUser = doctorProfile.user;
    if (docUser && (docUser.firstName || docUser.lastName)) {
      return `Dr. ${docUser.firstName || ''} ${docUser.lastName || ''}`.trim();
    }
    return undefined;
  }

  private formatPatientName(patient: any): string {
    if (!patient) return 'Self (Account Holder)';
    const full = [patient.firstName, patient.lastName].filter(Boolean).join(' ').trim();
    return full || patient.user?.email || 'Self (Account Holder)';
  }

  private parseDurationDays(raw: string | number | undefined): number {
    if (typeof raw === 'number' && !isNaN(raw) && raw >= 1) {
      return Math.round(raw);
    }
    if (typeof raw === 'string') {
      const m = raw.match(/(\d+)/);
      if (m) {
        const val = parseInt(m[1], 10);
        if (val >= 1) return val;
      }
    }
    return 7;
  }

  private mapDto(p: any, patientOverride?: any): PrescriptionResponseDto {
    const doctorName =
      this.formatDoctorName(p.doctorProfile) ||
      p.doctorName ||
      undefined;

    let pickupReminderEnabled: boolean | undefined = undefined;
    let pickupReminderHours: number | undefined = undefined;
    let collected: boolean | undefined = undefined;
    let collectedAt: string | undefined = undefined;
    let reminderStatus: 'ACTIVE' | 'DISABLED' | 'SUPPRESSED' | 'NOT_CONFIGURED' = 'NOT_CONFIGURED';

    if (p.reminderSchedule) {
      const rs = p.reminderSchedule;
      collected = Boolean(rs.collectedAt || rs.status === 'COMPLETED');
      collectedAt = rs.collectedAt
        ? (rs.collectedAt instanceof Date ? rs.collectedAt.toISOString() : new Date(rs.collectedAt).toISOString())
        : undefined;
      pickupReminderEnabled = Boolean(rs.enabled) && !collected && rs.status === 'ACTIVE';
      pickupReminderHours = rs.intervalHours || 4;
      if (collected || rs.status === 'CANCELLED') {
        reminderStatus = 'SUPPRESSED';
      } else if (pickupReminderEnabled) {
        reminderStatus = 'ACTIVE';
      } else {
        reminderStatus = 'DISABLED';
      }
    } else if (p.notes && typeof p.notes === 'string' && p.notes.includes('[PICKUP_REMINDER]:')) {
      try {
        const marker = p.notes.split('[PICKUP_REMINDER]:')[1];
        const parsed = JSON.parse(marker.split(/\n\[/)[0].trim());
        collected = !!parsed.collected;
        collectedAt = parsed.collectedAt || undefined;
        pickupReminderEnabled = !!parsed.enabled && !collected;
        pickupReminderHours = parsed.hours || 2;
        if (collected) {
          reminderStatus = 'SUPPRESSED';
        } else if (parsed.enabled === true) {
          reminderStatus = 'ACTIVE';
        } else if (parsed.enabled === false) {
          reminderStatus = 'DISABLED';
        }
      } catch {
        pickupReminderEnabled = undefined;
        pickupReminderHours = undefined;
        collected = false;
        reminderStatus = 'NOT_CONFIGURED';
      }
    }

    const cleanNotes = p.notes && typeof p.notes === 'string'
      ? p.notes.split(/\[PICKUP_REMINDER\]:|\[JSON_MEDICATIONS\]:|\[DISCONTINUED\]:/)[0].trim() || undefined
      : p.notes || undefined;

    const familyMemberId = p.familyMemberId ?? null;
    const recipientType: 'SELF' | 'FAMILY_MEMBER' = familyMemberId ? 'FAMILY_MEMBER' : 'SELF';
    const patient = p.patientProfile || patientOverride;
    const clinicalSubjectName = familyMemberId
      ? (p.familyMember?.fullName || 'Family Member')
      : this.formatPatientName(patient);
    const clinicalSubjectRelationship = familyMemberId
      ? (p.familyMember?.relationship || null)
      : null;

    const items: PrescriptionItemResponseDto[] = (p.items || []).map((it: any): PrescriptionItemResponseDto => ({
      id: it.id,
      prescriptionId: it.prescriptionId,
      drugName: it.drugName,
      dosage: it.dosage,
      form: it.form,
      route: it.route,
      frequency: it.frequency,
      durationDays: it.durationDays,
      instructions: it.instructions || undefined,
    }));

    const medications: PrescriptionMedicationAliasResponseDto[] = items.map((it) => ({
      name: it.drugName,
      dosage: it.dosage,
      form: it.form,
      route: it.route,
      frequency: it.frequency,
      duration: `${it.durationDays} days`,
      instructions: it.instructions,
    }));

    const isVerified = p.status !== 'DRAFT' && (p.isVerified !== undefined && p.isVerified !== null ? Boolean(p.isVerified) : true);
    const sourceType: 'Prescribed by Doctor' | 'Uploaded by Patient' =
      p.sourceType === 'Uploaded by Patient' ? 'Uploaded by Patient' : 'Prescribed by Doctor';
    const encounterRecord = p.encounter?.medicalRecord;
    const verifiedSelf = !familyMemberId && encounterRecord && !encounterRecord.isDeleted &&
      encounterRecord.patientProfileId === p.patientProfileId && encounterRecord.familyMemberId === null;
    const ownershipStatus: 'SCOPED' | 'UNSCOPED_LEGACY' | 'SELF_VERIFIED' = familyMemberId
      ? 'SCOPED'
      : verifiedSelf ? 'SELF_VERIFIED' : 'UNSCOPED_LEGACY';

    const clinicalNotesText = String(encounterRecord?.clinicalNotes || '');
    const extractSection = (prefix: string) => {
      const m = new RegExp(`(?:^|\\n)${prefix}:\\s*(.+)`).exec(clinicalNotesText);
      return m ? m[1].trim() : undefined;
    };
    const additionalDiag = Array.isArray(encounterRecord?.diagnoses)
      ? encounterRecord.diagnoses.find((d: any) => d.type === 'SECONDARY')?.description
      : undefined;

    return {
      id: p.id,
      patientProfileId: p.patientProfileId,
      doctorId: p.doctorId,
      doctorName,
      title: p.title || (p.diagnosisCode ? `Prescription (${p.diagnosisCode})` : 'Clinical Prescription'),
      diagnosis: p.diagnosis || undefined,
      diagnosisCode: p.diagnosisCode || undefined,
      additionalDiagnosis: additionalDiag || undefined,
      chiefComplaint: encounterRecord?.chiefComplaint || undefined,
      symptoms: extractSection('Symptoms'),
      clinicalFindings: extractSection('Clinical Findings'),
      clinicalRemarks: extractSection('Remarks'),
      medicalAdvice: encounterRecord?.treatmentPlan || undefined,
      followUpInstructions: encounterRecord?.followUpInstructions || undefined,
      facilityName: p.facilityName || p.doctorProfile?.facilities?.[0]?.facility?.name || undefined,
      recipientType,
      familyMemberId,
      appointmentId: p.appointmentId ?? null,
      clinicalSubjectName,
      clinicalSubjectRelationship,
      sourceType,
      verificationStatus: isVerified ? 'VERIFIED' : 'UNVERIFIED',
      isVerified,
      isLegacyMedicalReport: false,
      isAmbiguousOwnership: ownershipStatus === 'UNSCOPED_LEGACY',
      ownershipStatus,
      status: p.status,
      discontinueReason: p.discontinueReason || undefined,
      notes: cleanNotes,
      pickupReminderEnabled,
      pickupReminderHours,
      collected,
      collectedAt,
      reminderStatus,
      prescribedAt: p.prescribedAt instanceof Date ? p.prescribedAt.toISOString() : new Date(p.prescribedAt).toISOString(),
      createdAt: p.createdAt instanceof Date ? p.createdAt.toISOString() : new Date(p.createdAt).toISOString(),
      updatedAt: p.updatedAt instanceof Date ? p.updatedAt.toISOString() : new Date(p.updatedAt).toISOString(),
      items,
      medications,
      refills: (p.refills || []).map((rf: any): PrescriptionRefillResponseDto => ({
        id: rf.id,
        prescriptionId: rf.prescriptionId,
        refillDate: rf.refillDate instanceof Date ? rf.refillDate.toISOString() : new Date(rf.refillDate).toISOString(),
        refillNumber: rf.refillNumber,
        notes: rf.notes || undefined,
      })),
    };
  }

  private mapLegacyMedicalReportPrescription(r: any, patientOverride?: any): PrescriptionResponseDto {
    let meds: any[] = [];
    if (r.notes && typeof r.notes === 'string' && r.notes.includes('[JSON_MEDICATIONS]:')) {
      try {
        const after = r.notes.split('[JSON_MEDICATIONS]:')[1];
        const jsonStr = after.split(/\n\[/)[0].trim();
        const parsed = JSON.parse(jsonStr);
        if (Array.isArray(parsed)) meds = parsed;
      } catch {}
    }

    let pickupReminderEnabled: boolean | undefined = undefined;
    let pickupReminderHours: number | undefined = undefined;
    let collected = false;
    let collectedAt: string | undefined = undefined;
    if (r.notes && typeof r.notes === 'string' && r.notes.includes('[PICKUP_REMINDER]:')) {
      try {
        const after = r.notes.split('[PICKUP_REMINDER]:')[1];
        const parsed = JSON.parse(after.split(/\n\[/)[0].trim());
        collected = !!parsed.collected;
        collectedAt = parsed.collectedAt || undefined;
        pickupReminderEnabled = !!parsed.enabled && !collected;
        pickupReminderHours = parsed.hours || 2;
      } catch {}
    }

    const cleanNotes = r.notes && typeof r.notes === 'string'
      ? r.notes.split(/\[JSON_MEDICATIONS\]:|\[JSON_REFILLS\]:|\[DISCONTINUED\]:|\[PICKUP_REMINDER\]:/)[0].trim() || undefined
      : r.notes || undefined;

    const patient = r.patientProfile || patientOverride;
    const items: PrescriptionItemResponseDto[] = meds.map((m: any, idx: number) => ({
      id: `${r.id}-item-${idx + 1}`,
      prescriptionId: r.id,
      drugName: m.name || m.drugName || 'Medication',
      dosage: m.dosage || '',
      form: m.form || 'Tablet',
      route: m.route || 'ORAL',
      frequency: m.frequency || '',
      durationDays: this.parseDurationDays(m.durationDays ?? m.duration),
      instructions: m.instructions || undefined,
    }));

    const medications: PrescriptionMedicationAliasResponseDto[] = meds.map((m: any) => ({
      name: m.name || m.drugName || 'Medication',
      dosage: m.dosage || '',
      form: m.form || 'Tablet',
      route: m.route || 'ORAL',
      frequency: m.frequency || '',
      duration: m.duration || `${this.parseDurationDays(m.durationDays)} days`,
      instructions: m.instructions || undefined,
    }));

    const prescribedAt = r.reportDate || r.createdAt;
    const isVerified = r.verificationStatus === 'VERIFIED' || r.isVerified === true;

    return {
      id: r.id,
      patientProfileId: r.patientProfileId,
      doctorId: r.verifiedBy || 'LEGACY',
      doctorName: r.doctorName || r.prescribedBy || undefined,
      title: r.title,
      diagnosis: undefined,
      diagnosisCode: undefined,
      facilityName: r.facilityName || undefined,
      recipientType: 'SELF',
      familyMemberId: null,
      appointmentId: null,
      clinicalSubjectName: this.formatPatientName(patient),
      clinicalSubjectRelationship: null,
      sourceType: 'Prescribed by Doctor',
      verificationStatus: r.verificationStatus || (isVerified ? 'VERIFIED' : 'UNVERIFIED'),
      isVerified,
      isLegacyMedicalReport: true,
      isAmbiguousOwnership: true,
      ownershipStatus: 'UNSCOPED_LEGACY',
      status: r.status || 'ACTIVE',
      discontinueReason: undefined,
      notes: cleanNotes,
      pickupReminderEnabled,
      pickupReminderHours,
      collected,
      collectedAt,
      reminderStatus: undefined,
      prescribedAt: prescribedAt instanceof Date ? prescribedAt.toISOString() : new Date(prescribedAt).toISOString(),
      createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : new Date(r.createdAt).toISOString(),
      updatedAt: r.updatedAt instanceof Date ? r.updatedAt.toISOString() : new Date(r.updatedAt).toISOString(),
      items,
      medications,
      refills: [],
    };
  }

  private async resolveSubject(
    patientProfileId: string,
    patient: any,
    recipientType?: string,
    familyMemberId?: string,
    requireActiveMember = true,
  ): Promise<{ recipientType: 'SELF' | 'FAMILY_MEMBER'; familyMemberId: string | null }> {
    if (this.scopeService) {
      const resolved = await this.scopeService.resolveSubjectScope(
        patientProfileId,
        { recipientType, familyMemberId },
        { requireActiveMember, patient },
      );
      return {
        recipientType: resolved.recipientType,
        familyMemberId: resolved.familyMemberId,
      };
    }

    const rt = recipientType ? String(recipientType).trim().toUpperCase() : undefined;
    const fm = familyMemberId ? String(familyMemberId).trim() : undefined;
    const isSelfSentinel = !fm || fm.toUpperCase() === 'SELF' || fm.toLowerCase() === 'null';
    if (rt === 'FAMILY_MEMBER' && isSelfSentinel) {
      throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
    }
    if (rt === 'SELF' && !isSelfSentinel) {
      throw new BadRequestException('familyMemberId must not be provided when recipientType is SELF');
    }
    return {
      recipientType: isSelfSentinel ? 'SELF' : 'FAMILY_MEMBER',
      familyMemberId: isSelfSentinel ? null : fm!,
    };
  }

  private async verifyDoctorAuthorization(
    userId: string,
    patientProfileId: string,
    roles: string[],
    familyMemberId: string | null,
    requireFullAccess = false,
  ): Promise<void> {
    const upper = this.normalizeRoles(roles);
    if (upper.includes('ADMIN') || upper.includes('SUPER_ADMIN')) {
      return;
    }

    if (this.doctorAccessService) {
      await this.doctorAccessService.verifyAccess(userId, patientProfileId, upper, {
        includeAppointment: true,
        familyMemberId,
        ...(requireFullAccess ? { requireFullAccess: true } : {}),
      } as any);
    }

    if (this.scopeService) {
      await this.scopeService.verifySubjectConsentForClinician(userId, patientProfileId, upper, familyMemberId);
    }
  }

  private async resolvePrescriptionOwnership(patient: { id: string; userId?: string }, dto: Pick<CreatePrescriptionDto, 'bookingAccountId' | 'recipientType' | 'clinicalSubjectType' | 'familyMemberId' | 'appointmentId' | 'encounterId' | 'clinicalSubjectId'>, userId: string) {
    if (dto.bookingAccountId != null && dto.bookingAccountId !== patient.id && dto.bookingAccountId !== patient.userId) {
      throw new ForbiddenException('Booking account does not match resolved patient profile');
    }
    if (dto.recipientType && dto.clinicalSubjectType && dto.recipientType !== dto.clinicalSubjectType) {
      throw new BadRequestException('Conflicting clinical subject types');
    }
    const requestedType = dto.recipientType ?? dto.clinicalSubjectType;
    const hasContext = Boolean(dto.appointmentId || dto.encounterId);
    if (hasContext && !this.scopeService) throw new BadRequestException('Clinical context cannot be verified');
    const clinician = hasContext ? await this.repo.findDoctorProfileByUserId(userId) : null;
    if (hasContext && !clinician?.id) throw new ForbiddenException('Assigned clinician cannot be verified');
    const context = hasContext ? await this.scopeService!.resolvePrescriptionContext(patient.id, dto.appointmentId, dto.encounterId, clinician!.id) : null;
    if (!context && !requestedType && !dto.familyMemberId) {
      throw new BadRequestException('Prescription requires explicit clinical subject or verified appointment/encounter');
    }
    const resolvedSubject = await this.resolveSubject(
      patient.id, patient,
      requestedType ?? (context ? (context.familyMemberId ? 'FAMILY_MEMBER' : 'SELF') : undefined),
      dto.familyMemberId ?? (context?.familyMemberId || undefined), true,
    );
    if (context && resolvedSubject.familyMemberId !== context.familyMemberId) throw new BadRequestException('Prescription clinical subject mismatch');
    if (resolvedSubject.familyMemberId && !this.scopeService) throw new BadRequestException('Family member ownership cannot be verified');
    const verifiedSubjectId = resolvedSubject.familyMemberId ?? patient.id;
    if (dto.clinicalSubjectId != null && dto.clinicalSubjectId !== verifiedSubjectId) {
      throw new BadRequestException('Clinical subject ID does not match verified ownership');
    }
    return { context, resolvedSubject, verifiedSubjectId };
  }

  async createForPatient(
    userId: string,
    patientProfileId: string,
    dto: CreatePrescriptionDto,
    roles: string[] = [],
  ): Promise<PrescriptionResponseDto> {
    const upper = this.normalizeRoles(roles);
    const isDoctor = upper.includes('DOCTOR') || upper.includes('PRACTITIONER') || upper.includes('ADMIN') || upper.includes('SUPER_ADMIN');
    if (!isDoctor) {
      throw new ForbiddenException('Only clinicians may write and submit official prescriptions');
    }

    if (upper.includes('VETERINARIAN') && !upper.includes('DOCTOR_VET') && !upper.includes('ADMIN') && !upper.includes('SUPER_ADMIN')) {
      throw new ForbiddenException('Access denied: Veterinarians are not authorized to create prescriptions for human patients');
    }

    const patient = await this.repo.findPatientProfile(patientProfileId);
    if (!patient) {
      throw new NotFoundException(`Patient profile '${patientProfileId}' not found`);
    }

    const { context, resolvedSubject } = await this.resolvePrescriptionOwnership(patient, dto, userId);

    await this.verifyDoctorAuthorization(userId, patient.id, upper, resolvedSubject.familyMemberId);

    const normalizedItems =
      dto.items && dto.items.length > 0
        ? dto.items
        : (dto.medications || []).map((m) => ({
            drugName: m.name,
            dosage: m.dosage,
            form: m.form || 'Tablet',
            route: m.route || 'ORAL',
            frequency: m.frequency,
            durationDays: this.parseDurationDays(m.durationDays ?? m.duration),
            instructions: m.instructions,
          }));

    if (!normalizedItems || normalizedItems.length === 0) {
      throw new BadRequestException('Prescription must contain at least one medication item');
    }

    let doctorId = userId;
    const docProfile = await this.repo.findDoctorProfileByUserId(userId);
    if (docProfile) {
      doctorId = docProfile.id;
      const terms: string[] = [
        docProfile.primarySpecialization,
        docProfile.department,
        ...(docProfile.secondarySpecializations || []),
        ...(docProfile.subSpecializations || []),
      ].filter((s): s is string => Boolean(s)).map((s) => s.toUpperCase());

      const hasVet = terms.some((t: string) =>
        t.includes('VET') || t.includes('VETERINAR') || t.includes('ANIMAL') || t.includes('ZOOLOGICAL'),
      );
      const humanTerms = [
        'CARDIOLOGY', 'GENERAL MEDICINE', 'INTERNAL MEDICINE', 'PEDIATRICS',
        'SURGERY', 'DERMATOLOGY', 'NEUROLOGY', 'ORTHOPEDICS', 'ONCOLOGY',
      ];
      const hasHuman = terms.some((t: string) => humanTerms.some((h) => t.includes(h)));
      if (hasVet && !hasHuman) {
        throw new ForbiddenException('Access denied: Veterinarians are not authorized to create prescriptions for human patients');
      }
    }

    let finalNotes = dto.notes || '';
    const reminderHours = dto.pickupReminderHours || 2;
    const isDraft = dto.status === 'DRAFT';
    if (dto.status && !['DRAFT', 'ACTIVE'].includes(dto.status)) throw new BadRequestException('Invalid prescription creation status');
    const reminderEnabled = !isDraft && Boolean(dto.pickupReminderEnabled);

    if (reminderEnabled) {
      if (this.reminderService) {
        finalNotes = this.reminderService.syncPrescriptionNotesTrailer(
          finalNotes,
          true,
          reminderHours,
          false,
        );
      } else {
        finalNotes += `\n[PICKUP_REMINDER]:${JSON.stringify({
          enabled: true,
          hours: reminderHours,
        })}`;
      }
    }

    const data = {
      patientProfileId: patient.id,
      familyMemberId: resolvedSubject.familyMemberId,
      appointmentId: context?.appointmentId || dto.appointmentId || null,
      encounterId: dto.encounterId || null,
      idempotencyKey: dto.idempotencyKey ?? null,
      doctorId,
      title: dto.title,
      diagnosis: dto.diagnosis,
      diagnosisCode: dto.diagnosisCode || dto.diagnosis,
      facilityName: dto.facilityName,
      notes: finalNotes || undefined,
      status: dto.status || 'ACTIVE',
      sourceType: 'Prescribed by Doctor',
      isVerified: !isDraft,
      items: normalizedItems,
    };

    // The existing doctor/key unique constraint also protects simultaneous retries.
    // Never return an earlier record unless its owner, context and content match.
    const replay = async () => {
      if (!data.idempotencyKey) return null;
      const existing = await this.repo.findByDoctorAndIdempotencyKey(doctorId, data.idempotencyKey);
      if (!existing) return null;
      if (this.creationSignature(existing) !== this.creationSignature(data)) {
        throw new ConflictException('Idempotency key already used for a different prescription request');
      }
      return this.mapDto(existing, patient);
    };
    const assessmentPayload = {
      chiefComplaint: dto.chiefComplaint,
      symptoms: dto.symptoms,
      additionalDiagnosis: dto.additionalDiagnosis,
      clinicalFindings: dto.clinicalFindings,
      medicalAdvice: dto.medicalAdvice,
      followUpInstructions: dto.followUpInstructions,
      clinicalRemarks: dto.clinicalRemarks,
    };

    const previous = await replay();
    if (previous) {
      if (!isDraft && (previous.appointmentId || data.appointmentId) && typeof this.repo.completeConsultationForIssuedPrescription === 'function') {
        try {
          await this.repo.completeConsultationForIssuedPrescription(
            (previous.appointmentId || data.appointmentId)!,
            doctorId,
            dto.diagnosis,
            dto.notes,
            assessmentPayload,
          );
        } catch {}
      }
      return previous;
    }
    if (!isDraft) {
      // Re-run authoritative screening for the exact submitted items and subject.
      // Client-side approval is not evidence of a completed check.
      const screening = await this.checkInteractions(userId, {
        patientProfileId: patient.id, recipientType: resolvedSubject.recipientType,
        familyMemberId: resolvedSubject.familyMemberId ?? undefined,
        appointmentId: context?.appointmentId ?? dto.appointmentId, encounterId: dto.encounterId,
        allergyStatus: dto.allergyStatus,
        assessedAllergies: dto.assessedAllergies,
        medicationHistoryStatus: dto.medicationHistoryStatus,
        assessedCurrentMedications: dto.assessedCurrentMedications,
        medications: normalizedItems,
      }, roles);
      const blockingMissingData = (screening.missingData || []).filter(
        (code) => code !== 'MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED',
      );
      if (blockingMissingData.length > 0 || screening.severity === 'MAJOR') {
        throw new BadRequestException(
          this.buildScreeningRejectionMessage({
            ...screening,
            missingData: blockingMissingData,
          }),
        );
      }
    }
    let created: Awaited<ReturnType<PrescriptionRepository['create']>>;
    try {
      created = await this.repo.create(data);
    } catch (error) {
      if (data.idempotencyKey && (error as { code?: string })?.code === 'P2002') {
        const concurrent = await replay();
        if (concurrent) return concurrent;
      }
      throw error;
    }

    if (!isDraft && typeof this.repo.persistConsultationAllergyAssessment === 'function') {
      try {
        await this.repo.persistConsultationAllergyAssessment(
          patient.id,
          resolvedSubject.familyMemberId ?? null,
          dto.allergyStatus,
          dto.assessedAllergies ?? [],
        );
      } catch {}
    }

    if (!isDraft && (created.appointmentId || data.appointmentId) && typeof this.repo.completeConsultationForIssuedPrescription === 'function') {
      await this.repo.completeConsultationForIssuedPrescription(
        (created.appointmentId || data.appointmentId)!,
        doctorId,
        dto.diagnosis,
        dto.notes,
        assessmentPayload,
      );
    }

    if (reminderEnabled && this.reminderService) {
      try {
        const schedule = await this.reminderService.createOrUpdateSchedule({
          prescriptionId: created.id,
          patientProfileId: patient.id,
          doctorId,
          intervalHours: reminderHours,
          enabled: true,
          reminderStartTime: created.prescribedAt,
        });
        (created as any).reminderSchedule = schedule;
      } catch {}
    }

    return this.mapDto(created, patient);
  }

  private creationSignature(p: any): string {
    const items = (p.items ?? []).map((i: any) => JSON.stringify([
      i.drugName, i.dosage, i.form || 'Tablet', i.route || 'ORAL',
      i.frequency, i.durationDays, i.instructions || null,
    ])).sort();
    return JSON.stringify([
      p.patientProfileId, p.familyMemberId ?? null, p.appointmentId ?? null,
      p.encounterId ?? null, p.doctorId, p.title || null, p.diagnosis || null,
      p.diagnosisCode || null, p.facilityName || null, p.notes || null,
      p.status || 'ACTIVE', items,
    ]);
  }

  async getMyPrescriptions(
    userId: string,
    roles: string[] = [],
    familyMemberId?: string,
    recipientType?: string,
  ): Promise<PrescriptionResponseDto[]> {
    const patient = await this.repo.findPatientProfile(userId);
    if (!patient) {
      return [];
    }
    return this.getPatientPrescriptions(userId, patient.id, roles, familyMemberId, recipientType);
  }

  async getPatientPrescriptions(
    userId: string,
    patientProfileId: string,
    roles: string[] = [],
    familyMemberId?: string,
    recipientType?: string,
  ): Promise<PrescriptionResponseDto[]> {
    const patient = await this.repo.findPatientProfile(patientProfileId);
    if (!patient) {
      throw new NotFoundException(`Patient profile '${patientProfileId}' not found`);
    }

    const upper = this.normalizeRoles(roles);
    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isClinicianOrAdmin && patient.userId !== userId) {
      throw new ForbiddenException('Access to prescription history denied');
    }

    const resolvedSubject = await this.resolveSubject(
      patient.id,
      patient,
      recipientType,
      familyMemberId,
      true,
    );

    if (isClinicianOrAdmin && patient.userId !== userId) {
      if (!upper.includes('ADMIN') && !upper.includes('SUPER_ADMIN') && !upper.includes('DOCTOR_VET')) {
        const docProfile = await this.repo.findDoctorProfileByUserId(userId);
        if (docProfile) {
          const terms: string[] = [
            docProfile.primarySpecialization,
            docProfile.department,
            ...(docProfile.secondarySpecializations || []),
            ...(docProfile.subSpecializations || []),
          ].filter((s): s is string => Boolean(s)).map((s) => s.toUpperCase());

          const hasVet = terms.some((t: string) =>
            t.includes('VET') || t.includes('VETERINAR') || t.includes('ANIMAL') || t.includes('ZOOLOGICAL'),
          );
          const humanTerms = [
            'CARDIOLOGY', 'GENERAL MEDICINE', 'INTERNAL MEDICINE', 'PEDIATRICS',
            'SURGERY', 'DERMATOLOGY', 'NEUROLOGY', 'ORTHOPEDICS', 'ONCOLOGY',
          ];
          const hasHuman = terms.some((t: string) => humanTerms.some((h) => t.includes(h)));
          if (hasVet && !hasHuman) {
            throw new ForbiddenException('Access denied: Veterinarians are not authorized to view human patient prescriptions');
          }
        }
      }

      await this.verifyDoctorAuthorization(userId, patient.id, upper, resolvedSubject.familyMemberId);
    }

    const list = await this.repo.findByPatient(patient.id, resolvedSubject.familyMemberId);
    const visibleList = isClinicianOrAdmin
      ? list
      : list.filter((item) => String(item.status || '').toUpperCase() !== 'DRAFT');
    const canonicalMapped = visibleList.map((item) => this.mapDto(item, patient));

    // Legacy read-only bridge for SELF only: preserve historical medical_reports category=PRESCRIPTION rows without reassigning
    if (
      resolvedSubject.familyMemberId === null &&
      typeof this.repo.findLegacyMedicalReportPrescriptions === 'function'
    ) {
      const legacyReports = await this.repo.findLegacyMedicalReportPrescriptions(patient.id);
      const canonicalIds = new Set(canonicalMapped.map((c) => c.id));
      const legacyMapped = (legacyReports || [])
        .filter((lr: any) => !canonicalIds.has(lr.id) && (isClinicianOrAdmin || String(lr.status || '').toUpperCase() !== 'DRAFT'))
        .map((lr: any) => this.mapLegacyMedicalReportPrescription(lr, patient));

      return [...canonicalMapped, ...legacyMapped].sort(
        (a, b) => new Date(b.prescribedAt).getTime() - new Date(a.prescribedAt).getTime(),
      );
    }

    return canonicalMapped;
  }

  async getById(id: string, userId: string, roles: string[] = []): Promise<PrescriptionResponseDto> {
    const p = await this.repo.findById(id);
    if (!p) {
      if (typeof this.repo.findLegacyMedicalReportById === 'function') {
        const legacy = await this.repo.findLegacyMedicalReportById(id);
        if (legacy) {
          await this.assertEntityAccess(userId, legacy.patientProfileId, roles, null);
          const upper = this.normalizeRoles(roles);
          const isClinicianOrAdmin = upper.some(r => ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));
          if (!isClinicianOrAdmin && String(legacy.status || '').toUpperCase() === 'DRAFT') {
            throw new NotFoundException(`Prescription '${id}' not found`);
          }
          return this.mapLegacyMedicalReportPrescription(legacy);
        }
      }
      throw new NotFoundException(`Prescription '${id}' not found`);
    }

    await this.assertEntityAccess(userId, p.patientProfileId, roles, p.familyMemberId ?? null);
    const upper = this.normalizeRoles(roles);
    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isClinicianOrAdmin && String(p.status || '').toUpperCase() === 'DRAFT') {
      throw new NotFoundException(`Prescription '${id}' not found`);
    }
    return this.mapDto(p);
  }

  private async assertEntityAccess(
    userId: string,
    patientProfileId: string,
    roles: string[],
    familyMemberId: string | null,
  ): Promise<void> {
    const upper = this.normalizeRoles(roles);
    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isClinicianOrAdmin) {
      const patient = await this.repo.findPatientProfile(patientProfileId);
      if (!patient || patient.userId !== userId) {
        throw new ForbiddenException('Access to prescription details denied');
      }
      return;
    }
    await this.verifyDoctorAuthorization(userId, patientProfileId, upper, familyMemberId);
  }

  async getPreview(id: string, userId: string, roles: string[] = []): Promise<any> {
    const p = await this.getById(id, userId, roles);
    const patient = await this.repo.findPatientProfile(p.patientProfileId);

    return {
      header: {
        organization: 'CareID Health Vault 360 - Clinical Network',
        prescriptionId: p.id,
        issueDate: p.prescribedAt,
        status: p.status,
      },
      prescriber: {
        doctorId: p.doctorId,
        doctorName: p.doctorName || 'Authorized Clinician',
      },
      patient: {
        patientProfileId: p.patientProfileId,
        familyMemberId: p.familyMemberId,
        recipientType: p.recipientType,
        patientName: p.clinicalSubjectName || (patient ? `${patient.firstName || ''} ${patient.lastName || ''}`.trim() : 'Patient'),
        gender: p.familyMemberId ? null : patient?.gender,
        dateOfBirth: p.familyMemberId ? null : patient?.dateOfBirth,
      },
      diagnosisCode: p.diagnosisCode,
      medications: p.items.map((it, idx) => ({
        itemNumber: idx + 1,
        drugName: it.drugName,
        dosage: it.dosage,
        form: it.form,
        route: it.route,
        frequency: it.frequency,
        durationDays: it.durationDays,
        instructions: it.instructions,
      })),
      refills: p.refills,
      legalDisclaimer: p.status === 'DRAFT' ? 'Draft — Unissued. Not valid for dispensing.' : 'Prescription record. Refer to its current status and verification information.',
    };
  }

  async discontinue(
    id: string,
    dto: DiscontinuePrescriptionDto,
    userId: string,
    roles: string[] = [],
  ): Promise<PrescriptionResponseDto> {
    const existing = await this.repo.findById(id);
    if (!existing) {
      throw new NotFoundException(`Prescription '${id}' not found`);
    }

    const upper = this.normalizeRoles(roles);
    const isDoctor = upper.includes('DOCTOR') || upper.includes('PRACTITIONER') || upper.includes('ADMIN') || upper.includes('SUPER_ADMIN');
    if (!isDoctor) {
      throw new ForbiddenException('Only doctors may discontinue prescriptions');
    }

    await this.verifyDoctorAuthorization(userId, existing.patientProfileId, upper, existing.familyMemberId ?? null);

    if (!['ACTIVE', 'VERIFIED'].includes(existing.status)) {
      throw new BadRequestException('Discontinuation requires an issued prescription');
    }
    const updated = await this.repo.discontinue(id, dto.reason);
    return this.mapDto(updated);
  }

  async addRefill(
    id: string,
    dto: CreateRefillDto,
    userId: string,
    roles: string[] = [],
  ): Promise<PrescriptionResponseDto> {
    const existing = await this.repo.findById(id);
    if (!existing) {
      throw new NotFoundException(`Prescription '${id}' not found`);
    }
    if (existing.status === 'DISCONTINUED') {
      throw new BadRequestException('Cannot refill a discontinued prescription');
    }
    if (String(existing.status || '').toUpperCase() === 'DRAFT') {
      throw new BadRequestException('Cannot refill an unissued draft prescription');
    }

    await this.assertEntityAccess(userId, existing.patientProfileId, roles, existing.familyMemberId ?? null);

    const updated = await this.repo.addRefill(id, dto.notes);
    return this.mapDto(updated);
  }

  async getAllPrescriptions(
    userId: string,
    roles: string[] = [],
    query?: { status?: string; limit?: number; page?: number; familyMemberId?: string },
  ): Promise<PrescriptionResponseDto[]> {
    const upper = this.normalizeRoles(roles);
    if (upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException('Veterinary clinicians cannot access human prescription monitoring');
    }
    const isAuthorized = upper.some((r) =>
      ['DOCTOR', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isAuthorized) {
      throw new ForbiddenException('Access to global prescription monitoring denied');
    }
    const list = await this.repo.findAll(query);
    return list.map((item) => this.mapDto(item));
  }

  async markCollected(
    id: string,
    userId: string,
    roles: string[] = [],
  ): Promise<PrescriptionResponseDto> {
    const upper = this.normalizeRoles(roles);
    const isAuthorized = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isAuthorized) {
      throw new ForbiddenException('Only healthcare staff or administrators can mark prescriptions as collected');
    }

    const existing = await this.repo.findById(id);
    if (!existing) {
      if (typeof this.repo.findLegacyMedicalReportById === 'function') {
        const legacy = await this.repo.findLegacyMedicalReportById(id);
        if (legacy) {
          await this.verifyDoctorAuthorization(userId, legacy.patientProfileId, upper, null);
          if (!['ACTIVE', 'VERIFIED'].includes(legacy.status)) {
            throw new BadRequestException('Collection requires an issued prescription');
          }
          const now = new Date().toISOString();
          const trailer = JSON.stringify({ enabled: false, hours: 2, collected: true, collectedAt: now });
          const base = (legacy.notes || '').split('[PICKUP_REMINDER]:')[0].trim();
          const newNotes = base ? `${base}\n[PICKUP_REMINDER]:${trailer}` : `[PICKUP_REMINDER]:${trailer}`;
          const updatedLegacy = await this.repo.updateLegacyMedicalReportNotes(id, newNotes);
          return this.mapLegacyMedicalReportPrescription(updatedLegacy);
        }
      }
      throw new NotFoundException(`Prescription '${id}' not found`);
    }

    await this.verifyDoctorAuthorization(userId, existing.patientProfileId, upper, existing.familyMemberId ?? null);

    if (!['ACTIVE', 'VERIFIED'].includes(existing.status)) {
      throw new BadRequestException('Collection requires an issued prescription');
    }

    const now = new Date().toISOString();
    let updatedNotes = existing.notes || '';

    if (this.reminderService) {
      try {
        await this.reminderService.markCollected(id, new Date(), userId);
      } catch {}
      const parsed = this.reminderService.parseNotesTrailer(existing.notes);
      const hours = parsed?.hours || 2;
      updatedNotes = this.reminderService.syncPrescriptionNotesTrailer(
        existing.notes,
        false,
        hours,
        true,
        now,
      );
    } else {
      if (updatedNotes.includes('[PICKUP_REMINDER]:')) {
        const parts = updatedNotes.split('[PICKUP_REMINDER]:');
        let reminderObj: any = { enabled: false, hours: 2, collected: true, collectedAt: now };
        try {
          const parsed = JSON.parse(parts[1].trim());
          reminderObj = { ...parsed, enabled: false, collected: true, collectedAt: now };
        } catch {}
        updatedNotes = `${parts[0].trim()}\n[PICKUP_REMINDER]:${JSON.stringify(reminderObj)}`;
      } else {
        updatedNotes = `${updatedNotes.trim()}\n[PICKUP_REMINDER]:${JSON.stringify({
          enabled: false,
          hours: 2,
          collected: true,
          collectedAt: now,
        })}`.trim();
      }
    }

    const updated = await this.repo.markCollected(id, updatedNotes);
    if (!updated) {
      throw new NotFoundException(`Failed to mark prescription '${id}' as collected`);
    }
    return this.mapDto(updated);
  }

  async updateReminderSettings(
    id: string,
    enabled?: boolean,
    hours?: number,
    userId?: string,
    roles: string[] = [],
  ): Promise<PrescriptionResponseDto> {
    const upper = this.normalizeRoles(roles);
    const isAuthorized = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isAuthorized) {
      throw new ForbiddenException('Only clinicians and authorized staff may update reminder settings');
    }

    const existing = await this.repo.findById(id);
    if (!existing) {
      throw new NotFoundException(`Prescription '${id}' not found`);
    }

    if (userId) {
      await this.verifyDoctorAuthorization(userId, existing.patientProfileId, upper, existing.familyMemberId ?? null);
    }

    if (!['ACTIVE', 'VERIFIED'].includes(existing.status)) {
      throw new BadRequestException('Reminders require an issued prescription');
    }

    if (this.reminderService) {
      await this.reminderService.updateReminderSettings(id, enabled, hours);
    }

    const reloaded = await this.repo.findById(id);
    return this.mapDto(reloaded || existing);
  }

  private buildScreeningRejectionMessage(screening: CheckDrugInteractionResponseDto): string {
    const reasons: string[] = [];

    for (const allergy of screening.allergyAlerts || []) {
      reasons.push(
        `Allergy contraindication: ${allergy.drugName} conflicts with documented allergy "${allergy.allergyMatched}"${allergy.reaction ? ` (${allergy.reaction})` : ''}`,
      );
    }

    for (const interaction of screening.interactions || []) {
      if (interaction.severity === 'MAJOR') {
        reasons.push(
          `Major drug interaction: ${interaction.drugA} + ${interaction.drugB} (${interaction.clinicalDescription})`,
        );
      }
    }

    for (const dup of screening.duplicateTherapyAlerts || []) {
      reasons.push(`Duplicate therapy alert: ${dup.drugA} and ${dup.drugB} (${dup.therapeuticClass})`);
    }

    const missingLabels: Record<string, string> = {
      ALLERGY_DATA_UNAVAILABLE: 'patient allergy records are currently unavailable',
      ALLERGY_HISTORY_NOT_DOCUMENTED: 'patient allergy history is not documented',
      MEDICATION_DATA_UNAVAILABLE: 'patient current medication history is currently unavailable',
      MEDICATION_HISTORY_NOT_DOCUMENTED: 'patient current medication history is not documented',
      MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED: 'patient has prior prescriptions with unverified subject ownership or content',
    };

    for (const code of screening.missingData || []) {
      reasons.push(missingLabels[code] || code);
    }

    if (reasons.length === 0) {
      return 'Cannot issue active prescription due to an unresolved clinical safety finding.';
    }

    return `Cannot issue active prescription: ${reasons.join('; ')}. You may save as a draft until resolved.`;
  }

  async checkInteractions(userId: string, dto: CheckDrugInteractionRequestDto, roles: string[] = []): Promise<CheckDrugInteractionResponseDto> {
    const upper = this.normalizeRoles(roles);
    if (!userId || !upper.some(r => ['DOCTOR', 'PRACTITIONER', 'ADMIN', 'SUPER_ADMIN'].includes(r)) ||
        (upper.includes('VETERINARIAN') && !upper.includes('DOCTOR_VET') && !upper.includes('ADMIN') && !upper.includes('SUPER_ADMIN'))) {
      throw new ForbiddenException('Clinician authorization is required for prescription screening');
    }
    // Fail closed if the subject/authorization services are unavailable.
    if (!this.scopeService || !this.doctorAccessService) throw new ForbiddenException('Clinical authorization unavailable');
    const target = dto.patientProfileId || dto.bookingAccountId || await this.scopeService.resolvePrescriptionBookingProfile(dto.appointmentId, dto.encounterId);
    const patient = await this.repo.findPatientProfile(target);
    if (!patient) throw new NotFoundException('Patient profile not found');
    const { resolvedSubject, verifiedSubjectId } = await this.resolvePrescriptionOwnership(patient, dto, userId);
    // A grant to one medical record cannot authorize whole-subject medication/allergy retrieval.
    await this.verifyDoctorAuthorization(userId, patient.id, upper, resolvedSubject.familyMemberId, true);
    const data = await this.repo.getSubjectScreeningData(patient.id, resolvedSubject.familyMemberId);

    const assessedAllergies = (dto.assessedAllergies || []).map((a) => a.trim()).filter(Boolean);
    const effectiveAllergies = dto.allergyStatus === 'ASSESSED_PRESENT'
      ? [...new Set([...(data.allergies || []), ...assessedAllergies])]
      : (data.allergies || []);

    const assessedMeds = (dto.assessedCurrentMedications || []).map((m) => m.trim()).filter(Boolean);
    const effectiveMeds = dto.medicationHistoryStatus === 'ASSESSED_PRESENT'
      ? [...new Set([...(data.currentMedicationNames || []), ...assessedMeds])]
      : (data.currentMedicationNames || []);

    const result = this.interactionService.checkInteractions(dto, effectiveAllergies, effectiveMeds);

    const allergyResolvedInConsultation =
      dto.allergyStatus === 'ASSESSED_NONE' ||
      dto.allergyStatus === 'ASSESSED_PRESENT' ||
      dto.allergyStatus === 'UNKNOWN';
    const medResolvedInConsultation =
      dto.medicationHistoryStatus === 'ASSESSED_NONE' ||
      dto.medicationHistoryStatus === 'ASSESSED_PRESENT' ||
      dto.medicationHistoryStatus === 'UNKNOWN';

    const rawMissing: string[] = [...(data.missingData || [])];
    const filteredMissing = rawMissing.filter((code) => {
      if (code === 'ALLERGY_HISTORY_NOT_DOCUMENTED' && allergyResolvedInConsultation) return false;
      if (code === 'MEDICATION_HISTORY_NOT_DOCUMENTED' && (medResolvedInConsultation || !(data as any).hasHistoricalMedications)) return false;
      return true;
    });

    const allergyHistoryState = rawMissing.includes('ALLERGY_DATA_UNAVAILABLE')
      ? 'UNAVAILABLE'
      : effectiveAllergies.length > 0
        ? 'ASSESSED_PRESENT'
        : dto.allergyStatus === 'UNKNOWN'
          ? 'UNKNOWN'
          : (dto.allergyStatus === 'ASSESSED_NONE' || (data as any).allergyNegativeConfirmed)
            ? 'ASSESSED_NEGATIVE'
            : rawMissing.includes('ALLERGY_HISTORY_NOT_DOCUMENTED')
              ? 'NO_HISTORICAL_RECORDS'
              : 'ASSESSED_NEGATIVE';

    const medicationHistoryState = rawMissing.includes('MEDICATION_DATA_UNAVAILABLE')
      ? 'UNAVAILABLE'
      : effectiveMeds.length > 0
        ? 'ASSESSED_PRESENT'
        : dto.medicationHistoryStatus === 'UNKNOWN'
          ? 'UNKNOWN'
          : dto.medicationHistoryStatus === 'ASSESSED_NONE'
            ? 'ASSESSED_NEGATIVE'
            : (data as any).hasHistoricalMedications
              ? 'ASSESSED_PRESENT'
              : 'NO_HISTORICAL_RECORDS';

    const blockingMissing = filteredMissing.filter(
      (code) => code !== 'MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED',
    );
    const incomplete = filteredMissing.length > 0;
    const issuable = blockingMissing.length === 0 && result.severity !== 'MAJOR';

    return {
      ...result,
      severity: incomplete && !result.hasConflict ? 'UNKNOWN' : result.severity,
      screeningStatus: incomplete ? 'INCOMPLETE' : 'COMPLETE',
      missingData: filteredMissing,
      allergyHistoryState,
      medicationHistoryState,
      issuable,
      patientProfileId: patient.id, recipientType: resolvedSubject.recipientType,
      familyMemberId: resolvedSubject.familyMemberId, clinicalSubjectId: verifiedSubjectId,
    };
  }

  async retireSyntheticTestPrescription(
    userId: string,
    id: string,
    reason: string,
    roles: string[] = [],
    ipAddress?: string,
  ) {
    if (process.env.NODE_ENV === 'production') {
      throw new ForbiddenException('Synthetic test-data retirement is disabled in production runtime');
    }
    if (
      process.env.NODE_ENV !== 'test' &&
      !process.env.DATABASE_URL?.includes('careid_integration_db')
    ) {
      throw new ForbiddenException('Synthetic test-data retirement is restricted to local integration');
    }
    const upper = this.normalizeRoles(roles);
    if (!userId || !upper.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r))) {
      throw new ForbiddenException('Admin authorization is required for synthetic test-data retirement');
    }
    const trimmedReason = String(reason || '').trim();
    if (trimmedReason.length < 10) {
      throw new BadRequestException('A documented retirement reason (at least 10 characters) is required');
    }

    const candidate = await this.repo.findSyntheticRetirementCandidate(id);
    if (!candidate) {
      throw new NotFoundException(`Prescription '${id}' not found`);
    }
    if (!['ACTIVE', 'VERIFIED'].includes(candidate.status)) {
      throw new ConflictException(`Prescription '${id}' is already in non-active status '${candidate.status}'`);
    }
    if (candidate.appointmentId !== null || candidate.encounterId !== null) {
      throw new ForbiddenException('Cannot retire a prescription that has an associated clinical appointment or encounter');
    }
    if ((candidate._count?.refills ?? 0) > 0) {
      throw new ForbiddenException('Cannot retire a prescription with downstream refill records');
    }

    const labelText = `${candidate.title || ''} ${candidate.diagnosis || ''}`;
    const hasSyntheticLabel = /(phasec web self|synthetic)/i.test(labelText);
    const hasSyntheticPatient =
      /synthetic/i.test(candidate.patientProfile?.firstName || '') ||
      String(candidate.patientProfile?.user?.phone || '').startsWith('+1650555');

    if (!hasSyntheticLabel || !hasSyntheticPatient) {
      throw new ForbiddenException('Target prescription does not meet strict disposable synthetic test-data criteria');
    }

    const retired = await this.repo.retireSyntheticTestPrescription(
      id,
      userId,
      trimmedReason,
      ipAddress,
    );
    if (!retired) {
      throw new NotFoundException(`Prescription '${id}' not found`);
    }
    return retired;
  }
}
