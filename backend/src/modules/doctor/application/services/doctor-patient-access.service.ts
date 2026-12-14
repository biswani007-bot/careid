import {
  Injectable,
  Inject,
  NotFoundException,
  ForbiddenException,
} from '@nestjs/common';
import { IDoctorRepository } from '../../domain/repositories/doctor.repository.interface';
import { DatabaseService } from '@database/database.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import { Optional } from '@nestjs/common';

export interface DoctorPatientAccessCheckOptions {
  recordId?: string;
  attachmentId?: string;
  fileName?: string;
  ipAddress?: string;
  requireFullAccess?: boolean;
  includeAppointment?: boolean;
  familyMemberId?: string | null;
}

export interface DoctorPatientAccessResult {
  isAuthorized: boolean;
  authSource: string;
  patient: { id: string; userId?: string };
  doctor?: any;
  scopedRecordId?: string;
  scopedRecordIds?: string[];
}

export interface AuthorizedVaultRecordSummary {
  id: string;
  title: string;
  recordType: string;
  recordedAt: string;
  summary: string | null;
  attachmentCount: number;
}

export interface PreAuthorizedVaultRecordsResult {
  authorized: boolean;
  sharedCount: number;
  records: AuthorizedVaultRecordSummary[];
}

const VET_ROLES = ['VETERINARIAN', 'DOCTOR_VET', 'VET'];

@Injectable()
export class DoctorPatientAccessService {
  constructor(
    @Inject('IDoctorRepository')
    private readonly repository: IDoctorRepository,
    private readonly db: DatabaseService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

  normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
  }

  isVetRole(roles: any[] = []): boolean {
    const upper = this.normalizeRoles(roles);
    return upper.some((r) => VET_ROLES.includes(r));
  }

  isPureVeterinarian(doctor: any): boolean {
    if (!doctor) return false;
    if (doctor.clinicalPracticeType === 'VETERINARY_MEDICINE') return true;
    if (doctor.clinicalPracticeType === 'HUMAN_HEALTHCARE') return false;

    const terms: string[] = [
      doctor.primarySpecialization,
      doctor.department,
      ...(doctor.secondarySpecializations || []),
      ...(doctor.subSpecializations || []),
    ]
      .filter(Boolean)
      .map((s: string) => String(s).toUpperCase());

    const hasVet = terms.some(
      (t: string) =>
        t.includes('VET') ||
        t.includes('VETERINAR') ||
        t.includes('ANIMAL') ||
        t.includes('ZOOLOGICAL'),
    );
    if (!hasVet) return false;

    const humanTerms = [
      'CARDIOLOGY',
      'GENERAL MEDICINE',
      'INTERNAL MEDICINE',
      'PEDIATRICS',
      'SURGERY',
      'DERMATOLOGY',
      'NEUROLOGY',
      'ORTHOPEDICS',
      'ONCOLOGY',
    ];
    const hasHuman = terms.some((t: string) => humanTerms.some((h) => t.includes(h)));
    return hasVet && !hasHuman;
  }

  private async logDenied(
    userId: string,
    resourceId: string,
    details: string,
    ipAddress?: string,
  ): Promise<void> {
    try {
      await this.repository.createSecurityAuditLog({
        userId,
        action: 'CLINICAL_ACCESS_DENIED',
        resource: 'PATIENT_MEDICAL_RECORDS',
        resourceId,
        result: 'DENIED',
        details,
        ipAddress,
      });
    } catch {
      // Never mask authorization errors if audit logging fails
    }
  }

  private async checkReferralAttachmentAccess(
    doctorId: string,
    doctorUserId: string,
    activeFacilityIds: string[],
    patientIds: string[],
    attachmentId: string,
  ): Promise<boolean> {
    if (!(this.db as any)?.referralAttachment?.findFirst) {
      return false;
    }
    const doctorIdentifiers = [doctorId, doctorUserId].filter(Boolean);
    const link = await (this.db as any).referralAttachment.findFirst({
      where: {
        attachmentId,
        referral: {
          patientId: { in: patientIds },
          isDeleted: false,
          status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
          OR: [{ expiresAt: null }, { expiresAt: { gte: new Date() } }],
          AND: [
            {
              OR: [
                { referringDoctorId: { in: doctorIdentifiers } },
                { receivingDoctorId: { in: doctorIdentifiers } },
                ...(activeFacilityIds.length > 0
                  ? [
                      {
                        receivingFacilityId: { in: activeFacilityIds },
                        OR: [
                          { receivingDoctorId: null },
                          { receivingDoctorId: { in: doctorIdentifiers } },
                        ],
                      },
                    ]
                  : []),
              ],
            },
          ],
        },
      },
    });
    return Boolean(link);
  }

