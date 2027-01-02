import { Injectable, NotFoundException, ConflictException, BadRequestException } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { Prisma } from '@prisma/client';
import { IDoctorRepository } from '../../domain/repositories/doctor.repository.interface';
import {
  DoctorPatientsQueryDto,
  CreateDoctorPrescriptionDto,
  CreateDoctorVitalsDto,
  UpdatePrescriptionDto,
  CreateHospitalAdmissionDto,
} from '../../presentation/dto/doctor-patient-management.dto';
import { DoctorRegisterPatientDto } from '../../presentation/dto/doctor-register-patient.dto';
import {
  DoctorProfileEntity,
  DoctorQualificationEntity,
  DoctorCertificationEntity,
  DoctorExperienceEntity,
  DoctorDocumentEntity,
  DoctorScheduleSlotEntity,
  DoctorHistoryEntity,
  DoctorAuditLogEntity,
} from '../../domain/entities/doctor.entity';

@Injectable()
export class DoctorRepository implements IDoctorRepository {
  constructor(private readonly db: DatabaseService) {}

  async findProfileByUserId(userId: string): Promise<DoctorProfileEntity | null> {
    return (await this.db.doctorProfile.findUnique({
      where: { userId },
      include: {
        user: { select: { status: true } },
        qualifications: true,
        certifications: true,
        experiences: true,
        documents: { include: { medicalAttachment: true } },
        facilities: {
          where: { isActive: true },
          include: {
            facility: { select: { id: true, name: true, facilityType: true, facilityCode: true, city: true, state: true } },
            department: { select: { id: true, name: true } },
          },
        },
        history: { orderBy: { createdAt: 'desc' } },
      },
    })) as unknown as DoctorProfileEntity | null;
  }

  async createDoctor(data: any): Promise<DoctorProfileEntity> {
    const providerIdentifier = `DOC-360-${Date.now().toString().slice(-6)}`;
    const created = await this.db.doctorProfile.create({
      data: {
        userId: data.userId,
        fullName: data.fullName,
        gender: data.gender || null,
        dateOfBirth: data.dateOfBirth ? new Date(data.dateOfBirth) : null,
        profilePhotoUrl: data.profilePhotoUrl || null,
        digitalSignatureUrl: data.digitalSignatureUrl || null,
        biography: data.biography || null,
        professionalSummary: data.professionalSummary || null,
        yearsOfExperience: data.yearsOfExperience || 0,
        primarySpecialization: data.primarySpecialization,
        secondarySpecializations: data.secondarySpecializations || [],
        clinicalPracticeType:
          data.clinicalPracticeType ||
          (/veterin/i.test(`${data.primarySpecialization || ''} ${data.medicalCouncil || ''}`)
            ? 'VETERINARY_MEDICINE'
            : 'HUMAN_HEALTHCARE'),
        medicalCouncil: data.medicalCouncil,
        registrationNumber: data.registrationNumber,
        licenseNumber: data.licenseNumber,
        providerIdentifier,
        registrationState: data.registrationState || null,
        registrationCountry: data.registrationCountry || null,
        registrationIssueDate: data.registrationIssueDate ? new Date(data.registrationIssueDate) : null,
        registrationExpiryDate: data.registrationExpiryDate ? new Date(data.registrationExpiryDate) : null,
        verificationStatus: 'PENDING',
        department: data.department || null,
        subSpecializations: data.subSpecializations || [],
        clinicalInterests: data.clinicalInterests || [],
        servicesOffered: data.servicesOffered || [],
        languagesSpoken: data.languagesSpoken || [],
        emergencyPhone: data.emergencyPhone || null,
        officeAddress: data.officeAddress ? String(data.officeAddress).trim() || null : null,
        deaLicense: data.deaLicense ? String(data.deaLicense).trim() || null : null,
        educationCredit: data.educationCredit ? String(data.educationCredit).trim() || null : null,
        certificationsText: data.certificationsText ? String(data.certificationsText).trim() || null : null,
        npdbLetters: data.npdbLetters ? String(data.npdbLetters).trim() || null : null,
        personalNpi: data.personalNpi ? String(data.personalNpi).trim() || null : null,
        groupNpi: data.groupNpi ? String(data.groupNpi).trim() || null : null,
        einNumber: data.einNumber ? String(data.einNumber).trim() || null : null,
      },
      include: {
        qualifications: true,
        certifications: true,
        experiences: true,
        documents: true,
        history: true,
      },
    });

    await this.createHistory(created.id, {
      action: 'REGISTERED',
      newStatus: 'PENDING',
      reason: 'Initial master doctor profile registration',
      performedBy: data.userId,
    });

    return created as unknown as DoctorProfileEntity;
  }

  async findDoctorById(id: string, includeDeleted = false): Promise<DoctorProfileEntity | null> {
    return (await this.db.doctorProfile.findFirst({
      where: { id, ...(includeDeleted ? {} : { isDeleted: false }) },
      include: {
        user: { select: { status: true } },
        qualifications: true,
        certifications: true,
        experiences: true,
        documents: { include: { medicalAttachment: true } },
        facilities: {
          where: { isActive: true },
          include: {
            facility: { select: { id: true, name: true, facilityType: true, facilityCode: true, city: true, state: true } },
            department: { select: { id: true, name: true } },
          },
        },
        history: { orderBy: { createdAt: 'desc' } },
      },
    })) as unknown as DoctorProfileEntity | null;
  }

  async findDoctorByRegistrationNumber(registrationNumber: string): Promise<DoctorProfileEntity | null> {
    return (await this.db.doctorProfile.findUnique({
      where: { registrationNumber },
    })) as unknown as DoctorProfileEntity | null;
  }

  async findDoctorByLicenseNumber(licenseNumber: string): Promise<DoctorProfileEntity | null> {
    return (await this.db.doctorProfile.findUnique({
      where: { licenseNumber },
    })) as unknown as DoctorProfileEntity | null;
  }

  async findDoctorByProviderIdentifier(providerIdentifier: string): Promise<DoctorProfileEntity | null> {
    return (await this.db.doctorProfile.findUnique({
      where: { providerIdentifier },
    })) as unknown as DoctorProfileEntity | null;
  }

  private buildVerifiedDirectoryCriteria(practiceType?: string) {
    const criteria: any = {
      verificationStatus: 'VERIFIED' as const,
      user: { status: 'ACTIVE' as const },
    };
    if (practiceType && practiceType !== 'ALL') {
      criteria.clinicalPracticeType = practiceType;
    }
    return criteria;
  }

  async getVerifiedCategoryCounts(): Promise<{
    all: number;
    medical: number;
    veterinary: number;
    dental: number;
    vision: number;
    byPracticeType: Record<string, number>;
  }> {
    const rows = await this.db.doctorProfile.findMany({
      where: {
        isDeleted: false,
        verificationStatus: 'VERIFIED',
        user: { status: 'ACTIVE' },
      },
      select: {
        clinicalPracticeType: true,
        primarySpecialization: true,
        department: true,
      },
    });

    const byPracticeType: Record<string, number> = {};
    let medical = 0;
    let veterinary = 0;
    let dental = 0;
    let vision = 0;

    for (const r of rows) {
      const pt = r.clinicalPracticeType || 'HUMAN_HEALTHCARE';
      byPracticeType[pt] = (byPracticeType[pt] || 0) + 1;
      if (pt === 'VETERINARY_MEDICINE') {
        veterinary += 1;
      } else {
        medical += 1;
        const spec = `${r.primarySpecialization || ''} ${r.department || ''}`.toLowerCase();
        if (spec.includes('dent')) dental += 1;
        if (spec.includes('opt') || spec.includes('vision') || spec.includes('eye') || spec.includes('ophthalm')) vision += 1;
      }
    }

    return {
      all: rows.length,
      medical,
      veterinary,
      dental,
      vision,
      byPracticeType,
    };
  }

