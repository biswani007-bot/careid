import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
  ConflictException,
  Inject,
  Optional,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DatabaseService } from '@database/database.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import { IQrRepository } from '../../domain/repositories/qr.repository.interface';
import {
  GenerateQrDto,
  VerifyQrPayloadDto,
  RotateQrDto,
  RevokeQrDto,
  BulkGenerateQrDto,
  BulkQrActionDto,
  UpdateQrDto,
} from '../../presentation/dto/generate-qr.dto';
import {
  QrResponseDto,
  QrVerificationResultDto,
  QrClinicalAccessSummaryDto,
  QrVerifiedPatientSummaryDto,
  QrAnalyticsResponseDto,
  QrHistoryItemDto,
  QrScanLogItemDto,
} from '../../presentation/dto/qr-response.dto';
import { Logger } from 'nestjs-pino';
import * as crypto from 'crypto';
import {
  constantTimeEqual,
  hashQrToken,
  parseVerifyQrInput,
  resolveQrRuntimeConfig,
} from '../../infrastructure/security/qr-crypto.util';

const HMAC_SECRET = process.env.QR_HMAC_SECRET || 'hvapi_enterprise_qr_super_secret_key_360';
const VET_ROLES = ['VETERINARIAN', 'DOCTOR_VET', 'VET'];

@Injectable()
export class QrService {
  constructor(
    @Inject('IQrRepository')
    private readonly repository: IQrRepository,
    private readonly logger: Logger,
    @Optional() private readonly configService?: ConfigService,
    @Optional() private readonly db?: DatabaseService,
    @Optional() private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

  private async resolveProfile(userId: string): Promise<string> {
    const profile = await this.repository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }
    return profile.id;
  }

  private generateTokenAndSignature(entityId: string, entityType: string, nonce: string): { token: string; signature: string; checksum: string } {
    const payloadRaw = `${entityType}:${entityId}:${nonce}:${Date.now()}`;
    const checksum = crypto.createHash('sha256').update(payloadRaw).digest('hex');
    const signature = crypto.createHmac('sha256', HMAC_SECRET).update(checksum).digest('hex');
    const token = `HVQR-${crypto.randomBytes(8).toString('hex').toUpperCase()}`;
    return { token, signature, checksum };
  }

  private mapQr(q: any): QrResponseDto {
    const isIdentity = q.entityType === 'PATIENT_IDENTITY' || q.entityType === 'DEPENDENT_IDENTITY';
    const safeToken = isIdentity ? q.tokenPreview || '[PROTECTED]' : q.token;
    return {
      id: q.id,
      entityId: q.entityId,
      entityType: q.entityType,
      ownerId: q.ownerId,
      token: safeToken,
      signature: q.signature,
      status: q.status,
      version: q.version,
      nonce: q.nonce,
      checksum: q.checksum || undefined,
      issuedAt: q.issuedAt.toISOString(),
      expiresAt: q.expiresAt.toISOString(),
      rotatedAt: q.rotatedAt?.toISOString() || undefined,
      revokedAt: q.revokedAt?.toISOString() || undefined,
      revocationReason: q.revocationReason || undefined,
      isDeleted: q.isDeleted,
      createdAt: q.createdAt.toISOString(),
      updatedAt: q.updatedAt.toISOString(),
    };
  }

  // ─── QR Generation ─────────────────────────────────────────────────────────

  async generateQr(userId: string, dto: GenerateQrDto): Promise<QrResponseDto> {
    if (dto.entityType === 'PATIENT_IDENTITY') {
      throw new BadRequestException('Use /api/v1/qr/me/* for patient identity QR lifecycle');
    }
    if (dto.entityType === 'DEPENDENT_IDENTITY') {
      throw new BadRequestException('Use /api/v1/qr/family/:familyMemberId/* for dependent identity QR lifecycle');
    }
    const profileId = await this.resolveProfile(userId);

    // If an active QR already exists for this entity and type, return or replace
    const existing = await this.repository.findQrByEntity(dto.entityId, dto.entityType);
    if (existing && existing.status === 'ACTIVE') {
      return this.mapQr(existing);
    }

    const validityDays = dto.validityDays || 365;
    const expiresAt = new Date(Date.now() + validityDays * 24 * 60 * 60 * 1000);
    const nonce = crypto.randomBytes(16).toString('hex');

    const { token, signature, checksum } = this.generateTokenAndSignature(dto.entityId, dto.entityType, nonce);

    const qr = await this.repository.createQr({
      entityId: dto.entityId,
      entityType: dto.entityType,
      ownerId: profileId,
      token,
      signature,
      nonce,
      checksum,
      expiresAt,
    });

    await this.repository.createAuditLog({
      qrCodeId: qr.id,
      action: 'GENERATED',
      performedBy: userId,
      details: `Generated ${dto.entityType} QR token for entity ${dto.entityId}`,
    });

    this.logger.log({ msg: 'QR Token generated successfully', qrId: qr.id, entityType: dto.entityType });
    return this.mapQr(qr);
  }

  // ─── Verification Scan Engine ─────────────────────────────────────────────

