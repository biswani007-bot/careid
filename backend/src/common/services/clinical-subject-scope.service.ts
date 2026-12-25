import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';

export type ClinicalRecipientType = 'SELF' | 'FAMILY_MEMBER';

export interface ResolvedClinicalSubject {
  recipientType: ClinicalRecipientType;
  familyMemberId: string | null;
  clinicalSubjectName: string;
  clinicalSubjectRelationship: string | null;
  patientProfileId: string;
  familyMember?: any | null;
}

export interface AmbiguousOwnershipInfo {
  isAmbiguousOwnership: boolean;
  ownershipStatus: 'SCOPED' | 'UNSCOPED_LEGACY' | 'SELF_VERIFIED';
}

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

@Injectable()
export class ClinicalSubjectScopeService {
  constructor(@Optional() private readonly db?: DatabaseService) {}

  normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
  }

  private formatPatientName(patient: any): string {
    if (!patient) return 'Self (Account Holder)';
    const full = [patient.firstName, patient.lastName].filter(Boolean).join(' ').trim();
    return full || patient.fullName || patient.user?.email || 'Self (Account Holder)';
  }

  /**
   * Resolves strict SELF (familyMemberId = null) vs FAMILY_MEMBER (familyMemberId = <id>) scope.
   * Rejects foreign, nonexistent, or archived family members with 403/404, and mismatched recipientType/familyMemberId with 400.
   */
  async resolveSubjectScope(
    patientProfileId: string,
    input?: { recipientType?: string | null; familyMemberId?: string | null },
    options?: {
      requireActiveMember?: boolean;
      patient?: any;
    },
  ): Promise<ResolvedClinicalSubject> {
    const rawRecipient = input?.recipientType ? String(input.recipientType).trim().toUpperCase() : undefined;
    const rawFmId =
      input?.familyMemberId !== undefined && input?.familyMemberId !== null
        ? String(input.familyMemberId).trim()
        : undefined;

    if (rawRecipient && rawRecipient !== 'SELF' && rawRecipient !== 'FAMILY_MEMBER') {
      throw new BadRequestException(`Invalid recipientType '${input?.recipientType}'. Must be SELF or FAMILY_MEMBER.`);
    }

    const isSelfSentinel = !rawFmId || rawFmId.toUpperCase() === 'SELF' || rawFmId.toLowerCase() === 'null';

    if (rawRecipient === 'FAMILY_MEMBER' && isSelfSentinel) {
      throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
    }

    if (rawRecipient === 'SELF' && !isSelfSentinel) {
      throw new BadRequestException('familyMemberId must not be provided when recipientType is SELF');
    }

    let patient = options?.patient;
    if (!patient && this.db?.patientProfile?.findUnique) {
      patient = await this.db.patientProfile.findUnique({
        where: { id: patientProfileId },
        select: { id: true, userId: true, firstName: true, lastName: true },
      });
    }

    if (isSelfSentinel) {
      return {
        recipientType: 'SELF',
        familyMemberId: null,
        clinicalSubjectName: this.formatPatientName(patient),
        clinicalSubjectRelationship: null,
        patientProfileId,
        familyMember: null,
      };
    }

    if (!this.db?.familyMember?.findUnique) {
      return {
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: rawFmId!,
        clinicalSubjectName: 'Family Member',
        clinicalSubjectRelationship: null,
        patientProfileId,
        familyMember: null,
      };
    }

    const member = await this.db.familyMember.findUnique({
      where: { id: rawFmId! },
    });

    if (!member) {
      throw new NotFoundException(`Family member '${rawFmId}' not found`);
    }

    if (member.patientProfileId !== patientProfileId) {
      throw new ForbiddenException('Access denied: family member does not belong to this patient profile');
    }

    const requireActive = options?.requireActiveMember !== false;
    if (requireActive && (member.status === 'ARCHIVED' || member.archivedAt !== null)) {
      throw new NotFoundException(`Family member '${rawFmId}' is archived and unavailable for clinical access`);
    }

    return {
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: member.id,
      clinicalSubjectName: member.fullName,
      clinicalSubjectRelationship: member.relationship || null,
      patientProfileId,
      familyMember: member,
    };
  }

  /**
   * Returns the set of active, non-expired ConsentCategory values granted for a family member.
   */
  async getActiveFamilyMemberCategories(familyMemberId: string): Promise<Set<string>> {
    const active = new Set<string>();
    if (!this.db?.consentRecord?.findMany) {
      return active;
    }
    const records = await this.db.consentRecord.findMany({
      where: {
        familyMemberId,
      },
    });
    const now = new Date();
    for (const r of records || []) {
      if (r.isActive === true && (!r.expiresAt || new Date(r.expiresAt) > now)) {
        if (r.category) active.add(String(r.category).toUpperCase());
      }
    }
    return active;
  }

  /**
   * Maps a medical record's category/type to the governing family member ConsentCategory.
   */
  mapRecordCategoryToConsentCategory(
    categoryOrType?: string | null,
  ): 'MEDICAL_RECORDS' | 'DENTAL_RECORDS' | 'VISION_RECORDS' {
    const raw = String(categoryOrType || '').trim().toUpperCase();
    if (raw.includes('DENTAL')) return 'DENTAL_RECORDS';
    if (raw.includes('VISION') || raw.includes('OPTIC') || raw.includes('OPHTHALM')) {
      return 'VISION_RECORDS';
    }
    return 'MEDICAL_RECORDS';
  }

  /**
   * Verifies that an active, non-expired ConsentRecord exists for the given
   * familyMemberId and category (MEDICAL_RECORDS, DENTAL_RECORDS, VISION_RECORDS, EMERGENCY_ACCESS).
   */
  async verifyFamilyMemberCategoryAccess(
    familyMemberId: string,
    category: 'MEDICAL_RECORDS' | 'DENTAL_RECORDS' | 'VISION_RECORDS' | 'EMERGENCY_ACCESS',
  ): Promise<void> {
    if (!this.db?.consentRecord?.findMany) {
      return;
    }
    const records = await this.db.consentRecord.findMany({
      where: {
        familyMemberId,
        category: category as any,
      },
    });
    const now = new Date();
    const hasActive = (records || []).some(
      (r: any) => r.isActive === true && (!r.expiresAt || new Date(r.expiresAt) > now),
    );
    if (!hasActive) {
      throw new ForbiddenException(
        `Access denied: ${category} permission is not granted or has expired for this family member`,
      );
    }
  }

  /**
   * Validates that an appointmentId (when provided) belongs to patientProfileId,
   * is not cancelled/no-show, and matches the resolved clinical subject (SELF vs FAMILY_MEMBER).
   */
  async validateAppointmentSubjectConsistency(
    patientProfileId: string,
    familyMemberId: string | null,
    appointmentId?: string | null,
  ): Promise<any | null> {
    if (!appointmentId) return null;
    const trimmed = String(appointmentId).trim();
    if (!trimmed) return null;

    if (!UUID_REGEX.test(trimmed)) {
      throw new BadRequestException('Invalid appointmentId format');
    }

    if (!this.db?.appointment?.findUnique) {
      return null;
    }

    const appt = await this.db.appointment.findUnique({
      where: { id: trimmed },
      select: {
        id: true,
        patientProfileId: true,
        doctorProfileId: true,
        recipientType: true,
        familyMemberId: true,
        status: true,
        isDeleted: true,
      },
    });

    if (!appt || appt.isDeleted) {
      throw new NotFoundException(`Appointment '${trimmed}' not found`);
    }

    if (appt.patientProfileId !== patientProfileId) {
      throw new ForbiddenException('Access denied: appointment belongs to a different patient profile');
    }

    if (['CANCELLED', 'NO_SHOW'].includes(String(appt.status).toUpperCase())) {
      throw new BadRequestException(`Cannot associate clinical record with ${appt.status} appointment`);
    }

    const apptFmId = appt.familyMemberId || null;
    if (apptFmId !== (familyMemberId || null)) {
      throw new BadRequestException(
        'Appointment clinical subject mismatch: appointment recipient does not match selected clinical subject',
      );
    }

    return appt;
  }

  /** Resolve prescription ownership from persisted context, never a display name or booking ID. */
  async resolvePrescriptionBookingProfile(appointmentId?: string, encounterId?: string): Promise<string> {
    if (!this.db || (!appointmentId && !encounterId)) throw new BadRequestException('Select an appointment or consultation linked to a patient profile');
    if (appointmentId && !UUID_REGEX.test(appointmentId)) throw new BadRequestException('Invalid appointmentId format');
    if (encounterId && !UUID_REGEX.test(encounterId)) throw new BadRequestException('Invalid encounterId format');
    const appointment = appointmentId ? await this.db.appointment.findUnique({ where: { id: appointmentId }, select: { patientProfileId: true, isDeleted: true } }) : null;
    const encounter = encounterId ? await this.db.medicalEncounter.findUnique({ where: { id: encounterId }, select: { medicalRecord: { select: { patientProfileId: true, isDeleted: true } } } }) : null;
    if (appointmentId && (!appointment || appointment.isDeleted)) throw new NotFoundException('Appointment not found');
    if (encounterId && (!encounter || encounter.medicalRecord.isDeleted)) throw new NotFoundException('Encounter not found');
    const target = appointment?.patientProfileId ?? encounter?.medicalRecord.patientProfileId;
    if (!target) throw new BadRequestException('Patient profile not linked to this appointment or consultation');
    if (encounter && encounter.medicalRecord.patientProfileId !== target) throw new ForbiddenException('Appointment and consultation patient profiles do not match');
    // The caller must still validate context and authorization before accessing history.
    return target;
  }

  async resolvePrescriptionContext(patientProfileId: string, appointmentId?: string, encounterId?: string, doctorProfileId?: string): Promise<{ familyMemberId: string | null; appointmentId?: string } | null> {
    if (!appointmentId && !encounterId) return null;
    if (!this.db) throw new BadRequestException('Clinical context cannot be verified');
    let encounterScope: { familyMemberId: string | null; appointmentId?: string } | undefined;
    if (encounterId) {
      if (!UUID_REGEX.test(encounterId)) throw new BadRequestException('Invalid encounterId format');
      const encounter = await this.db.medicalEncounter.findUnique({
        where: { id: encounterId },
        select: { appointmentId: true, doctorProfileId: true, medicalRecord: { select: { patientProfileId: true, familyMemberId: true, isDeleted: true } } },
      });
      if (!encounter || encounter.medicalRecord.isDeleted) throw new NotFoundException('Encounter not found');
      if (doctorProfileId && encounter.doctorProfileId !== doctorProfileId) throw new ForbiddenException('Encounter belongs to a different clinician');
      if (encounter.medicalRecord.patientProfileId !== patientProfileId) throw new ForbiddenException('Encounter belongs to a different patient profile');
      if (appointmentId && encounter.appointmentId !== appointmentId) throw new BadRequestException('Encounter appointment mismatch');
      encounterScope = { familyMemberId: encounter.medicalRecord.familyMemberId, appointmentId: encounter.appointmentId ?? undefined };
    }
    const effectiveAppointmentId = appointmentId || encounterScope?.appointmentId;
    if (!effectiveAppointmentId) return encounterScope ?? null;
    if (!UUID_REGEX.test(effectiveAppointmentId)) throw new BadRequestException('Invalid appointmentId format');
    const appointment = await this.db.appointment.findUnique({
      where: { id: effectiveAppointmentId },
      select: { familyMemberId: true, recipientType: true, patientProfileId: true, isDeleted: true, status: true, petId: true, doctorProfileId: true },
    });
    if (!appointment || appointment.isDeleted) throw new NotFoundException('Appointment not found');
    if (doctorProfileId && appointment.doctorProfileId !== doctorProfileId) throw new ForbiddenException('Appointment belongs to a different clinician');
    if (appointment.petId) throw new BadRequestException('Veterinary appointments cannot be used for human clinical prescriptions');
    if (appointment.patientProfileId !== patientProfileId) throw new ForbiddenException('Appointment belongs to a different patient profile');
    if (['CANCELLED', 'NO_SHOW'].includes(String(appointment.status).toUpperCase())) throw new BadRequestException('Cannot associate prescription with inactive appointment');
    const familyMemberId = appointment.familyMemberId ?? null;
    if (appointment.recipientType !== (familyMemberId ? 'FAMILY_MEMBER' : 'SELF')) throw new BadRequestException('Appointment has ambiguous clinical ownership');
    if (encounterScope && encounterScope.familyMemberId !== familyMemberId) throw new BadRequestException('Encounter clinical subject mismatch');
    return { familyMemberId, appointmentId: effectiveAppointmentId };
  }

  /**
   * Verifies subject-scoped clinician authorization when familyMemberId is provided or when SELF is requested.
   * For FAMILY_MEMBER: checks active appointment for that family member OR active family ConsentRecord + SecurityConsent/ShareGrant/Referral.
   * For SELF: rejects doctors who ONLY have a FAMILY_MEMBER appointment and no SELF appointment or SecurityConsent/Referral/ShareGrant.
   */
  async verifySubjectConsentForClinician(
    callerUserId: string,
    patientProfileId: string,
    roles: string[],
    familyMemberId: string | null,
  ): Promise<void> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.includes('ADMIN') || upperRoles.includes('SUPER_ADMIN')) {
      return;
    }

    const isClinician = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isClinician || !this.db) {
      return;
    }

    const doctor = await this.db.doctorProfile?.findUnique?.({
      where: { userId: callerUserId },
      select: {
        id: true,
        userId: true,
        facilities: { where: { isActive: true }, select: { facilityId: true } },
      },
    });

    const staff = !doctor
      ? await (this.db as any).staffMember?.findFirst?.({
          where: { userId: callerUserId, isDeleted: false },
          select: { primaryFacilityId: true, secondaryFacilityId: true },
        })
      : null;

    const facilityIds = doctor
      ? (doctor.facilities || []).map((f: any) => f.facilityId).filter(Boolean)
      : [staff?.primaryFacilityId, staff?.secondaryFacilityId].filter(Boolean);

    const doctorIdentifiers = doctor ? [doctor.id, doctor.userId].filter(Boolean) : [];
    const now = new Date();

    const patient = await this.db.patientProfile?.findUnique?.({
      where: { id: patientProfileId },
      select: { id: true, userId: true },
    });
    const patientIds = [patientProfileId, patient?.userId].filter(Boolean) as string[];
    const patientFmRows = this.db.familyMember?.findMany
      ? await this.db.familyMember.findMany({
          where: { patientProfileId },
          select: { id: true },
        })
      : [];
    const patientFmIds = (patientFmRows || []).map((m: any) => m.id).filter(Boolean) as string[];

    const accountWideSecurityConsentFilter = {
      AND: [
        {
          NOT: {
            purpose: { startsWith: 'FAMILY_MEMBER_SHARE:' },
          },
        },
        ...(patientFmIds.length > 0
          ? [
              {
                OR: [
                  { evidenceReference: null },
                  { evidenceReference: { notIn: patientFmIds } },
                ],
              },
            ]
          : []),
      ],
    };

    const referralClinicianFilter =
      doctorIdentifiers.length > 0 || facilityIds.length > 0
        ? [
            {
              OR: [
                ...(doctorIdentifiers.length > 0
                  ? [
                      { referringDoctorId: { in: doctorIdentifiers } },
                      { receivingDoctorId: { in: doctorIdentifiers } },
                    ]
                  : []),
                ...(facilityIds.length > 0
                  ? [
                      {
                        receivingFacilityId: { in: facilityIds },
                        OR: [
                          { receivingDoctorId: null },
                          ...(doctorIdentifiers.length > 0
                            ? [{ receivingDoctorId: { in: doctorIdentifiers } }]
                            : []),
                        ],
                      },
                    ]
                  : []),
              ],
            },
          ]
        : [{ id: '__NO_CLINICIAN_MATCH__' }];

    if (familyMemberId !== null) {
      // Must have active subject-specific appointment OR active ConsentRecord + SecurityConsent/Referral/ShareGrant
      const fmAppt = await this.db.appointment?.findFirst?.({
        where: {
          patientProfileId,
          familyMemberId,
          isDeleted: false,
          status: { in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'] },
          OR: [
            ...(doctorIdentifiers.length > 0 ? [{ doctorProfileId: { in: doctorIdentifiers } }] : []),
            ...(facilityIds.length > 0 ? [{ facilityId: { in: facilityIds } }] : []),
          ],
        },
        select: { id: true },
      });
      if (fmAppt) return;

      const activeFmConsent = await this.db.consentRecord?.findFirst?.({
        where: {
          patientProfileId,
          familyMemberId,
          isActive: true,
          revokedAt: null,
          OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
        },
        select: { id: true },
      });

      const activeSecConsent = await this.db.securityConsentRecord?.findFirst?.({
        where: {
          patientId: { in: patientIds },
          isDeleted: false,
          status: 'GRANTED',
          consentType: { in: ['TREATMENT', 'DATA_SHARING'] },
          withdrawnAt: null,
          OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
          AND: [
            {
              OR: [
                ...(doctorIdentifiers.length > 0 ? [{ authorizedDoctorId: { in: doctorIdentifiers } }] : []),
                ...(facilityIds.length > 0 ? [{ authorizedFacilityId: { in: facilityIds } }] : []),
              ],
            },
            {
              OR: [
                { purpose: `FAMILY_MEMBER_SHARE:${familyMemberId}` },
                { evidenceReference: familyMemberId },
                accountWideSecurityConsentFilter,
              ],
            },
          ],
        },
        select: { id: true, purpose: true, evidenceReference: true },
      });

      if (activeFmConsent && activeSecConsent) {
        const purpose = String((activeSecConsent as any).purpose || '');
        const evRef = (activeSecConsent as any).evidenceReference || null;
        const isOtherFmShare =
          (purpose.startsWith('FAMILY_MEMBER_SHARE:') && purpose !== `FAMILY_MEMBER_SHARE:${familyMemberId}`) ||
          (evRef && evRef !== familyMemberId && patientFmIds.includes(evRef));
        if (!isOtherFmShare) return;
      }

      const fmReferral = await (this.db.patientReferral as any)?.findFirst?.({
        where: {
          patientId: { in: patientIds },
          familyMemberId,
          isDeleted: false,
          status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
          OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
          AND: referralClinicianFilter,
        },
        select: { id: true },
      });
      if (fmReferral) return;

      const fmShareGrant = await (this.db.recordShareGrant as any)?.findFirst?.({
        where: {
          isRevoked: false,
          revokedAt: null,
          expiresAt: { gt: now },
          medicalRecord: {
            patientProfileId,
            familyMemberId,
            isDeleted: false,
          },
          OR: [
            ...(doctorIdentifiers.length > 0 ? [{ recipientType: 'DOCTOR', recipientTarget: { in: doctorIdentifiers } }] : []),
            ...(facilityIds.length > 0 ? [{ recipientType: 'FACILITY', recipientTarget: { in: facilityIds } }] : []),
          ],
        },
        select: { id: true },
      });
      if (fmShareGrant) return;

      throw new ForbiddenException(
        'Access denied: You do not have active clinical or consent authorization for this family member',
      );
    }

    // SELF (familyMemberId === null): ensure a doctor with ONLY a FAMILY_MEMBER appointment or FAMILY_MEMBER_SHARE cannot read SELF records
    const selfSecConsent = await this.db.securityConsentRecord?.findFirst?.({
      where: {
        patientId: { in: patientIds },
        isDeleted: false,
        status: 'GRANTED',
        consentType: { in: ['TREATMENT', 'DATA_SHARING'] },
        withdrawnAt: null,
        OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
        AND: [
          {
            OR: [
              ...(doctorIdentifiers.length > 0 ? [{ authorizedDoctorId: { in: doctorIdentifiers } }] : []),
              ...(facilityIds.length > 0 ? [{ authorizedFacilityId: { in: facilityIds } }] : []),
            ],
          },
          accountWideSecurityConsentFilter,
        ],
      },
      select: { id: true, purpose: true, evidenceReference: true },
    });
    if (selfSecConsent) {
      const purpose = String((selfSecConsent as any).purpose || '');
      const evRef = (selfSecConsent as any).evidenceReference || null;
      const isMemberScoped =
        purpose.startsWith('FAMILY_MEMBER_SHARE:') || (evRef && patientFmIds.includes(evRef));
      if (!isMemberScoped) return;
    }

    const selfAppt = await this.db.appointment?.findFirst?.({
      where: {
        patientProfileId,
        familyMemberId: null,
        isDeleted: false,
        status: { in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'] },
        OR: [
          ...(doctorIdentifiers.length > 0 ? [{ doctorProfileId: { in: doctorIdentifiers } }] : []),
          ...(facilityIds.length > 0 ? [{ facilityId: { in: facilityIds } }] : []),
        ],
      },
      select: { id: true },
    });
    if (selfAppt) return;

    const selfReferral = await (this.db.patientReferral as any)?.findFirst?.({
      where: {
        patientId: { in: patientIds },
        familyMemberId: null,
        isDeleted: false,
        status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
        OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
        AND: referralClinicianFilter,
      },
      select: { id: true },
    });
    if (selfReferral) return;

    const selfShareGrant = await (this.db.recordShareGrant as any)?.findFirst?.({
      where: {
        isRevoked: false,
        revokedAt: null,
        expiresAt: { gt: now },
        medicalRecord: {
          patientProfileId,
          familyMemberId: null,
          isDeleted: false,
        },
        OR: [
          ...(doctorIdentifiers.length > 0 ? [{ recipientType: 'DOCTOR', recipientTarget: { in: doctorIdentifiers } }] : []),
          ...(facilityIds.length > 0 ? [{ recipientType: 'FACILITY', recipientTarget: { in: facilityIds } }] : []),
        ],
      },
      select: { id: true },
    });
    if (selfShareGrant) return;

    throw new ForbiddenException(
      'Access denied: Clinician authorization is scoped to a family member and does not cover SELF records',
    );
  }

  /**
   * Determines whether an unscoped (familyMemberId === null) clinical row is an ambiguous legacy record
   * that must be preserved read-only without automatic reassignment.
   */
  computeAmbiguousOwnership(
    row: {
      familyMemberId?: string | null;
      sourceType?: string | null;
      title?: string | null;
      isLegacyMedicalReport?: boolean;
      category?: string | null;
    },
    familyMemberNames: string[] = [],
  ): AmbiguousOwnershipInfo {
    if (row?.familyMemberId) {
      return { isAmbiguousOwnership: false, ownershipStatus: 'SCOPED' };
    }

    if (row?.isLegacyMedicalReport) {
      return { isAmbiguousOwnership: true, ownershipStatus: 'UNSCOPED_LEGACY' };
    }

    const title = String(row?.title || '').toLowerCase();
    const mentionsFamilyDoc =
      title.includes('family supporting document') ||
      familyMemberNames.some((n) => n && n.trim().length > 1 && title.includes(n.trim().toLowerCase()));

    if (mentionsFamilyDoc) {
      return { isAmbiguousOwnership: true, ownershipStatus: 'UNSCOPED_LEGACY' };
    }

    if (!row?.sourceType && familyMemberNames.length > 0) {
      return { isAmbiguousOwnership: true, ownershipStatus: 'UNSCOPED_LEGACY' };
    }

    return { isAmbiguousOwnership: false, ownershipStatus: 'SELF_VERIFIED' };
  }

  async getFamilyMemberNames(patientProfileId: string): Promise<string[]> {
    if (!this.db?.familyMember?.findMany) return [];
    const members = await this.db.familyMember.findMany({
      where: { patientProfileId },
      select: { fullName: true },
    });
    return (members || []).map((m: any) => m.fullName).filter(Boolean);
  }

  /**
   * Read-only diagnostic summary of unscoped (family_member_id IS NULL) legacy clinical records.
   * Never mutates any rows.
   */
  async getLegacyUnscopedSummary(patientProfileId: string) {
    if (!this.db) {
      return {
        patientProfileId,
        autoReassignmentPerformed: false,
        familyMembersCount: 0,
        legacyMedicalReportPrescriptions: { count: 0, items: [] },
        unscopedPrescriptions: { count: 0, items: [] },
        unscopedMedicalRecords: { count: 0, ambiguousCount: 0, items: [] },
        unscopedLaboratoryReports: { count: 0, items: [] },
      };
    }

    const [familyMembers, legacyReportRx, unscopedRx, unscopedMr, unscopedLabs] = await Promise.all([
      this.db.familyMember.findMany({
        where: { patientProfileId },
        select: { id: true, fullName: true, relationship: true, status: true },
      }),
      (this.db.medicalReport as any).findMany({
        where: {
          patientProfileId,
          category: 'PRESCRIPTION',
          isDeleted: false,
          familyMemberId: null,
        },
        orderBy: { createdAt: 'desc' },
        select: { id: true, title: true, doctorName: true, reportDate: true, createdAt: true },
      }),
      this.db.prescription.findMany({
        where: {
          patientProfileId,
          familyMemberId: null,
        },
        orderBy: { createdAt: 'desc' },
        select: { id: true, diagnosisCode: true, sourceType: true, createdAt: true },
      }),
      this.db.medicalRecord.findMany({
        where: {
          patientProfileId,
          familyMemberId: null,
          isDeleted: false,
        },
        orderBy: { createdAt: 'desc' },
        select: { id: true, title: true, sourceType: true, createdAt: true },
      }),
      (this.db.laboratoryReport as any).findMany({
        where: {
          patientProfileId,
          familyMemberId: null,
        },
        orderBy: { createdAt: 'desc' },
        select: { id: true, laboratoryName: true, reportedDate: true, createdAt: true },
      }),
    ]);

    const fmNames = (familyMembers || []).map((m: any) => m.fullName).filter(Boolean);
    const mappedMr = (unscopedMr || []).map((r: any) => {
      const ownership = this.computeAmbiguousOwnership(
        { familyMemberId: null, sourceType: r.sourceType, title: r.title },
        fmNames,
      );
      return {
        id: r.id,
        title: r.title,
        sourceType: r.sourceType || null,
        isAmbiguousOwnership: ownership.isAmbiguousOwnership,
        ownershipStatus: ownership.ownershipStatus,
        createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : r.createdAt,
      };
    });

    return {
      patientProfileId,
      autoReassignmentPerformed: false,
      familyMembersCount: (familyMembers || []).length,
      legacyMedicalReportPrescriptions: {
        count: (legacyReportRx || []).length,
        items: (legacyReportRx || []).map((r: any) => ({
          id: r.id,
          title: r.title,
          doctorName: r.doctorName || null,
          reportDate: r.reportDate ? new Date(r.reportDate).toISOString() : null,
          createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : r.createdAt,
          isAmbiguousOwnership: true,
          ownershipStatus: 'UNSCOPED_LEGACY',
        })),
      },
      unscopedPrescriptions: {
        count: (unscopedRx || []).length,
        items: (unscopedRx || []).map((r: any) => ({
          id: r.id,
          diagnosisCode: r.diagnosisCode || null,
          sourceType: r.sourceType || null,
          isAmbiguousOwnership: !r.sourceType && fmNames.length > 0,
          ownershipStatus: !r.sourceType && fmNames.length > 0 ? 'UNSCOPED_LEGACY' : 'SELF_VERIFIED',
          createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : r.createdAt,
        })),
      },
      unscopedMedicalRecords: {
        count: mappedMr.length,
        ambiguousCount: mappedMr.filter((m: any) => m.isAmbiguousOwnership).length,
        items: mappedMr,
      },
      unscopedLaboratoryReports: {
        count: (unscopedLabs || []).length,
        items: (unscopedLabs || []).map((l: any) => ({
          id: l.id,
          laboratoryName: l.laboratoryName,
          reportedDate: l.reportedDate ? new Date(l.reportedDate).toISOString() : null,
          isAmbiguousOwnership: fmNames.length > 0,
          ownershipStatus: fmNames.length > 0 ? 'UNSCOPED_LEGACY' : 'SELF_VERIFIED',
        })),
      },
    };
  }
}