  async findDoctors(
    includeDeleted = false,
    page = 1,
    limit = 50,
    filterVerified = false,
    practiceType?: string,
  ): Promise<DoctorProfileEntity[]> {
    const safeLimit = Math.min(Math.max(1, limit || 50), 100);
    const safePage = Math.max(1, page || 1);
    const skip = (safePage - 1) * safeLimit;

    const where: any = includeDeleted ? {} : { isDeleted: false };
    if (filterVerified) {
      Object.assign(where, this.buildVerifiedDirectoryCriteria(practiceType));
    } else if (practiceType && practiceType !== 'ALL') {
      where.clinicalPracticeType = practiceType;
    }

    return (await this.db.doctorProfile.findMany({
      where,
      include: {
        qualifications: true,
        certifications: true,
        experiences: true,
        documents: true,
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: safeLimit,
      skip,
    })) as unknown as DoctorProfileEntity[];
  }

  async findPendingDoctors(): Promise<DoctorProfileEntity[]> {
    return (await this.db.doctorProfile.findMany({
      where: { verificationStatus: 'PENDING', isDeleted: false },
      include: { qualifications: true, documents: true },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 50,
    })) as unknown as DoctorProfileEntity[];
  }

  async updateDoctor(id: string, data: any): Promise<DoctorProfileEntity> {
    return (await this.db.doctorProfile.update({
      where: { id },
      data: {
        fullName: data.fullName || undefined,
        gender: data.gender || undefined,
        dateOfBirth: data.dateOfBirth ? new Date(data.dateOfBirth) : undefined,
        profilePhotoUrl: data.profilePhotoUrl || undefined,
        digitalSignatureUrl: data.digitalSignatureUrl || undefined,
        biography: data.biography || undefined,
        professionalSummary: data.professionalSummary || undefined,
        yearsOfExperience: data.yearsOfExperience ?? undefined,
        primarySpecialization: data.primarySpecialization || undefined,
        secondarySpecializations: data.secondarySpecializations || undefined,
        clinicalPracticeType: data.clinicalPracticeType || undefined,
        medicalCouncil: data.medicalCouncil || undefined,
        registrationNumber: data.registrationNumber || undefined,
        licenseNumber: data.licenseNumber || undefined,
        registrationState: data.registrationState || undefined,
        registrationCountry: data.registrationCountry || undefined,
        registrationIssueDate: data.registrationIssueDate ? new Date(data.registrationIssueDate) : undefined,
        registrationExpiryDate:
          data.registrationExpiryDate !== undefined
            ? (data.registrationExpiryDate
                ? new Date(
                    /^\d{4}-\d{2}-\d{2}$/.test(String(data.registrationExpiryDate).trim())
                      ? `${String(data.registrationExpiryDate).trim()}T00:00:00.000Z`
                      : data.registrationExpiryDate,
                  )
                : null)
            : undefined,
        verificationStatus: data.verificationStatus as any || undefined,
        verificationNotes: data.verificationNotes || undefined,
        verifiedBy: data.verifiedBy || undefined,
        verifiedAt: data.verifiedAt ? new Date(data.verifiedAt) : undefined,
        department: data.department || undefined,
        subSpecializations: data.subSpecializations || undefined,
        clinicalInterests: data.clinicalInterests || undefined,
        servicesOffered: data.servicesOffered || undefined,
        languagesSpoken: data.languagesSpoken || undefined,
        emergencyPhone: data.emergencyPhone || undefined,
        officeAddress:
          data.officeAddress !== undefined
            ? (String(data.officeAddress ?? '').trim() || null)
            : undefined,
        isDeleted: data.isDeleted ?? undefined,
        deletedAt: data.deletedAt || undefined,
      },
      include: {
        user: { select: { status: true } },
        qualifications: true,
        certifications: true,
        experiences: true,
        documents: { include: { medicalAttachment: true } },
        facilities: {
          where: { isActive: true },
          include: {
            facility: { select: { id: true, name: true, facilityType: true, facilityCode: true, city: true, state: true } },
            department: { select: { id: true, name: true } },
          },
        },
        history: { orderBy: { createdAt: 'desc' } },
      },
    })) as unknown as DoctorProfileEntity;
  }

  async updateProfessionalCredentials(
    id: string,
    data: {
      deaLicense?: string | null;
      educationCredit?: string | null;
      certificationsText?: string | null;
      npdbLetters?: string | null;
      personalNpi?: string | null;
      groupNpi?: string | null;
      einNumber?: string | null;
    },
  ): Promise<DoctorProfileEntity> {
    const updateData: Record<string, string | null> = {};
    const keys: Array<keyof typeof data> = [
      'deaLicense',
      'educationCredit',
      'certificationsText',
      'npdbLetters',
      'personalNpi',
      'groupNpi',
      'einNumber',
    ];
    for (const key of keys) {
      if (data[key] !== undefined) {
        const raw = data[key];
        const trimmed = raw === null ? '' : String(raw).trim();
        updateData[key] = trimmed.length > 0 ? trimmed : null;
      }
    }

    return (await this.db.doctorProfile.update({
      where: { id },
      data: updateData,
      include: {
        user: { select: { status: true } },
        qualifications: true,
        certifications: true,
        experiences: true,
        documents: { include: { medicalAttachment: true } },
        facilities: {
          where: { isActive: true },
          include: {
            facility: { select: { id: true, name: true, facilityType: true, facilityCode: true, city: true, state: true } },
            department: { select: { id: true, name: true } },
          },
        },
        history: { orderBy: { createdAt: 'desc' } },
      },
    })) as unknown as DoctorProfileEntity;
  }

  async softDeleteDoctor(id: string): Promise<void> {
    await this.db.doctorProfile.update({
      where: { id },
      data: { isDeleted: true, deletedAt: new Date() },
    });
  }

  async searchDoctors(query: string, filterVerified = false, practiceType?: string): Promise<DoctorProfileEntity[]> {
    const q = query.toLowerCase();
    const where: any = {
      isDeleted: false,
      OR: [
        { fullName: { contains: q, mode: 'insensitive' } },
        { registrationNumber: { contains: q, mode: 'insensitive' } },
        { licenseNumber: { contains: q, mode: 'insensitive' } },
        { primarySpecialization: { contains: q, mode: 'insensitive' } },
        { department: { contains: q, mode: 'insensitive' } },
      ],
    };
    if (filterVerified) {
      Object.assign(where, this.buildVerifiedDirectoryCriteria(practiceType));
    } else if (practiceType && practiceType !== 'ALL') {
      where.clinicalPracticeType = practiceType;
    }
    return (await this.db.doctorProfile.findMany({
      where,
      include: { qualifications: true, documents: true },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 50,
    })) as unknown as DoctorProfileEntity[];
  }

  async addQualification(doctorProfileId: string, data: any): Promise<DoctorQualificationEntity> {
    return (await this.db.doctorQualification.create({
      data: {
        doctorProfileId,
        degreeName: data.degreeName,
        instituteName: data.instituteName,
        passingYear: data.passingYear,
        specialization: data.specialization || null,
      },
    })) as unknown as DoctorQualificationEntity;
  }

  async addCertification(doctorProfileId: string, data: any): Promise<DoctorCertificationEntity> {
    return (await this.db.doctorCertification.create({
      data: {
        doctorProfileId,
        title: data.title,
        issuingAuthority: data.issuingAuthority,
        issueDate: data.issueDate ? new Date(data.issueDate) : null,
        expiryDate: data.expiryDate ? new Date(data.expiryDate) : null,
      },
    })) as unknown as DoctorCertificationEntity;
  }

  async addExperience(doctorProfileId: string, data: any): Promise<DoctorExperienceEntity> {
    return (await this.db.doctorExperience.create({
      data: {
        doctorProfileId,
        designation: data.designation,
        hospitalName: data.hospitalName,
        startDate: new Date(data.startDate),
        endDate: data.endDate ? new Date(data.endDate) : null,
        isCurrent: data.isCurrent ?? false,
      },
    })) as unknown as DoctorExperienceEntity;
  }

  async attachDocument(doctorProfileId: string, data: any): Promise<DoctorDocumentEntity> {
    return (await this.db.doctorDocument.create({
      data: {
        doctorProfileId,
        documentType: data.documentType,
        medicalAttachmentId: data.medicalAttachmentId || null,
        verificationStatus: 'PENDING',
      },
      include: { medicalAttachment: true },
    })) as unknown as DoctorDocumentEntity;
  }

  async findDocumentsByDoctorId(doctorProfileId: string): Promise<DoctorDocumentEntity[]> {
    return (await this.db.doctorDocument.findMany({
      where: { doctorProfileId },
      include: { medicalAttachment: true },
      orderBy: { createdAt: 'desc' },
    })) as unknown as DoctorDocumentEntity[];
  }

  async findDocumentById(docId: string): Promise<DoctorDocumentEntity | null> {
    return (await this.db.doctorDocument.findUnique({
      where: { id: docId },
      include: { medicalAttachment: true },
    })) as unknown as DoctorDocumentEntity | null;
  }

  async deleteDocument(docId: string): Promise<void> {
    await this.db.doctorDocument.delete({
      where: { id: docId },
    });
  }

  async assignPrimaryFacility(doctorId: string, facilityId: string): Promise<void> {
    const facility = await this.db.facility.findUnique({ where: { id: facilityId } });
    if (!facility) return;
    await this.db.doctorFacility.upsert({
      where: {
        doctorId_facilityId: {
          doctorId,
          facilityId,
        },
      },
      update: {
        assignmentType: 'PRIMARY',
        isActive: true,
      },
      create: {
        doctorId,
        facilityId,
        assignmentType: 'PRIMARY',
        privileges: [],
        startDate: new Date(),
        isActive: true,
      },
    });
  }

  async findSlotsByDoctorId(doctorProfileId: string): Promise<DoctorScheduleSlotEntity[]> {
    return (await this.db.doctorScheduleSlot.findMany({
      where: { doctorProfileId },
      orderBy: { startTime: 'asc' },
    })) as unknown as DoctorScheduleSlotEntity[];
  }

  async createHistory(doctorProfileId: string, data: {
    action: string;
    previousStatus?: string;
    newStatus: string;
    reason?: string;
    performedBy?: string;
  }): Promise<DoctorHistoryEntity> {
    return (await this.db.doctorHistory.create({
      data: {
        doctorProfileId,
        action: data.action,
        previousStatus: data.previousStatus || null,
        newStatus: data.newStatus,
        reason: data.reason || null,
        performedBy: data.performedBy || null,
      },
    })) as unknown as DoctorHistoryEntity;
  }

  async findHistoryByDoctorId(doctorProfileId: string): Promise<DoctorHistoryEntity[]> {
    return (await this.db.doctorHistory.findMany({
      where: { doctorProfileId },
      orderBy: { createdAt: 'desc' },
    })) as unknown as DoctorHistoryEntity[];
  }

  async createAuditLog(data: {
    doctorProfileId: string;
    action: string;
    performedBy?: string;
    details?: string;
  }): Promise<DoctorAuditLogEntity> {
    return (await this.db.doctorAuditLog.create({
      data: {
        doctorProfileId: data.doctorProfileId,
        action: data.action,
        performedBy: data.performedBy || null,
        details: data.details || null,
      },
    })) as unknown as DoctorAuditLogEntity;
  }

  async getStatistics() {
    const totalDoctors = await this.db.doctorProfile.count({ where: { isDeleted: false } });
    const verifiedDoctors = await this.db.doctorProfile.count({ where: { verificationStatus: 'VERIFIED', isDeleted: false } });
    const pendingDoctors = await this.db.doctorProfile.count({ where: { verificationStatus: 'PENDING', isDeleted: false } });
    const suspendedDoctors = await this.db.doctorProfile.count({ where: { verificationStatus: 'SUSPENDED', isDeleted: false } });

    return {
      totalDoctors,
      verifiedDoctors,
      pendingDoctors,
      suspendedDoctors,
    };
  }

  async findPatientProfileById(patientProfileId: string): Promise<any | null> {
    return this.db.patientProfile.findFirst({
      where: {
        OR: [
          { id: patientProfileId },
          { userId: patientProfileId },
        ],
      },
      include: {
        user: {
          select: {
            id: true,
            email: true,
            phone: true,
            status: true,
          },
        },
      },
    });
  }

  async getDoctorActiveFacilityIds(doctorId: string): Promise<string[]> {
    const facilities = await this.db.doctorFacility.findMany({
      where: { doctorId, isActive: true },
      select: { facilityId: true },
    });
    return facilities.map((f) => f.facilityId);
  }

  async getUserFacilityIds(userId: string): Promise<string[]> {
    const staff = await this.db.staffMember.findFirst({
      where: { userId, isDeleted: false },
      select: { primaryFacilityId: true, secondaryFacilityId: true },
    });
    if (!staff) return [];
    const ids: string[] = [];
    if (staff.primaryFacilityId) ids.push(staff.primaryFacilityId);
    if (staff.secondaryFacilityId) ids.push(staff.secondaryFacilityId);
    return ids;
  }

  async verifyDoctorPatientAccess(
    doctorId: string,
    doctorUserId: string,
    patientProfileId: string,
    activeFacilityIds: string[],
    options?: {
      includeAppointment?: boolean;
      recordId?: string;
      familyMemberId?: string | null;
    },
  ): Promise<{
    isAuthorized: boolean;
    authSource?: string;
    scopeRecordId?: string;
    scopedRecordIds?: string[];
    reason?: string;
  }> {
    const patientIds = [patientProfileId];
    let patient: { id: string; userId: string } | null = null;
    if (this.db.patientProfile?.findFirst) {
      patient = await this.db.patientProfile.findFirst({
        where: {
          OR: [{ id: patientProfileId }, { userId: patientProfileId }],
        },
        select: { id: true, userId: true },
      });
    } else if (this.db.patientProfile?.findUnique) {
      patient = await this.db.patientProfile.findUnique({
        where: { id: patientProfileId },
        select: { id: true, userId: true },
      });
    }
    if (patient) {
      if (patient.id && !patientIds.includes(patient.id)) patientIds.push(patient.id);
      if (patient.userId && !patientIds.includes(patient.userId)) patientIds.push(patient.userId);
    }

    const doctorIdentifiers = [doctorId, doctorUserId].filter(Boolean);
    const now = new Date();
    const targetFmId = options?.familyMemberId !== undefined ? (options.familyMemberId || null) : undefined;
    const patientFmRows = this.db.familyMember?.findMany
      ? await this.db.familyMember.findMany({
          where: { patientProfileId: patient?.id || patientProfileId },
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

    // 1. Check Active Patient Security Consent (GRANTED, not withdrawn, not expired)
    const activeConsent = this.db.securityConsentRecord?.findFirst
      ? await this.db.securityConsentRecord.findFirst({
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
                  {
                    authorizedFacilityId: { in: activeFacilityIds },
                    OR: [
                      { authorizedDoctorId: null },
                      { authorizedDoctorId: { in: doctorIdentifiers } },
                    ],
                  },
                ],
              },
              consentScopeFilter,
            ],
          },
          orderBy: { createdAt: 'desc' },
        })
      : null;

    if (activeConsent) {
      const purpose = String((activeConsent as any).purpose || '');
      const evRef = (activeConsent as any).evidenceReference || null;
      const isWrongMemberScope =
        typeof targetFmId === 'string' && targetFmId.length > 0
          ? (purpose.startsWith('FAMILY_MEMBER_SHARE:') && purpose !== `FAMILY_MEMBER_SHARE:${targetFmId}`) ||
            (evRef && evRef !== targetFmId && patientFmIds.includes(evRef))
          : purpose.startsWith('FAMILY_MEMBER_SHARE:') || (evRef && patientFmIds.includes(evRef));
      if (!isWrongMemberScope) {
        return {
          isAuthorized: true,
          authSource: 'CONSENT',
          scopeRecordId: undefined,
        };
      }
    }

    // 2. Check Active Patient Referral (ACCEPTED / IN_PROGRESS, not expired)
    const activeReferral = this.db.patientReferral?.findFirst
      ? await this.db.patientReferral.findFirst({
          where: {
            patientId: { in: patientIds },
            isDeleted: false,
            ...(targetFmId !== undefined ? { familyMemberId: targetFmId } : {}),
            status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
            OR: [{ expiresAt: null }, { expiresAt: { gte: now } }],
            AND: [
              {
                OR: [
                  { referringDoctorId: { in: doctorIdentifiers } },
                  { receivingDoctorId: { in: doctorIdentifiers } },
                  {
                    receivingFacilityId: { in: activeFacilityIds },
                    OR: [
                      { receivingDoctorId: null },
                      { receivingDoctorId: { in: doctorIdentifiers } },
                    ],
                  },
                ],
              },
            ],
          },
          orderBy: { createdAt: 'desc' },
        })
      : null;

    if (activeReferral) {
      if (activeReferral.accessScope === 'ALL_RECORDS') {
        return {
          isAuthorized: true,
          authSource: 'REFERRAL',
          scopeRecordId: undefined,
        };
      }
      if (activeReferral.medicalRecordId) {
        return {
          isAuthorized: true,
          authSource: 'REFERRAL',
          scopeRecordId: activeReferral.medicalRecordId,
        };
      }
    }