  private normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
  }

  private isPureVeterinarian(doctor: any): boolean {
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

  private async verifyCallerEligibility(
    verifierUserId: string | undefined,
    roles: string[] = [],
  ): Promise<{
    isAdmin: boolean;
    isVeterinarian: boolean;
    doctorId?: string;
    doctorFullName?: string;
    activeFacilityIds: string[];
  }> {
    const normalizedRoles = this.normalizeRoles(roles);
    const hasVetRole = normalizedRoles.some((r) => VET_ROLES.includes(r));

    if (
      normalizedRoles.length > 0 &&
      !hasVetRole &&
      !normalizedRoles.some((r) => ['DOCTOR', 'ADMIN', 'SUPER_ADMIN'].includes(r))
    ) {
      throw new ForbiddenException('Only authorized doctors or administrators can verify QR codes');
    }

    const isAdmin = normalizedRoles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN');

    if (!verifierUserId) {
      throw new ForbiddenException('Authenticated verifier is required');
    }

    if (!this.db) {
      throw new ForbiddenException('Doctor verification context is unavailable');
    }

    const user = await (this.db as any).user.findUnique({
      where: { id: verifierUserId },
      select: { id: true, status: true },
    });

    if (!user || user.status !== 'ACTIVE') {
      throw new ForbiddenException('Verifier user account is not active');
    }

    if (isAdmin) {
      return { isAdmin: true, isVeterinarian: false, activeFacilityIds: [] };
    }

    const doctor = await (this.db as any).doctorProfile.findUnique({
      where: { userId: verifierUserId },
      select: {
        id: true,
        userId: true,
        fullName: true,
        verificationStatus: true,
        clinicalPracticeType: true,
        primarySpecialization: true,
        secondarySpecializations: true,
        subSpecializations: true,
        department: true,
        isDeleted: true,
        facilities: {
          where: { isActive: true },
          include: {
            facility: {
              select: {
                id: true,
                isDeleted: true,
                verificationStatus: true,
              },
            },
          },
        },
      },
    });

    if (!doctor || doctor.isDeleted) {
      throw new ForbiddenException('Verified doctor profile is required');
    }

    const isVeterinarian = hasVetRole || this.isPureVeterinarian(doctor);

    if (doctor.verificationStatus !== 'VERIFIED') {
      throw new ForbiddenException('Doctor profile must be VERIFIED to scan patient QR codes');
    }

    const activeFacilityIds = (doctor.facilities || [])
      .filter(
        (df: any) =>
          df.isActive &&
          df.facility &&
          !df.facility.isDeleted &&
          !['REJECTED', 'SUSPENDED', 'REVOKED'].includes(df.facility.verificationStatus),
      )
      .map((df: any) => df.facilityId || df.facility.id)
      .filter(Boolean) as string[];

    if (!isVeterinarian && activeFacilityIds.length === 0) {
      throw new ForbiddenException('Doctor must be affiliated with at least one active verified facility');
    }

    return {
      isAdmin: false,
      isVeterinarian,
      doctorId: doctor.id,
      doctorFullName: doctor.fullName,
      activeFacilityIds,
    };
  }

  private async evaluateReadOnlyClinicalAccess(params: {
    isAdmin: boolean;
    doctorId?: string;
    doctorUserId?: string;
    activeFacilityIds: string[];
    patientProfileId: string;
    patientUserId: string;
  }): Promise<QrClinicalAccessSummaryDto> {
    if (params.isAdmin) {
      return {
        hasRecordAccess: true,
        hasProfileAccess: true,
        accessSource: 'ADMIN',
        consentStatus: 'GRANTED',
        granted: true,
        accessLevel: 'FULL_RECORDS',
      };
    }

    if (!this.db || !params.doctorId || !params.doctorUserId) {
      return {
        hasRecordAccess: false,
        hasProfileAccess: false,
        accessSource: 'NONE',
        consentStatus: 'NOT_GRANTED',
        granted: false,
        accessLevel: 'NONE',
        reason: 'Clinical access context unavailable',
      };
    }

    const db: any = this.db;
    const patientIds = Array.from(new Set([params.patientProfileId, params.patientUserId].filter(Boolean)));
    const doctorIdentifiers = Array.from(new Set([params.doctorId, params.doctorUserId].filter(Boolean)));
    const now = new Date();

    const patientFmRows = db.familyMember?.findMany
      ? await db.familyMember.findMany({
          where: { patientProfileId: params.patientProfileId },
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
                OR: [{ evidenceReference: null }, { evidenceReference: { notIn: patientFmIds } }],
              },
            ]
          : []),
      ],
    };

    const activeConsent = db.securityConsentRecord?.findFirst
      ? await db.securityConsentRecord.findFirst({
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
                  { authorizedDoctorId: { in: doctorIdentifiers } },
                  ...(params.activeFacilityIds.length > 0
                    ? [
                        {
                          authorizedFacilityId: { in: params.activeFacilityIds },
                          OR: [
                            { authorizedDoctorId: null },
                            { authorizedDoctorId: { in: doctorIdentifiers } },
                          ],
                        },
                      ]
                    : []),
                ],
              },
              accountWideConsentFilter,
            ],
          },
          orderBy: { createdAt: 'desc' },
        })
      : null;

      if (activeConsent) {
        const purpose = String(activeConsent.purpose || '');
        const evRef = activeConsent.evidenceReference || null;
        const isWrongMemberScope =
          purpose.startsWith('FAMILY_MEMBER_SHARE:') || (evRef && patientFmIds.includes(evRef));
        if (!isWrongMemberScope) {
          return {
            hasRecordAccess: true,
            hasProfileAccess: true,
            accessSource: 'CONSENT',
            consentStatus: 'GRANTED',
            granted: true,
            accessLevel: 'FULL_RECORDS',
          };
        }
      }

    const activeReferral = db.patientReferral?.findFirst
      ? await db.patientReferral.findFirst({
          where: {
            patientId: { in: patientIds },
            isDeleted: false,
            familyMemberId: null,
            status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
            OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
            AND: [
              {
                OR: [
                  { referringDoctorId: { in: doctorIdentifiers } },
                  { receivingDoctorId: { in: doctorIdentifiers } },
                  ...(params.activeFacilityIds.length > 0
                    ? [
                        {
                          receivingFacilityId: { in: params.activeFacilityIds },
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
          orderBy: { createdAt: 'desc' },
        })
      : null;

    if (activeReferral && (activeReferral.accessScope === 'ALL_RECORDS' || activeReferral.medicalRecordId)) {
      return {
        hasRecordAccess: true,
        hasProfileAccess: true,
        accessSource: 'REFERRAL',
        consentStatus: 'GRANTED',
        granted: true,
        accessLevel: 'FULL_RECORDS',
      };
    }

    if (db.recordShareGrant?.findMany) {
      const shareGrants = await db.recordShareGrant.findMany({
        where: {
          isRevoked: false,
          revokedAt: null,
          expiresAt: { gt: now },
          medicalRecord: {
            patientProfileId: { in: patientIds },
            isDeleted: false,
            status: { not: 'ARCHIVED' },
            familyMemberId: null,
          },
          OR: [
            { recipientType: 'DOCTOR', recipientTarget: { in: doctorIdentifiers } },
            ...(params.activeFacilityIds.length > 0
              ? [{ recipientType: 'FACILITY', recipientTarget: { in: params.activeFacilityIds } }]
              : []),
          ],
        },
        select: { medicalRecordId: true },
      });

      if ((shareGrants || []).some((g: any) => Boolean(g.medicalRecordId))) {
        return {
          hasRecordAccess: true,
          hasProfileAccess: true,
          accessSource: 'SHARE_GRANT',
          consentStatus: 'GRANTED',
          granted: true,
          accessLevel: 'FULL_RECORDS',
        };
      }
    }

    if (db.appointment?.findFirst) {
      const activeAppointment = await db.appointment.findFirst({
        where: {
          patientProfileId: { in: patientIds },
          doctorProfileId: { in: doctorIdentifiers },
          isDeleted: false,
          familyMemberId: null,
          status: { in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'] },
        },
        orderBy: { appointmentDate: 'desc' },
      });
      if (activeAppointment) {
        return {
          hasRecordAccess: false,
          hasProfileAccess: true,
          accessSource: 'APPOINTMENT',
          consentStatus: 'NOT_GRANTED',
          granted: true,
          accessLevel: 'PROFILE_ONLY',
          reason: 'Active appointment grants profile visibility only; patient consent is required for medical records',
        };
      }
    }

    return {
      hasRecordAccess: false,
      hasProfileAccess: false,
      accessSource: 'NONE',
      consentStatus: 'NOT_GRANTED',
      granted: false,
      accessLevel: 'NONE',
      reason: 'Patient has not granted clinical record consent to this doctor or facility',
    };
  }

  private async evaluateReadOnlyDependentClinicalAccess(params: {
    isAdmin: boolean;
    doctorId?: string;
    doctorUserId?: string;
    activeFacilityIds: string[];
    patientProfileId: string;
    patientUserId: string;
    familyMemberId: string;
  }): Promise<QrClinicalAccessSummaryDto> {
    if (params.isAdmin) {
      return {
        hasRecordAccess: true,
        hasProfileAccess: true,
        accessSource: 'ADMIN',
        consentStatus: 'GRANTED',
        granted: true,
        accessLevel: 'FULL_RECORDS',
      };
    }

    if (!this.db || !params.doctorId || !params.doctorUserId) {
      return {
        hasRecordAccess: false,
        hasProfileAccess: false,
        accessSource: 'NONE',
        consentStatus: 'NOT_GRANTED',
        granted: false,
        accessLevel: 'NONE',
        reason: 'Clinical access context unavailable',
      };
    }

    const db: any = this.db;
    const patientIds = Array.from(new Set([params.patientProfileId, params.patientUserId].filter(Boolean)));
    const doctorIdentifiers = Array.from(new Set([params.doctorId, params.doctorUserId].filter(Boolean)));
    const now = new Date();

    const patientFmRows = db.familyMember?.findMany
      ? await db.familyMember.findMany({
          where: { patientProfileId: params.patientProfileId },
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
                OR: [{ evidenceReference: null }, { evidenceReference: { notIn: patientFmIds } }],
              },
            ]
          : []),
      ],
    };

    const activeFmConsent = db.consentRecord?.findFirst
      ? await db.consentRecord.findFirst({
          where: {
            patientProfileId: params.patientProfileId,
            familyMemberId: params.familyMemberId,
            isActive: true,
            revokedAt: null,
            OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
          },
          select: { id: true },
        })
      : null;

    const activeSecConsent = db.securityConsentRecord?.findFirst
      ? await db.securityConsentRecord.findFirst({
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
                  { authorizedDoctorId: { in: doctorIdentifiers } },
                  ...(params.activeFacilityIds.length > 0
                    ? [
                        {
                          authorizedFacilityId: { in: params.activeFacilityIds },
                          OR: [
                            { authorizedDoctorId: null },
                            { authorizedDoctorId: { in: doctorIdentifiers } },
                          ],
                        },
                      ]
                    : []),
                ],
              },
              {
                OR: [
                  { purpose: `FAMILY_MEMBER_SHARE:${params.familyMemberId}` },
                  { evidenceReference: params.familyMemberId },
                  accountWideConsentFilter,
                ],
              },
            ],
          },
          orderBy: { createdAt: 'desc' },
        })
      : null;

    if (activeFmConsent && activeSecConsent) {
      const purpose = String(activeSecConsent.purpose || '');
      const evRef = activeSecConsent.evidenceReference || null;
      const isOtherFmShare =
        (purpose.startsWith('FAMILY_MEMBER_SHARE:') &&
          purpose !== `FAMILY_MEMBER_SHARE:${params.familyMemberId}`) ||
        (evRef && evRef !== params.familyMemberId && patientFmIds.includes(evRef));
      if (!isOtherFmShare) {
        return {
          hasRecordAccess: true,
          hasProfileAccess: true,
          accessSource: 'CONSENT',
          consentStatus: 'GRANTED',
          granted: true,
          accessLevel: 'FULL_RECORDS',
        };
      }
    }

    const activeReferral = db.patientReferral?.findFirst
      ? await db.patientReferral.findFirst({
          where: {
            patientId: { in: patientIds },
            familyMemberId: params.familyMemberId,
            isDeleted: false,
            status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
            OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
            AND: [
              {
                OR: [
                  { referringDoctorId: { in: doctorIdentifiers } },
                  { receivingDoctorId: { in: doctorIdentifiers } },
                  ...(params.activeFacilityIds.length > 0
                    ? [
                        {
                          receivingFacilityId: { in: params.activeFacilityIds },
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
          orderBy: { createdAt: 'desc' },
        })
      : null;

    if (activeReferral && (activeReferral.accessScope === 'ALL_RECORDS' || activeReferral.medicalRecordId)) {
      return {
        hasRecordAccess: true,
        hasProfileAccess: true,
        accessSource: 'REFERRAL',
        consentStatus: 'GRANTED',
        granted: true,
        accessLevel: 'FULL_RECORDS',
      };
    }

    if (db.recordShareGrant?.findMany) {
      const shareGrants = await db.recordShareGrant.findMany({
        where: {
          isRevoked: false,
          revokedAt: null,
          expiresAt: { gt: now },
          medicalRecord: {
            patientProfileId: params.patientProfileId,
            familyMemberId: params.familyMemberId,
            isDeleted: false,
            status: { not: 'ARCHIVED' },
          },
          OR: [
            { recipientType: 'DOCTOR', recipientTarget: { in: doctorIdentifiers } },
            ...(params.activeFacilityIds.length > 0
              ? [{ recipientType: 'FACILITY', recipientTarget: { in: params.activeFacilityIds } }]
              : []),
          ],
        },
        select: { medicalRecordId: true },
      });

      if ((shareGrants || []).some((g: any) => Boolean(g.medicalRecordId))) {
        return {
          hasRecordAccess: true,
          hasProfileAccess: true,
          accessSource: 'SHARE_GRANT',
          consentStatus: 'GRANTED',
          granted: true,
          accessLevel: 'FULL_RECORDS',
        };
      }
    }

    if (db.appointment?.findFirst) {
      const activeAppointment = await db.appointment.findFirst({
        where: {
          patientProfileId: params.patientProfileId,
          familyMemberId: params.familyMemberId,
          isDeleted: false,
          status: { in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'] },
          OR: [
            { doctorProfileId: { in: doctorIdentifiers } },
            ...(params.activeFacilityIds.length > 0
              ? [{ facilityId: { in: params.activeFacilityIds } }]
              : []),
          ],
        },
        orderBy: { appointmentDate: 'desc' },
      });
      if (activeAppointment) {
        return {
          hasRecordAccess: false,
          hasProfileAccess: true,
          accessSource: 'APPOINTMENT',
          consentStatus: 'NOT_GRANTED',
          granted: true,
          accessLevel: 'PROFILE_ONLY',
          reason:
            'Active dependent appointment grants profile visibility only; guardian consent is required for medical records',
        };
      }
    }

    return {
      hasRecordAccess: false,
      hasProfileAccess: false,
      accessSource: 'NONE',
      consentStatus: 'NOT_GRANTED',
      granted: false,
      accessLevel: 'NONE',
      reason: 'Guardian has not granted clinical record consent for this family member',
    };
  }

  private normalizeQrSharedFields(raw: unknown): {
    fullName: boolean;
    careIdNumber: boolean;
    dateOfBirth: boolean;
    bloodGroup: boolean;
    gender: boolean;
    profilePhoto: boolean;
    mobileNumber: boolean;
    emailAddress: boolean;
    residentialAddress: boolean;
  } {
    const obj =
      raw && typeof raw === 'object' && !Array.isArray(raw)
        ? (raw as Record<string, unknown>)
        : {};
    return {
      fullName: typeof obj.fullName === 'boolean' ? obj.fullName : true,
      careIdNumber: typeof obj.careIdNumber === 'boolean' ? obj.careIdNumber : true,
      dateOfBirth: typeof obj.dateOfBirth === 'boolean' ? obj.dateOfBirth : false,
      bloodGroup: typeof obj.bloodGroup === 'boolean' ? obj.bloodGroup : false,
      gender: typeof obj.gender === 'boolean' ? obj.gender : false,
      profilePhoto: typeof obj.profilePhoto === 'boolean' ? obj.profilePhoto : false,
      mobileNumber: typeof obj.mobileNumber === 'boolean' ? obj.mobileNumber : false,
      emailAddress: typeof obj.emailAddress === 'boolean' ? obj.emailAddress : false,
      residentialAddress:
        typeof obj.residentialAddress === 'boolean' ? obj.residentialAddress : false,
    };
  }

  private formatResidentialAddress(profile: any): string | null {
    const parts = [
      profile.currentAddressLine1,
      profile.currentAddressLine2,
      profile.currentCity,
      profile.currentDistrict,
      profile.currentState,
      profile.currentPostalCode,
      profile.currentCountry,
    ]
      .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
      .map((v) => v.trim());

    if (parts.length > 0) {
      return parts.join(', ');
    }
    if (typeof profile.address === 'string' && profile.address.trim().length > 0) {
      return profile.address.trim();
    }
    return null;
  }

  private buildVerifiedPatientSummary(
    profile: any,
    rawSharedFields?: unknown,
  ): { patient: QrVerifiedPatientSummaryDto; disclosedFields: string[] } {
    const sharedFields = this.normalizeQrSharedFields(rawSharedFields ?? profile?.qrSharedFields);
    const patient: QrVerifiedPatientSummaryDto = { id: profile.id };
    const disclosedFields: string[] = ['id'];

    if (sharedFields.fullName) {
      const firstName =
        typeof profile.firstName === 'string' && profile.firstName.trim().length > 0
          ? profile.firstName.trim()
          : null;
      const lastName =
        typeof profile.lastName === 'string' && profile.lastName.trim().length > 0
          ? profile.lastName.trim()
          : null;
      const fullName = [firstName, lastName].filter(Boolean).join(' ') || 'Not provided';
      patient.fullName = fullName;
      patient.firstName = firstName;
      patient.lastName = lastName;
      disclosedFields.push('fullName');
    }

    if (sharedFields.careIdNumber) {
      const patientNumber =
        typeof profile.patientNumber === 'string' && profile.patientNumber.trim().length > 0
          ? profile.patientNumber.trim()
          : 'Not provided';
      patient.patientNumber = patientNumber;
      patient.careIdNumber = patientNumber;
      disclosedFields.push('careIdNumber', 'patientNumber');
    }

    if (sharedFields.dateOfBirth) {
      patient.dateOfBirth = profile.dateOfBirth
        ? new Date(profile.dateOfBirth).toISOString().split('T')[0]
        : null;
      disclosedFields.push('dateOfBirth');
    }

    if (sharedFields.gender) {
      patient.gender =
        typeof profile.gender === 'string' && profile.gender.trim().length > 0
          ? profile.gender.trim()
          : null;
      disclosedFields.push('gender');
    }

    if (sharedFields.bloodGroup) {
      patient.bloodGroup =
        typeof profile.bloodGroup === 'string' && profile.bloodGroup.trim().length > 0
          ? profile.bloodGroup.trim()
          : null;
      disclosedFields.push('bloodGroup');
    }

    if (sharedFields.profilePhoto) {
      patient.photoUrl =
        typeof profile.photoUrl === 'string' && profile.photoUrl.trim().length > 0
          ? profile.photoUrl.trim()
          : null;
      disclosedFields.push('profilePhoto', 'photoUrl');
    }

    if (sharedFields.mobileNumber) {
      patient.mobileNumber =
        typeof profile.user?.phone === 'string' && profile.user.phone.trim().length > 0
          ? profile.user.phone.trim()
          : null;
      disclosedFields.push('mobileNumber');
    }

    if (sharedFields.emailAddress) {
      patient.emailAddress =
        typeof profile.user?.email === 'string' && profile.user.email.trim().length > 0
          ? profile.user.email.trim()
          : null;
      disclosedFields.push('emailAddress');
    }

    if (sharedFields.residentialAddress) {
      patient.residentialAddress = this.formatResidentialAddress(profile);
      disclosedFields.push('residentialAddress');
    }

    return { patient, disclosedFields };
  }

  async verifyQrPayload(
    dto: VerifyQrPayloadDto,
    verifierUserId?: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<QrVerificationResultDto> {
    const scannedAt = new Date().toISOString();
    const cfg = resolveQrRuntimeConfig(this.configService);
    const rawInput =
      typeof dto?.qrPayload === 'string' && dto.qrPayload.length > 0
        ? dto.qrPayload
        : typeof dto?.token === 'string'
          ? dto.token
          : typeof dto?.qrPayload === 'string'
            ? dto.qrPayload
            : '';
    const parsed = parseVerifyQrInput(rawInput, cfg);

    // For PATIENT_IDENTITY / DEPENDENT_IDENTITY / PET_IDENTITY / APPOINTMENT_QR inputs, or whenever db/roles are provided:
    let callerContext: {
      isAdmin: boolean;
      isVeterinarian: boolean;
      doctorId?: string;
      doctorFullName?: string;
      activeFacilityIds: string[];
    } | null = null;

    if (
      parsed.kind === 'CANONICAL_V1' ||
      parsed.kind === 'DEPENDENT_V1' ||
      parsed.kind === 'PET_V1' ||
      parsed.kind === 'LEGACY_CAREID_URL' ||
      parsed.kind === 'APPOINTMENT_QR' ||
      this.db ||
      roles.length > 0
    ) {
      callerContext = await this.verifyCallerEligibility(verifierUserId, roles);
    }

    if (callerContext && !callerContext.isAdmin) {
      if (parsed.kind === 'PET_V1' && !callerContext.isVeterinarian) {
        throw new ForbiddenException({
          code: 'VET_PATIENT_QR_FORBIDDEN',
          errorCode: 'VET_PATIENT_QR_FORBIDDEN',
          message: 'This QR code belongs to a veterinary patient.',
        });
      }
      if (
        callerContext.isVeterinarian &&
        (parsed.kind === 'CANONICAL_V1' ||
          parsed.kind === 'DEPENDENT_V1' ||
          parsed.kind === 'LEGACY_CAREID_URL' ||
          parsed.kind === 'APPOINTMENT_QR')
      ) {
        throw new ForbiddenException({
          code: 'HUMAN_PATIENT_QR_FORBIDDEN',
          errorCode: 'HUMAN_PATIENT_QR_FORBIDDEN',
          message: 'This QR code belongs to a human patient.',
        });
      }
    }

    if (parsed.kind === 'PET_V1') {
      return this.verifyPetIdentityQrPayload({
        rawToken: parsed.rawToken,
        dto,
        cfg,
        verifierUserId,
        callerContext,
        ipAddress,
        scannedAt,
      });
    }

    const viewerIdentity = callerContext?.doctorFullName
      ? `Dr. ${callerContext.doctorFullName}`
      : callerContext?.isAdmin
        ? 'Admin'
        : 'Doctor';

    if (parsed.kind === 'APPOINTMENT_QR') {
      await this.repository.createScanLog({
        entityId: 'UNKNOWN',
        entityType: 'APPOINTMENT',
        verifierUserId,
        validationResult: 'TYPE_MISMATCH',
        accessOutcome: 'DENIED_TYPE_MISMATCH',
        disclosedFields: [],
        viewerIdentity,
        failureReason: parsed.reason,
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      throw new BadRequestException({
        code: 'QR_TYPE_MISMATCH_APPOINTMENT',
        errorCode: 'QR_TYPE_MISMATCH_APPOINTMENT',
        message:
          'QR_TYPE_MISMATCH_APPOINTMENT: Appointment QR codes must be verified via /api/v1/appointments/qr/verify',
      });
    }

    if (parsed.kind === 'MALFORMED' || parsed.kind === 'UNSUPPORTED_FORMAT') {
      await this.repository.createScanLog({
        entityId: 'UNKNOWN',
        entityType: 'PATIENT_IDENTITY',
        verifierUserId,
        validationResult: parsed.kind,
        accessOutcome: 'DENIED_INVALID',
        disclosedFields: [],
        viewerIdentity,
        failureReason: parsed.reason,
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: parsed.kind,
        errorCode: parsed.errorCode,
        entityType: 'UNKNOWN',
        entityId: 'UNKNOWN',
        ownerId: 'UNKNOWN',
        failureReason: parsed.reason,
        scannedAt,
      };
    }

    // Legacy non-identity HVQR-* path (DOCTOR_ID, FACILITY_ID, STAFF_ID, INSURANCE, IMMUNISATION, CUSTOM, HEALTH_CARD)
    if (parsed.kind === 'LEGACY_ENTITY') {
      const qr = await this.repository.findQrByToken(parsed.token);
      if (
        !qr ||
        qr.isDeleted ||
        qr.entityType === 'PATIENT_IDENTITY' ||
        qr.entityType === 'DEPENDENT_IDENTITY'
      ) {
        await this.repository.createScanLog({
          entityId: 'UNKNOWN',
          entityType: 'CUSTOM',
          verifierUserId,
          validationResult: 'INVALID',
          accessOutcome: 'DENIED_INVALID',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'QR Token not found in repository',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          status: 'INVALID',
          errorCode: 'QR_INVALID',
          entityType: 'UNKNOWN',
          entityId: 'UNKNOWN',
          ownerId: 'UNKNOWN',
          failureReason: 'Invalid or non-existing QR token',
          scannedAt,
        };
      }

      if (qr.checksum && qr.signature && /^[0-9a-f]{64}$/i.test(qr.signature)) {
        const expectedSig = crypto.createHmac('sha256', HMAC_SECRET).update(qr.checksum).digest('hex');
        if (!constantTimeEqual(qr.signature.toLowerCase(), expectedSig.toLowerCase())) {
          await this.repository.createScanLog({
            qrCodeId: qr.id,
            entityId: qr.entityId,
            entityType: qr.entityType,
            verifierUserId,
            validationResult: 'INVALID',
            accessOutcome: 'DENIED_INVALID',
            disclosedFields: [],
            viewerIdentity,
            failureReason: 'QR token signature verification failed',
            deviceInfo: dto.deviceInfo,
            ipAddress,
            location: dto.location,
            platform: 'DOCTOR_APP',
          });
          return {
            isValid: false,
            status: 'INVALID',
            errorCode: 'QR_INVALID',
            entityType: qr.entityType,
            entityId: qr.entityId,
            ownerId: qr.ownerId,
            failureReason: 'Invalid QR token signature',
            scannedAt,
          };
        }
      }

      if (qr.status === 'ROTATED') {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId,
          validationResult: 'ROTATED',
          accessOutcome: 'DENIED_ROTATED',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'QR token has been rotated out of service',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          status: 'ROTATED',
          errorCode: 'QR_ROTATED',
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'QR Token has been rotated out',
          scannedAt,
        };
      }

      if (qr.status === 'REVOKED') {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId,
          validationResult: 'REVOKED',
          accessOutcome: 'DENIED_REVOKED',
          disclosedFields: [],
          viewerIdentity,
          failureReason: `QR token revoked: ${qr.revocationReason || 'No reason provided'}`,
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          status: 'REVOKED',
          errorCode: 'QR_REVOKED',
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'QR Token has been revoked',
          scannedAt,
        };
      }

      if (qr.status === 'EXPIRED' || new Date() > new Date(qr.expiresAt)) {
        if (qr.status === 'ACTIVE') {
          await this.repository.updateQr(qr.id, { status: 'EXPIRED' });
        }
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId,
          validationResult: 'EXPIRED',
          accessOutcome: 'DENIED_EXPIRED',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'QR token validity period has expired',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          status: 'EXPIRED',
          errorCode: 'QR_EXPIRED',
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'QR Token has expired',
          scannedAt,
        };
      }

      if (qr.status !== 'ACTIVE') {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId,
          validationResult: 'INVALID',
          accessOutcome: 'DENIED_INVALID',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'QR token is not active',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          status: 'INVALID',
          errorCode: 'QR_INVALID',
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'QR Token is not active',
          scannedAt,
        };
      }

      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: qr.entityType,
        verifierUserId,
        validationResult: 'VALID',
        accessOutcome: 'ALLOWED',
        viewerIdentity,
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });

      return {
        isValid: true,
        valid: true,
        status: 'VALID',
        tokenFormat: 'LEGACY_ENTITY',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        scannedAt,
      };
    }

    // PATIENT_IDENTITY or DEPENDENT_IDENTITY verification
    const expectedEntityType =
      parsed.kind === 'DEPENDENT_V1' ? 'DEPENDENT_IDENTITY' : 'PATIENT_IDENTITY';
    const tokenHash = hashQrToken(parsed.rawToken, cfg.pepper);
    const qr = this.repository.findQrByTokenHash
      ? await this.repository.findQrByTokenHash(tokenHash)
      : null;

    if (!qr || qr.isDeleted) {
      await this.repository.createScanLog({
        entityId: 'UNKNOWN',
        entityType: expectedEntityType,
        verifierUserId,
        validationResult: 'INVALID',
        accessOutcome: 'DENIED_INVALID',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'Identity QR token not found',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'INVALID',
        errorCode: 'QR_INVALID',
        entityType: 'UNKNOWN',
        entityId: 'UNKNOWN',
        ownerId: 'UNKNOWN',
        failureReason: 'Invalid or non-existing QR token',
        scannedAt,
      };
    }

    const expectedSignature = `sha256:${tokenHash}`;
    const validIntegrity =
      constantTimeEqual(qr.signature || '', expectedSignature) &&
      (!qr.checksum || constantTimeEqual(qr.checksum, tokenHash));

    if (
      !validIntegrity ||
      qr.entityType !== expectedEntityType ||
      (qr.environment || 'LOCAL') !== cfg.mode
    ) {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: expectedEntityType,
        verifierUserId,
        validationResult: 'INVALID',
        accessOutcome: 'DENIED_INVALID',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'QR integrity, type, or environment check failed',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'INVALID',
        errorCode: 'QR_INVALID',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'Invalid QR token',
        scannedAt,
      };
    }

    if (qr.status === 'ROTATED' || (qr.status === 'REVOKED' && qr.revocationReason === 'REPLACED_BY_PATIENT')) {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: expectedEntityType,
        verifierUserId,
        validationResult: 'ROTATED',
        accessOutcome: 'DENIED_ROTATED',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'QR token has been rotated out of service',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'ROTATED',
        errorCode: 'QR_ROTATED',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'QR Token has been rotated out',
        scannedAt,
      };
    }

    if (qr.status === 'REVOKED') {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: expectedEntityType,
        verifierUserId,
        validationResult: 'REVOKED',
        accessOutcome: 'DENIED_REVOKED',
        disclosedFields: [],
        viewerIdentity,
        failureReason: `QR token revoked: ${qr.revocationReason || 'Revoked by patient'}`,
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'REVOKED',
        errorCode: 'QR_REVOKED',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'QR Token has been revoked',
        scannedAt,
      };
    }

    const now = new Date();
    if (qr.status === 'EXPIRED' || new Date(qr.expiresAt) <= now) {
      if (qr.status === 'ACTIVE') {
        await this.repository.updateQr(qr.id, { status: 'EXPIRED' });
      }
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: expectedEntityType,
        verifierUserId,
        validationResult: 'EXPIRED',
        accessOutcome: 'DENIED_EXPIRED',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'QR token validity period has expired',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'EXPIRED',
        errorCode: 'QR_EXPIRED',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'QR Token has expired',
        scannedAt,
      };
    }

    if (qr.status !== 'ACTIVE') {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: expectedEntityType,
        verifierUserId,
        validationResult: 'INVALID',
        accessOutcome: 'DENIED_INVALID',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'QR token is not active',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'INVALID',
        errorCode: 'QR_INVALID',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'QR Token is not active',
        scannedAt,
      };
    }

    if (expectedEntityType === 'DEPENDENT_IDENTITY') {
      const fmId = qr.familyMemberId || qr.entityId;
      const profile = this.repository.findPatientIdentityProfileById
        ? await this.repository.findPatientIdentityProfileById(qr.ownerId)
        : null;

      if (!profile || (profile.user?.status && profile.user.status !== 'ACTIVE')) {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: fmId,
          entityType: 'DEPENDENT_IDENTITY',
          verifierUserId,
          validationResult: 'DISABLED',
          accessOutcome: 'DENIED_DISABLED',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'Guardian account is inactive or unavailable',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          valid: false,
          status: 'DISABLED',
          errorCode: 'PATIENT_INACTIVE',
          entityType: qr.entityType,
          entityId: fmId,
          ownerId: qr.ownerId,
          failureReason: 'Guardian account is inactive or unavailable',
          scannedAt,
        };
      }

      const fm = this.repository.findFamilyMemberForGuardian
        ? await this.repository.findFamilyMemberForGuardian(fmId)
        : (this.db as any)?.familyMember?.findUnique
          ? await (this.db as any).familyMember.findUnique({ where: { id: fmId } })
          : null;

      if (!fm || fm.patientProfileId !== profile.id) {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: fmId,
          entityType: 'DEPENDENT_IDENTITY',
          verifierUserId,
          validationResult: 'INVALID',
          accessOutcome: 'DENIED_INVALID',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'Dependent profile not found or ownership mismatch',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          valid: false,
          status: 'INVALID',
          errorCode: 'QR_INVALID',
          entityType: qr.entityType,
          entityId: fmId,
          ownerId: qr.ownerId,
          failureReason: 'Dependent profile not found or invalid',
          scannedAt,
        };
      }

      if (fm.status !== 'ACTIVE' || fm.archivedAt !== null) {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: fm.id,
          entityType: 'DEPENDENT_IDENTITY',
          verifierUserId,
          validationResult: 'DISABLED',
          accessOutcome: 'DENIED_DISABLED',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'Dependent profile is inactive or archived',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });
        return {
          isValid: false,
          valid: false,
          status: 'DISABLED',
          errorCode: 'DEPENDENT_INACTIVE',
          entityType: qr.entityType,
          entityId: fm.id,
          ownerId: profile.id,
          failureReason: 'Dependent profile is inactive or archived',
          scannedAt,
        };
      }

      const scope =
        this.scopeService ?? (this.db ? new ClinicalSubjectScopeService(this.db) : undefined);
      if (scope) {
        const effectiveRoles =
          roles.length > 0 ? roles : callerContext?.isAdmin ? ['ADMIN'] : ['DOCTOR'];
        try {
          await scope.verifySubjectConsentForClinician(
            verifierUserId!,
            profile.id,
            effectiveRoles,
            fm.id,
          );
        } catch (err) {
          if (err instanceof ForbiddenException) {
            await this.repository.createScanLog({
              qrCodeId: qr.id,
              entityId: fm.id,
              entityType: 'DEPENDENT_IDENTITY',
              verifierUserId,
              validationResult: 'UNAUTHORIZED',
              accessOutcome: 'DENIED_UNAUTHORIZED',
              disclosedFields: [],
              viewerIdentity,
              failureReason: err.message,
              deviceInfo: dto.deviceInfo,
              ipAddress,
              location: dto.location,
              platform: 'DOCTOR_APP',
            });
          }
          throw err;
        }
      }

      const clinicalAccess = await this.evaluateReadOnlyDependentClinicalAccess({
        isAdmin: Boolean(callerContext?.isAdmin),
        doctorId: callerContext?.doctorId,
        doctorUserId: verifierUserId,
        activeFacilityIds: callerContext?.activeFacilityIds || [],
        patientProfileId: profile.id,
        patientUserId: profile.userId,
        familyMemberId: fm.id,
      });

      if (!clinicalAccess.granted) {
        await this.repository.createScanLog({
          qrCodeId: qr.id,
          entityId: fm.id,
          entityType: 'DEPENDENT_IDENTITY',
          verifierUserId,
          validationResult: 'DENIED',
          accessOutcome: 'DENIED_UNAUTHORIZED',
          disclosedFields: [],
          viewerIdentity,
          failureReason: 'Patient information unavailable',
          deviceInfo: dto.deviceInfo,
          ipAddress,
          location: dto.location,
          platform: 'DOCTOR_APP',
        });

        return {
          isValid: false,
          valid: false,
          status: 'CLINICAL_ACCESS_DENIED',
          errorCode: 'CLINICAL_ACCESS_DENIED',
          failureReason: 'Patient information unavailable',
          entityType: 'DEPENDENT_IDENTITY',
          entityId: fm.id,
          ownerId: profile.id,
          scannedAt,
          patient: undefined,
          familyMember: null,
          guardian: null,
          clinicalAccess,
        };
      }

      const guardianFullName =
        [profile.firstName, profile.lastName]
          .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
          .map((v) => v.trim())
          .join(' ') || 'Not provided';

      const cleanFmId = fm.id.replace(/[^a-zA-Z0-9]/g, '').toUpperCase();
      const dependentCareId =
        profile.patientNumber && profile.patientNumber.trim().length > 0
          ? `${profile.patientNumber.trim()}-FM-${cleanFmId.slice(0, 6)}`
          : `CID-FM-${cleanFmId.slice(0, 8)}`;

      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: fm.id,
        entityType: 'DEPENDENT_IDENTITY',
        verifierUserId,
        validationResult: 'VALID',
        accessOutcome: clinicalAccess.granted ? 'ALLOWED' : 'DENIED_UNAUTHORIZED',
        disclosedFields: ['id', 'fullName', 'relationship', 'careIdNumber'],
        viewerIdentity,
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });

      return {
        isValid: true,
        valid: true,
        status: 'VALID',
        tokenFormat: parsed.kind,
        qrType: 'DEPENDENT_IDENTITY_QR',
        clinicalSubjectType: 'FAMILY_MEMBER',
        clinicalSubjectId: fm.id,
        familyMemberId: fm.id,
        bookingAccountId: profile.id,
        entityType: 'DEPENDENT_IDENTITY',
        entityId: fm.id,
        ownerId: profile.id,
        scannedAt,
        patient: {
          id: fm.id,
          patientNumber: dependentCareId,
          careIdNumber: dependentCareId,
          fullName: fm.fullName,
          firstName: fm.fullName,
          lastName: null,
          dateOfBirth: null,
          gender: null,
          bloodGroup: null,
          photoUrl: null,
        },
        familyMember: {
          id: fm.id,
          fullName: fm.fullName,
          relationship: fm.relationship || null,
          gender: null,
          dateOfBirth: null,
          careIdNumber: dependentCareId,
        },
        guardian: {
          id: profile.id,
          fullName: guardianFullName,
        },
        clinicalAccess,
      };
    }

    const profile = this.repository.findPatientIdentityProfileById
      ? await this.repository.findPatientIdentityProfileById(qr.entityId)
      : null;

    if (!profile || (profile.user?.status && profile.user.status !== 'ACTIVE')) {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: 'PATIENT_IDENTITY',
        verifierUserId,
        validationResult: 'DISABLED',
        accessOutcome: 'DENIED_DISABLED',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'Patient account is inactive or unavailable',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'DISABLED',
        errorCode: 'PATIENT_INACTIVE',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'Patient account is inactive or unavailable',
        scannedAt,
      };
    }

    if (!profile.qrSharingEnabled) {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: 'PATIENT_IDENTITY',
        verifierUserId,
        validationResult: 'DISABLED',
        accessOutcome: 'DENIED_DISABLED',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'Patient QR sharing is disabled',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'DISABLED',
        errorCode: 'QR_SHARING_DISABLED',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'Patient QR sharing is currently disabled',
        scannedAt,
      };
    }

    const clinicalAccess = await this.evaluateReadOnlyClinicalAccess({
      isAdmin: Boolean(callerContext?.isAdmin),
      doctorId: callerContext?.doctorId,
      doctorUserId: verifierUserId,
      activeFacilityIds: callerContext?.activeFacilityIds || [],
      patientProfileId: profile.id,
      patientUserId: profile.userId,
    });

    if (!clinicalAccess.granted) {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: profile.id,
        entityType: 'PATIENT_IDENTITY',
        verifierUserId,
        validationResult: 'DENIED',
        accessOutcome: 'DENIED_UNAUTHORIZED',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'Patient information unavailable',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });

      return {
        isValid: false,
        valid: false,
        status: 'CLINICAL_ACCESS_DENIED',
        errorCode: 'CLINICAL_ACCESS_DENIED',
        failureReason: 'Patient information unavailable',
        entityType: 'PATIENT_IDENTITY',
        entityId: profile.id,
        ownerId: profile.id,
        scannedAt,
        patient: undefined,
        familyMember: null,
        guardian: null,
        clinicalAccess,
      };
    }

    const { patient, disclosedFields } = this.buildVerifiedPatientSummary(
      profile,
      profile.qrSharedFields,
    );

    await this.repository.createScanLog({
      qrCodeId: qr.id,
      entityId: profile.id,
      entityType: 'PATIENT_IDENTITY',
      verifierUserId,
      validationResult: 'VALID',
      accessOutcome: clinicalAccess.granted ? 'ALLOWED' : 'DENIED_UNAUTHORIZED',
      disclosedFields,
      viewerIdentity,
      deviceInfo: dto.deviceInfo,
      ipAddress,
      location: dto.location,
      platform: 'DOCTOR_APP',
    });

    return {
      isValid: true,
      valid: true,
      status: 'VALID',
      tokenFormat: parsed.kind,
      qrType: 'PATIENT_IDENTITY_QR',
      clinicalSubjectType: 'SELF',
      clinicalSubjectId: profile.id,
      familyMemberId: null,
      bookingAccountId: profile.id,
      entityType: 'PATIENT_IDENTITY',
      entityId: profile.id,
      ownerId: profile.id,
      scannedAt,
      patient,
      familyMember: null,
      guardian: null,
      clinicalAccess,
    };
  }

  private async verifyPetIdentityQrPayload(params: {
    rawToken: string;
    dto: VerifyQrPayloadDto;
    cfg: ReturnType<typeof resolveQrRuntimeConfig>;
    verifierUserId?: string;
    callerContext: {
      isAdmin: boolean;
      isVeterinarian: boolean;
      doctorId?: string;
      doctorFullName?: string;
      activeFacilityIds: string[];
    } | null;
    ipAddress?: string;
    scannedAt: string;
  }): Promise<QrVerificationResultDto> {
    const { rawToken, dto, cfg, verifierUserId, callerContext, ipAddress, scannedAt } = params;
    const viewerIdentity = callerContext?.doctorFullName
      ? `Dr. ${callerContext.doctorFullName}`
      : callerContext?.isAdmin
        ? 'Admin'
        : 'Veterinarian';

    const tokenHash = hashQrToken(rawToken, cfg.pepper);
    const qr = this.repository.findQrByTokenHash
      ? await this.repository.findQrByTokenHash(tokenHash)
      : null;

    if (!qr || qr.isDeleted) {
      await this.repository.createScanLog({
        entityId: 'UNKNOWN',
        entityType: 'PET_IDENTITY',
        verifierUserId,
        validationResult: 'INVALID',
        accessOutcome: 'DENIED_INVALID',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'Pet QR token not found',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'INVALID',
        errorCode: 'QR_INVALID',
        entityType: 'PET_IDENTITY',
        entityId: 'UNKNOWN',
        ownerId: 'UNKNOWN',
        failureReason: 'Invalid or non-existing pet QR token',
        scannedAt,
      };
    }

    const expectedSignature = `sha256:${tokenHash}`;
    const validIntegrity =
      constantTimeEqual(qr.signature || '', expectedSignature) &&
      (!qr.checksum || constantTimeEqual(qr.checksum, tokenHash));

    if (!validIntegrity || qr.entityType !== 'PET_IDENTITY' || (qr.environment || 'LOCAL') !== cfg.mode) {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: 'PET_IDENTITY',
        verifierUserId,
        validationResult: 'INVALID',
        accessOutcome: 'DENIED_INVALID',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'Pet QR integrity, type, or environment check failed',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      return {
        isValid: false,
        valid: false,
        status: 'INVALID',
        errorCode: 'QR_INVALID',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'Invalid pet QR token',
        scannedAt,
      };
    }

    if (qr.status === 'REVOKED' || qr.status === 'ROTATED') {
      return {
        isValid: false,
        valid: false,
        status: qr.status,
        errorCode: qr.status === 'ROTATED' ? 'QR_ROTATED' : 'QR_REVOKED',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'Pet QR token is no longer active',
        scannedAt,
      };
    }

    if (qr.status === 'EXPIRED' || new Date(qr.expiresAt) <= new Date()) {
      return {
        isValid: false,
        valid: false,
        status: 'EXPIRED',
        errorCode: 'QR_EXPIRED',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'Pet QR token has expired',
        scannedAt,
      };
    }

    const petId = qr.petId || qr.entityId;
    const pet = this.repository.findPetById ? await this.repository.findPetById(petId) : null;
    if (!pet) {
      return {
        isValid: false,
        valid: false,
        status: 'INVALID',
        errorCode: 'QR_INVALID',
        entityType: qr.entityType,
        entityId: qr.entityId,
        ownerId: qr.ownerId,
        failureReason: 'Pet profile is unavailable',
        scannedAt,
      };
    }

    const isAdmin = Boolean(callerContext?.isAdmin);
    const hasAccess = isAdmin
      ? true
      : this.repository.hasVeterinaryPetAccess && verifierUserId
        ? await this.repository.hasVeterinaryPetAccess(verifierUserId, pet.id)
        : false;

    if (!hasAccess) {
      await this.repository.createScanLog({
        qrCodeId: qr.id,
        entityId: pet.id,
        entityType: 'PET_IDENTITY',
        verifierUserId,
        validationResult: 'VALID',
        accessOutcome: 'DENIED_UNAUTHORIZED',
        disclosedFields: [],
        viewerIdentity,
        failureReason: 'Veterinarian is not authorized for this pet',
        deviceInfo: dto.deviceInfo,
        ipAddress,
        location: dto.location,
        platform: 'DOCTOR_APP',
      });
      throw new ForbiddenException({
        code: 'VET_CLINICAL_ACCESS_DENIED',
        errorCode: 'VET_CLINICAL_ACCESS_DENIED',
        message: 'Access denied: you are not authorized to view clinical records for this pet.',
      });
    }

    await this.repository.createScanLog({
      qrCodeId: qr.id,
      entityId: pet.id,
      entityType: 'PET_IDENTITY',
      verifierUserId,
      validationResult: 'VALID',
      accessOutcome: 'ALLOWED',
      disclosedFields: ['id', 'name', 'species', 'breed', 'gender', 'dateOfBirth', 'weight'],
      viewerIdentity,
      deviceInfo: dto.deviceInfo,
      ipAddress,
      location: dto.location,
      platform: 'DOCTOR_APP',
    });

    const ownerProfile = pet.owner?.patientProfile;
    const guardianName = ownerProfile
      ? [ownerProfile.firstName, ownerProfile.lastName].filter(Boolean).join(' ').trim() || 'Pet Guardian'
      : 'Pet Guardian';

    return {
      isValid: true,
      valid: true,
      status: 'VALID',
      tokenFormat: 'PET_V1',
      qrType: 'PET_IDENTITY_QR',
      clinicalSubjectType: 'PET',
      clinicalSubjectId: pet.id,
      petId: pet.id,
      familyMemberId: null,
      bookingAccountId: ownerProfile?.id || pet.ownerUserId,
      entityType: 'PET_IDENTITY',
      entityId: pet.id,
      ownerId: qr.ownerId,
      scannedAt,
      pet: {
        id: pet.id,
        name: pet.name,
        species: pet.species,
        breed: pet.breed ?? null,
        gender: pet.gender ?? null,
        dateOfBirth: pet.dob ?? null,
        weight: pet.weight ?? null,
        photoUrl: null,
        microchipId: pet.microchipId ?? null,
      },
      guardian: ownerProfile
        ? {
            id: ownerProfile.id,
            fullName: guardianName,
          }
        : null,
      clinicalAccess: {
        hasRecordAccess: true,
        hasProfileAccess: true,
        accessSource: isAdmin ? 'ADMIN' : 'VETERINARY_CARE_RELATIONSHIP',
        consentStatus: 'GRANTED',
        granted: true,
        accessLevel: 'FULL_CLINICAL',
      },
    };
  }

  // ─── Lifecycle Operations ──────────────────────────────────────────────────

  async rotateQr(userId: string, id?: string, dto?: RotateQrDto, roles: string[] = []): Promise<QrResponseDto> {
    const profile = await this.repository.findProfileByUserId(userId);
    const ownerId = profile ? profile.id : userId;
    const isStaffOrAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'STAFF', 'FACILITY_ADMIN'].includes(r));

    let qr: any = null;

    if (id) {
      const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
      if (!isUuid) {
        throw new BadRequestException('Invalid QR code identifier format. Must be a valid UUID');
      }
      qr = await this.repository.findQrById(id);
      if (!qr) {
        throw new NotFoundException(`QR Code '${id}' not found`);
      }
    } else {
      const userQrs = await this.repository.findQrsByOwner(ownerId);
      const activeQrs = (userQrs || []).filter((q) => q.status === 'ACTIVE');
      if (activeQrs.length === 0) {
        throw new NotFoundException('No active QR code found to rotate');
      }
      if (activeQrs.length > 1) {
        throw new ConflictException('Multiple active QR codes exist for this account. Explicit qrId is required to rotate');
      }
      qr = activeQrs[0];
    }

    const qrId: string = qr.id;
    if (!isStaffOrAdmin && qr.ownerId !== ownerId && qr.ownerId !== userId) {
      throw new ForbiddenException('Access denied');
    }
    if (qr.entityType === 'PATIENT_IDENTITY') {
      throw new BadRequestException('Use /api/v1/qr/me/replace for patient identity QR rotation');
    }
    if (qr.entityType === 'DEPENDENT_IDENTITY') {
      throw new BadRequestException('Use /api/v1/qr/family/:familyMemberId/replace for dependent identity QR rotation');
    }
    if (qr.status === 'REVOKED') throw new BadRequestException('Cannot rotate a revoked QR code');

    const prevToken = qr.token;
    const prevStatus = qr.status;
    const newNonce = crypto.randomBytes(16).toString('hex');
    const { token: newToken, signature: newSignature, checksum: newChecksum } = this.generateTokenAndSignature(qr.entityId, qr.entityType, newNonce);

    const updated = await this.repository.updateQr(qrId, {
      token: newToken,
      signature: newSignature,
      nonce: newNonce,
      checksum: newChecksum,
      status: 'ACTIVE',
      version: qr.version + 1,
      rotatedAt: new Date(),
    });

    await this.repository.createHistory({
      qrCodeId: qrId,
      action: 'ROTATED',
      previousToken: prevToken,
      newToken,
      previousStatus: prevStatus,
      newStatus: 'ACTIVE',
      reason: dto?.reason || 'Security token rotation',
      performedBy: userId,
    });

    await this.repository.createAuditLog({
      qrCodeId: qrId,
      action: 'ROTATED',
      performedBy: userId,
      details: `Rotated QR token to version ${qr.version + 1}`,
    });

    return this.mapQr(updated);
  }

  async revokeQr(userId: string, id?: string, dto?: RevokeQrDto, roles: string[] = []): Promise<QrResponseDto> {
    const profile = await this.repository.findProfileByUserId(userId);
    const ownerId = profile ? profile.id : userId;
    const isStaffOrAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'STAFF', 'FACILITY_ADMIN'].includes(r));

    let qr: any = null;

    if (id) {
      const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
      if (!isUuid) {
        throw new BadRequestException('Invalid QR code identifier format. Must be a valid UUID');
      }
      qr = await this.repository.findQrById(id);
      if (!qr) {
        throw new NotFoundException(`QR Code '${id}' not found`);
      }
    } else {
      const userQrs = await this.repository.findQrsByOwner(ownerId);
      const activeQrs = (userQrs || []).filter((q) => q.status === 'ACTIVE');
      if (activeQrs.length === 0) {
        throw new NotFoundException('No active QR code found to revoke');
      }
      if (activeQrs.length > 1) {
        throw new ConflictException('Multiple active QR codes exist for this account. Explicit qrId is required to revoke');
      }
      qr = activeQrs[0];
    }

    const qrId: string = qr.id;
    if (!isStaffOrAdmin && qr.ownerId !== ownerId && qr.ownerId !== userId) {
      throw new ForbiddenException('Access denied');
    }
    if (qr.status === 'REVOKED') throw new BadRequestException('QR code is already revoked');

    const prevStatus = qr.status;
    const updated = await this.repository.updateQr(qrId, {
      status: 'REVOKED',
      revokedAt: new Date(),
      revocationReason: dto?.reason || 'Revoked by owner/admin',
    });

    await this.repository.createHistory({
      qrCodeId: qrId,
      action: 'REVOKED',
      previousStatus: prevStatus,
      newStatus: 'REVOKED',
      reason: dto?.reason || 'Revoked',
      performedBy: userId,
    });

    await this.repository.createAuditLog({
      qrCodeId: qrId,
      action: 'REVOKED',
      performedBy: userId,
      details: dto?.reason || 'Revoked QR code',
    });

    return this.mapQr(updated);
  }

  async restoreQr(userId: string, id: string): Promise<QrResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const qr = await this.repository.findQrById(id, true);

    if (!qr) throw new NotFoundException('QR Code not found');
    if (qr.ownerId !== profileId) throw new ForbiddenException('Access denied');
    if (qr.entityType === 'PATIENT_IDENTITY') {
      throw new BadRequestException('Patient identity QR codes cannot be restored; use /api/v1/qr/me/ensure or /api/v1/qr/me/replace');
    }
    if (qr.entityType === 'DEPENDENT_IDENTITY') {
      throw new BadRequestException('Dependent identity QR codes cannot be restored; use /api/v1/qr/family/:familyMemberId/ensure or /replace');
    }

    const prevStatus = qr.status;
    const updated = await this.repository.updateQr(id, {
      status: 'ACTIVE',
      revokedAt: null,
      revocationReason: null,
      isDeleted: false,
      deletedAt: null,
    });

    await this.repository.createHistory({
      qrCodeId: id,
      action: 'RESTORED',
      previousStatus: prevStatus,
      newStatus: 'ACTIVE',
      performedBy: userId,
    });

    return this.mapQr(updated);
  }

  async archiveQr(userId: string, id: string): Promise<QrResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const qr = await this.repository.findQrById(id);

    if (!qr) throw new NotFoundException('QR Code not found');
    if (qr.ownerId !== profileId) throw new ForbiddenException('Access denied');

    const prevStatus = qr.status;
    const updated = await this.repository.updateQr(id, { status: 'ARCHIVED' });

    await this.repository.createHistory({
      qrCodeId: id,
      action: 'ARCHIVED',
      previousStatus: prevStatus,
      newStatus: 'ARCHIVED',
      performedBy: userId,
    });

    return this.mapQr(updated);
  }

  // ─── Query Operations ─────────────────────────────────────────────────────

  async getUserQrs(userId: string, entityType?: string): Promise<QrResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const qrs = await this.repository.findQrsByOwner(profileId, entityType);
    return qrs.map((q) => this.mapQr(q));
  }

  async getQrById(userId: string, id: string): Promise<QrResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const qr = await this.repository.findQrById(id);

    if (!qr) throw new NotFoundException('QR Code not found');
    if (qr.ownerId !== profileId) throw new ForbiddenException('Access denied');

    return this.mapQr(qr);
  }

  async updateQr(userId: string, id: string, dto: UpdateQrDto): Promise<QrResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const qr = await this.repository.findQrById(id);

    if (!qr) throw new NotFoundException('QR Code not found');
    if (qr.ownerId !== profileId) throw new ForbiddenException('Access denied');

    const newExpiry = dto.validityDays
      ? new Date(Date.now() + dto.validityDays * 24 * 60 * 60 * 1000)
      : undefined;

    const updated = await this.repository.updateQr(id, { expiresAt: newExpiry });
    return this.mapQr(updated);
  }

  async softDeleteQr(userId: string, id: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const qr = await this.repository.findQrById(id);

    if (!qr) throw new NotFoundException('QR Code not found');
    if (qr.ownerId !== profileId) throw new ForbiddenException('Access denied');

    await this.repository.softDeleteQr(id);
    return { message: 'QR Code soft-deleted successfully' };
  }

  async getQrHistory(userId: string, id: string): Promise<QrHistoryItemDto[]> {
    const profileId = await this.resolveProfile(userId);
    const qr = await this.repository.findQrById(id, true);

    if (!qr) throw new NotFoundException('QR Code not found');
    if (qr.ownerId !== profileId) throw new ForbiddenException('Access denied');

    const history = await this.repository.findHistoryByQrId(id);
    const isIdentityQr =
      qr.entityType === 'PATIENT_IDENTITY' || qr.entityType === 'DEPENDENT_IDENTITY';
    return history.map((h) => ({
      id: h.id,
      qrCodeId: h.qrCodeId,
      action: h.action,
      previousToken: isIdentityQr ? undefined : h.previousToken || undefined,
      newToken: isIdentityQr ? undefined : h.newToken || undefined,
      previousStatus: h.previousStatus || undefined,
      newStatus: h.newStatus,
      reason: h.reason || undefined,
      performedBy: h.performedBy || undefined,
      createdAt: h.createdAt.toISOString(),
    }));
  }

  async getQrScanLogs(userId: string, id: string): Promise<QrScanLogItemDto[]> {
    const profileId = await this.resolveProfile(userId);
    const qr = await this.repository.findQrById(id, true);

    if (!qr) throw new NotFoundException('QR Code not found');
    if (qr.ownerId !== profileId) throw new ForbiddenException('Access denied');

    const logs = await this.repository.findScanLogsByQrId(id);
    return logs.map((l) => ({
      id: l.id,
      qrCodeId: l.qrCodeId || undefined,
      entityId: l.entityId,
      entityType: l.entityType,
      verifierUserId: l.verifierUserId || undefined,
      validationResult: l.validationResult,
      failureReason: l.failureReason || undefined,
      deviceInfo: l.deviceInfo || undefined,
      ipAddress: l.ipAddress || undefined,
      location: l.location || undefined,
      platform: l.platform || undefined,
      scannedAt: l.scannedAt.toISOString(),
    }));
  }

  async searchQrs(query: string): Promise<QrResponseDto[]> {
    if (!query || query.trim().length === 0) return [];
    const qrs = await this.repository.searchQrs(query.trim());
    return qrs.map((q) => this.mapQr(q));
  }

  async getAnalytics(): Promise<QrAnalyticsResponseDto> {
    return this.repository.getAnalytics();
  }

  // ─── Bulk Operations ───────────────────────────────────────────────────────

  async bulkGenerate(userId: string, dto: BulkGenerateQrDto): Promise<QrResponseDto[]> {
    const results: QrResponseDto[] = [];
    if (!dto || !dto.items || !Array.isArray(dto.items)) return results;
    for (const item of dto.items) {
      try {
        const generated = await this.generateQr(userId, item);
        results.push(generated);
      } catch (err) {
        // Skip individual failure
      }
    }
    return results;
  }

  async bulkRotate(userId: string, dto: BulkQrActionDto, roles: string[] = []): Promise<{ processed: number; message: string }> {
    let count = 0;
    if (!dto || !dto.qrIds || !Array.isArray(dto.qrIds)) {
      return { processed: 0, message: 'Successfully rotated 0 QR codes' };
    }
    for (const id of dto.qrIds) {
      try {
        await this.rotateQr(userId, id, { reason: dto.reason }, roles);
        count++;
      } catch (err) {
        // Continue processing batch
      }
    }
    return { processed: count, message: `Successfully rotated ${count} QR codes` };
  }

  async bulkRevoke(userId: string, dto: BulkQrActionDto, roles: string[] = []): Promise<{ processed: number; message: string }> {
    let count = 0;
    if (!dto || !dto.qrIds || !Array.isArray(dto.qrIds)) {
      return { processed: 0, message: 'Successfully revoked 0 QR codes' };
    }
    for (const id of dto.qrIds) {
      try {
        await this.revokeQr(userId, id, { reason: dto.reason }, roles);
        count++;
      } catch (err) {
        // Continue processing batch
      }
    }
    return { processed: count, message: `Successfully revoked ${count} QR codes` };
  }

  async getDoctorScanHistory(verifierUserId: string, roles: string[] = []): Promise<QrScanLogItemDto[]> {
    const caller = await this.verifyCallerEligibility(verifierUserId, roles);
    const logs = await this.repository.findScanLogsByVerifier(verifierUserId);
    return Promise.all(logs.map(async (l) => {
      let subject: Partial<QrScanLogItemDto> = {};
      if (l.validationResult === 'VALID' && l.accessOutcome === 'ALLOWED' && Array.isArray(l.disclosedFields) && l.disclosedFields.includes('fullName')) {
        if (l.entityType === 'DEPENDENT_IDENTITY') {
          const member = await this.repository.findFamilyMemberForGuardian?.(l.entityId);
          const access = member?.patientProfile ? await this.evaluateReadOnlyDependentClinicalAccess({ ...caller, doctorUserId: verifierUserId, patientProfileId: member.patientProfileId, patientUserId: member.patientProfile.userId, familyMemberId: member.id }) : null;
          if (access?.granted && member && member.id === l.entityId && !member.archivedAt && member.status === 'ACTIVE') {
            subject = { patientName: member.fullName, bookingAccountId: member.patientProfileId, familyMemberId: member.id, recipientType: 'FAMILY_MEMBER', guardianName: member.patientProfile ? [member.patientProfile.firstName, member.patientProfile.lastName].filter(Boolean).join(' ') : undefined };
          }
        } else if (l.entityType === 'PATIENT_IDENTITY') {
          const patient = await this.repository.findPatientIdentityProfileById?.(l.entityId);
          const access = patient ? await this.evaluateReadOnlyClinicalAccess({ ...caller, doctorUserId: verifierUserId, patientProfileId: patient.id, patientUserId: patient.userId }) : null;
          if (access?.granted && patient?.id === l.entityId) subject = { patientName: [patient.firstName, patient.lastName].filter(Boolean).join(' '), bookingAccountId: patient.id, familyMemberId: null, recipientType: 'SELF' };
        }
      }
      return {
      ...subject,
      id: l.id,
      qrCodeId: l.qrCodeId || '',
      entityId: l.entityId,
      entityType: l.entityType,
      verifierUserId: l.verifierUserId || undefined,
      validationResult: l.validationResult,
      accessOutcome: l.accessOutcome || undefined,
      failureReason: l.failureReason || undefined,
      deviceInfo: l.deviceInfo || undefined,
      ipAddress: l.ipAddress || undefined,
      location: l.location || undefined,
      platform: l.platform || undefined,
      scannedAt: l.scannedAt.toISOString(),
    }; }));
  }
}