  private async verifyStaffFacilityAccess(
    callerUserId: string,
    patient: { id: string; userId?: string },
    opts: DoctorPatientAccessCheckOptions,
  ): Promise<DoctorPatientAccessResult> {
    const facilityIds = await this.repository.getUserFacilityIds(callerUserId);
    if (!facilityIds || facilityIds.length === 0) {
      await this.logDenied(
        callerUserId,
        patient.id,
        `Staff/FacilityAdmin ${callerUserId} has no active facility affiliations`,
        opts.ipAddress,
      );
      throw new ForbiddenException(
        'Active healthcare facility affiliation is required to access patient records',
      );
    }

    const patientIds = [patient.id, patient.userId].filter(Boolean) as string[];
    const now = new Date();
    const targetFmId = opts.familyMemberId !== undefined ? (opts.familyMemberId || null) : undefined;
    const patientFmRows = (this.db as any)?.familyMember?.findMany
      ? await (this.db as any).familyMember.findMany({
          where: { patientProfileId: patient.id },
          select: { id: true },
        })
      : [];
    const patientFmIds = (patientFmRows || []).map((m: any) => m.id).filter(Boolean) as string[];

    const accountWideConsentFilter = {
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

    const consentScopeFilter =
      typeof targetFmId === 'string' && targetFmId.length > 0
        ? {
            OR: [
              { purpose: `FAMILY_MEMBER_SHARE:${targetFmId}` },
              { evidenceReference: targetFmId },
              accountWideConsentFilter,
            ],
          }
        : accountWideConsentFilter;

    if ((this.db as any)?.securityConsentRecord?.findFirst) {
      const consent = await (this.db as any).securityConsentRecord.findFirst({
        where: {
          patientId: { in: patientIds },
          isDeleted: false,
          status: 'GRANTED',
          consentType: { in: ['TREATMENT', 'DATA_SHARING'] },
          withdrawnAt: null,
          authorizedFacilityId: { in: facilityIds },
          OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
          AND: [consentScopeFilter],
        },
      });
      if (consent) {
        const purpose = String((consent as any).purpose || '');
        const evRef = (consent as any).evidenceReference || null;
        const isWrongMemberScope =
          typeof targetFmId === 'string' && targetFmId.length > 0
            ? (purpose.startsWith('FAMILY_MEMBER_SHARE:') && purpose !== `FAMILY_MEMBER_SHARE:${targetFmId}`) ||
              (evRef && evRef !== targetFmId && patientFmIds.includes(evRef))
            : purpose.startsWith('FAMILY_MEMBER_SHARE:') || (evRef && patientFmIds.includes(evRef));
        if (!isWrongMemberScope) {
          return { isAuthorized: true, authSource: 'FACILITY_CONSENT', patient };
        }
      }
    }

    if ((this.db as any)?.patientReferral?.findFirst) {
      const referral = await (this.db as any).patientReferral.findFirst({
        where: {
          patientId: { in: patientIds },
          isDeleted: false,
          ...(targetFmId !== undefined ? { familyMemberId: targetFmId } : {}),
          status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
          receivingFacilityId: { in: facilityIds },
          OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
        },
      });
      if (referral) {
        if (referral.accessScope === 'ALL_RECORDS') {
          return { isAuthorized: true, authSource: 'FACILITY_REFERRAL', patient };
        }
        if (referral.medicalRecordId) {
          if (opts.requireFullAccess) {
            throw new ForbiddenException(
              'Access denied: Referral scope is restricted to the referred medical record',
            );
          }
          if (opts.recordId && opts.recordId !== referral.medicalRecordId) {
            throw new ForbiddenException(
              'Access denied: Medical record is outside the referral scope',
            );
          }
          return {
            isAuthorized: true,
            authSource: 'FACILITY_REFERRAL',
            patient,
            scopedRecordId: referral.medicalRecordId,
          };
        }
      }
    }

    if ((this.db as any)?.recordShareGrant?.findMany) {
      const shareGrants = await (this.db as any).recordShareGrant.findMany({
        where: {
          isRevoked: false,
          revokedAt: null,
          expiresAt: { gt: now },
          recipientType: 'FACILITY',
          recipientTarget: { in: facilityIds },
          medicalRecord: {
            patientProfileId: { in: patientIds },
            isDeleted: false,
            status: { not: 'ARCHIVED' },
            ...(targetFmId !== undefined ? { familyMemberId: targetFmId } : {}),
          },
        },
        select: { medicalRecordId: true },
      });
      const scopedRecordIds = Array.from(
        new Set((shareGrants || []).map((g: any) => g.medicalRecordId).filter(Boolean)),
      ) as string[];
      if (scopedRecordIds.length > 0) {
        if (opts.requireFullAccess) {
          throw new ForbiddenException(
            'Access denied: Share grant scope is restricted to specific medical records',
          );
        }
        if (opts.recordId && !scopedRecordIds.includes(opts.recordId)) {
          throw new ForbiddenException(
            'Access denied: Medical record is outside the share grant scope',
          );
        }
        return {
          isAuthorized: true,
          authSource: 'FACILITY_SHARE_GRANT',
          patient,
          scopedRecordId: scopedRecordIds.length === 1 ? scopedRecordIds[0] : undefined,
          scopedRecordIds,
        };
      }
    }

    if (opts.includeAppointment && (this.db as any)?.appointment?.findFirst) {
      const appt = await (this.db as any).appointment.findFirst({
        where: {
          patientProfileId: { in: patientIds },
          facilityId: { in: facilityIds },
          isDeleted: false,
          ...(targetFmId !== undefined ? { familyMemberId: targetFmId } : {}),
          status: {
            in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'],
          },
        },
      });
      if (appt) {
        return { isAuthorized: true, authSource: 'FACILITY_APPOINTMENT', patient };
      }
    }

    await this.logDenied(
      callerUserId,
      patient.id,
      `Staff/FacilityAdmin ${callerUserId} denied access to patient ${patient.id}`,
      opts.ipAddress,
    );
    throw new ForbiddenException(
      "Access denied: You do not have valid clinical authorization to access this patient's records",
    );
  }

  async verifyAccess(
    callerUserId: string,
    patientProfileId: string,
    roles: any[] = [],
    opts: DoctorPatientAccessCheckOptions = {},
  ): Promise<DoctorPatientAccessResult> {
    const upperRoles = this.normalizeRoles(roles);

    if (upperRoles.includes('ADMIN') || upperRoles.includes('SUPER_ADMIN')) {
      const patient = await this.repository.findPatientProfileById(patientProfileId);
      if (!patient) {
        throw new NotFoundException(`Patient not found for identifier: ${patientProfileId}`);
      }
      return {
        isAuthorized: true,
        authSource: 'ADMIN',
        patient,
      };
    }

    if (this.isVetRole(upperRoles)) {
      await this.logDenied(
        callerUserId,
        patientProfileId,
        `Veterinarian role user ${callerUserId} attempted to access human patient clinical records`,
        opts.ipAddress,
      );
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const isStaffOnly =
      upperRoles.some((r) => ['STAFF', 'FACILITY_ADMIN'].includes(r)) &&
      !upperRoles.some((r) => ['DOCTOR', 'PRACTITIONER'].includes(r));

    if (isStaffOnly) {
      const patient = await this.repository.findPatientProfileById(patientProfileId);
      if (!patient) {
        throw new NotFoundException(`Patient not found for identifier: ${patientProfileId}`);
      }
      return this.verifyStaffFacilityAccess(callerUserId, patient, opts);
    }

    const doctor = await this.repository.findProfileByUserId(callerUserId);
    if (!doctor) {
      await this.logDenied(
        callerUserId,
        patientProfileId,
        'User with DOCTOR role has no DoctorProfile record',
        opts.ipAddress,
      );
      throw new NotFoundException('Doctor profile not found');
    }

    if (this.isPureVeterinarian(doctor)) {
      await this.logDenied(
        callerUserId,
        patientProfileId,
        `Veterinarian doctor ${doctor.id} attempted to access human patient clinical records`,
        opts.ipAddress,
      );
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    if (doctor.verificationStatus === 'SUSPENDED') {
      await this.logDenied(
        callerUserId,
        patientProfileId,
        `Suspended doctor ${doctor.id} attempted to access patient ${patientProfileId}`,
        opts.ipAddress,
      );
      throw new ForbiddenException('Doctor registration is currently suspended');
    }

    if (doctor.verificationStatus === 'REJECTED') {
      await this.logDenied(
        callerUserId,
        patientProfileId,
        `Rejected doctor ${doctor.id} attempted to access patient ${patientProfileId}`,
        opts.ipAddress,
      );
      throw new ForbiddenException('Doctor registration was rejected');
    }

    const activeFacilityIds = await this.repository.getDoctorActiveFacilityIds(doctor.id);
    if (!activeFacilityIds || activeFacilityIds.length === 0) {
      await this.logDenied(
        callerUserId,
        patientProfileId,
        `Doctor ${doctor.id} has no active facility affiliations`,
        opts.ipAddress,
      );
      throw new ForbiddenException(
        'Active healthcare facility affiliation is required to access patient records',
      );
    }

    const patient = await this.repository.findPatientProfileById(patientProfileId);
    if (!patient) {
      await this.logDenied(
        callerUserId,
        patientProfileId,
        `Target patient not found for identifier: ${patientProfileId}`,
        opts.ipAddress,
      );
      throw new NotFoundException(`Patient not found for identifier: ${patientProfileId}`);
    }

    const patientIds = [patient.id, patient.userId].filter(Boolean) as string[];
    const authResult = await this.repository.verifyDoctorPatientAccess(
      doctor.id,
      doctor.userId,
      patient.id,
      activeFacilityIds,
      {
        includeAppointment: opts.includeAppointment,
        recordId: opts.recordId,
        familyMemberId: opts.familyMemberId,
      } as any,
    );

    if (!authResult.isAuthorized) {
      // Check if an explicit ReferralAttachment grants access to the requested attachment
      if (opts.attachmentId || opts.fileName) {
        const attachment = await this.findAttachment(opts);
        if (
          attachment &&
          patientIds.includes(attachment.patientProfileId) &&
          (await this.checkReferralAttachmentAccess(
            doctor.id,
            doctor.userId,
            activeFacilityIds,
            patientIds,
            attachment.id,
          ))
        ) {
          return {
            isAuthorized: true,
            authSource: 'REFERRAL',
            patient,
            doctor,
          };
        }
      }

      await this.logDenied(
        callerUserId,
        patient.id,
        `Doctor ${doctor.fullName} (${doctor.id}) denied access to patient ${patient.id}: ${authResult.reason}`,
        opts.ipAddress,
      );
      throw new ForbiddenException(
        "Access denied: You do not have valid clinical authorization to access this patient's records",
      );
    }

    const allowedIds =
      authResult.scopedRecordIds && authResult.scopedRecordIds.length > 0
        ? authResult.scopedRecordIds
        : authResult.scopeRecordId
          ? [authResult.scopeRecordId]
          : undefined;

    if ((authResult.authSource === 'REFERRAL' || authResult.authSource === 'SHARE_GRANT') && allowedIds) {
      if (opts.requireFullAccess) {
        throw new ForbiddenException(
          authResult.authSource === 'SHARE_GRANT'
            ? 'Access denied: Share grant scope is restricted to specific medical records'
            : 'Access denied: Referral scope is restricted to the referred medical record',
        );
      }
      if (opts.recordId && !allowedIds.includes(opts.recordId)) {
        throw new ForbiddenException(
          authResult.authSource === 'SHARE_GRANT'
            ? 'Access denied: Medical record is outside the share grant scope'
            : 'Access denied: Medical record is outside the referral scope',
        );
      }
      if (opts.attachmentId || opts.fileName) {
        const attachment = await this.findAttachment(opts);
        if (!attachment) {
          throw new ForbiddenException(
            'Access denied: Attachment is outside the authorized scope',
          );
        }
        const matchesRecord = attachment.medicalRecordId
          ? allowedIds.includes(attachment.medicalRecordId)
          : false;
        const matchesReferralAttachment = matchesRecord
          ? true
          : authResult.authSource === 'REFERRAL'
            ? await this.checkReferralAttachmentAccess(
                doctor.id,
                doctor.userId,
                activeFacilityIds,
                patientIds,
                attachment.id,
              )
            : false;
        if (!matchesReferralAttachment) {
          throw new ForbiddenException(
            'Access denied: Attachment is outside the authorized scope',
          );
        }
      }
    }

    if (opts.familyMemberId !== undefined && this.scopeService) {
      await this.scopeService.resolveSubjectScope(
        patient.id,
        {
          recipientType: opts.familyMemberId ? 'FAMILY_MEMBER' : 'SELF',
          familyMemberId: opts.familyMemberId,
        },
        { requireActiveMember: true, patient },
      );
      await this.scopeService.verifySubjectConsentForClinician(
        callerUserId,
        patient.id,
        upperRoles,
        opts.familyMemberId ?? null,
      );
    }

    return {
      isAuthorized: true,
      authSource: authResult.authSource || 'AUTHORIZED',
      patient,
      doctor,
      scopedRecordId: authResult.scopeRecordId,
      scopedRecordIds: authResult.scopedRecordIds,
    };
  }

  async verifyClinicalRelationship(
    callerUserId: string,
    patientProfileId: string,
    roles: any[] = [],
    opts: DoctorPatientAccessCheckOptions = {},
  ): Promise<DoctorPatientAccessResult> {
    return this.verifyAccess(callerUserId, patientProfileId, roles, {
      ...opts,
      includeAppointment: true,
    });
  }

  async getAuthorizedVaultRecordsForAppointment(
    callerUserId: string,
    patientProfileId: string,
    roles: any[] = [],
    opts?: { appointmentStatus?: string; familyMemberId?: string | null },
  ): Promise<PreAuthorizedVaultRecordsResult> {
    const empty: PreAuthorizedVaultRecordsResult = {
      authorized: false,
      sharedCount: 0,
      records: [],
    };
    const apptStatus = String(opts?.appointmentStatus || '').toUpperCase();
    if (apptStatus === 'CANCELLED' || apptStatus === 'NO_SHOW') {
      return empty;
    }

    const targetFmId = opts?.familyMemberId ?? null;

    let access: DoctorPatientAccessResult;
    try {
      access = await this.verifyAccess(callerUserId, patientProfileId, roles, {
        includeAppointment: false,
        familyMemberId: targetFmId,
      });
    } catch {
      return empty;
    }

    if (!access.isAuthorized) {
      return empty;
    }

    if (!(this.db as any)?.medicalRecord?.findMany) {
      return { authorized: true, sharedCount: 0, records: [] };
    }

    const patientIds = [access.patient.id, access.patient.userId].filter(Boolean) as string[];
    const allowedIds =
      access.scopedRecordIds && access.scopedRecordIds.length > 0
        ? access.scopedRecordIds
        : access.scopedRecordId
          ? [access.scopedRecordId]
          : undefined;

    const where: any = {
      patientProfileId: { in: patientIds },
      familyMemberId: targetFmId,
      petId: null,
      isDeleted: false,
      status: { not: 'ARCHIVED' },
      ...(allowedIds ? { id: { in: allowedIds } } : {}),
      encounters: {
        none: {
          encounterType: {
            in: ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'],
          },
        },
      },
    };

    const records = await (this.db as any).medicalRecord.findMany({
      where,
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 50,
      select: {
        id: true,
        title: true,
        chiefComplaint: true,
        clinicalNotes: true,
        createdAt: true,
        encounters: {
          take: 1,
          orderBy: { encounterDate: 'desc' },
          select: { encounterType: true, encounterDate: true },
        },
        _count: {
          select: {
            attachments: {
              where: { isDeleted: false },
            },
          },
        },
      },
    });

    const mapped: AuthorizedVaultRecordSummary[] = (records || []).map((rec: any) => {
      const recordedDate = rec.encounters?.[0]?.encounterDate || rec.createdAt;
      return {
        id: rec.id,
        title: rec.title,
        recordType: rec.encounters?.[0]?.encounterType || 'GENERAL_MEDICAL',
        recordedAt: recordedDate ? new Date(recordedDate).toISOString() : new Date().toISOString(),
        summary: rec.chiefComplaint || rec.clinicalNotes || null,
        attachmentCount: rec._count?.attachments ?? 0,
      };
    });

    return {
      authorized: true,
      sharedCount: mapped.length,
      records: mapped,
    };
  }

  private async findAttachment(opts: DoctorPatientAccessCheckOptions): Promise<any | null> {
    if (!(this.db as any)?.medicalAttachment?.findFirst) {
      return null;
    }
    if (opts.attachmentId) {
      return (this.db as any).medicalAttachment.findFirst({
        where: { id: opts.attachmentId, isDeleted: false },
        select: { id: true, medicalRecordId: true, patientProfileId: true, fileName: true },
      });
    }
    if (opts.fileName) {
      return (this.db as any).medicalAttachment.findFirst({
        where: { fileName: opts.fileName, isDeleted: false },
        select: { id: true, medicalRecordId: true, patientProfileId: true, fileName: true },
      });
    }
    return null;
  }
}