    // 3. Check Active RecordShareGrant (not revoked, not expired, scoped to granted medicalRecordIds)
    if (this.db.recordShareGrant?.findMany) {
      const shareGrants = await this.db.recordShareGrant.findMany({
        where: {
          isRevoked: false,
          revokedAt: null,
          expiresAt: { gt: now },
          medicalRecord: {
            patientProfileId: { in: patientIds },
            isDeleted: false,
            status: { not: 'ARCHIVED' },
            ...(targetFmId !== undefined ? { familyMemberId: targetFmId } : {}),
          },
          OR: [
            { recipientType: 'DOCTOR', recipientTarget: { in: doctorIdentifiers } },
            ...(activeFacilityIds.length > 0
              ? [{ recipientType: 'FACILITY', recipientTarget: { in: activeFacilityIds } }]
              : []),
          ],
        },
        select: { medicalRecordId: true },
      });

      const scopedRecordIds = Array.from(
        new Set((shareGrants || []).map((g: any) => g.medicalRecordId).filter(Boolean)),
      ) as string[];

      if (scopedRecordIds.length > 0) {
        if (!options?.recordId || scopedRecordIds.includes(options.recordId)) {
          return {
            isAuthorized: true,
            authSource: 'SHARE_GRANT',
            scopeRecordId: scopedRecordIds.length === 1 ? scopedRecordIds[0] : undefined,
            scopedRecordIds,
          };
        }
      }
    }

    // 4. Optional Clinical Relationship via Active Appointment (NEVER used for EHR Vault access, NEVER includes NO_SHOW/CANCELLED)
    if (options?.includeAppointment && this.db.appointment?.findFirst) {
      const activeAppointment = await this.db.appointment.findFirst({
        where: {
          patientProfileId: { in: patientIds },
          doctorProfileId: { in: doctorIdentifiers },
          isDeleted: false,
          ...(targetFmId !== undefined ? { familyMemberId: targetFmId } : {}),
          status: { in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'] },
        },
        orderBy: { appointmentDate: 'desc' },
      });
      if (activeAppointment) {
        return {
          isAuthorized: true,
          authSource: 'APPOINTMENT',
          scopeRecordId: undefined,
        };
      }
    }

    // Historical authorship (MedicalRecord.createdById) is strictly REMOVED as an authorization pathway.

    const failureReason = activeReferral && activeReferral.accessScope !== 'ALL_RECORDS' && !activeReferral.medicalRecordId
      ? 'Referral does not have an attached medical record or explicit clinical access scope'
      : 'No active referral with valid scope or active consent designated for doctor/facility found';

    return {
      isAuthorized: false,
      reason: failureReason,
    };
  }

  async findPatientMedicalRecords(
    patientProfileId: string,
    options: {
      page?: number;
      limit?: number;
      status?: string;
      startDate?: Date;
      endDate?: Date;
      includeArchived?: boolean;
      scopedRecordId?: string;
      scopedRecordIds?: string[];
      skipPagination?: boolean;
      excludePet?: boolean;
      familyMemberId?: string | null;
    },
  ): Promise<{ items: any[]; total: number }> {
    const safePage = Math.max(1, options.page || 1);
    const safeLimit = Math.min(Math.max(1, options.limit || 20), 100);
    const skip = (safePage - 1) * safeLimit;

    const targetPatientIds = [patientProfileId];
    try {
      const pat = await this.db.patientProfile.findFirst({
        where: { OR: [{ id: patientProfileId }, { userId: patientProfileId }] },
        select: { id: true, userId: true },
      });
      if (pat) {
        if (pat.id && !targetPatientIds.includes(pat.id)) targetPatientIds.push(pat.id);
        if (pat.userId && !targetPatientIds.includes(pat.userId)) targetPatientIds.push(pat.userId);
      }
    } catch {}

    const where: any = {
      patientProfileId: targetPatientIds.length > 1 ? { in: targetPatientIds } : patientProfileId,
      isDeleted: false,
      ...(options.includeArchived ? {} : { status: { not: 'ARCHIVED' } }),
      ...(options.familyMemberId !== undefined ? { familyMemberId: options.familyMemberId || null } : {}),
    };

    if (options.scopedRecordIds && options.scopedRecordIds.length > 0) {
      where.id = { in: options.scopedRecordIds };
    } else if (options.scopedRecordId) {
      where.id = options.scopedRecordId;
    }

    if (options.status) {
      where.status = options.status;
    }

    if (options.startDate || options.endDate) {
      where.createdAt = {};
      if (options.startDate) where.createdAt.gte = options.startDate;
      if (options.endDate) where.createdAt.lte = options.endDate;
    }

    if (options.excludePet) {
      where.AND = [
        ...(where.AND || []),
        { petId: null },
        {
          encounters: {
            none: {
              encounterType: {
                in: ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'],
              },
            },
          },
        },
        {
          attachments: {
            none: {
              isDeleted: false,
              category: {
                in: ['PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'],
              },
            },
          },
        },
        {
          NOT: {
            OR: [
              {
                AND: [
                  { attachments: { some: { isDeleted: false } } },
                  { attachments: { every: { category: 'INSURANCE_DOCUMENT' } } },
                ],
              },
              {
                AND: [
                  { clinicalNotes: { contains: '[OCR-VERIFIED:' } },
                  { clinicalNotes: { contains: 'policyNumber:' } },
                ],
              },
              { title: { contains: 'veterinary', mode: 'insensitive' } },
              { title: { contains: 'animal clinic', mode: 'insensitive' } },
              { title: { contains: 'animal hospital', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'Species: Canine', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'Species: Feline', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'Patient ID: PET-', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'veterinary hospital', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'animal clinic', mode: 'insensitive' } },
            ],
          },
        },
      ];
    }

    const include = {
      encounters: true,
      diagnoses: true,
      vitalSigns: true,
      procedures: true,
      addenda: { orderBy: { createdAt: 'asc' as const } },
      attachments: {
        where: { isDeleted: false },
        select: {
          id: true,
          medicalRecordId: true,
          patientProfileId: true,
          fileName: true,
          originalName: true,
          fileSize: true,
          mimeType: true,
          category: true,
          storageUrl: true,
          checksum: true,
          version: true,
          isDeleted: true,
          virusScanStatus: true,
          createdAt: true,
          updatedAt: true,
        },
      },
    };

    if (options.skipPagination) {
      const records = await this.db.medicalRecord.findMany({
        where,
        orderBy: [
          { createdAt: 'desc' },
          { id: 'desc' },
        ],
        include,
      });
      return { total: records.length, items: records };
    }

    const [total, records] = await Promise.all([
      this.db.medicalRecord.count({ where }),
      this.db.medicalRecord.findMany({
        where,
        skip,
        take: safeLimit,
        orderBy: [
          { createdAt: 'desc' },
          { id: 'desc' },
        ],
        include,
      }),
    ]);

    return { total, items: records };
  }

