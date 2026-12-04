import { Injectable, NotFoundException, ForbiddenException, BadRequestException, Optional } from '@nestjs/common';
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

    if (p.reminderSchedule) {
      const rs = p.reminderSchedule;
      collected = Boolean(rs.collectedAt || rs.status === 'CANCELLED' || rs.status === 'COMPLETED');
      collectedAt = rs.collectedAt
        ? (rs.collectedAt instanceof Date ? rs.collectedAt.toISOString() : new Date(rs.collectedAt).toISOString())
        : undefined;
      pickupReminderEnabled = Boolean(rs.enabled) && !collected && rs.status === 'ACTIVE';
      pickupReminderHours = rs.intervalHours || 4;
    } else if (p.notes && typeof p.notes === 'string' && p.notes.includes('[PICKUP_REMINDER]:')) {
      try {
        const marker = p.notes.split('[PICKUP_REMINDER]:')[1];
        const parsed = JSON.parse(marker.split(/\n\[/)[0].trim());
        collected = !!parsed.collected;
        collectedAt = parsed.collectedAt || undefined;
        pickupReminderEnabled = !!parsed.enabled && !collected;
        pickupReminderHours = parsed.hours || 2;
      } catch {
        pickupReminderEnabled = true;
        pickupReminderHours = 2;
        collected = false;
      }
    }

    const cleanNotes = p.notes && typeof p.notes === 'string'
      ? p.notes.split(/\[PICKUP_REMINDER\]:|\[JSON_MEDICATIONS\]:/)[0].trim() || undefined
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

    const isVerified = p.isVerified !== undefined && p.isVerified !== null ? Boolean(p.isVerified) : true;
    const sourceType: 'Prescribed by Doctor' | 'Uploaded by Patient' =
      p.sourceType === 'Uploaded by Patient' ? 'Uploaded by Patient' : 'Prescribed by Doctor';
    const ownershipStatus: 'SCOPED' | 'UNSCOPED_LEGACY' | 'SELF_VERIFIED' = familyMemberId
      ? 'SCOPED'
      : 'SELF_VERIFIED';

    return {
      id: p.id,
      patientProfileId: p.patientProfileId,
      doctorId: p.doctorId,
      doctorName,
      title: p.title || (p.diagnosisCode ? `Prescription (${p.diagnosisCode})` : 'Clinical Prescription'),
      diagnosis: p.diagnosis || undefined,
      diagnosisCode: p.diagnosisCode || undefined,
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
      isAmbiguousOwnership: false,
      ownershipStatus,
      status: p.status,
      discontinueReason: p.discontinueReason || undefined,
      notes: cleanNotes,
      pickupReminderEnabled,
      pickupReminderHours,
      collected,
      collectedAt,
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
  ): Promise<void> {
    const upper = this.normalizeRoles(roles);
    if (upper.includes('ADMIN') || upper.includes('SUPER_ADMIN')) {
      return;
    }

    if (this.doctorAccessService) {
      await this.doctorAccessService.verifyAccess(userId, patientProfileId, upper, {
        includeAppointment: true,
        familyMemberId,
      } as any);
    }

    if (this.scopeService) {
      await this.scopeService.verifySubjectConsentForClinician(userId, patientProfileId, upper, familyMemberId);
    }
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

    const resolvedSubject = await this.resolveSubject(
      patient.id,
      patient,
      dto.recipientType,
      dto.familyMemberId,
      true,
    );

    if (this.scopeService && dto.appointmentId) {
      await this.scopeService.validateAppointmentSubjectConsistency(
        patient.id,
        resolvedSubject.familyMemberId,
        dto.appointmentId,
      );
    }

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
    const reminderEnabled = Boolean(dto.pickupReminderEnabled);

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

    const created = await this.repo.create({
      patientProfileId: patient.id,
      familyMemberId: resolvedSubject.familyMemberId,
      appointmentId: dto.appointmentId || null,
      doctorId,
      title: dto.title,
      diagnosis: dto.diagnosis,
      diagnosisCode: dto.diagnosisCode || dto.diagnosis,
      facilityName: dto.facilityName,
      notes: finalNotes || undefined,
      status: dto.status || 'ACTIVE',
      sourceType: 'Prescribed by Doctor',
      isVerified: true,
      items: normalizedItems,
    });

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
    const canonicalMapped = list.map((item) => this.mapDto(item, patient));

    // Legacy read-only bridge for SELF only: preserve historical medical_reports category=PRESCRIPTION rows without reassigning
    if (
      resolvedSubject.familyMemberId === null &&
      typeof this.repo.findLegacyMedicalReportPrescriptions === 'function'
    ) {
      const legacyReports = await this.repo.findLegacyMedicalReportPrescriptions(patient.id);
      const canonicalIds = new Set(canonicalMapped.map((c) => c.id));
      const legacyMapped = (legacyReports || [])
        .filter((lr: any) => !canonicalIds.has(lr.id))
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
          return this.mapLegacyMedicalReportPrescription(legacy);
        }
      }
      throw new NotFoundException(`Prescription '${id}' not found`);
    }

    await this.assertEntityAccess(userId, p.patientProfileId, roles, p.familyMemberId ?? null);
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
      legalDisclaimer: 'This prescription is digitally verified and legally binding under telemedicine and healthcare governance guidelines.',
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

    if (this.reminderService) {
      await this.reminderService.updateReminderSettings(id, enabled, hours);
    }

    const reloaded = await this.repo.findById(id);
    return this.mapDto(reloaded || existing);
  }

  async checkInteractions(dto: CheckDrugInteractionRequestDto): Promise<CheckDrugInteractionResponseDto> {
    let patientAllergies: string[] = [];
    if (dto.patientProfileId) {
      patientAllergies = await this.repo.getPatientAllergies(dto.patientProfileId);
    }
    return this.interactionService.checkInteractions(dto, patientAllergies);
  }
}