  async getPatientTimeline(
    patientProfileId: string,
    options: {
      page?: number;
      limit?: number;
      scopedRecordId?: string;
      scopedRecordIds?: string[];
      excludePet?: boolean;
      familyMemberId?: string | null;
    },
  ): Promise<{ items: any[]; total: number }> {
    const safePage = Math.max(1, options.page || 1);
    const safeLimit = Math.min(Math.max(1, options.limit || 20), 100);
    const skip = (safePage - 1) * safeLimit;

    const effectiveScopedIds =
      options.scopedRecordIds && options.scopedRecordIds.length > 0
        ? options.scopedRecordIds
        : options.scopedRecordId
          ? [options.scopedRecordId]
          : undefined;

    const recordWhere: any = {
      patientProfileId,
      isDeleted: false,
      ...(options.familyMemberId !== undefined ? { familyMemberId: options.familyMemberId || null } : {}),
    };
    if (effectiveScopedIds) {
      recordWhere.id = effectiveScopedIds.length === 1 ? effectiveScopedIds[0] : { in: effectiveScopedIds };
    }
    if (options.excludePet) {
      recordWhere.AND = [
        ...(recordWhere.AND || []),
        { petId: null },
        {
          encounters: {
            none: {
              encounterType: {
                in: ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'],
              },
            },
          },
        },
        {
          attachments: {
            none: {
              isDeleted: false,
              category: {
                in: ['PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'],
              },
            },
          },
        },
        {
          NOT: {
            OR: [
              {
                AND: [
                  { attachments: { some: { isDeleted: false } } },
                  { attachments: { every: { category: 'INSURANCE_DOCUMENT' } } },
                ],
              },
              {
                AND: [
                  { clinicalNotes: { contains: '[OCR-VERIFIED:' } },
                  { clinicalNotes: { contains: 'policyNumber:' } },
                ],
              },
              { title: { contains: 'veterinary', mode: 'insensitive' } },
              { title: { contains: 'animal clinic', mode: 'insensitive' } },
              { title: { contains: 'animal hospital', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'Species: Canine', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'Species: Feline', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'Patient ID: PET-', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'veterinary hospital', mode: 'insensitive' } },
              { clinicalNotes: { contains: 'animal clinic', mode: 'insensitive' } },
            ],
          },
        },
      ];
    }

    const attachmentWhere: any = {
      patientProfileId,
      isDeleted: false,
      ...(options.familyMemberId !== undefined ? { familyMemberId: options.familyMemberId || null } : {}),
      ...(effectiveScopedIds
        ? {
            medicalRecordId:
              effectiveScopedIds.length === 1 ? effectiveScopedIds[0] : { in: effectiveScopedIds },
          }
        : {}),
    };
    if (options.excludePet) {
      attachmentWhere.AND = [
        ...(attachmentWhere.AND || []),
        {
          category: {
            notIn: ['PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'],
          },
        },
        {
          OR: [
            { medicalRecordId: null },
            {
              medicalRecord: {
                petId: null,
                encounters: {
                  none: {
                    encounterType: {
                      in: ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'],
                    },
                  },
                },
              },
            },
          ],
        },
      ];
    }

    const [totalRecords, totalAttachments] = await Promise.all([
      this.db.medicalRecord.count({ where: recordWhere }),
      this.db.medicalAttachment.count({
        where: attachmentWhere,
      }),
    ]);

    const globalTotal = totalRecords + totalAttachments;

    if (globalTotal === 0 || skip >= globalTotal) {
      return { total: globalTotal, items: [] };
    }

    let timelineItems: any[] = [];

    if (typeof (this.db as any).$queryRaw === 'function' && (!effectiveScopedIds || effectiveScopedIds.length <= 1)) {
      const recordFmSql =
        options.familyMemberId === undefined
          ? Prisma.empty
          : options.familyMemberId
            ? Prisma.sql`AND medical_records.family_member_id = ${options.familyMemberId}`
            : Prisma.sql`AND medical_records.family_member_id IS NULL`;

      const attachmentFmSql =
        options.familyMemberId === undefined
          ? Prisma.empty
          : options.familyMemberId
            ? Prisma.sql`AND medical_attachments.family_member_id = ${options.familyMemberId}`
            : Prisma.sql`AND medical_attachments.family_member_id IS NULL`;

      const recordExcludePetSql = options.excludePet
        ? Prisma.sql`
            AND medical_records.pet_id IS NULL
            AND NOT EXISTS (
              SELECT 1 FROM medical_encounters me
              WHERE me.medical_record_id = medical_records.id
                AND UPPER(COALESCE(me.encounter_type, '')) IN ('PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD')
            )
            AND NOT EXISTS (
              SELECT 1 FROM medical_attachments ma2
              WHERE ma2.medical_record_id = medical_records.id
                AND ma2.is_deleted = false
                AND ma2.category::text IN ('PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD')
            )
            AND COALESCE(medical_records.title, '') !~* '\m(veterinary|animal\s+clinic|animal\s+hospital)\M'
            AND COALESCE(medical_records.clinical_notes, '') !~* '\m(Species:\s*(Canine|Feline|Avian|Equine|Rabbit|Reptile)|Patient\s+ID:\s*PET-|prescribingDoctor:.*\mDVM\M|veterinary\s+hospital|animal\s+clinic)\M'
          `
        : Prisma.empty;

      const attachmentExcludePetSql = options.excludePet
        ? Prisma.sql`
            AND medical_attachments.category::text NOT IN ('PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD')
            AND (
              medical_attachments.medical_record_id IS NULL
              OR (
                NOT EXISTS (
                  SELECT 1 FROM medical_records mr_pet
                  WHERE mr_pet.id = medical_attachments.medical_record_id
                    AND (
                      mr_pet.pet_id IS NOT NULL
                      OR COALESCE(mr_pet.title, '') ~* '\m(veterinary|animal\s+clinic|animal\s+hospital)\M'
                      OR COALESCE(mr_pet.clinical_notes, '') ~* '\m(Species:\s*(Canine|Feline|Avian|Equine|Rabbit|Reptile)|Patient\s+ID:\s*PET-|prescribingDoctor:.*\mDVM\M|veterinary\s+hospital|animal\s+clinic)\M'
                    )
                )
                AND NOT EXISTS (
                  SELECT 1 FROM medical_encounters me2
                  WHERE me2.medical_record_id = medical_attachments.medical_record_id
                    AND UPPER(COALESCE(me2.encounter_type, '')) IN ('PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD')
                )
              )
            )
          `
        : Prisma.empty;

      const rows = options.scopedRecordId
        ? await (this.db as any).$queryRaw(Prisma.sql`
            SELECT 
              id,
              item_type,
              title,
              item_date,
              status,
              summary,
              category,
              file_name,
              original_name,
              file_size,
              mime_type,
              storage_url,
              medical_record_id,
              virus_scan_status
            FROM (
              SELECT 
                id,
                'MEDICAL_RECORD' AS item_type,
                title,
                created_at AS item_date,
                status::text AS status,
                COALESCE(chief_complaint, clinical_notes) AS summary,
                NULL::text AS category,
                NULL::text AS file_name,
                NULL::text AS original_name,
                NULL::integer AS file_size,
                NULL::text AS mime_type,
                NULL::text AS storage_url,
                NULL::text AS medical_record_id,
                NULL::text AS virus_scan_status
              FROM medical_records
              WHERE patient_profile_id = ${patientProfileId} AND id = ${options.scopedRecordId} AND is_deleted = false ${recordFmSql} ${recordExcludePetSql}

              UNION ALL

              SELECT 
                id,
                'ATTACHMENT' AS item_type,
                file_name AS title,
                created_at AS item_date,
                NULL::text AS status,
                NULL::text AS summary,
                category::text AS category,
                file_name,
                original_name,
                file_size,
                mime_type,
                storage_url,
                medical_record_id,
                virus_scan_status
              FROM medical_attachments
              WHERE patient_profile_id = ${patientProfileId} AND medical_record_id = ${options.scopedRecordId} AND is_deleted = false ${attachmentFmSql} ${attachmentExcludePetSql}
            ) timeline
            ORDER BY item_date DESC, id DESC
            LIMIT ${safeLimit} OFFSET ${skip}
          `)
        : await (this.db as any).$queryRaw(Prisma.sql`
            SELECT 
              id,
              item_type,
              title,
              item_date,
              status,
              summary,
              category,
              file_name,
              original_name,
              file_size,
              mime_type,
              storage_url,
              medical_record_id,
              virus_scan_status
            FROM (
              SELECT 
                id,
                'MEDICAL_RECORD' AS item_type,
                title,
                created_at AS item_date,
                status::text AS status,
                COALESCE(chief_complaint, clinical_notes) AS summary,
                NULL::text AS category,
                NULL::text AS file_name,
                NULL::text AS original_name,
                NULL::integer AS file_size,
                NULL::text AS mime_type,
                NULL::text AS storage_url,
                NULL::text AS medical_record_id,
                NULL::text AS virus_scan_status
              FROM medical_records
              WHERE patient_profile_id = ${patientProfileId} AND is_deleted = false ${recordFmSql} ${recordExcludePetSql}

              UNION ALL

              SELECT 
                id,
                'ATTACHMENT' AS item_type,
                file_name AS title,
                created_at AS item_date,
                NULL::text AS status,
                NULL::text AS summary,
                category::text AS category,
                file_name,
                original_name,
                file_size,
                mime_type,
                storage_url,
                medical_record_id,
                virus_scan_status
              FROM medical_attachments
              WHERE patient_profile_id = ${patientProfileId} AND is_deleted = false ${attachmentFmSql} ${attachmentExcludePetSql}
            ) timeline
            ORDER BY item_date DESC, id DESC
            LIMIT ${safeLimit} OFFSET ${skip}
          `);

      const recordIds = (rows as any[]).filter((r) => r.item_type === 'MEDICAL_RECORD').map((r) => r.id);
      const encountersByRecordId: Record<string, any[]> = {};
      const diagnosesByRecordId: Record<string, any[]> = {};

      if (recordIds.length > 0 && this.db.medicalEncounter?.findMany && this.db.clinicalDiagnosis?.findMany) {
        const [encounters, diagnoses] = await Promise.all([
          this.db.medicalEncounter.findMany({
            where: { medicalRecordId: { in: recordIds } },
          }),
          this.db.clinicalDiagnosis.findMany({
            where: { medicalRecordId: { in: recordIds } },
          }),
        ]);
        for (const e of encounters || []) {
          if (!encountersByRecordId[e.medicalRecordId]) encountersByRecordId[e.medicalRecordId] = [];
          encountersByRecordId[e.medicalRecordId].push(e);
        }
        for (const d of diagnoses || []) {
          if (!diagnosesByRecordId[d.medicalRecordId]) diagnosesByRecordId[d.medicalRecordId] = [];
          diagnosesByRecordId[d.medicalRecordId].push(d);
        }
      }

      for (const row of rows as any[]) {
        if (row.item_type === 'MEDICAL_RECORD') {
          timelineItems.push({
            id: row.id,
            type: 'MEDICAL_RECORD',
            title: row.title,
            date: new Date(row.item_date).toISOString(),
            status: row.status,
            summary: row.summary || undefined,
            details: {
              encounters: encountersByRecordId[row.id] || [],
              diagnoses: diagnosesByRecordId[row.id] || [],
            },
          });
        } else {
          const uploadedAt = new Date(row.item_date).toISOString();
          timelineItems.push({
            id: row.id,
            type: 'ATTACHMENT',
            title: row.title,
            date: uploadedAt,
            category: row.category,
            details: {
              id: row.id,
              fileName: row.file_name || row.title,
              originalName: row.original_name,
              mimeType: row.mime_type,
              fileSize: row.file_size !== null ? Number(row.file_size) : 0,
              storageUrl: row.storage_url || undefined,
              category: row.category,
              uploadedAt,
              medicalRecordId: row.medical_record_id || undefined,
              virusScanStatus: row.virus_scan_status,
            },
          });
        }
      }
    } else {
      const [records, attachments] = await Promise.all([
        this.db.medicalRecord.findMany({
          where: recordWhere,
          include: { encounters: true, diagnoses: true, attachments: true },
        }),
        this.db.medicalAttachment.findMany({
          where: attachmentWhere,
        }),
      ]);

      const combined: any[] = [
        ...records.map((r: any) => ({
          id: r.id,
          type: 'MEDICAL_RECORD',
          title: r.title,
          date: r.createdAt,
          status: r.status,
          summary: r.chiefComplaint || r.clinicalNotes,
          details: { encounters: r.encounters || [], diagnoses: r.diagnoses || [] },
        })),
        ...attachments.map((a: any) => {
          const uploadedAt = new Date(a.createdAt).toISOString();
          return {
            id: a.id,
            type: 'ATTACHMENT',
            title: a.fileName,
            date: a.createdAt,
            category: a.category,
            details: {
              id: a.id,
              fileName: a.fileName,
              originalName: a.originalName,
              mimeType: a.mimeType,
              fileSize: a.fileSize !== null && a.fileSize !== undefined ? Number(a.fileSize) : 0,
              storageUrl: a.storageUrl || undefined,
              category: a.category,
              uploadedAt,
              medicalRecordId: a.medicalRecordId || undefined,
              virusScanStatus: a.virusScanStatus,
            },
          };
        }),
      ].sort((a, b) => new Date(b.date).getTime() - new Date(a.date).getTime() || b.id.localeCompare(a.id));

      timelineItems = combined.slice(skip, skip + safeLimit);
    }

    return { total: globalTotal, items: timelineItems };
  }

  async createMedicalRecordAuditLog(data: {
    action: string;
    performedBy: string;
    details: string;
    ipAddress?: string;
    medicalRecordId?: string;
  }): Promise<any> {
    return this.db.medicalRecordAuditLog.create({
      data: {
        action: data.action,
        performedBy: data.performedBy,
        details: data.details,
        ipAddress: data.ipAddress || null,
        medicalRecordId: data.medicalRecordId || null,
      },
    });
  }

  async createMedicalRecord(patientProfileId: string, data: any): Promise<any> {
    const recordData = {
        patientProfileId,
        familyMemberId: data.familyMemberId ?? null,
        sourceType: data.sourceType || 'Prescribed by Doctor',
        isVerified: data.isVerified !== undefined ? Boolean(data.isVerified) : true,
        title: data.title,
        chiefComplaint: data.chiefComplaint || null,
        clinicalNotes: data.clinicalNotes || null,
        treatmentPlan: data.treatmentPlan || null,
        followUpInstructions: data.followUpInstructions || null,
        status: data.status || 'FINAL',
        createdById: data.createdById || null,
        encounters: data.encounter ? {
          create: {
            appointmentId: data.appointmentId || null,
            doctorProfileId: data.doctorProfileId || null,
            providerName: data.encounter.providerName || null,
            facilityName: data.encounter.facilityName || null,
            encounterType: data.encounter.encounterType || 'CONSULTATION',
            encounterDate: data.encounter.encounterDate ? new Date(data.encounter.encounterDate) : new Date(),
          },
        } : undefined,
        diagnoses: data.diagnoses && data.diagnoses.length > 0 ? {
          create: data.diagnoses.map((d: any) => ({
            code: d.code || null,
            description: d.description,
            type: d.type || 'PRIMARY',
            status: d.status || 'ACTIVE',
          })),
        } : undefined,
        vitalSigns: data.vitalSigns ? {
          create: {
            heightCm: data.vitalSigns.heightCm ?? null,
            weightKg: data.vitalSigns.weightKg ?? null,
            bmi: data.vitalSigns.bmi ?? null,
            systolicBp: data.vitalSigns.systolicBp ?? null,
            diastolicBp: data.vitalSigns.diastolicBp ?? null,
            pulseBpm: data.vitalSigns.pulseBpm ?? null,
            respirationRate: data.vitalSigns.respirationRate ?? null,
            temperatureC: data.vitalSigns.temperatureC ?? null,
            bloodSugarMgDl: data.vitalSigns.bloodSugarMgDl ?? null,
            oxygenSaturation: data.vitalSigns.oxygenSaturation ?? null,
          },
        } : undefined,
        procedures: data.procedures && data.procedures.length > 0 ? {
          create: data.procedures.map((p: any) => ({
            name: p.name,
            code: p.code || null,
            performedAt: p.performedAt ? new Date(p.performedAt) : null,
            notes: p.notes || null,
          })),
        } : undefined,
      };
    const include = {
        encounters: true,
        diagnoses: true,
        vitalSigns: true,
        procedures: true,
        attachments: {
          where: { isDeleted: false },
          select: {
            id: true,
            medicalRecordId: true,
            patientProfileId: true,
            fileName: true,
            originalName: true,
            fileSize: true,
            mimeType: true,
            category: true,
            storageUrl: true,
            checksum: true,
            version: true,
            isDeleted: true,
            virusScanStatus: true,
            createdAt: true,
            updatedAt: true,
          },
        },
      } as const;
    if (data.appointmentId) {
      return this.db.$transaction(async tx => {
        const existing = await tx.medicalEncounter.findUnique({ where: { appointmentId: data.appointmentId } });
        if (!existing) return tx.medicalRecord.create({ data: recordData, include });
        if (existing.doctorProfileId !== data.doctorProfileId || (data.encounterId && existing.id !== data.encounterId)) {
          throw new ConflictException('Consultation encounter does not match verified context');
        }
        // Only finalize a fresh, empty Start Visit draft. Never overwrite historical records.
        const { encounters, patientProfileId: _patient, familyMemberId: _member, createdById: _author, ...noteData } = recordData;
        return tx.medicalRecord.update({
          where: {
            id: existing.medicalRecordId, patientProfileId, familyMemberId: data.familyMemberId ?? null,
            isDeleted: false, sourceType: 'APPOINTMENT', status: 'DRAFT', title: 'Clinical Visit Record',
            createdById: data.createdById, clinicalNotes: null, chiefComplaint: null, treatmentPlan: null,
            followUpInstructions: null, diagnoses: { none: {} }, vitalSigns: { none: {} },
            procedures: { none: {} }, attachments: { none: {} }, addenda: { none: {} },
          },
          data: noteData,
          include,
        });
      }).catch(err => {
        if (err?.code === 'P2025' || err?.code === 'P2002') throw new ConflictException('Consultation already documented or existing encounter cannot be safely updated');
        throw err;
      });
    }
    return this.db.medicalRecord.create({ data: recordData, include });
  }

  async findMedicalRecordById(recordId: string): Promise<any | null> {
    return this.db.medicalRecord.findUnique({
      where: { id: recordId },
      include: {
        encounters: true,
        diagnoses: true,
        vitalSigns: true,
        procedures: true,
        addenda: { orderBy: { createdAt: 'asc' } },
        attachments: {
          where: { isDeleted: false },
        },
      },
    });
  }

  async updateMedicalRecord(recordId: string, data: any): Promise<any> {
    return this.db.medicalRecord.update({
      where: { id: recordId },
      data: {
        title: data.title ?? undefined,
        chiefComplaint: data.chiefComplaint ?? undefined,
        clinicalNotes: data.clinicalNotes ?? undefined,
        treatmentPlan: data.treatmentPlan ?? undefined,
        followUpInstructions: data.followUpInstructions ?? undefined,
        status: data.status ?? undefined,
      },
      include: {
        encounters: true,
        diagnoses: true,
        vitalSigns: true,
        procedures: true,
        addenda: { orderBy: { createdAt: 'asc' } },
        attachments: {
          where: { isDeleted: false },
        },
      },
    });
  }

  async createSecurityAuditLog(data: {
    userId?: string;
    action: string;
    resource: string;
    resourceId?: string;
    result: string;
    details?: string;
    ipAddress?: string;
  }): Promise<any> {
    return this.db.securityPlatformAuditLog.create({
      data: {
        userId: data.userId || null,
        action: data.action,
        resource: data.resource,
        resourceId: data.resourceId || null,
        result: data.result || 'DENIED',
        details: data.details || null,
        ipAddress: data.ipAddress || null,
      },
    });
  }

  async findAuthorizedPatients(
    doctorId: string,
    doctorUserId: string,
    activeFacilityIds: string[],
    query: DoctorPatientsQueryDto,
  ): Promise<{ items: any[]; total: number }> {
    const doctorIdentifiers = [doctorId, doctorUserId].filter(Boolean);
    const authMap = new Map<string, string>(); // patientId -> authSource

    // 1. Appointments
    if (this.db.appointment?.findMany) {
      try {
        const appointments = await this.db.appointment.findMany({
          where: {
            doctorProfileId: { in: doctorIdentifiers },
            isDeleted: false,
            familyMemberId: null,
            petId: null,
            status: { in: ['SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'RESCHEDULED'] },
          },
          select: { patientProfileId: true },
          distinct: ['patientProfileId'],
        });
        for (const a of appointments) {
          if (a.patientProfileId) authMap.set(a.patientProfileId, 'APPOINTMENT');
        }
      } catch (apptErr) {
        // Log defensively without failing the request
      }
    }

    // 2. Referrals
    if (this.db.patientReferral?.findMany) {
      try {
        const referrals = await this.db.patientReferral.findMany({
          where: {
            isDeleted: false,
            familyMemberId: null,
            status: { in: ['ACCEPTED', 'IN_PROGRESS'] },
            OR: [
              { expiresAt: null },
              { expiresAt: { gte: new Date() } },
            ],
            AND: [
              {
                OR: [
                  { referringDoctorId: { in: doctorIdentifiers } },
                  { receivingDoctorId: { in: doctorIdentifiers } },
                  {
                    receivingFacilityId: { in: activeFacilityIds },
                    OR: [
                      { receivingDoctorId: null },
                      { receivingDoctorId: { in: doctorIdentifiers } },
                    ],
                  },
                ],
              },
            ],
          },
          select: { patientId: true },
          distinct: ['patientId'],
        });
        for (const r of referrals) {
          if (r.patientId && !authMap.has(r.patientId)) {
            authMap.set(r.patientId, 'REFERRAL');
          }
        }
      } catch (refErr) {
        // Log defensively without failing the request
      }
    }

    // 3. Security Consents
    if (this.db.securityConsentRecord?.findMany) {
      try {
        const consents = await this.db.securityConsentRecord.findMany({
          where: {
            isDeleted: false,
            status: 'GRANTED',
            consentType: { in: ['TREATMENT', 'DATA_SHARING'] },
            withdrawnAt: null,
            NOT: { purpose: { startsWith: 'FAMILY_MEMBER_SHARE:' } },
            OR: [
              { expiresAt: null },
              { expiresAt: { gte: new Date() } },
            ],
            AND: [
              {
                OR: [
                  { authorizedDoctorId: { in: doctorIdentifiers } },
                  {
                    authorizedFacilityId: { in: activeFacilityIds },
                    OR: [
                      { authorizedDoctorId: null },
                      { authorizedDoctorId: { in: doctorIdentifiers } },
                    ],
                  },
                ],
              },
            ],
          },
          select: { patientId: true },
          distinct: ['patientId'],
        });
        for (const c of consents) {
          if (c.patientId && !authMap.has(c.patientId)) {
            authMap.set(c.patientId, 'CONSENT');
          }
        }
      } catch (consentErr) {
        // Log defensively without failing the request
      }
    }

    const allAuthorizedIds = Array.from(authMap.keys());
    if (allAuthorizedIds.length === 0) {
      return { items: [], total: 0 };
    }

    const safePage = Math.max(1, query.page || 1);
    const safeLimit = Math.min(Math.max(1, query.limit || 20), 100);
    const skip = (safePage - 1) * safeLimit;

    const searchTerm = (query.search || query.q || '').trim();

    const where: any = {
      OR: [
        { id: { in: allAuthorizedIds } },
        { userId: { in: allAuthorizedIds } },
      ],
    };

    if (query.gender) {
      where.gender = { equals: query.gender, mode: 'insensitive' };
    }
    if (query.bloodGroup) {
      where.bloodGroup = query.bloodGroup;
    }
    if (query.status) {
      where.status = query.status;
    }

    if (searchTerm) {
      where.AND = [
        {
          OR: [
            { firstName: { contains: searchTerm, mode: 'insensitive' } },
            { lastName: { contains: searchTerm, mode: 'insensitive' } },
            { currentCity: { contains: searchTerm, mode: 'insensitive' } },
            {
              user: {
                OR: [
                  { phone: { contains: searchTerm } },
                  { email: { contains: searchTerm, mode: 'insensitive' } },
                ],
              },
            },
          ],
        },
      ];
    }

    const [items, total] = await Promise.all([
      this.db.patientProfile.findMany({
        where,
        skip,
        take: safeLimit,
        include: {
          user: {
            select: { id: true, phone: true, email: true, status: true, accountVerificationStatus: true },
          },
          emergencyContacts: { orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }], take: 1 },
        },
        orderBy: { updatedAt: 'desc' },
      }),
      this.db.patientProfile.count({ where }),
    ]);

    const enrichedItems = items.map((item: any) => ({
      ...item,
      authSource: authMap.get(item.id) || authMap.get(item.userId) || 'AUTHORIZED',
    }));

    return { items: enrichedItems, total };
  }

  async findPatientDetailsForDoctor(patientProfileId: string): Promise<any | null> {
    return this.db.patientProfile.findFirst({
      where: {
        OR: [{ id: patientProfileId }, { userId: patientProfileId }],
      },
      include: {
        user: {
          select: { id: true, phone: true, email: true, status: true, accountVerificationStatus: true, createdAt: true },
        },
        emergencyContacts: { orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }], take: 1 },
      },
    });
  }

  async findPatientPrescriptions(
    patientProfileId: string,
    options: { page?: number; limit?: number; familyMemberId?: string | null },
  ): Promise<{ items: any[]; total: number }> {
    const safePage = Math.max(1, options.page || 1);
    const safeLimit = Math.min(Math.max(1, options.limit || 20), 100);
    const skip = (safePage - 1) * safeLimit;

    const patient = await this.db.patientProfile.findFirst({
      where: { OR: [{ id: patientProfileId }, { userId: patientProfileId }] },
      select: { id: true },
    });
    const targetPatientId = patient ? patient.id : patientProfileId;
    const fmScope = options.familyMemberId !== undefined ? (options.familyMemberId || null) : undefined;

    const canonicalWhere: any = {
      patientProfileId: targetPatientId,
      ...(fmScope !== undefined ? { familyMemberId: fmScope } : {}),
    };

    const canonicalRows = this.db.prescription?.findMany
      ? await this.db.prescription.findMany({
          where: canonicalWhere,
          include: {
            items: true,
            refills: { orderBy: { refillNumber: 'asc' } },
            familyMember: true,
            doctorProfile: {
              include: {
                facilities: {
                  where: { isActive: true },
                  take: 1,
                  include: { facility: { select: { name: true } } },
                },
              },
            },
          },
          orderBy: { prescribedAt: 'desc' },
        })
      : [];

    const mappedCanonical = (canonicalRows || []).map((p: any) => {
      const docName = p.doctorProfile?.fullName
        ? (p.doctorProfile.fullName.startsWith('Dr.') ? p.doctorProfile.fullName : `Dr. ${p.doctorProfile.fullName}`)
        : null;
      const meds = (p.items || []).map((it: any) => ({
        name: it.drugName,
        dosage: it.dosage,
        frequency: it.frequency,
        duration: `${it.durationDays} days`,
        instructions: it.instructions || '',
      }));
      const cleanUserNotes = (p.notes || '').split('[PICKUP_REMINDER]:')[0].trim();
      const notesJson = JSON.stringify({
        userNotes: cleanUserNotes,
        medications: meds,
        refills: (p.refills || []).map((r: any) => ({
          refillNumber: r.refillNumber,
          authorizedAt: r.refillDate instanceof Date ? r.refillDate.toISOString() : r.refillDate,
          authorizedBy: docName,
          notes: r.notes || '',
        })),
        discontinuation: {
          isDiscontinued: p.status === 'DISCONTINUED',
          discontinueReason: p.discontinueReason || '',
          reason: p.discontinueReason || '',
        },
      });
      return {
        id: p.id,
        patientProfileId: p.patientProfileId,
        familyMemberId: p.familyMemberId ?? null,
        familyMember: p.familyMember || null,
        title: p.title || `Prescription (${p.diagnosisCode || 'Clinical Order'})`,
        description: p.notes || 'Electronic Clinical Prescription',
        category: 'PRESCRIPTION',
        status: p.status,
        reportDate: p.prescribedAt,
        doctorName: docName,
        prescribedBy: docName,
        providerName: p.doctorProfile?.primarySpecialization || null,
        facilityName: p.facilityName || p.doctorProfile?.facilities?.[0]?.facility?.name || null,
        notes: notesJson,
        sourceType: p.sourceType || 'Prescribed by Doctor',
        isVerified: p.isVerified !== undefined && p.isVerified !== null ? Boolean(p.isVerified) : true,
        verificationStatus: (p.isVerified ?? true) ? 'VERIFIED' : 'UNVERIFIED',
        isAmbiguousOwnership: false,
        isDeleted: false,
        verifiedBy: p.doctorProfile?.userId || p.doctorId,
        createdAt: p.createdAt,
        updatedAt: p.updatedAt,
        attachments: [],
      };
    });

    let legacyReports: any[] = [];
    if (fmScope === null || fmScope === undefined) {
      const legacyWhere: any = {
        patientProfileId: targetPatientId,
        category: 'PRESCRIPTION',
        isDeleted: false,
        familyMemberId: null,
      };
      legacyReports = await this.db.medicalReport.findMany({
        where: legacyWhere,
        include: { attachments: true },
        orderBy: { reportDate: 'desc' },
      });
    }

    const canonicalIds = new Set(mappedCanonical.map((c: any) => c.id));
    const combined = [
      ...mappedCanonical,
      ...(legacyReports || []).filter((lr: any) => !canonicalIds.has(lr.id)),
    ].sort((a: any, b: any) => new Date(b.reportDate || b.createdAt).getTime() - new Date(a.reportDate || a.createdAt).getTime());

    return {
      items: combined.slice(skip, skip + safeLimit),
      total: combined.length,
    };
  }

  async createPatientPrescription(
    patientProfileId: string,
    doctor: any,
    dto: CreateDoctorPrescriptionDto,
  ): Promise<any> {
    const patient = await this.db.patientProfile.findFirst({
      where: { OR: [{ id: patientProfileId }, { userId: patientProfileId }] },
      select: { id: true },
    });
    const targetPatientId = patient ? patient.id : patientProfileId;

    const medicationSummary = (dto.medications || [])
      .map(
        (m, idx) =>
          `${idx + 1}. ${m.name} ${m.dosage} - ${m.frequency} for ${m.duration}${m.instructions ? ` (${m.instructions})` : ''}`,
      )
      .join('\n');

    const fullDescription = dto.description
      ? `${dto.description}\n\nMedications:\n${medicationSummary}`
      : `Prescribed Medications:\n${medicationSummary}`;

    const tags = (dto.medications || []).map((m) => m.name);
    if (dto.diagnosis) tags.push(dto.diagnosis);

    const reportDate = dto.reportDate ? new Date(dto.reportDate) : new Date();

    const jsonPayload = JSON.stringify(dto.medications || []);
    let notesContent = dto.notes
      ? `${dto.notes}\n[JSON_MEDICATIONS]:${jsonPayload}`
      : `[JSON_MEDICATIONS]:${jsonPayload}`;

    if (dto.pickupReminderEnabled) {
      const reminderData = {
        enabled: true,
        hours: dto.pickupReminderHours || 2,
        configuredAt: new Date().toISOString(),
      };
      notesContent += `\n[PICKUP_REMINDER]:${JSON.stringify(reminderData)}`;
    }

    return this.db.medicalReport.create({
      data: {
        patientProfileId: targetPatientId,
        title: dto.title,
        description: fullDescription,
        category: 'PRESCRIPTION',
        status: 'UPLOADED',
        reportDate,
        prescribedBy: doctor.fullName,
        doctorName: doctor.fullName,
        providerName: doctor.primarySpecialization || null,
        facilityName: dto.facilityName || null,
        tags,
        notes: notesContent,
        verificationStatus: 'VERIFIED',
        verifiedBy: doctor.userId,
        verifiedAt: new Date(),
      },
      include: {
        attachments: true,
      },
    });
  }

  async findPatientVitals(
    patientProfileId: string,
    options: { page?: number; limit?: number; familyMemberId?: string | null },
  ): Promise<{ items: any[]; total: number }> {
    const safePage = Math.max(1, options.page || 1);
    const safeLimit = Math.min(Math.max(1, options.limit || 20), 100);
    const skip = (safePage - 1) * safeLimit;

    const patient = await this.db.patientProfile.findFirst({
      where: { OR: [{ id: patientProfileId }, { userId: patientProfileId }] },
      select: { id: true },
    });
    const targetPatientId = patient ? patient.id : patientProfileId;

    const where: any = {
      medicalRecord: {
        patientProfileId: targetPatientId,
        isDeleted: false,
        ...(options.familyMemberId !== undefined ? { familyMemberId: options.familyMemberId || null } : {}),
      },
    };

    const [items, total] = await Promise.all([
      this.db.vitalSigns.findMany({
        where,
        skip,
        take: safeLimit,
        include: {
          medicalRecord: {
            select: {
              id: true,
              title: true,
              createdById: true,
              createdAt: true,
            },
          },
        },
        orderBy: { recordedAt: 'desc' },
      }),
      this.db.vitalSigns.count({ where }),
    ]);

    return { items, total };
  }

  async createPatientVitals(
    patientProfileId: string,
    doctor: any,
    dto: CreateDoctorVitalsDto,
  ): Promise<any> {
    const patient = await this.db.patientProfile.findFirst({
      where: { OR: [{ id: patientProfileId }, { userId: patientProfileId }] },
      select: { id: true },
    });
    const targetPatientId = patient ? patient.id : patientProfileId;

    let medicalRecordId = dto.medicalRecordId;

    if (medicalRecordId) {
      const existingRecord = await this.db.medicalRecord.findFirst({
        where: {
          id: medicalRecordId,
          patientProfileId: targetPatientId,
          isDeleted: false,
          ...(dto.familyMemberId !== undefined ? { familyMemberId: dto.familyMemberId || null } : {}),
        },
      });
      if (!existingRecord) {
        throw new NotFoundException(`Medical record ${medicalRecordId} not found for this patient`);
      }
    } else {
      const newRecord = await this.db.medicalRecord.create({
        data: {
          patientProfileId: targetPatientId,
          familyMemberId: dto.familyMemberId || null,
          sourceType: 'Prescribed by Doctor',
          isVerified: true,
          title: 'Vital Signs Entry',
          clinicalNotes: `Vitals recorded by Dr. ${doctor.fullName}`,
          status: 'FINAL',
          createdById: doctor.id,
        },
      });
      medicalRecordId = newRecord.id;
    }

    let calculatedBmi = null;
    if (dto.heightCm && dto.weightKg && dto.heightCm > 0) {
      const heightM = dto.heightCm / 100;
      calculatedBmi = parseFloat((dto.weightKg / (heightM * heightM)).toFixed(2));
    }

    const recordedAt = dto.recordedAt ? new Date(dto.recordedAt) : new Date();

    return this.db.vitalSigns.create({
      data: {
        medicalRecordId,
        heightCm: dto.heightCm ?? null,
        weightKg: dto.weightKg ?? null,
        bmi: calculatedBmi,
        systolicBp: dto.systolicBp ?? null,
        diastolicBp: dto.diastolicBp ?? null,
        pulseBpm: dto.pulseBpm ?? null,
        respirationRate: dto.respirationRate ?? null,
        temperatureC: dto.temperatureC ?? null,
        bloodSugarMgDl: dto.bloodSugarMgDl ?? null,
        oxygenSaturation: dto.oxygenSaturation ?? null,
        recordedAt,
      },
      include: {
        medicalRecord: {
          select: {
            id: true,
            title: true,
            createdById: true,
            createdAt: true,
          },
        },
      },
    });
  }

  async findPrescriptionById(prescriptionId: string): Promise<any | null> {
    const report = await this.db.medicalReport.findFirst({
      where: {
        id: prescriptionId,
        category: 'PRESCRIPTION',
        isDeleted: false,
      },
      include: {
        familyMember: true,
        patientProfile: {
          select: {
            id: true,
            userId: true,
            patientNumber: true,
            firstName: true,
            lastName: true,
            dateOfBirth: true,
            gender: true,
            emergencyContacts: { orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }], take: 1 },
            user: {
              select: {
                id: true,
                phone: true,
                email: true,
              },
            },
          },
        },
        attachments: true,
      },
    });

    if (report) return report;

    // Search dedicated prescription table
    const p = await this.db.prescription.findUnique({
      where: { id: prescriptionId },
      include: {
        items: true,
        refills: { orderBy: { refillNumber: 'asc' } },
        familyMember: true,
        patientProfile: {
          select: {
            id: true,
            userId: true,
            patientNumber: true,
            firstName: true,
            lastName: true,
            dateOfBirth: true,
            gender: true,
            emergencyContacts: { orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }], take: 1 },
            user: {
              select: {
                id: true,
                phone: true,
                email: true,
              },
            },
          },
        },
        doctorProfile: {
          include: {
            user: true,
            facilities: {
              where: { isActive: true },
              take: 1,
              include: { facility: { select: { name: true } } },
            },
          },
        },
      },
    });

    if (!p) return null;

    const docName = p.doctorProfile?.fullName
      ? (p.doctorProfile.fullName.startsWith('Dr.') ? p.doctorProfile.fullName : `Dr. ${p.doctorProfile.fullName}`)
      : null;
    let pickupReminderObj: { enabled: boolean; hours: number; collected?: boolean; collectedAt?: string | null } | undefined = undefined;
    let cleanUserNotes = p.notes || '';
    if (p.notes && p.notes.includes('[PICKUP_REMINDER]:')) {
      try {
        const marker = p.notes.split('[PICKUP_REMINDER]:')[1];
        const parsed = JSON.parse(marker.trim());
        pickupReminderObj = {
          enabled: !!parsed.enabled && !parsed.collected,
          hours: parsed.hours || 2,
          collected: !!parsed.collected,
          collectedAt: parsed.collectedAt || null,
        };
        cleanUserNotes = p.notes.split('[PICKUP_REMINDER]:')[0].trim();
      } catch {
        pickupReminderObj = { enabled: true, hours: 2, collected: false, collectedAt: null };
      }
    }

    const notesJson = JSON.stringify({
      userNotes: cleanUserNotes,
      medications: p.items.map((it) => ({
        name: it.drugName,
        dosage: it.dosage,
        frequency: it.frequency,
        duration: `${it.durationDays} days`,
        instructions: it.instructions || '',
      })),
      refills: p.refills.map((r) => ({
        refillNumber: r.refillNumber,
        authorizedAt: r.refillDate.toISOString(),
        authorizedBy: docName,
        notes: r.notes || '',
      })),
      discontinuation: {
        isDiscontinued: p.status === 'DISCONTINUED',
        discontinueReason: p.discontinueReason || '',
        reason: p.discontinueReason || '',
      },
      pickupReminder: pickupReminderObj,
    });

    return {
      id: p.id,
      patientProfileId: p.patientProfileId,
      patientProfile: p.patientProfile,
      familyMemberId: p.familyMemberId ?? null,
      familyMember: p.familyMember || null,
      recipientType: p.familyMemberId ? 'FAMILY_MEMBER' : 'SELF',
      title: p.title || `Prescription (${p.diagnosisCode || 'Clinical Order'})`,
      description: p.notes || 'Electronic Clinical Prescription',
      category: 'PRESCRIPTION',
      status: p.status,
      reportDate: p.prescribedAt,
      doctorName: docName,
      prescribedBy: docName,
      providerName: p.doctorProfile?.primarySpecialization || null,
      doctorLicenseNumber: p.doctorProfile?.licenseNumber || null,
      doctorProviderIdentifier: p.doctorProfile?.providerIdentifier || null,
      facilityName: p.facilityName || p.doctorProfile?.facilities?.[0]?.facility?.name || null,
      ownFacilityName: p.facilityName || null,
      diagnosis: p.diagnosis || null,
      diagnosisCode: p.diagnosisCode || null,
      pdfMedications: p.items.map((it) => ({
        name: it.drugName,
        strength: undefined as string | undefined,
        form: it.form || undefined,
        route: it.route || undefined,
        dosage: it.dosage || undefined,
        frequency: it.frequency || undefined,
        duration: it.durationDays ? `${it.durationDays} ${it.durationDays === 1 ? 'day' : 'days'}` : undefined,
        instructions: it.instructions || undefined,
      })),
      notes: notesJson,
      sourceType: p.sourceType || 'Prescribed by Doctor',
      isVerified: p.isVerified !== undefined && p.isVerified !== null ? Boolean(p.isVerified) : true,
      verificationStatus: (p.isVerified ?? true) ? 'VERIFIED' : 'UNVERIFIED',
      isAmbiguousOwnership: false,
      isDeleted: false,
      verifiedBy: p.doctorProfile?.userId || p.doctorId,
      createdAt: p.createdAt,
      updatedAt: p.updatedAt,
      attachments: [],
    };
  }

  async updatePrescription(prescriptionId: string, data: any): Promise<any> {
    const existsInReport = await this.db.medicalReport.findUnique({
      where: { id: prescriptionId },
      select: { id: true },
    });

    if (existsInReport) {
      return this.db.medicalReport.update({
        where: { id: prescriptionId },
        data,
        include: {
          patientProfile: {
            select: {
              id: true,
              userId: true,
              patientNumber: true,
              firstName: true,
              lastName: true,
              dateOfBirth: true,
              gender: true,
              emergencyContacts: { orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }], take: 1 },
              user: {
                select: {
                  id: true,
                  phone: true,
                  email: true,
                },
              },
            },
          },
          attachments: true,
        },
      });
    }

    // Otherwise update dedicated prescription
    let isDiscontinued = false;
    let discontinueReason: string | undefined = undefined;
    let userNotes: string | undefined = undefined;

    if (typeof data.notes === 'string') {
      const discMatch = data.notes.match(/\[DISCONTINUED\]:(.*)/);
      if (discMatch) {
        try {
          const disc = JSON.parse(discMatch[1]);
          if (disc && (disc.isDiscontinued === true || disc.isDiscontinued === 'true')) {
            isDiscontinued = true;
            discontinueReason = disc.discontinueReason || disc.reason;
          }
        } catch {}
      }
      userNotes = data.notes.split(/\n\[/)[0].trim();
    } else if (typeof data.notes === 'object' && data.notes !== null) {
      isDiscontinued = !!data.notes?.discontinuation?.isDiscontinued;
      discontinueReason = data.notes?.discontinuation?.discontinueReason || data.notes?.discontinuation?.reason;
      userNotes = data.notes?.userNotes;
    }

    await this.db.prescription.update({
      where: { id: prescriptionId },
      data: {
        status: isDiscontinued ? 'DISCONTINUED' : (data.status || undefined),
        discontinueReason: isDiscontinued ? discontinueReason : undefined,
        notes: typeof data.notes === 'string' ? data.notes : (userNotes || undefined),
        updatedAt: new Date(),
      },
    });

    // CR-08: If prescription is marked collected in notes, cancel any active reminder schedule in DB
    try {
      if (typeof data.notes === 'string' && data.notes.includes('[PICKUP_REMINDER]:') && data.notes.includes('"collected":true')) {
        await this.db.prescriptionReminderSchedule.updateMany({
          where: { prescriptionId },
          data: {
            enabled: false,
            status: 'CANCELLED',
            collectedAt: new Date(),
            nextDueAt: null,
            updatedAt: new Date(),
          },
        });
        await this.db.prescriptionReminderEvent.updateMany({
          where: { prescriptionId, status: { in: ['SCHEDULED', 'QUEUED'] } },
          data: {
            status: 'CANCELLED',
            failureReason: 'Prescription marked collected by patient/pharmacy (CR-08)',
          },
        });
      }
    } catch {}

    return this.findPrescriptionById(prescriptionId);
  }

  async sendPrescriptionNotification(params: {
    prescriptionId: string;
    recipientUserId: string;
    title: string;
    message: string;
    metadata: string;
  }): Promise<{ notificationId: string; alreadySent: boolean; status: string }> {
    const existing = await this.db.notification.findFirst({
      where: {
        recipientUserId: params.recipientUserId,
        metadata: { contains: params.prescriptionId },
        isDeleted: false,
      },
      orderBy: { createdAt: 'desc' },
    });

    if (existing) {
      return {
        notificationId: existing.id,
        alreadySent: true,
        status: existing.status,
      };
    }

    const created = await this.db.notification.create({
      data: {
        recipientUserId: params.recipientUserId,
        title: params.title,
        message: params.message,
        notificationType: 'REPORT',
        priority: 'NORMAL',
        channel: 'IN_APP',
        status: 'SENT',
        sentAt: new Date(),
        metadata: params.metadata,
      },
    });

    await this.db.notificationAuditLog.create({
      data: {
        notificationId: created.id,
        action: 'PRESCRIPTION_SENT_TO_PATIENT',
        performedBy: params.recipientUserId,
        details: `Prescription ${params.prescriptionId} sent to patient user ${params.recipientUserId}`,
      },
    });

    return {
      notificationId: created.id,
      alreadySent: false,
      status: created.status,
    };
  }

  async savePrescriptionToMedicalRecord(params: {
    prescriptionId: string;
    patientProfileId: string;
    familyMemberId?: string | null;
    sourceType?: string;
    isVerified?: boolean;
    title: string;
    chiefComplaint?: string;
    clinicalNotes: string;
    treatmentPlan?: string;
    createdById: string;
  }): Promise<{ medicalRecordId: string; alreadySaved: boolean }> {
    const marker = `[Prescription ID: ${params.prescriptionId}]`;
    const existing = await this.db.medicalRecord.findFirst({
      where: {
        patientProfileId: params.patientProfileId,
        familyMemberId: params.familyMemberId || null,
        clinicalNotes: { contains: marker },
        isDeleted: false,
      },
    });

    if (existing) {
      return {
        medicalRecordId: existing.id,
        alreadySaved: true,
      };
    }

    const created = await this.db.medicalRecord.create({
      data: {
        patientProfileId: params.patientProfileId,
        familyMemberId: params.familyMemberId || null,
        sourceType: params.sourceType || 'Prescribed by Doctor',
        isVerified: params.isVerified !== undefined ? Boolean(params.isVerified) : true,
        title: params.title,
        chiefComplaint: params.chiefComplaint || params.title,
        clinicalNotes: `${params.clinicalNotes}\n${marker}`.trim(),
        treatmentPlan: params.treatmentPlan || null,
        status: 'FINAL',
        createdById: params.createdById,
      },
    });

    return {
      medicalRecordId: created.id,
      alreadySaved: false,
    };
  }

  async refillPrescriptionAtomic(prescriptionId: string, newNotes: string, auditData: any): Promise<any> {
    return this.db.$transaction(async (tx) => {
      const existsInReport = await tx.medicalReport.findUnique({
        where: { id: prescriptionId },
        select: { id: true },
      });

      let updatedRecord: any = null;
      if (existsInReport) {
        updatedRecord = await tx.medicalReport.update({
          where: { id: prescriptionId },
          data: {
            notes: newNotes,
            updatedAt: new Date(),
          },
          include: {
            patientProfile: {
              select: {
                id: true,
                userId: true,
                patientNumber: true,
                firstName: true,
                lastName: true,
                dateOfBirth: true,
                gender: true,
                emergencyContacts: { orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }], take: 1 },
                user: {
                  select: {
                    id: true,
                    phone: true,
                    email: true,
                  },
                },
              },
            },
            attachments: true,
          },
        });
      } else {
        const count = await tx.prescriptionRefill.count({ where: { prescriptionId } });
        await tx.prescriptionRefill.create({
          data: {
            prescriptionId,
            refillNumber: count + 1,
            notes: auditData.details || 'Standard refill authorized',
          },
        });
        await tx.prescription.update({
          where: { id: prescriptionId },
          data: { updatedAt: new Date() },
        });
        updatedRecord = await this.findPrescriptionById(prescriptionId);
      }

      await tx.medicalRecordAuditLog.create({
        data: {
          action: auditData.action,
          performedBy: auditData.performedBy,
          details: auditData.details,
          ipAddress: auditData.ipAddress || null,
          medicalRecordId: null,
        },
      });

      return updatedRecord;
    });
  }

  async findPatientAdmissions(
    patientProfileId: string,
    options: { page?: number; limit?: number; familyMemberId?: string | null },
  ): Promise<{ items: any[]; total: number }> {
    const safePage = Math.max(1, options.page || 1);
    const safeLimit = Math.min(Math.max(1, options.limit || 20), 100);
    const skip = (safePage - 1) * safeLimit;

    const patient = await this.db.patientProfile.findFirst({
      where: { OR: [{ id: patientProfileId }, { userId: patientProfileId }] },
      select: { id: true },
    });
    const targetPatientId = patient ? patient.id : patientProfileId;

    const where: Prisma.MedicalEncounterWhereInput = {
      encounterType: 'ADMISSION',
      medicalRecord: {
        patientProfileId: targetPatientId,
        isDeleted: false,
        ...(options.familyMemberId !== undefined ? { familyMemberId: options.familyMemberId || null } : {}),
      },
    };

    const [items, total] = await Promise.all([
      this.db.medicalEncounter.findMany({
        where,
        skip,
        take: safeLimit,
        orderBy: { encounterDate: 'desc' },
        include: {
          medicalRecord: {
            include: {
              diagnoses: true,
            },
          },
        },
      }),
      this.db.medicalEncounter.count({ where }),
    ]);

    return { items, total };
  }

  async createPatientAdmission(
    patientProfileId: string,
    doctor: any,
    dto: CreateHospitalAdmissionDto,
  ): Promise<any> {
    const patient = await this.db.patientProfile.findFirst({
      where: { OR: [{ id: patientProfileId }, { userId: patientProfileId }] },
      select: { id: true },
    });
    const targetPatientId = patient ? patient.id : patientProfileId;

    const admissionDate = dto.admissionDate ? new Date(dto.admissionDate) : new Date();
    const facility = dto.facilityName || null;
    const provider = dto.attendingDoctorName || doctor.fullName;
    const admissionTitle = dto.title || `Hospital Admission - ${dto.admissionType || 'Inpatient'}`;

    return this.db.$transaction(async (tx) => {
      const record = await tx.medicalRecord.create({
        data: {
          patientProfileId: targetPatientId,
          familyMemberId: (dto as any).familyMemberId || null,
          sourceType: 'Prescribed by Doctor',
          isVerified: true,
          title: admissionTitle,
          chiefComplaint: dto.reasonForAdmission || null,
          clinicalNotes:
            dto.clinicalNotes ||
            (dto.ward || dto.roomBed
              ? `Ward: ${dto.ward || 'N/A'}, Bed: ${dto.roomBed || 'N/A'}`
              : null),
          treatmentPlan: dto.treatmentPlan || null,
          status: 'FINAL',
          createdById: doctor.userId,
        },
      });

      const encounter = await tx.medicalEncounter.create({
        data: {
          medicalRecordId: record.id,
          encounterDate: admissionDate,
          providerName: provider,
          facilityName: facility,
          encounterType: 'ADMISSION',
        },
      });

      let diagnoses: any[] = [];
      if (dto.admittingDiagnosis) {
        const diag = await tx.clinicalDiagnosis.create({
          data: {
            medicalRecordId: record.id,
            description: dto.admittingDiagnosis,
            type: 'ADMISSION',
            status: 'ACTIVE',
          },
        });
        diagnoses = [diag];
      }

      return {
        ...encounter,
        medicalRecord: {
          ...record,
          diagnoses,
        },
      };
    });
  }

  async registerPatientByDoctor(doctor: any, dto: DoctorRegisterPatientDto): Promise<any> {
    const cleanPhone = dto.phone.trim();
    const cleanEmail = dto.email ? dto.email.trim().toLowerCase() : null;

    return await this.db.$transaction(async (tx) => {
      // 1. Check existing user - Never automatically link or overwrite existing patient records based only on phone or email
      const existingUser = await tx.user.findFirst({
        where: {
          OR: [
            { phone: cleanPhone },
            ...(cleanEmail ? [{ email: cleanEmail }] : []),
          ],
        },
        include: {
          patientProfile: true,
        },
      });

      if (existingUser) {
        throw new ConflictException(
          'A user or patient profile with this phone number or email is already registered in CareID. Existing patients cannot be automatically linked or overwritten without patient-initiated consent or QR verification.',
        );
      }

      // Create new user for newly onboarded patient
      const user = await tx.user.create({
        data: {
          phone: cleanPhone,
          email: cleanEmail,
          status: 'ACTIVE',
        },
        include: {
          patientProfile: true,
        },
      });

      // Link PATIENT role
      const patientRole = await tx.role.findUnique({
        where: { name: 'PATIENT' },
      });
      if (patientRole) {
        await tx.userRole.create({
          data: {
            userId: user.id,
            roleId: patientRole.id,
          },
        });
      }

      // Create new patient profile
      const patientNumber = `PT-${Date.now().toString().slice(-6)}-${Math.floor(1000 + Math.random() * 9000)}`;
      const patientProfile = await tx.patientProfile.create({
        data: {
          userId: user.id,
          patientNumber,
          firstName: dto.firstName.trim(),
          lastName: dto.lastName.trim(),
          dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : null,
          gender: dto.gender || null,
          bloodGroup: dto.bloodGroup || null,
          photoUrl: (dto as any).photoUrl || null,
          photoKey: (dto as any).photoKey || null,
          address: dto.address || null,
          currentAddressLine1: dto.address || null,
          currentCity: dto.city || null,
          currentState: dto.state || null,
          currentPostalCode: dto.postalCode || null,
          currentCountry: dto.country || null,
          status: 'ACTIVE',
          onboardingStep: 6,
        },
      });

      // Create emergency contact if provided
      if (dto.emergencyContact) {
        await tx.emergencyContact.create({
          data: {
            patientProfileId: patientProfile.id,
            name: dto.emergencyContact.name.trim(),
            relationship: dto.emergencyContact.relationship.trim().toUpperCase(),
            phone: dto.emergencyContact.phone.trim(),
          },
        });
      }

      // Issue active Digital Health Card
      const cardNumber = `HC-${Date.now().toString().slice(-6)}-${Math.floor(1000 + Math.random() * 9000)}`;
      const expiresAt = new Date();
      expiresAt.setFullYear(expiresAt.getFullYear() + 1);

      const healthCard = await tx.healthCard.create({
        data: {
          patientProfileId: patientProfile.id,
          cardNumber,
          status: 'ACTIVE',
          issuedAt: new Date(),
          expiresAt,
        },
      });

      // Issue QrCode
      const qrPayload = `CAREID:HC:${healthCard.id}:${patientProfile.id}:${Date.now()}`;
      await tx.qrCode.create({
        data: {
          entityId: healthCard.id,
          entityType: 'HEALTH_CARD',
          ownerId: user.id,
          token: qrPayload,
          signature: `SIG_${Date.now()}_${Math.random().toString(36).substring(2, 8)}`,
          nonce: String(Date.now()),
          status: 'ACTIVE',
          expiresAt,
        },
      });

      // 2. Clinical Consent Grant - In-person walk-in registration consent captured by doctor
      const consentRecord = await tx.securityConsentRecord.create({
        data: {
          patientId: patientProfile.id,
          authorizedDoctorId: doctor.id,
          authorizedFacilityId: dto.facilityId || null,
          consentType: 'TREATMENT',
          status: 'GRANTED',
          purpose: 'DOCTOR_INITIATED_CLINICAL_REGISTRATION',
          accessScope: 'ALL',
          capturedBy: doctor.userId,
          evidenceReference: 'IN_PERSON_WALK_IN_VERBAL_CONSENT',
          grantedAt: new Date(),
        },
      });

      // 3. Initial Clinical Record & Encounter
      let initialRecord: any = null;
      if (dto.initialChiefComplaint || dto.initialVitals) {
        initialRecord = await tx.medicalRecord.create({
          data: {
            patientProfileId: patientProfile.id,
            title: dto.initialChiefComplaint?.trim() || 'Doctor Walk-in Clinical Consultation',
            chiefComplaint: dto.initialChiefComplaint?.trim() || null,
            clinicalNotes: dto.clinicalNotes?.trim() || null,
            status: 'FINAL',
            createdById: doctor.userId,
          },
        });

        let walkInFacilityName: string | null = null;
        if (dto.facilityId) {
          const fac = await tx.facility.findUnique({ where: { id: dto.facilityId }, select: { name: true } });
          walkInFacilityName = fac?.name || null;
        }

        await tx.medicalEncounter.create({
          data: {
            medicalRecordId: initialRecord.id,
            providerName: doctor.fullName,
            facilityName: walkInFacilityName,
            encounterType: 'WALK_IN_CONSULTATION',
            encounterDate: new Date(),
          },
        });

        if (dto.initialVitals) {
          await tx.vitalSigns.create({
            data: {
              medicalRecordId: initialRecord.id,
              systolicBp: dto.initialVitals.systolicBp,
              diastolicBp: dto.initialVitals.diastolicBp,
              pulseBpm: dto.initialVitals.pulseBpm,
              temperatureC: dto.initialVitals.temperatureC,
              weightKg: dto.initialVitals.weightKg,
              heightCm: dto.initialVitals.heightCm,
              respirationRate: dto.initialVitals.respirationRate,
              oxygenSaturation: dto.initialVitals.oxygenSaturation,
            },
          });
        }
      }

      // 4. Retrieve Active Health Card
      const activeCard = healthCard;
      const qrToken = qrPayload;

      // 5. Audit Log
      await tx.auditLog.create({
        data: {
          userId: doctor.userId,
          action: 'DOCTOR_REGISTERED_PATIENT',
          details: `Doctor ${doctor.fullName} (${doctor.id}) registered patient ${patientProfile.firstName} ${patientProfile.lastName} (${patientProfile.patientNumber})`,
        },
      });

      // 6. Notification
      try {
        await tx.notification.create({
          data: {
            recipientUserId: user.id,
            recipientPhone: cleanPhone,
            recipientEmail: cleanEmail,
            title: 'Welcome to CareID',
            message: `You were registered with CareID by Dr. ${doctor.fullName}. Your CareID number is ${patientProfile.patientNumber}.`,
            notificationType: 'GENERAL',
            channel: 'IN_APP',
            status: 'SENT',
            sentAt: new Date(),
          },
        });
      } catch {}

      return {
        success: true,
        message: 'Patient registered and clinical access authorized successfully',
        isExistingPatient: false,
        patientProfile: {
          id: patientProfile.id,
          userId: user.id,
          patientNumber: patientProfile.patientNumber || '',
          firstName: patientProfile.firstName || dto.firstName.trim(),
          lastName: patientProfile.lastName || dto.lastName.trim(),
          dateOfBirth: patientProfile.dateOfBirth ? patientProfile.dateOfBirth.toISOString().split('T')[0] : null,
          gender: patientProfile.gender || null,
          bloodGroup: patientProfile.bloodGroup || null,
          phone: user.phone,
          email: user.email,
          photoUrl: patientProfile.photoUrl || (dto as any).photoUrl || null,
          status: patientProfile.status,
          onboardingStep: patientProfile.onboardingStep,
          createdAt: patientProfile.createdAt.toISOString(),
        },
        healthCard: activeCard
          ? {
              id: activeCard.id,
              cardNumber: activeCard.cardNumber,
              status: activeCard.status,
              expiresAt: activeCard.expiresAt.toISOString(),
              qrPayload: qrToken,
            }
          : null,
        clinicalAuthorization: {
          authorizedDoctorId: doctor.id,
          authSource: 'CONSENT',
          consentGranted: true,
          grantedAt: consentRecord.grantedAt?.toISOString() || new Date().toISOString(),
        },
        initialRecord: initialRecord
          ? {
              id: initialRecord.id,
              title: initialRecord.title,
              chiefComplaint: initialRecord.chiefComplaint,
              clinicalNotes: initialRecord.clinicalNotes,
            }
          : null,
      };
    });
  }

  async updatePatientClinicalAlerts(
    patientProfileId: string,
    data: { knownAllergies?: string[]; chronicConditions?: string[]; disabilities?: string[] },
  ): Promise<any> {
    return this.db.patientProfile.update({
      where: { id: patientProfileId },
      data: {
        ...(data.knownAllergies !== undefined ? { knownAllergies: data.knownAllergies } : {}),
        ...(data.chronicConditions !== undefined ? { chronicConditions: data.chronicConditions } : {}),
        ...(data.disabilities !== undefined ? { disabilities: data.disabilities } : {}),
      },
      include: {
        user: true,
        emergencyContacts: { orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }], take: 1 },
      },
    });
  }

  async getSpecialties(activeOnly = true, search?: string, practiceType?: string): Promise<any[]> {
    // 1. Ensure MEDICAL_SPECIALTIES category exists
    let category = await (this.db as any).masterDataCategory.findUnique({
      where: { code: 'MEDICAL_SPECIALTIES' },
    });

    const DEFAULT_SPECIALTIES = [
      { name: 'Cardiology', code: 'CARDIOLOGY', description: 'Heart and cardiovascular system' },
      { name: 'Neurology', code: 'NEUROLOGY', description: 'Brain and nervous system' },
      { name: 'Oncology', code: 'ONCOLOGY', description: 'Cancer diagnosis and treatment' },
      { name: 'Pediatrics', code: 'PEDIATRICS', description: 'Infant, child, and adolescent medicine' },
      { name: 'Dermatology', code: 'DERMATOLOGY', description: 'Skin, hair, and nail disorders' },
      { name: 'Orthopedics', code: 'ORTHOPEDICS', description: 'Bones, joints, and muscular system' },
      { name: 'General Surgery', code: 'GENERAL_SURGERY', description: 'Surgical interventions and operative care' },
      { name: 'Psychiatry', code: 'PSYCHIATRY', description: 'Mental health and behavioral disorders' },
      { name: 'Internal Medicine', code: 'INTERNAL_MEDICINE', description: 'Adult diseases prevention and treatment' },
      { name: 'Pulmonology', code: 'PULMONOLOGY', description: 'Lungs and respiratory system disorders' },
      { name: 'Rheumatology', code: 'RHEUMATOLOGY', description: 'Autoimmune diseases and joint disorders' },
      { name: 'Veterinary Medicine', code: 'VETERINARY_MEDICINE', description: 'Veterinary clinical practice and animal care' },
    ];

    if (!category) {
      category = await (this.db as any).masterDataCategory.create({
        data: {
          code: 'MEDICAL_SPECIALTIES',
          name: 'Medical Specialties',
          description: 'Master catalogue of clinical specialties and subspecialties',
          status: 'ACTIVE',
        },
      });

      // Seed default specialties
      for (let i = 0; i < DEFAULT_SPECIALTIES.length; i++) {
        const item = DEFAULT_SPECIALTIES[i];
        await (this.db as any).masterDataItem.create({
          data: {
            categoryId: category.id,
            code: item.code,
            name: item.name,
            description: item.description,
            sortOrder: i + 1,
            isDefault: true,
            status: 'ACTIVE',
          },
        });
      }
    } else {
      // Ensure Pulmonology, Rheumatology, and other defaults exist in category
      for (const item of DEFAULT_SPECIALTIES) {
        const exists = await (this.db as any).masterDataItem.findFirst({
          where: {
            categoryId: category.id,
            OR: [
              { code: item.code },
              { name: { equals: item.name, mode: 'insensitive' } },
            ],
          },
        });
        if (!exists) {
          await (this.db as any).masterDataItem.create({
            data: {
              categoryId: category.id,
              code: item.code,
              name: item.name,
              description: item.description,
              sortOrder: 10,
              isDefault: false,
              status: 'ACTIVE',
            },
          });
        }
      }
    }

    const where: any = {
      categoryId: category.id,
      isDeleted: false,
    };

    if (activeOnly) {
      where.status = 'ACTIVE';
    }

    if (search && search.trim()) {
      where.OR = [
        { name: { contains: search.trim(), mode: 'insensitive' } },
        { code: { contains: search.trim(), mode: 'insensitive' } },
      ];
    }

    if (practiceType && practiceType.trim()) {
      where.clinicalPracticeType = practiceType.trim();
    }

    const items = await (this.db as any).masterDataItem.findMany({
      where,
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
    });

    return items.map((i: any) => ({
      id: i.id,
      code: i.code,
      name: i.name,
      description: i.description,
      clinicalPracticeType: i.clinicalPracticeType || (i.code === 'VETERINARIAN' || i.code === 'VETERINARY_MEDICINE' ? 'VETERINARY_MEDICINE' : 'HUMAN_HEALTHCARE'),
      status: i.status,
      sortOrder: i.sortOrder,
      isDefault: i.isDefault,
      createdAt: i.createdAt,
      updatedAt: i.updatedAt,
    }));
  }

  async addSpecialty(name: string, description?: string): Promise<any> {
    const trimmed = name.trim();
    if (trimmed.length < 2) {
      throw new BadRequestException('Specialty name must be at least 2 characters');
    }

    let category = await (this.db as any).masterDataCategory.findUnique({
      where: { code: 'MEDICAL_SPECIALTIES' },
    });
    if (!category) {
      await this.getSpecialties();
      category = await (this.db as any).masterDataCategory.findUnique({
        where: { code: 'MEDICAL_SPECIALTIES' },
      });
    }

    const existing = await (this.db as any).masterDataItem.findFirst({
      where: {
        categoryId: category.id,
        isDeleted: false,
        name: { equals: trimmed, mode: 'insensitive' },
      },
    });

    if (existing) {
      if (existing.status !== 'ACTIVE') {
        return await (this.db as any).masterDataItem.update({
          where: { id: existing.id },
          data: { status: 'ACTIVE', description: description || existing.description },
        });
      }
      throw new ConflictException(`Specialty "${trimmed}" already exists in the catalogue`);
    }

    let code = trimmed.toUpperCase().replace(/[^A-Z0-9]/g, '_');
    const codeDup = await (this.db as any).masterDataItem.findFirst({
      where: { categoryId: category.id, code },
    });
    if (codeDup) {
      code = `${code}_${Date.now().toString().slice(-4)}`;
    }

    const item = await (this.db as any).masterDataItem.create({
      data: {
        categoryId: category.id,
        code,
        name: trimmed,
        description: description || null,
        status: 'ACTIVE',
        sortOrder: 50,
      },
    });

    return {
      id: item.id,
      code: item.code,
      name: item.name,
      description: item.description,
      status: item.status,
      sortOrder: item.sortOrder,
      isDefault: item.isDefault,
      createdAt: item.createdAt,
      updatedAt: item.updatedAt,
    };
  }

  async updateSpecialty(id: string, data: { name?: string; description?: string; status?: string }): Promise<any> {
    const item = await (this.db as any).masterDataItem.findUnique({ where: { id } });
    if (!item) {
      throw new NotFoundException('Specialty not found in catalogue');
    }

    const updateData: any = {};
    if (data.name && data.name.trim()) {
      const trimmed = data.name.trim();
      const dup = await (this.db as any).masterDataItem.findFirst({
        where: {
          categoryId: item.categoryId,
          id: { not: id },
          isDeleted: false,
          name: { equals: trimmed, mode: 'insensitive' },
        },
      });
      if (dup) {
        throw new ConflictException(`Specialty "${trimmed}" already exists in the catalogue`);
      }
      updateData.name = trimmed;
    }

    if (data.description !== undefined) {
      updateData.description = data.description;
    }

    if (data.status) {
      updateData.status = data.status.toUpperCase() === 'ACTIVE' ? 'ACTIVE' : 'INACTIVE';
    }

    const updated = await (this.db as any).masterDataItem.update({
      where: { id },
      data: updateData,
    });

    return {
      id: updated.id,
      code: updated.code,
      name: updated.name,
      description: updated.description,
      status: updated.status,
      sortOrder: updated.sortOrder,
      isDefault: updated.isDefault,
      createdAt: updated.createdAt,
      updatedAt: updated.updatedAt,
    };
  }

  async deleteSpecialty(id: string): Promise<any> {
    const item = await (this.db as any).masterDataItem.findUnique({ where: { id } });
    if (!item) {
      throw new NotFoundException('Specialty not found in catalogue');
    }

    await (this.db as any).masterDataItem.update({
      where: { id },
      data: { status: 'INACTIVE' },
    });

    return {
      success: true,
      id,
      message: `Specialty "${item.name}" deactivated successfully without affecting existing doctor profiles`,
    };
  }

  async updatePatientPhoto(
    patientProfileId: string,
    photoUrl: string | null,
    photoKey: string | null,
  ): Promise<any> {
    return this.db.patientProfile.update({
      where: { id: patientProfileId },
      data: {
        photoUrl,
        photoKey,
      },
    });
  }

  async findPatientProfileByUserId(userId: string): Promise<any | null> {
    return this.db.patientProfile.findUnique({ where: { userId } });
  }

  async getDoctorRatingSummary(doctorProfileId: string, patientProfileId?: string | null) {
    const agg = await this.db.doctorRating.aggregate({
      where: { doctorProfileId },
      _avg: { rating: true },
      _count: { rating: true },
    });
    const totalRatings = agg._count.rating || 0;
    const averageRating = totalRatings > 0 && agg._avg.rating != null
      ? Number(agg._avg.rating.toFixed(1))
      : null;

    let myRating: number | null = null;
    if (patientProfileId) {
      const mine = await this.db.doctorRating.findUnique({
        where: {
          doctorProfileId_patientProfileId: { doctorProfileId, patientProfileId },
        },
        select: { rating: true },
      });
      myRating = mine?.rating ?? null;
    }

    return {
      doctorProfileId,
      averageRating,
      totalRatings,
      myRating,
    };
  }

  async upsertDoctorRating(doctorProfileId: string, patientProfileId: string, rating: number) {
    await this.db.doctorRating.upsert({
      where: {
        doctorProfileId_patientProfileId: { doctorProfileId, patientProfileId },
      },
      create: {
        doctorProfileId,
        patientProfileId,
        rating,
      },
      update: {
        rating,
      },
    });
    return this.getDoctorRatingSummary(doctorProfileId, patientProfileId);
  }
}
