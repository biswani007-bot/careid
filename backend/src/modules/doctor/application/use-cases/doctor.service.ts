import { Injectable, NotFoundException, BadRequestException, ForbiddenException, ConflictException, Inject, Optional } from '@nestjs/common';
import { randomUUID } from 'crypto';
import * as crypto from 'crypto';
import * as fs from 'fs';
import * as path from 'path';
import { validateImageBuffer, validateSafeUrl } from '@common/utils/file-security.util';
import { ClinicalPdfBuilder } from '@common/utils/clinical-pdf.builder';
import { IDoctorRepository } from '../../domain/repositories/doctor.repository.interface';
import {
  RegisterDoctorDto, AddQualificationDto, AddCertificationDto, AddExperienceDto,
  AttachDoctorDocumentDto, DoctorActionDto, RenewLicenseDto,
} from '../../presentation/dto/register-doctor.dto';
import {
  DoctorProfileFullResponseDto, DoctorDocumentResponseDto, DoctorHistoryItemDto, DoctorStatsResponseDto,
} from '../../presentation/dto/doctor-response.dto';
import { DoctorProfileResponseDto, ScheduleSlotResponseDto } from '../../presentation/dto/doctor-profile.dto';
import { DoctorPatientRecordsQueryDto } from '../../presentation/dto/doctor-patient-records.dto';
import {
  DoctorPatientsQueryDto,
  DoctorSubjectPaginationQueryDto,
  DoctorPatientSummaryDto,
  DoctorPatientDetailDto,
  CreateDoctorPrescriptionDto,
  DoctorPrescriptionResponseDto,
  CreateDoctorVitalsDto,
  DoctorVitalSignsResponseDto,
  MedicationItemDto,
  UpdatePrescriptionDto,
  PrescriptionRefillDto,
  DiscontinuePrescriptionDto,
  PrescriptionRefillItemDto,
  PrescriptionDetailDto,
  PrescriptionExportResponseDto,
  CreateHospitalAdmissionDto,
  HospitalAdmissionResponseDto,
} from '../../presentation/dto/doctor-patient-management.dto';
import {
  MedicalRecordResponseDto,
  MedicalTimelineItemDto,
} from '@modules/medical-record/presentation/dto/medical-record-response.dto';
import {
  CreateMedicalRecordDto,
  UpdateMedicalRecordDto,
} from '@modules/medical-record/presentation/dto/create-medical-record.dto';
import { PaginationQueryDto, PaginatedResponseDto, buildPaginationMeta } from '@common/dto/pagination.dto';
import { DoctorRegisterPatientDto, DoctorRegisterPatientResponseDto } from '../../presentation/dto/doctor-register-patient.dto';
import { QrService } from '@modules/qr/application/use-cases/qr.service';
import { QrEntityType } from '@modules/qr/presentation/dto/generate-qr.dto';
import { Logger } from 'nestjs-pino';
import { DoctorPatientAccessService } from '../services/doctor-patient-access.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';

const DOCTOR_DOCUMENT_LABELS: Record<string, string> = {
  CERTIFICATION_UPLOAD: 'Certification Upload',
  NPDB_LETTERS_UPLOAD: 'NPDB Letters Upload',
  LICENSE_UPLOAD: 'License Upload',
  MEDICAL_LICENSE: 'Certification Upload',
  GOVERNMENT_ID: 'NPDB Letters Upload',
  AFFILIATION_LETTER: 'License Upload',
  DEGREE_CERTIFICATE: 'Degree Certificate',
  BOARD_CERTIFICATE: 'Board Certificate',
};

export function getDoctorDocumentLabel(documentType?: string | null): string {
  const key = (documentType || '').trim().toUpperCase();
  return DOCTOR_DOCUMENT_LABELS[key] || key || 'Document';
}

@Injectable()
export class DoctorService {
  constructor(
    @Inject('IDoctorRepository')
    private readonly repository: IDoctorRepository,
    private readonly qrService: QrService,
    private readonly logger: Logger,
    @Optional() private readonly doctorAccessService?: DoctorPatientAccessService,
    @Optional() private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

  private mapDoctor(d: any): DoctorProfileFullResponseDto {
    return {
      id: d.id,
      userId: d.userId,
      fullName: d.fullName,
      gender: d.gender || undefined,
      dateOfBirth: d.dateOfBirth ? new Date(d.dateOfBirth).toISOString().split('T')[0] : undefined,
      profilePhotoUrl: d.profilePhotoUrl || undefined,
      digitalSignatureUrl: d.digitalSignatureUrl || undefined,
      biography: d.biography || undefined,
      professionalSummary: d.professionalSummary || undefined,
      yearsOfExperience: d.yearsOfExperience,
      primarySpecialization: d.primarySpecialization,
      secondarySpecializations: d.secondarySpecializations || [],
      clinicalPracticeType: d.clinicalPracticeType || 'HUMAN_HEALTHCARE',
      medicalCouncil: d.medicalCouncil,
      registrationNumber: d.registrationNumber,
      licenseNumber: d.licenseNumber,
      providerIdentifier: d.providerIdentifier,
      registrationState: d.registrationState || undefined,
      registrationCountry: d.registrationCountry || undefined,
      registrationIssueDate: d.registrationIssueDate ? new Date(d.registrationIssueDate).toISOString().split('T')[0] : undefined,
      registrationExpiryDate: d.registrationExpiryDate ? new Date(d.registrationExpiryDate).toISOString().split('T')[0] : undefined,
      verificationStatus: d.verificationStatus,
      verificationNotes: d.verificationNotes || undefined,
      verifiedBy: d.verifiedBy || undefined,
      verifiedAt: d.verifiedAt?.toISOString() || undefined,
      department: d.department || undefined,
      subSpecializations: d.subSpecializations || [],
      clinicalInterests: d.clinicalInterests || [],
      servicesOffered: d.servicesOffered || [],
      languagesSpoken: d.languagesSpoken || [],
      emergencyPhone: d.emergencyPhone || undefined,
      officeAddress: d.officeAddress || undefined,
      deaLicense: d.deaLicense || undefined,
      educationCredit: d.educationCredit || undefined,
      certificationsText: d.certificationsText || undefined,
      npdbLetters: d.npdbLetters || undefined,
      personalNpi: d.personalNpi || undefined,
      groupNpi: d.groupNpi || undefined,
      einNumber: d.einNumber || undefined,
      isDeleted: d.isDeleted,
      qualifications: d.qualifications?.map((q: any) => ({
        id: q.id,
        degreeName: q.degreeName,
        instituteName: q.instituteName,
        passingYear: q.passingYear,
        specialization: q.specialization || undefined,
        createdAt: q.createdAt.toISOString(),
      })) || [],
      certifications: d.certifications?.map((c: any) => ({
        id: c.id,
        title: c.title,
        issuingAuthority: c.issuingAuthority,
        issueDate: c.issueDate ? new Date(c.issueDate).toISOString().split('T')[0] : undefined,
        expiryDate: c.expiryDate ? new Date(c.expiryDate).toISOString().split('T')[0] : undefined,
        createdAt: c.createdAt.toISOString(),
      })) || [],
      experiences: d.experiences?.map((e: any) => ({
        id: e.id,
        designation: e.designation,
        hospitalName: e.hospitalName,
        startDate: new Date(e.startDate).toISOString().split('T')[0],
        endDate: e.endDate ? new Date(e.endDate).toISOString().split('T')[0] : undefined,
        isCurrent: e.isCurrent,
        createdAt: e.createdAt.toISOString(),
      })) || [],
      documents: d.documents?.map((doc: any) => ({
        id: doc.id,
        documentType: doc.documentType,
        documentLabel: getDoctorDocumentLabel(doc.documentType),
        medicalAttachmentId: doc.medicalAttachmentId || undefined,
        verificationStatus: doc.verificationStatus,
        fileName: doc.medicalAttachment?.originalName || doc.fileName || undefined,
        mimeType: doc.medicalAttachment?.mimeType || doc.mimeType || undefined,
        fileSize: doc.medicalAttachment?.fileSize || doc.fileSize || undefined,
        fileUrl: doc.medicalAttachment?.storageUrl || doc.fileUrl || `/api/v1/doctors/${d.id}/documents/${doc.id}/file`,
        createdAt: doc.createdAt.toISOString(),
      })) || [],
      facilities: Array.isArray(d.facilities)
        ? d.facilities
            .filter((f: any) => f.isActive !== false)
            .map((f: any) => ({
              id: f.id,
              facilityId: f.facilityId,
              facilityName: f.facility?.name || f.facilityName || undefined,
              name: f.facility?.name || f.facilityName || undefined,
              facilityType: f.facility?.facilityType || undefined,
              assignmentType: f.assignmentType || (f.isPrimary ? 'PRIMARY' : 'VISITING'),
              departmentId: f.departmentId || undefined,
              departmentName: f.department?.name || undefined,
              isActive: f.isActive !== false,
              isPrimary: f.assignmentType === 'PRIMARY' || Boolean(f.isPrimary),
            }))
        : undefined,
      createdAt: d.createdAt.toISOString(),
      updatedAt: d.updatedAt.toISOString(),
    };
  }

  // ─── Registration & Profile Management ────────────────────────────────────

  async registerDoctor(userId: string, dto: RegisterDoctorDto): Promise<DoctorProfileFullResponseDto> {
    let resolvedUserId = userId;
    if (!resolvedUserId) {
      if (!dto.phone) {
        throw new BadRequestException('phone is required for doctor self-registration');
      }
      const isDemo = dto.isDemo === true;
      if (isDemo && process.env.ENABLE_DEMO_TESTING !== 'true') {
        throw new ForbiddenException('Demo doctor registration is not enabled on this server');
      }
      const lookupPhone = isDemo ? `demo:${dto.phone.trim()}` : dto.phone.trim();
      const prisma = (this.repository as any).db || (this.repository as any).prisma;
      if (prisma?.user) {
        let user = await prisma.user.findUnique({ where: { phone: lookupPhone } });
        if (!user) {
          user = await prisma.user.create({
            data: {
              phone: lookupPhone,
              email: dto.email || null,
              status: 'ACTIVE',
            },
          });
        }
        resolvedUserId = user.id;
        const doctorRole = await prisma.role?.findFirst?.({
          where: { name: 'DOCTOR' },
        });
        if (doctorRole && prisma.userRole) {
          const existingRole = await prisma.userRole.findFirst({
            where: { userId: resolvedUserId, roleId: doctorRole.id },
          });
          if (!existingRole) {
            await prisma.userRole.create({
              data: { userId: resolvedUserId, roleId: doctorRole.id },
            });
          }
        }
      }
    }

    const existingProfile = await this.repository.findProfileByUserId(resolvedUserId);
    if (existingProfile) {
      throw new ConflictException('Doctor profile already exists for this user account');
    }

    const regDup = await this.repository.findDoctorByRegistrationNumber(dto.registrationNumber);
    if (regDup) {
      throw new ConflictException('Medical registration number already registered in Master Provider Registry');
    }

    const licDup = await this.repository.findDoctorByLicenseNumber(dto.licenseNumber);
    if (licDup) {
      throw new ConflictException('Medical license number already registered');
    }

    const deaTrimmed = typeof dto.deaLicense === 'string' ? dto.deaLicense.trim() : '';
    if (!deaTrimmed) {
      throw new BadRequestException('DEA is required');
    }
    const personalNpiRaw = typeof dto.personalNpi === 'string' ? dto.personalNpi.trim() : '';
    if (!personalNpiRaw) {
      throw new BadRequestException('Personal NPI is required');
    }
    const personalNpiDigits = personalNpiRaw.replace(/\D/g, '');
    if (personalNpiDigits.length !== 10 || personalNpiRaw.replace(/[\s-]/g, '') !== personalNpiDigits) {
      throw new BadRequestException('Personal NPI must be a 10-digit number');
    }

    let normalizedGroupNpi: string | null = null;
    if (dto.groupNpi !== undefined && dto.groupNpi !== null && String(dto.groupNpi).trim() !== '') {
      const groupNpiRaw = String(dto.groupNpi).trim();
      const groupNpiDigits = groupNpiRaw.replace(/\D/g, '');
      if (groupNpiDigits.length !== 10 || groupNpiRaw.replace(/[\s-]/g, '') !== groupNpiDigits) {
        throw new BadRequestException('Group NPI must be a 10-digit number');
      }
      normalizedGroupNpi = groupNpiDigits;
    }

    let normalizedEin: string | null = null;
    if (dto.einNumber !== undefined && dto.einNumber !== null && String(dto.einNumber).trim() !== '') {
      const cleanedEin = String(dto.einNumber).trim().replace(/\s+/g, '');
      if (!/^\d{2}-?\d{7}$/.test(cleanedEin)) {
        throw new BadRequestException('EIN Number must follow XX-XXXXXXX (9 digits) format');
      }
      normalizedEin = cleanedEin.includes('-')
        ? cleanedEin
        : `${cleanedEin.slice(0, 2)}-${cleanedEin.slice(2)}`;
    }

    const {
      firstName: _firstName,
      lastName: _lastName,
      email: _email,
      phone: _phone,
      licenseExpiryDate,
      additionalSpecializations,
      subSpecialty: _subSpecialty,
      primaryFacilityId,
      officeNumber: _officeNumber,
      ...doctorDto
    } = dto;

    const created = await this.repository.createDoctor({
      ...doctorDto,
      deaLicense: deaTrimmed,
      personalNpi: personalNpiDigits,
      groupNpi: normalizedGroupNpi,
      einNumber: normalizedEin,
      registrationExpiryDate:
        (doctorDto as any).registrationExpiryDate || licenseExpiryDate || undefined,
      secondarySpecializations:
        additionalSpecializations ?? doctorDto.secondarySpecializations,
      userId: resolvedUserId,
    });

    if (primaryFacilityId && typeof (this.repository as any).assignPrimaryFacility === 'function') {
      try {
        await (this.repository as any).assignPrimaryFacility(created.id, primaryFacilityId);
      } catch (err) {
        this.logger.warn({ msg: 'Primary facility assignment skipped during self-register', err });
      }
    }

    const hydrated = (await this.repository.findDoctorById(created.id)) || created;

    // Request QR identity token generation from Enterprise QR Subsystem
    try {
      const qr = await this.qrService.generateQr(resolvedUserId, {
        entityId: hydrated.id,
        entityType: QrEntityType.DOCTOR_ID,
      });
      (hydrated as any).qrToken = qr.token;
    } catch (err) {
      this.logger.warn({ msg: 'QR generation skipped for doctor profile', err });
    }

    await this.repository.createAuditLog({
      doctorProfileId: hydrated.id,
      action: 'REGISTERED',
      performedBy: resolvedUserId,
      details: `Master Doctor profile created with provider ID ${hydrated.providerIdentifier}`,
    });

    const mapped = this.mapDoctor(hydrated) as any;
    mapped.registrationUploadToken = this.signRegistrationUploadToken(hydrated.id, resolvedUserId);
    return mapped;
  }

  private getRegistrationTokenSecret(): string {
    return process.env.JWT_SECRET || 'careid-doctor-registration-upload-secret';
  }

  private signRegistrationUploadToken(doctorId: string, userId: string): string {
    const payload = Buffer.from(
      JSON.stringify({
        doctorId,
        userId,
        purpose: 'DOCTOR_REGISTRATION_UPLOAD',
        exp: Date.now() + 30 * 60 * 1000,
      }),
    ).toString('base64url');
    const sig = crypto
      .createHmac('sha256', this.getRegistrationTokenSecret())
      .update(payload)
      .digest('base64url');
    return `${payload}.${sig}`;
  }

  async verifyRegistrationUploadToken(
    doctorId: string,
    token: string,
  ): Promise<{ doctorId: string; userId: string }> {
    if (!token || !token.includes('.')) {
      throw new ForbiddenException('Valid registration upload token is required');
    }
    const [payloadB64, sig] = token.split('.', 2);
    const expectedSig = crypto
      .createHmac('sha256', this.getRegistrationTokenSecret())
      .update(payloadB64)
      .digest('base64url');
    if (
      sig.length !== expectedSig.length ||
      !crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(expectedSig))
    ) {
      throw new ForbiddenException('Invalid registration upload token');
    }
    let parsed: any;
    try {
      parsed = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));
    } catch {
      throw new ForbiddenException('Malformed registration upload token');
    }
    if (
      parsed?.purpose !== 'DOCTOR_REGISTRATION_UPLOAD' ||
      parsed?.doctorId !== doctorId ||
      !parsed?.userId ||
      typeof parsed?.exp !== 'number' ||
      Date.now() > parsed.exp
    ) {
      throw new ForbiddenException('Registration upload token expired or mismatched');
    }
    const doctor = await this.repository.findDoctorById(doctorId);
    if (!doctor || doctor.userId !== parsed.userId || doctor.verificationStatus !== 'PENDING') {
      throw new ForbiddenException('Registration upload token is only valid for pending registration');
    }
    return { doctorId: parsed.doctorId, userId: parsed.userId };
  }

  async getDoctors(
    page = 1,
    limit = 50,
    specialty?: string,
    search?: string,
    status?: string,
    practiceType?: string,
  ): Promise<DoctorProfileFullResponseDto[]> {
    const filterVerified = status === 'VERIFIED';
    let doctors = filterVerified
      ? await this.repository.findDoctors(false, page, limit, true, practiceType)
      : await this.repository.findDoctors(false, page, limit, false, practiceType);

    if (status && !filterVerified) {
      doctors = doctors.filter((d: any) => d.verificationStatus === status);
    }
    if (specialty) {
      const specLower = specialty.toLowerCase();
      doctors = doctors.filter((d: any) =>
        (d.specialization || d.primarySpecialization || '').toLowerCase().includes(specLower) ||
        (d.department || '').toLowerCase().includes(specLower),
      );
    }
    if (search) {
      const searchLower = search.toLowerCase();
      doctors = doctors.filter((d: any) =>
        `${d.firstName || ''} ${d.lastName || ''} ${d.fullName || ''}`.toLowerCase().includes(searchLower) ||
        (d.licenseNumber || '').toLowerCase().includes(searchLower) ||
        (d.specialization || d.primarySpecialization || '').toLowerCase().includes(searchLower),
      );
    }
    return doctors.map((d) => this.mapDoctor(d));
  }

  async getVerifiedCategories() {
    return this.repository.getVerifiedCategoryCounts();
  }

  async getPendingDoctors(): Promise<DoctorProfileFullResponseDto[]> {
    const doctors = await this.repository.findPendingDoctors();
    return doctors.map((d) => this.mapDoctor(d));
  }

  async getMyProfile(userId: string): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findProfileByUserId(userId);
    if (!doctor || doctor.isDeleted) {
      throw new NotFoundException('Doctor profile not found for authenticated user');
    }
    return this.mapDoctor(doctor);
  }

  async getDoctorById(
    id: string,
    caller?: { userId?: string; roles?: string[] },
  ): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found in Master Registry');
    }

    if (caller) {
      const roles = caller.roles || [];
      const isStaffOrAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));
      const isOwner = caller.userId && doctor.userId === caller.userId;

      if (!isStaffOrAdmin && !isOwner) {
        const userStatus = (doctor as any).user?.status;
        const isEligibleProvider =
          !doctor.isDeleted &&
          doctor.verificationStatus === 'VERIFIED' &&
          (!userStatus || userStatus === 'ACTIVE');

        if (!isEligibleProvider) {
          throw new NotFoundException('Doctor profile not found in Master Registry');
        }
      }
    }

    return this.mapDoctor(doctor);
  }

  async updateDoctor(
    id: string,
    dto: Partial<RegisterDoctorDto>,
    caller?: { userId: string; roles: string[] },
  ): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    // Enforce strict post-registration credential ownership:
    // Neither Admin nor callers via PUT /doctors/:id may modify doctor-managed Professional Credentials.
    const doctorOnlyCredentialFields = [
      'deaLicense',
      'educationCredit',
      'certificationsText',
      'npdbLetters',
      'personalNpi',
      'groupNpi',
      'einNumber',
    ];
    for (const field of doctorOnlyCredentialFields) {
      if ((dto as any)[field] !== undefined) {
        throw new ForbiddenException(
          'Professional credentials can only be updated by the authenticated doctor via PATCH /doctors/me/professional-credentials',
        );
      }
    }

    if (caller) {
      const isSuperAdmin = caller.roles?.includes('SUPER_ADMIN');
      const isAdmin = caller.roles?.includes('ADMIN');
      const isOwner = doctor.userId === caller.userId;

      if (!isSuperAdmin && !isAdmin && !isOwner) {
        throw new ForbiddenException('You are not authorized to update another doctor\'s profile');
      }

      if (!isSuperAdmin && !isAdmin) {
        const protectedFields = [
          'clinicalPracticeType',
          'verificationStatus',
          'verificationNotes',
          'verifiedBy',
          'verifiedAt',
          'registrationNumber',
          'licenseNumber',
          'providerIdentifier',
          'medicalCouncil',
          'isDeleted',
          'deletedAt',
          'userId',
        ];
        for (const field of protectedFields) {
          if ((dto as any)[field] !== undefined) {
            throw new ForbiddenException(
              `Clinicians are not authorized to modify protected credential or administrative field: ${field}`,
            );
          }
        }
      }
    }

    if (dto.yearsOfExperience !== undefined) {
      const yrs = Number(dto.yearsOfExperience);
      if (!Number.isFinite(yrs) || !Number.isInteger(yrs) || yrs < 0 || yrs > 80) {
        throw new BadRequestException(
          'yearsOfExperience must be a whole number between 0 and 80',
        );
      }
    }

    if (dto.professionalSummary !== undefined && dto.professionalSummary !== null) {
      if (String(dto.professionalSummary).trim().length > 2000) {
        throw new BadRequestException(
          'professionalSummary must not exceed 2000 characters',
        );
      }
    }

    if ((dto as any).biography !== undefined && (dto as any).biography !== null) {
      if (String((dto as any).biography).trim().length > 2000) {
        throw new BadRequestException(
          'biography must not exceed 2000 characters',
        );
      }
    }

    if (dto.primarySpecialization !== undefined) {
      if (String(dto.primarySpecialization).trim().length < 2) {
        throw new BadRequestException(
          'primarySpecialization must be at least 2 characters',
        );
      }
    }

    const updatePayload: any = { ...dto };
    if (updatePayload.registrationExpiryDate === undefined && updatePayload.licenseExpiryDate !== undefined) {
      updatePayload.registrationExpiryDate = updatePayload.licenseExpiryDate;
    }
    delete updatePayload.licenseExpiryDate;

    if (updatePayload.officeAddress !== undefined && updatePayload.officeAddress !== null) {
      const trimmedAddr = String(updatePayload.officeAddress).trim();
      if (trimmedAddr.length > 500) {
        throw new BadRequestException('officeAddress must not exceed 500 characters');
      }
      updatePayload.officeAddress = trimmedAddr.length > 0 ? trimmedAddr : null;
    }

    const updated = await this.repository.updateDoctor(id, updatePayload);

    await this.repository.createAuditLog({
      doctorProfileId: id,
      action: 'UPDATED',
      performedBy: caller?.userId,
      details: 'Updated master doctor profile details',
    });

    return this.mapDoctor(updated);
  }

  async updateMyProfessionalCredentials(
    userId: string,
    dto: {
      deaLicense?: string | null;
      educationCredit?: string | null;
      certificationsText?: string | null;
      npdbLetters?: string | null;
      personalNpi?: string | null;
      groupNpi?: string | null;
      einNumber?: string | null;
    },
  ): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findProfileByUserId(userId);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const normalized: Record<string, string | null | undefined> = {};
    const fieldRules: Array<{ key: keyof typeof dto; label: string; maxLen: number; required?: boolean }> = [
      { key: 'deaLicense', label: 'DEA', maxLen: 64, required: true },
      { key: 'personalNpi', label: 'Personal NPI', maxLen: 32, required: true },
      { key: 'groupNpi', label: 'Group NPI', maxLen: 32 },
      { key: 'einNumber', label: 'EIN Number', maxLen: 32 },
      { key: 'educationCredit', label: 'Education Credit', maxLen: 120 },
      { key: 'certificationsText', label: 'Certifications', maxLen: 1000 },
      { key: 'npdbLetters', label: 'NPDB: Letters', maxLen: 500 },
    ];
    const updatedKeys: string[] = [];

    for (const rule of fieldRules) {
      if (dto[rule.key] !== undefined) {
        const raw = dto[rule.key];
        const trimmed = raw === null ? '' : String(raw).trim();
        if (rule.required && trimmed.length === 0) {
          throw new BadRequestException(`${rule.label} is required`);
        }
        if (trimmed.length > rule.maxLen) {
          throw new BadRequestException(`${rule.label} must not exceed ${rule.maxLen} characters`);
        }
        normalized[rule.key] = trimmed.length > 0 ? trimmed : null;
        updatedKeys.push(rule.label);
      }
    }

    if (normalized.personalNpi) {
      const digitsOnly = normalized.personalNpi.replace(/\D/g, '');
      if (digitsOnly.length !== 10 || normalized.personalNpi.replace(/[\s-]/g, '') !== digitsOnly) {
        throw new BadRequestException('Personal NPI must be a 10-digit number');
      }
      normalized.personalNpi = digitsOnly;
    }

    if (normalized.groupNpi) {
      const digitsOnly = normalized.groupNpi.replace(/\D/g, '');
      if (digitsOnly.length !== 10 || normalized.groupNpi.replace(/[\s-]/g, '') !== digitsOnly) {
        throw new BadRequestException('Group NPI must be a 10-digit number');
      }
      normalized.groupNpi = digitsOnly;
    }

    if (normalized.einNumber) {
      const cleaned = normalized.einNumber.replace(/\s+/g, '');
      if (!/^\d{2}-?\d{7}$/.test(cleaned)) {
        throw new BadRequestException('EIN Number must follow XX-XXXXXXX (9 digits) format');
      }
      normalized.einNumber = cleaned.includes('-')
        ? cleaned
        : `${cleaned.slice(0, 2)}-${cleaned.slice(2)}`;
    }

    const updated = typeof this.repository.updateProfessionalCredentials === 'function'
      ? await this.repository.updateProfessionalCredentials(doctor.id, normalized)
      : await this.repository.updateDoctor(doctor.id, normalized);

    // Log ONLY field labels updated — NEVER log sensitive credential values.
    if (updatedKeys.length > 0) {
      await this.repository.createHistory(doctor.id, {
        action: 'PROFESSIONAL_CREDENTIALS_UPDATED',
        previousStatus: doctor.verificationStatus,
        newStatus: doctor.verificationStatus,
        reason: `Updated fields: ${updatedKeys.join(', ')}`,
        performedBy: userId,
      });
    }

    return this.mapDoctor(updated);
  }

  async requestCredentialUpdate(
    id: string,
    callerUserId: string,
    payload: {
      registrationNumber?: string;
      licenseNumber?: string;
      medicalCouncil?: string;
      registrationExpiryDate?: string;
      reason?: string;
    },
  ): Promise<{ success: boolean; status: string; message: string; doctor: DoctorProfileFullResponseDto }> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');
    if (doctor.userId !== callerUserId) {
      throw new ForbiddenException('You can only request credential updates for your own profile');
    }

    const changes: string[] = [];
    if (payload.registrationNumber?.trim()) {
      changes.push(`registrationNumber: "${payload.registrationNumber.trim()}"`);
    }
    if (payload.licenseNumber?.trim()) {
      changes.push(`licenseNumber: "${payload.licenseNumber.trim()}"`);
    }
    if (payload.medicalCouncil?.trim()) {
      changes.push(`medicalCouncil: "${payload.medicalCouncil.trim()}"`);
    }
    if (payload.registrationExpiryDate?.trim()) {
      changes.push(`registrationExpiryDate: "${payload.registrationExpiryDate.trim()}"`);
    }
    if (changes.length === 0) {
      throw new BadRequestException('At least one credential field change must be provided');
    }

    const summary = `[PENDING CREDENTIAL UPDATE] Proposed: ${changes.join(', ')}${payload.reason?.trim() ? ` | Reason: ${payload.reason.trim()}` : ''}`;

    // Preserve verified registrationNumber/licenseNumber/medicalCouncil until admin approval
    const updated = await this.repository.updateDoctor(id, {
      verificationNotes: summary,
    });

    await this.repository.createHistory(id, {
      action: 'CREDENTIAL_UPDATE_REQUESTED',
      previousStatus: doctor.verificationStatus,
      newStatus: 'PENDING_REVIEW',
      reason: summary,
      performedBy: callerUserId,
    });

    await this.repository.createAuditLog({
      doctorProfileId: id,
      action: 'CREDENTIAL_UPDATE_REQUESTED',
      performedBy: callerUserId,
      details: summary,
    });

    return {
      success: true,
      status: 'PENDING_REVIEW',
      message: 'Credential update request submitted for administrative verification. Existing verified credentials remain active until approved.',
      doctor: this.mapDoctor(updated),
    };
  }

  async softDeleteDoctor(id: string): Promise<{ message: string }> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    await this.repository.softDeleteDoctor(id);
    return { message: 'Doctor profile soft-deleted from active registry' };
  }

  // ─── Verification Workflow ───────────────────────────────────────────────

  async verifyDoctor(id: string, dto: DoctorActionDto, verifierUserId?: string): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const prevStatus = doctor.verificationStatus;
    const updated = await this.repository.updateDoctor(id, {
      verificationStatus: 'VERIFIED',
      verificationNotes: dto.reason || 'Medical credentials verified by admin',
      verifiedBy: verifierUserId || 'ADMIN',
      verifiedAt: new Date(),
    });

    if (doctor.userId) {
      const prisma = (this.repository as any).db;
      const isVet = String(doctor.clinicalPracticeType || '').toUpperCase().includes('VET');
      const targetRoleName = isVet ? 'VETERINARIAN' : 'DOCTOR';
      const targetRole = await prisma.role.findFirst({ where: { name: targetRoleName } });
      if (targetRole) {
        const existingRole = await prisma.userRole.findFirst({
          where: { userId: doctor.userId, roleId: targetRole.id },
        });
        if (!existingRole) {
          await prisma.userRole.create({
            data: { userId: doctor.userId, roleId: targetRole.id },
          });
        }
      }

      if (typeof prisma.user?.updateMany === 'function') {
        await prisma.user.updateMany({
          where: {
            id: doctor.userId,
            accountVerificationStatus: { not: 'VERIFIED' },
          },
          data: {
            accountVerificationStatus: 'VERIFIED',
            accountVerifiedAt: new Date(),
            accountVerificationMethod: 'ADMIN',
            ...(verifierUserId ? { accountVerifiedById: verifierUserId } : {}),
          },
        });
      }
    }

    await this.repository.createHistory(id, {
      action: 'VERIFIED',
      previousStatus: prevStatus,
      newStatus: 'VERIFIED',
      reason: dto.reason || 'Credentials verified',
      performedBy: verifierUserId || 'ADMIN',
    });

    await this.repository.createAuditLog({
      doctorProfileId: id,
      action: 'VERIFIED',
      performedBy: verifierUserId,
      details: 'Doctor profile status set to VERIFIED',
    });

    return this.mapDoctor(updated);
  }

  async rejectDoctor(id: string, dto: DoctorActionDto, verifierUserId?: string): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const prevStatus = doctor.verificationStatus;
    const note = dto.reason || dto.notes;
    const updated = await this.repository.updateDoctor(id, {
      verificationStatus: 'REJECTED',
      verificationNotes: note || 'Credentials verification rejected',
    });

    await this.repository.createHistory(id, {
      action: 'REJECTED',
      previousStatus: prevStatus,
      newStatus: 'REJECTED',
      reason: note || 'Verification rejected',
      performedBy: verifierUserId || 'ADMIN',
    });

    return this.mapDoctor(updated);
  }

  async suspendDoctor(id: string, dto: DoctorActionDto, adminUserId?: string): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const prevStatus = doctor.verificationStatus;
    const note = dto.reason || dto.notes;
    const updated = await this.repository.updateDoctor(id, {
      verificationStatus: 'SUSPENDED',
      verificationNotes: note || 'Practice suspended',
    });

    await this.repository.createHistory(id, {
      action: 'SUSPENDED',
      previousStatus: prevStatus,
      newStatus: 'SUSPENDED',
      reason: note || 'Registration suspended',
      performedBy: adminUserId || 'ADMIN',
    });

    return this.mapDoctor(updated);
  }

  async restoreDoctor(
    id: string,
    dto: DoctorActionDto,
    caller?: { userId: string; roles?: string[] } | string,
  ): Promise<DoctorProfileFullResponseDto> {
    const callerUserId = typeof caller === 'string' ? caller : caller?.userId;
    const callerRoles = typeof caller === 'string' ? [] : (caller?.roles || []);

    const doctor = await this.repository.findDoctorById(id, true);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const isSuperAdmin = callerRoles.includes('SUPER_ADMIN');
    const isAdmin = callerRoles.includes('ADMIN');
    const isFacilityAdmin = callerRoles.includes('FACILITY_ADMIN');

    if (callerRoles.length > 0 && !isSuperAdmin && !isAdmin && isFacilityAdmin) {
      const adminFacilityIds = await this.repository.getUserFacilityIds(callerUserId || '');
      const doctorFacilityIds = await this.repository.getDoctorActiveFacilityIds(id);

      const hasSharedFacility =
        adminFacilityIds.length > 0 &&
        doctorFacilityIds.some((facId) => adminFacilityIds.includes(facId));

      if (!hasSharedFacility) {
        throw new ForbiddenException(
          'Facility administrators can only restore doctors affiliated with their facility',
        );
      }
    }

    const prevStatus = doctor.verificationStatus;
    const note = dto.reason || dto.notes;

    // Avoid direct transition to VERIFIED without checking whether credentials were ever verified
    const wasPreviouslyVerified = Boolean(doctor.verifiedAt && doctor.verifiedBy);
    const targetStatus = wasPreviouslyVerified ? 'VERIFIED' : 'PENDING';

    const updated = await this.repository.updateDoctor(id, {
      verificationStatus: targetStatus,
      isDeleted: false,
      deletedAt: null,
    });

    await this.repository.createHistory(id, {
      action: 'RESTORED',
      previousStatus: prevStatus,
      newStatus: targetStatus,
      reason:
        note ||
        (wasPreviouslyVerified
          ? 'Registration restored'
          : 'Registration restored to pending credential verification'),
      performedBy: callerUserId || 'ADMIN',
    });

    await this.repository.createAuditLog({
      doctorProfileId: id,
      action: 'RESTORED',
      performedBy: callerUserId,
      details: `Doctor registration restored to ${targetStatus}`,
    });

    return this.mapDoctor(updated);
  }

  async renewLicense(id: string, dto: RenewLicenseDto, adminUserId?: string): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const prevExpiry = doctor.registrationExpiryDate;
    const updated = await this.repository.updateDoctor(id, {
      registrationExpiryDate: new Date(dto.newExpiryDate),
      verificationStatus: 'VERIFIED',
    });

    await this.repository.createHistory(id, {
      action: 'LICENSE_RENEWED',
      newStatus: 'VERIFIED',
      reason: dto.reason || `License extended to ${dto.newExpiryDate}`,
      performedBy: adminUserId || 'ADMIN',
    });

    return this.mapDoctor(updated);
  }

  // ─── Sub-entity Management (Qualifications & Documents) ────────────────────

  async addQualification(id: string, dto: AddQualificationDto): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    await this.repository.addQualification(id, dto);
    const updated = await this.repository.findDoctorById(id);
    return this.mapDoctor(updated!);
  }

  async addCertification(id: string, dto: AddCertificationDto): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    await this.repository.addCertification(id, dto);
    const updated = await this.repository.findDoctorById(id);
    return this.mapDoctor(updated!);
  }

  async addExperience(id: string, dto: AddExperienceDto): Promise<DoctorProfileFullResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    await this.repository.addExperience(id, dto);
    const updated = await this.repository.findDoctorById(id);
    return this.mapDoctor(updated!);
  }

  async attachDocument(id: string, dto: AttachDoctorDocumentDto): Promise<DoctorDocumentResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const doc = await this.repository.attachDocument(id, dto);

    await this.repository.createAuditLog({
      doctorProfileId: id,
      action: 'DOCUMENT_ATTACHED',
      details: `Attached ${dto.documentType} document using MedicalAttachment ${dto.medicalAttachmentId}`,
    });

    return {
      id: doc.id,
      documentType: doc.documentType,
      documentLabel: getDoctorDocumentLabel(doc.documentType),
      medicalAttachmentId: doc.medicalAttachmentId || undefined,
      verificationStatus: doc.verificationStatus,
      createdAt: doc.createdAt.toISOString(),
    };
  }

  async getDocuments(id: string): Promise<DoctorDocumentResponseDto[]> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const docs = await this.repository.findDocumentsByDoctorId(id);
    const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'doctor-documents', id);
    const filesOnDisk = fs.existsSync(uploadDir) ? fs.readdirSync(uploadDir) : [];

    return docs.map((d) => {
      const matchedFile = filesOnDisk.find((f) => f.startsWith(`${d.id}_`));
      let fileName: string | undefined = (d as any).medicalAttachment?.originalName || undefined;
      let mimeType: string | undefined = (d as any).medicalAttachment?.mimeType || undefined;
      let fileSize: number | undefined = (d as any).medicalAttachment?.fileSize || undefined;
      let fileUrl: string | undefined = (d as any).medicalAttachment?.storageUrl || undefined;

      if (matchedFile) {
        const fullPath = path.join(uploadDir, matchedFile);
        const stat = fs.statSync(fullPath);
        fileName = matchedFile.substring(d.id.length + 1);
        fileSize = stat.size;
        const lower = fileName.toLowerCase();
        mimeType = lower.endsWith('.pdf')
          ? 'application/pdf'
          : lower.endsWith('.png')
            ? 'image/png'
            : 'image/jpeg';
        fileUrl = `/api/v1/doctors/${id}/documents/${d.id}/file`;
      }

      return {
        id: d.id,
        documentType: d.documentType,
        documentLabel: getDoctorDocumentLabel(d.documentType),
        medicalAttachmentId: d.medicalAttachmentId || undefined,
        verificationStatus: d.verificationStatus,
        fileName,
        mimeType,
        fileSize,
        fileUrl,
        createdAt: d.createdAt.toISOString(),
      };
    });
  }

  async uploadDocument(
    callerUserId: string,
    roles: string[],
    id: string,
    documentTypeInput: string | undefined,
    file: any,
  ): Promise<DoctorDocumentResponseDto> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const isAdmin = roles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN');
    if (!isAdmin && doctor.userId !== callerUserId) {
      throw new ForbiddenException('You can only upload credentials for your own profile');
    }

    if (!file || !file.buffer || file.buffer.length === 0) {
      throw new BadRequestException('A credential document file is required');
    }
    if (file.size > 10 * 1024 * 1024) {
      throw new BadRequestException('Document file size exceeds maximum limit of 10MB');
    }

    const allowedDocTypes = [
      // Current canonical Professional Documents (Optional) slots
      'CERTIFICATION_UPLOAD',
      'NPDB_LETTERS_UPLOAD',
      'LICENSE_UPLOAD',
      // Legacy document types retained for full backward compatibility
      'MEDICAL_LICENSE',
      'DEGREE_CERTIFICATE',
      'GOVERNMENT_ID',
      'BOARD_CERTIFICATE',
      'AFFILIATION_LETTER',
    ];
    const documentType = (documentTypeInput || 'LICENSE_UPLOAD').trim().toUpperCase();
    if (!allowedDocTypes.includes(documentType)) {
      throw new BadRequestException(`Invalid documentType. Allowed: ${allowedDocTypes.join(', ')}`);
    }

    const buf: Buffer = file.buffer;
    const isPdf = buf.length >= 5 && buf.subarray(0, 5).toString('ascii') === '%PDF-';
    let safeExt = '';
    let mimeType = '';
    if (isPdf) {
      safeExt = 'pdf';
      mimeType = 'application/pdf';
    } else {
      const detectedExt = validateImageBuffer(buf).toLowerCase();
      if (!['jpg', 'jpeg', 'png'].includes(detectedExt)) {
        throw new BadRequestException('Only PDF, JPG, JPEG, and PNG documents are allowed');
      }
      safeExt = detectedExt === 'png' ? 'png' : 'jpg';
      mimeType = safeExt === 'png' ? 'image/png' : 'image/jpeg';
    }

    const doc = await this.repository.attachDocument(id, { documentType });

    const rawBase = path
      .basename(file.originalname || `credential.${safeExt}`)
      .replace(/[^a-zA-Z0-9._-]/g, '_');
    const safeOriginalName = rawBase.toLowerCase().endsWith(`.${safeExt}`) ? rawBase : `${rawBase}.${safeExt}`;

    const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'doctor-documents', id);
    if (!fs.existsSync(uploadDir)) {
      fs.mkdirSync(uploadDir, { recursive: true });
    }
    const targetPath = path.join(uploadDir, `${doc.id}_${safeOriginalName}`);
    fs.writeFileSync(targetPath, buf);

    await this.repository.createAuditLog({
      doctorProfileId: id,
      action: 'DOCUMENT_UPLOADED',
      performedBy: callerUserId,
      details: `Uploaded ${documentType} document (${safeOriginalName}, ${buf.length} bytes)`,
    });

    return {
      id: doc.id,
      documentType: doc.documentType,
      documentLabel: getDoctorDocumentLabel(doc.documentType),
      medicalAttachmentId: doc.medicalAttachmentId || undefined,
      verificationStatus: doc.verificationStatus,
      fileName: safeOriginalName,
      mimeType,
      fileSize: buf.length,
      fileUrl: `/api/v1/doctors/${id}/documents/${doc.id}/file`,
      createdAt: doc.createdAt.toISOString(),
    };
  }

  async getDocumentFile(
    callerUserId: string,
    roles: string[],
    id: string,
    docId: string,
  ): Promise<{ buffer: Buffer; fileName: string; mimeType: string }> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const isAdmin = roles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN');
    if (!isAdmin && doctor.userId !== callerUserId) {
      throw new ForbiddenException('You can only access your own credential documents');
    }

    const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'doctor-documents', id);
    if (fs.existsSync(uploadDir)) {
      const matched = fs.readdirSync(uploadDir).find((f) => f.startsWith(`${docId}_`));
      if (matched) {
        const fullPath = path.join(uploadDir, matched);
        const fileName = matched.substring(docId.length + 1);
        const lower = fileName.toLowerCase();
        const mimeType = lower.endsWith('.pdf')
          ? 'application/pdf'
          : lower.endsWith('.png')
            ? 'image/png'
            : 'image/jpeg';

        return {
          buffer: fs.readFileSync(fullPath),
          fileName,
          mimeType,
        };
      }
    }

    const docs = await this.repository.findDocumentsByDoctorId(id);
    const doc = docs.find((d) => d.id === docId) as any;
    if (doc?.medicalAttachment?.storageKey) {
      const safeDataRoot = path.resolve(process.cwd(), 'data');
      const candidatePath = path.resolve(process.cwd(), doc.medicalAttachment.storageKey);
      if (candidatePath.startsWith(safeDataRoot) && fs.existsSync(candidatePath)) {
        const fileName = doc.medicalAttachment.originalName || path.basename(candidatePath);
        const mimeType = doc.medicalAttachment.mimeType || 'application/octet-stream';
        return {
          buffer: fs.readFileSync(candidatePath),
          fileName,
          mimeType,
        };
      }
    }

    throw new NotFoundException('Document file not found');
  }

  async deleteDocument(
    callerUserId: string,
    roles: string[],
    id: string,
    docId: string,
    reason?: string,
  ): Promise<{
    success: boolean;
    id: string;
    doctorProfileId: string;
    documentType: string;
    deletedFile: boolean;
    sharedAttachmentPreserved: boolean;
  }> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const isAdmin = roles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN');
    if (!isAdmin && doctor.userId !== callerUserId) {
      throw new ForbiddenException('You can only delete credential documents for your own profile');
    }

    // Retrieve exact document and verify relationship to the requested doctor
    let doc: any = null;
    if (typeof this.repository.findDocumentById === 'function') {
      doc = await this.repository.findDocumentById(docId);
    } else {
      const docs = await this.repository.findDocumentsByDoctorId(id);
      doc = docs.find((d) => d.id === docId) || null;
    }

    if (!doc || doc.doctorProfileId !== id) {
      throw new NotFoundException('Document not found for this doctor profile');
    }

    const previousStatus = String(doc.verificationStatus || 'PENDING').toUpperCase();
    const trimmedReason = reason?.trim() || undefined;

    // Verified document protection: only ADMIN/SUPER_ADMIN with an explicit reason
    if (previousStatus === 'VERIFIED') {
      if (!isAdmin) {
        throw new ForbiddenException(
          'Verified credential documents cannot be deleted directly by a doctor. Please contact an administrator.',
        );
      }
      if (!trimmedReason) {
        throw new BadRequestException(
          'A deletion reason is required to delete a verified credential document.',
        );
      }
    }

    // Record audit event (and verification history when deleting a verified credential)
    await this.repository.createAuditLog({
      doctorProfileId: id,
      action: previousStatus === 'VERIFIED' ? 'VERIFIED_DOCUMENT_DELETED' : 'DOCUMENT_DELETED',
      performedBy: callerUserId,
      details: `Deleted ${doc.documentType} document (${doc.id}, previousStatus=${previousStatus})${trimmedReason ? ` — Reason: ${trimmedReason}` : ''}`,
    });

    if (previousStatus === 'VERIFIED') {
      await this.repository.createHistory(id, {
        action: 'DOCUMENT_DELETED',
        previousStatus: doctor.verificationStatus,
        newStatus: doctor.verificationStatus,
        reason: `Verified document ${doc.documentType} (${doc.id}) removed by admin: ${trimmedReason}`,
        performedBy: callerUserId,
      });
    }

    // Delete only the DoctorDocument DB row — never delete shared MedicalAttachment rows
    if (typeof this.repository.deleteDocument === 'function') {
      await this.repository.deleteDocument(docId);
    } else {
      const prisma = (this.repository as any).db;
      if (prisma?.doctorDocument?.delete) {
        await prisma.doctorDocument.delete({ where: { id: docId } });
      }
    }

    // Safely unlink ONLY the private disk file inside data/uploads/doctor-documents/<doctorId>/<docId>_*
    let deletedFile = false;
    const baseRoot = path.resolve(process.cwd(), 'data', 'uploads', 'doctor-documents');
    const uploadDir = path.resolve(baseRoot, id);
    if (uploadDir.startsWith(baseRoot + path.sep) && fs.existsSync(uploadDir)) {
      const matched = fs.readdirSync(uploadDir).filter((f) => f.startsWith(`${docId}_`));
      for (const fileName of matched) {
        const candidatePath = path.resolve(uploadDir, fileName);
        if (candidatePath.startsWith(uploadDir + path.sep)) {
          try {
            fs.unlinkSync(candidatePath);
            deletedFile = true;
          } catch (unlinkErr) {
            this.logger.warn({
              msg: 'Private doctor document file unlink skipped',
              docId,
              doctorId: id,
              err: (unlinkErr as Error)?.message,
            });
          }
        }
      }
    }

    return {
      success: true,
      id: doc.id,
      doctorProfileId: id,
      documentType: doc.documentType,
      deletedFile,
      sharedAttachmentPreserved: Boolean(doc.medicalAttachmentId),
    };
  }

  async generateQr(userId: string, id: string): Promise<{ doctorId: string; qrToken: string }> {
    const doctor = await this.repository.findDoctorById(id);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const qr = await this.qrService.generateQr(userId, {
      entityId: id,
      entityType: QrEntityType.DOCTOR_ID,
    });

    return { doctorId: id, qrToken: qr.token };
  }

  async getHistory(id: string): Promise<DoctorHistoryItemDto[]> {
    const doctor = await this.repository.findDoctorById(id, true);
    if (!doctor) throw new NotFoundException('Doctor profile not found');

    const history = await this.repository.findHistoryByDoctorId(id);
    return history.map((h) => ({
      id: h.id,
      doctorProfileId: h.doctorProfileId,
      action: h.action,
      previousStatus: h.previousStatus || undefined,
      newStatus: h.newStatus,
      reason: h.reason || undefined,
      performedBy: h.performedBy || undefined,
      createdAt: h.createdAt.toISOString(),
    }));
  }

  // ─── Search & Statistics ──────────────────────────────────────────────────

  async searchDoctors(query: string, filterVerified = false, practiceType?: string): Promise<DoctorProfileFullResponseDto[]> {
    if (!query || query.trim().length === 0) return [];
    const doctors = await this.repository.searchDoctors(query.trim(), filterVerified, practiceType);
    return doctors.map((d) => this.mapDoctor(d));
  }

  async getStatistics(): Promise<DoctorStatsResponseDto> {
    return this.repository.getStatistics();
  }

  // ─── Legacy Method Hooks (Backward Compatibility) ──────────────────────────

  async getDoctorProfile(doctorId: string): Promise<DoctorProfileResponseDto> {
    const doctor = await this.repository.findDoctorById(doctorId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }

    return {
      id: doctor.id,
      fullName: doctor.fullName,
      specialization: doctor.primarySpecialization,
      credentials: doctor.medicalCouncil || 'MD',
    };
  }

  async getDoctorSlots(doctorId: string): Promise<ScheduleSlotResponseDto[]> {
    const doctor = await this.repository.findDoctorById(doctorId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }

    const slots = await this.repository.findSlotsByDoctorId(doctorId);
    return slots.map((s) => ({
      id: s.id,
      startTime: s.startTime,
      endTime: s.endTime,
      isBooked: s.isBooked,
    }));
  }

  // ─── Doctor Access to Patient Medical Records & Timeline ────────────────────

  private isVeterinaryClinicalRecord(r: any, mapped?: any): boolean {
    if (!r) return false;
    if (r.petId) return true;
    if (mapped?.category === 'PET') return true;

    const encounters: any[] = Array.isArray(r.encounters) ? r.encounters : [];
    if (
      encounters.some((enc) =>
        ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'].includes(
          String(enc?.encounterType || '').toUpperCase(),
        ),
      )
    ) {
      return true;
    }

    const attachments: any[] = Array.isArray(r.attachments) ? r.attachments : [];
    if (
      attachments.some((att) =>
        ['PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD', 'PET'].includes(
          String(att?.category || '').toUpperCase(),
        ),
      )
    ) {
      return true;
    }

    const title = String(r.title || '');
    const facilityNames = encounters.map((e) => String(e?.facilityName || '')).join(' ');
    if (/\b(veterinary|animal\s+clinic|animal\s+hospital)\b/i.test(`${title} ${facilityNames}`)) {
      return true;
    }

    const notes = String(r.clinicalNotes || '');
    if (
      /\b(Species:\s*(Canine|Feline|Avian|Equine|Rabbit|Reptile)|Patient\s+ID:\s*PET-|prescribingDoctor:.*\bDVM\b|veterinary\s+hospital|animal\s+clinic)\b/i.test(
        notes,
      )
    ) {
      return true;
    }

    return false;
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
    ].filter(Boolean).map((s: string) => String(s).toUpperCase());

    const hasVet = terms.some((t: string) =>
      t.includes('VET') || t.includes('VETERINAR') || t.includes('ANIMAL') || t.includes('ZOOLOGICAL'),
    );
    if (!hasVet) return false;

    const humanTerms = [
      'CARDIOLOGY', 'GENERAL MEDICINE', 'INTERNAL MEDICINE', 'PEDIATRICS',
      'SURGERY', 'DERMATOLOGY', 'NEUROLOGY', 'ORTHOPEDICS', 'ONCOLOGY',
    ];
    const hasHuman = terms.some((t: string) => humanTerms.some((h) => t.includes(h)));
    return hasVet && !hasHuman;
  }

  private async resolveDoctorSubject(
    patientProfileId: string,
    input?: { recipientType?: string; familyMemberId?: string },
  ): Promise<{ recipientType: 'SELF' | 'FAMILY_MEMBER'; familyMemberId: string | null }> {
    if (this.scopeService) {
      const resolved = await this.scopeService.resolveSubjectScope(
        patientProfileId,
        { recipientType: input?.recipientType, familyMemberId: input?.familyMemberId },
        { requireActiveMember: true },
      );
      return {
        recipientType: resolved.recipientType,
        familyMemberId: resolved.familyMemberId,
      };
    }

    const rt = input?.recipientType ? String(input.recipientType).trim().toUpperCase() : undefined;
    const fm = input?.familyMemberId !== undefined && input?.familyMemberId !== null
      ? String(input.familyMemberId).trim()
      : undefined;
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

  private async verifyDoctorPatientAccess(
    userId: string,
    patientProfileId: string,
    ipAddress?: string,
    includeAppointment = false,
    familyMemberId?: string | null,
  ): Promise<{ doctor: any; patient: any; authSource: string; scopedRecordId?: string; scopedRecordIds?: string[] }> {
    const accessService =
      this.doctorAccessService ||
      new DoctorPatientAccessService(this.repository, (this.repository as any).db, this.scopeService);
    const result = await accessService.verifyAccess(userId, patientProfileId, ['DOCTOR'], {
      ipAddress,
      includeAppointment,
      ...(familyMemberId !== undefined ? { familyMemberId } : {}),
    });
    return {
      doctor: result.doctor,
      patient: result.patient,
      authSource: result.authSource,
      scopedRecordId: result.scopedRecordId,
      scopedRecordIds: result.scopedRecordIds,
    };
  }

  async getPatientMedicalRecords(
    userId: string,
    patientProfileId: string,
    query: DoctorPatientRecordsQueryDto,
    ipAddress?: string,
  ): Promise<PaginatedResponseDto<MedicalRecordResponseDto>> {
    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: query.recipientType,
      familyMemberId: query.familyMemberId,
    });
    const { doctor, patient, authSource, scopedRecordId, scopedRecordIds } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: query.recipientType,
          familyMemberId: query.familyMemberId,
        })
      : preSubject;

    const page = query.page || 1;
    const limit = query.limit || 20;
    const startDate = query.startDate ? new Date(query.startDate) : undefined;
    const endDate = query.endDate ? new Date(query.endDate) : undefined;
    const normalizedCategory = this.normalizeCategoryQuery(query.category);
    if (String(doctor?.clinicalPracticeType || '').toUpperCase() === 'UNMAPPED') {
      return {
        data: [],
        meta: buildPaginationMeta(0, page, limit),
      };
    }
    const isVet = this.isPureVeterinarian(doctor);

    if (normalizedCategory === 'PET' && !isVet) {
      return {
        data: [],
        meta: buildPaginationMeta(0, page, limit),
      };
    }

    const result = await this.repository.findPatientMedicalRecords(patient.id, {
      page,
      limit,
      status: query.status,
      startDate,
      endDate,
      includeArchived: query.includeArchived,
      scopedRecordId,
      scopedRecordIds,
      familyMemberId: resolvedSubject.familyMemberId,
      ...(normalizedCategory ? { skipPagination: true } : {}),
      ...(!isVet ? { excludePet: true } : {}),
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_PATIENT_RECORDS_VIEWED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) retrieved medical records for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    const mappedPairs = result.items.map((raw) => ({
      raw,
      mapped: this.mapMedicalRecord(raw),
    }));

    const scopedPairs = isVet
      ? mappedPairs.filter((p) => this.isVeterinaryClinicalRecord(p.raw, p.mapped))
      : mappedPairs.filter((p) => !this.isVeterinaryClinicalRecord(p.raw, p.mapped));

    const recordsToMap = scopedPairs.map((p) => p.raw);
    await this.attachOcrMetadataToRecords(recordsToMap);
    const enrichedPairs = scopedPairs.map((p) => ({
      raw: p.raw,
      mapped: this.mapMedicalRecord(p.raw),
    }));

    if (normalizedCategory) {
      const filtered = enrichedPairs
        .filter((p) => this.matchesCategoryFilter(p.mapped, p.raw, normalizedCategory))
        .map((p) => p.mapped);
      const total = filtered.length;
      const offset = (page - 1) * limit;
      return {
        data: filtered.slice(offset, offset + limit),
        meta: buildPaginationMeta(total, page, limit),
      };
    }

    const excludedCount = mappedPairs.length - scopedPairs.length;
    const adjustedTotal = Math.max(0, result.total - excludedCount);

    return {
      data: enrichedPairs.map((p) => p.mapped),
      meta: buildPaginationMeta(adjustedTotal, page, limit),
    };
  }

  async getPatientTimeline(
    userId: string,
    patientProfileId: string,
    query: DoctorSubjectPaginationQueryDto,
    ipAddress?: string,
  ): Promise<PaginatedResponseDto<MedicalTimelineItemDto>> {
    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: query.recipientType,
      familyMemberId: query.familyMemberId,
    });
    const { doctor, patient, authSource, scopedRecordId, scopedRecordIds } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: query.recipientType,
          familyMemberId: query.familyMemberId,
        })
      : preSubject;

    const page = query.page || 1;
    const limit = query.limit || 20;
    if (String(doctor?.clinicalPracticeType || '').toUpperCase() === 'UNMAPPED') {
      return {
        data: [],
        meta: buildPaginationMeta(0, page, limit),
      };
    }
    const isVet = this.isPureVeterinarian(doctor);

    const result = await this.repository.getPatientTimeline(patient.id, {
      page,
      limit,
      scopedRecordId,
      scopedRecordIds,
      familyMemberId: resolvedSubject.familyMemberId,
      ...(!isVet ? { excludePet: true } : {}),
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_PATIENT_TIMELINE_VIEWED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) retrieved medical timeline for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    const isVetTimelineItem = (item: any): boolean => {
      const cat = String(item?.category || '').toUpperCase();
      if (['PET', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD', 'VETERINARY'].includes(cat)) {
        return true;
      }
      return this.isVeterinaryClinicalRecord({
        petId: item?.petId || item?.details?.petId,
        title: item?.title,
        clinicalNotes: item?.details?.summary || item?.details?.clinicalNotes || item?.summary,
        encounters: item?.details?.encounters,
      });
    };

    const rawItems = Array.isArray(result.items) ? result.items : [];
    const scopedItems = isVet
      ? rawItems.filter((item) => isVetTimelineItem(item))
      : rawItems.filter((item) => !isVetTimelineItem(item));

    const excludedCount = rawItems.length - scopedItems.length;
    const adjustedTotal = Math.max(0, result.total - excludedCount);

    const mappedItems: MedicalTimelineItemDto[] = scopedItems.map((item) => ({
      id: item.id,
      eventType: item.type || item.eventType || 'MEDICAL_RECORD',
      title: item.title,
      status: item.status || undefined,
      category: item.category || undefined,
      date: new Date(item.date).toISOString(),
      details: item.details || {},
    }));

    return {
      data: mappedItems,
      meta: buildPaginationMeta(adjustedTotal, page, limit),
    };
  }

  async createPatientEncounter(
    userId: string,
    patientProfileId: string,
    dto: CreateMedicalRecordDto,
    ipAddress?: string,
  ): Promise<MedicalRecordResponseDto> {
    if (dto.recipientType && dto.clinicalSubjectType && dto.recipientType !== dto.clinicalSubjectType) {
      throw new BadRequestException('Conflicting clinical subject types');
    }
    const requestedType = dto.recipientType ?? dto.clinicalSubjectType;
    if (!requestedType && !dto.familyMemberId && !dto.appointmentId && !dto.encounterId) {
      throw new BadRequestException('Consultation requires an explicit clinical subject or verified appointment');
    }
    if ((dto.appointmentId || dto.encounterId) && !this.scopeService) {
      throw new BadRequestException('Clinical context cannot be verified');
    }
    const context = await this.scopeService?.resolvePrescriptionContext(patientProfileId, dto.appointmentId, dto.encounterId);
    const effectiveType = requestedType ?? (context ? (context.familyMemberId ? 'FAMILY_MEMBER' : 'SELF') : undefined);
    const effectiveMemberId = dto.familyMemberId ?? context?.familyMemberId ?? undefined;
    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: effectiveType,
      familyMemberId: effectiveMemberId,
    });
    const { doctor, patient, authSource, scopedRecordId, scopedRecordIds } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: effectiveType,
          familyMemberId: effectiveMemberId,
        })
      : preSubject;

    if (scopedRecordId || scopedRecordIds?.length) throw new ForbiddenException('Record-only access cannot create consultations');
    if (dto.bookingAccountId && dto.bookingAccountId !== patient.id || dto.patientProfileId && dto.patientProfileId !== patient.id || dto.patientId && dto.patientId !== patient.id) {
      throw new ForbiddenException('Booking account does not match consultation patient');
    }
    if (context && context.familyMemberId !== resolvedSubject.familyMemberId ||
        dto.clinicalSubjectId && dto.clinicalSubjectId !== (resolvedSubject.familyMemberId ?? patient.id)) {
      throw new BadRequestException('Consultation clinical subject mismatch');
    }
    if (resolvedSubject.familyMemberId && !this.scopeService) throw new BadRequestException('Family subject cannot be verified');
    if (context) {
      const db = (this.repository as any).db;
      if (!context.appointmentId || !db) throw new BadRequestException('Consultation appointment cannot be verified');
      const appointment = await db.appointment.findUnique({ where: { id: context.appointmentId }, select: { doctorProfileId: true } });
      if (!appointment || appointment.doctorProfileId !== doctor.id) throw new ForbiddenException('Appointment is not assigned to this doctor');
    }

    // Calculate BMI if height and weight are provided
    if (dto.vitalSigns && dto.vitalSigns.heightCm && dto.vitalSigns.weightKg && dto.vitalSigns.heightCm > 0) {
      const heightM = dto.vitalSigns.heightCm / 100;
      (dto.vitalSigns as any).bmi = Math.round((dto.vitalSigns.weightKg / (heightM * heightM)) * 10) / 10;
    }

    // Default provider name if not explicitly set
    const encounterData = dto.encounter ? { ...dto.encounter } : {
      providerName: doctor.fullName,
      encounterType: 'CONSULTATION',
      encounterDate: new Date().toISOString(),
    };
    if (!encounterData.providerName) {
      encounterData.providerName = doctor.fullName;
    }

    const record = await this.repository.createMedicalRecord(patient.id, {
      ...dto,
      appointmentId: context?.appointmentId,
      doctorProfileId: doctor.id,
      familyMemberId: resolvedSubject.familyMemberId,
      sourceType: 'Prescribed by Doctor',
      isVerified: true,
      encounter: encounterData,
      createdById: doctor.userId,
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_ENCOUNTER_CREATED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) documented encounter for patient ${patient.id} via ${authSource}`,
      ipAddress,
      medicalRecordId: record.id,
    });

    return this.mapMedicalRecord(record);
  }

  async updatePatientMedicalRecord(
    userId: string,
    patientProfileId: string,
    recordId: string,
    dto: UpdateMedicalRecordDto,
    ipAddress?: string,
  ): Promise<MedicalRecordResponseDto> {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
    );

    const record = await this.repository.findMedicalRecordById(recordId);
    if (!record || record.patientProfileId !== patient.id) {
      throw new NotFoundException(`Medical record '${recordId}' not found for patient`);
    }

    if ((record as any).familyMemberId !== undefined) {
      await this.verifyDoctorPatientAccess(
        userId,
        patient.id,
        ipAddress,
        false,
        (record as any).familyMemberId ?? null,
      );
    }

    if (String(doctor?.clinicalPracticeType || '').toUpperCase() === 'UNMAPPED') {
      throw new ForbiddenException('Unmapped clinical practice type cannot access clinical records');
    }

    if (this.isPureVeterinarian(doctor) !== this.isVeterinaryClinicalRecord(record)) {
      throw new ForbiddenException('Cross-practice clinical record access is prohibited');
    }

    if (record.status === 'ARCHIVED') {
      throw new BadRequestException('Archived medical records are immutable and cannot be updated');
    }

    // Verify authorship: doctor can only update records they authored
    if (record.createdById && record.createdById !== doctor.userId) {
      throw new ForbiddenException('You can only update clinical records that you authored');
    }

    const updated = await this.repository.updateMedicalRecord(recordId, dto);

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_RECORD_UPDATED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) updated medical record ${recordId} via ${authSource}`,
      ipAddress,
      medicalRecordId: recordId,
    });

    return this.mapMedicalRecord(updated);
  }

  private normalizeCategoryQuery(raw?: string): string | undefined {
    const token = (raw || '').trim().toUpperCase();
    if (!token || token === 'ALL' || token === 'ALL_RECORDS') {
      return undefined;
    }
    if (
      [
        'DENTAL',
        'DENTAL_REPORT',
        'DENTAL_IMAGING',
        'DENTAL_XRAY',
        'DENTAL_TREATMENT_RECORD',
        'DENTAL_PRESCRIPTION',
      ].includes(token)
    ) {
      return 'DENTAL';
    }
    if (
      [
        'VISION',
        'OPHTHALMOLOGY',
        'VISION_EXAMINATION',
        'EYE_TEST_REPORT',
        'RETINAL_IMAGING',
        'OPTICAL_PRESCRIPTION',
        'CONTACT_LENS_RECORD',
      ].includes(token)
    ) {
      return 'VISION';
    }
    if (['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'].includes(token)) {
      return 'PET';
    }
    if (['LAB_REPORT', 'LAB_REPORTS', 'LAB_RESULT', 'LABORATORY'].includes(token)) {
      return 'LAB_REPORT';
    }
    if (['CLINICAL_NOTE', 'CLINICAL_NOTES', 'CLINICAL', 'SOAP', 'PROGRESS_NOTE'].includes(token)) {
      return 'CLINICAL_NOTE';
    }
    if (
      [
        'MEDICAL',
        'GENERAL_MEDICAL',
        'GENERAL_MEDICAL_REPORT',
        'MEDICAL_CERTIFICATE',
        'DISCHARGE_SUMMARY',
        'OTHER_MEDICAL',
      ].includes(token)
    ) {
      return 'GENERAL_MEDICAL';
    }
    return token;
  }

  private deriveCategory(r: any): string {
    if (r?.petId) {
      return 'PET';
    }
    if (r.category) {
      const explicit = this.normalizeCategoryQuery(String(r.category));
      if (
        explicit &&
        ['GENERAL_MEDICAL', 'DENTAL', 'VISION', 'PET', 'LAB_REPORT', 'CLINICAL_NOTE'].includes(
          explicit,
        )
      ) {
        return explicit;
      }
    }

    const encTypes = (r.encounters || [])
      .map((e: any) => (e.encounterType || '').toUpperCase())
      .join(' ');
    const attCats = (r.attachments || []).map((a: any) => (a.category || '').toUpperCase());
    const text = `${r.title || ''} ${r.chiefComplaint || ''} ${r.clinicalNotes || ''} ${encTypes}`.toUpperCase();
    const headerText = `${r.title || ''} ${r.chiefComplaint || ''}`.toUpperCase();

    if (
      encTypes.includes('DENTAL') ||
      attCats.some((c: string) => c.startsWith('DENTAL')) ||
      text.includes('DENTAL') ||
      text.includes('TOOTH') ||
      text.includes('TEETH')
    ) {
      return 'DENTAL';
    }
    if (
      encTypes.includes('VISION') ||
      encTypes.includes('OPHTHAL') ||
      attCats.some(
        (c: string) =>
          c.startsWith('VISION') ||
          c.startsWith('EYE_TEST') ||
          c.startsWith('RETINAL') ||
          c.startsWith('OPTICAL') ||
          c.startsWith('CONTACT_LENS'),
      ) ||
      /\b(VISION|EYE|EYES|OPTOMETRY|OPHTHAL\w*|RETINAL|OPTICAL)\b/.test(text)
    ) {
      return 'VISION';
    }
    if (
      encTypes.includes('PET') ||
      encTypes.includes('VETERINAR') ||
      attCats.some((c: string) => c.startsWith('PET_') || c === 'PET' || c === 'VETERINARY')
    ) {
      return 'PET';
    }
    if (
      encTypes.includes('LAB_REPORT') ||
      encTypes.includes('LAB_RESULT') ||
      encTypes.includes('LABORATORY') ||
      attCats.some((c: string) => ['LAB_RESULT', 'LAB_REPORT', 'LABORATORY'].includes(c)) ||
      /\b(LAB_REPORT|LAB REPORT|LAB_RESULT|LAB TEST)\b/.test(headerText)
    ) {
      return 'LAB_REPORT';
    }
    if (
      encTypes.includes('CLINICAL_NOTE') ||
      encTypes.includes('SOAP') ||
      encTypes.includes('PROGRESS_NOTE') ||
      attCats.some((c: string) => c === 'CLINICAL_NOTE')
    ) {
      return 'CLINICAL_NOTE';
    }
    return 'GENERAL_MEDICAL';
  }

  private matchesCategoryFilter(
    mappedRecord: MedicalRecordResponseDto,
    _rawRecord: any,
    normalizedFilter: string,
  ): boolean {
    const cat = (mappedRecord.category || '').toUpperCase();
    const subCat = (mappedRecord.subCategory || '').toUpperCase();
    const attCats = (mappedRecord.attachments || []).map((a) => (a.category || '').toUpperCase());

    switch (normalizedFilter) {
      case 'DENTAL':
        return cat === 'DENTAL';
      case 'VISION':
        return cat === 'VISION';
      case 'PET':
        return cat === 'PET';
      case 'LAB_REPORT':
        return (
          cat === 'LAB_REPORT' ||
          attCats.some((c) => ['LAB_RESULT', 'LAB_REPORT', 'LABORATORY'].includes(c))
        );
      case 'CLINICAL_NOTE':
        return (
          cat === 'CLINICAL_NOTE' ||
          (cat === 'GENERAL_MEDICAL' &&
            (subCat === 'CONSULTATION' ||
              Boolean(mappedRecord.clinicalNotes?.trim()) ||
              attCats.includes('CLINICAL_NOTE')))
        );
      case 'GENERAL_MEDICAL':
        return cat === 'GENERAL_MEDICAL';
      case 'PRESCRIPTION':
        return (
          subCat.includes('PRESCRIPTION') ||
          attCats.includes('PRESCRIPTION') ||
          (mappedRecord.title || '').toUpperCase().includes('PRESCRIPTION')
        );
      case 'RADIOLOGY':
      case 'IMAGING':
        return (
          subCat.includes('RADIOLOGY') ||
          subCat.includes('IMAGING') ||
          attCats.some((c) => ['RADIOLOGY', 'DICOM'].includes(c))
        );
      case 'CONSULTATION':
        return subCat === 'CONSULTATION';
      default:
        return cat === normalizedFilter;
    }
  }

  private async attachOcrMetadataToRecords(records: any[], dbOverride?: any): Promise<void> {
    const db = dbOverride || (this.repository as any)?.db;
    if (!db?.oCRJob?.findMany || !Array.isArray(records) || records.length === 0) return;

    const attIds = records
      .flatMap((r: any) => (Array.isArray(r?.attachments) ? r.attachments : []))
      .map((a: any) => a?.id)
      .filter((id: any): id is string => typeof id === 'string' && id.length > 0);
    if (attIds.length === 0) return;

    const jobs = await db.oCRJob.findMany({
      where: { medicalAttachmentId: { in: attIds }, isDeleted: false },
      orderBy: { createdAt: 'desc' },
      include: {
        pages: { orderBy: { pageNumber: 'asc' } },
        extractedFields: { orderBy: { createdAt: 'asc' } },
      },
    });

    const ocrByAttId = new Map<string, any>();
    for (const j of jobs || []) {
      if (!j?.medicalAttachmentId || ocrByAttId.has(j.medicalAttachmentId)) continue;
      const ocrText = Array.isArray(j.pages)
        ? j.pages
            .map((p: any) => (typeof p?.rawText === 'string' ? p.rawText.trim() : ''))
            .filter(Boolean)
            .join('\n\n')
        : '';
      const extractedFields = Array.isArray(j.extractedFields)
        ? j.extractedFields.map((f: any) => ({
            id: f.id,
            fieldName: String(f.fieldName || ''),
            fieldValue: String(f.fieldValue ?? ''),
            confidence: typeof f.confidence === 'number' ? f.confidence : null,
            validationStatus: f.validationStatus ? String(f.validationStatus) : null,
            requiresReview: Boolean(f.requiresReview),
          }))
        : [];
      ocrByAttId.set(j.medicalAttachmentId, {
        ...j,
        ocrJobId: j.id,
        ocrStatus: String(j.status || 'COMPLETED'),
        ocrText: ocrText || null,
        ocrConfidence: typeof j.overallConfidence === 'number' ? j.overallConfidence : null,
        ocrDocumentType: j.documentType ? String(j.documentType) : null,
        extractedFields,
      });
    }

    for (const r of records) {
      let primaryMeta: any = null;
      for (const a of Array.isArray(r?.attachments) ? r.attachments : []) {
        const meta = a?.id ? ocrByAttId.get(a.id) : undefined;
        if (meta) {
          a.ocrJobs = [meta];
          a._ocrMeta = meta;
          if (!primaryMeta) {
            primaryMeta = meta;
          }
        }
      }
      if (primaryMeta) {
        r._ocrMeta = primaryMeta;
      }
    }
  }

  private mapMedicalRecord(r: any): MedicalRecordResponseDto {
    const toSafeIso = (d: any, fallback = new Date().toISOString()): string => {
      if (!d) return fallback;
      try {
        const parsed = d instanceof Date ? d : new Date(d);
        return isNaN(parsed.getTime()) ? fallback : parsed.toISOString();
      } catch {
        return fallback;
      }
    };

    const category = this.deriveCategory(r);
    const familyMemberId = r.familyMemberId ?? null;
    const recipientType: 'SELF' | 'FAMILY_MEMBER' = familyMemberId ? 'FAMILY_MEMBER' : 'SELF';
    const isVerified = r.isVerified !== undefined && r.isVerified !== null ? Boolean(r.isVerified) : false;
    const sourceType = r.sourceType || (isVerified ? 'Prescribed by Doctor' : 'Uploaded by Patient');
    const ownership = this.scopeService
      ? this.scopeService.computeAmbiguousOwnership({
          familyMemberId,
          sourceType: r.sourceType,
          title: r.title,
        })
      : {
          isAmbiguousOwnership: !familyMemberId && (!r.sourceType || String(r.title || '').toLowerCase().includes('family supporting document')),
          ownershipStatus: familyMemberId ? ('SCOPED' as const) : ('SELF_VERIFIED' as const),
        };

    return {
      id: r.id,
      patientProfileId: r.patientProfileId,
      familyMemberId,
      recipientType,
      sourceType,
      isVerified,
      verificationStatus: isVerified ? 'VERIFIED' : 'UNVERIFIED',
      isAmbiguousOwnership: ownership.isAmbiguousOwnership,
      ownershipStatus: ownership.ownershipStatus,
      title: r.title,
      chiefComplaint: r.chiefComplaint || undefined,
      clinicalNotes: r.clinicalNotes || undefined,
      treatmentPlan: r.treatmentPlan || undefined,
      followUpInstructions: r.followUpInstructions || undefined,
      category,
      subCategory: r.subCategory || r.encounters?.[0]?.encounterType || undefined,
      status: r.status,
      isDeleted: Boolean(r.isDeleted),
      deletedAt: r.deletedAt ? toSafeIso(r.deletedAt) : undefined,
      encounters: Array.isArray(r.encounters) ? r.encounters : [],
      diagnoses: Array.isArray(r.diagnoses) ? r.diagnoses : [],
      vitalSigns: Array.isArray(r.vitalSigns) ? r.vitalSigns : [],
      procedures: Array.isArray(r.procedures) ? r.procedures : [],
      addenda: (Array.isArray(r.addenda) ? r.addenda : []).map((add: any) => ({
        id: add.id,
        medicalRecordId: add.medicalRecordId,
        authorDoctorId: add.authorDoctorId,
        authorName: add.authorName,
        addendumNotes: add.addendumNotes,
        reason: add.reason || undefined,
        createdAt: toSafeIso(add.createdAt),
      })),
      attachments: (Array.isArray(r.attachments) ? r.attachments : []).map((a: any) => {
        const latestOcr = a._ocrMeta || (Array.isArray(a.ocrJobs) && a.ocrJobs.length > 0 ? a.ocrJobs[0] : null);
        return {
          id: a.id,
          medicalRecordId: a.medicalRecordId || undefined,
          patientProfileId: a.patientProfileId,
          fileName: a.fileName,
          originalName: a.originalName,
          fileSize: a.fileSize !== null && a.fileSize !== undefined ? Number(a.fileSize) : 0,
          mimeType: a.mimeType,
          category: a.category,
          storageKey: '', // Suppressed for security credentials isolation
          storageUrl: a.storageUrl || (a.fileName ? `/api/v1/attachments/file/${a.fileName}` : undefined),
          checksum: a.checksum || undefined,
          version: a.version || 1,
          isDeleted: Boolean(a.isDeleted),
          virusScanStatus: a.virusScanStatus,
          ...(latestOcr ? {
            ocrJobId: latestOcr.ocrJobId || latestOcr.id || undefined,
            ocrStatus: latestOcr.ocrStatus || latestOcr.status || undefined,
            ocrText: latestOcr.ocrText || undefined,
            ocrConfidence: latestOcr.ocrConfidence ?? latestOcr.overallConfidence ?? undefined,
            ocrDocumentType: latestOcr.ocrDocumentType || latestOcr.documentType || undefined,
            ocrExtractedFields: Array.isArray(latestOcr.extractedFields)
              ? latestOcr.extractedFields
              : undefined,
          } : {}),
          createdAt: toSafeIso(a.createdAt),
          updatedAt: toSafeIso(a.updatedAt),
        };
      }),
      ocrJobId: r._ocrMeta?.ocrJobId || r._ocrMeta?.id || undefined,
      ocrStatus: r._ocrMeta?.ocrStatus || r._ocrMeta?.status || undefined,
      ocrText: r._ocrMeta?.ocrText || undefined,
      ocrConfidence: r._ocrMeta?.ocrConfidence ?? r._ocrMeta?.overallConfidence ?? undefined,
      ocrDocumentType: r._ocrMeta?.ocrDocumentType || r._ocrMeta?.documentType || undefined,
      ocrExtractedFields: Array.isArray(r._ocrMeta?.extractedFields)
        ? r._ocrMeta.extractedFields
        : undefined,
      createdAt: toSafeIso(r.createdAt),
      updatedAt: toSafeIso(r.updatedAt),
    };
  }

  // ─── Doctor Patient Management APIs ──────────────────────────────────────────

  async registerPatientByDoctor(
    userId: string,
    dto: DoctorRegisterPatientDto,
    ipAddress?: string,
  ): Promise<DoctorRegisterPatientResponseDto> {
    const doctor = await this.repository.findProfileByUserId(userId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }
    if (doctor.verificationStatus === 'SUSPENDED') {
      throw new ForbiddenException('Doctor registration is currently suspended');
    }
    if (doctor.verificationStatus === 'REJECTED') {
      throw new ForbiddenException('Doctor registration was rejected');
    }
    if (this.isPureVeterinarian(doctor)) {
      throw new ForbiddenException('Access denied: Veterinarians are not authorized to register human patients');
    }

    if (!dto.firstName || !dto.lastName || !dto.phone) {
      throw new BadRequestException('Patient first name, last name, and phone number are required');
    }

    const cleanPhone = dto.phone.trim();
    if (cleanPhone.length < 8) {
      throw new BadRequestException('Invalid patient phone number format');
    }

    const result = await this.repository.registerPatientByDoctor(doctor, dto);

    await this.repository.createSecurityAuditLog({
      userId,
      action: 'DOCTOR_REGISTERED_PATIENT',
      resource: 'PATIENT_PROFILE',
      resourceId: result.patientProfile.id,
      result: 'SUCCESS',
      details: `Doctor ${doctor.fullName} (${doctor.id}) initiated registration for patient ${result.patientProfile.firstName} ${result.patientProfile.lastName} [existing=${result.isExistingPatient}] from IP ${ipAddress || 'unknown'}`,
    });

    return result;
  }

  async uploadPatientPhotoByDoctor(
    userId: string,
    patientProfileId: string,
    photoUrl?: string,
    photoKey?: string,
    file?: any,
    ipAddress?: string,
  ): Promise<any> {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      true,
    );

    let finalPhotoUrl = photoUrl;
    let finalPhotoKey = photoKey;
    let targetPath: string | undefined;
    let safeFilename: string | undefined;
    let uploadDir: string | undefined;

    if (file) {
      if (file.size > 5 * 1024 * 1024) {
        throw new BadRequestException('Profile photo size exceeds maximum limit of 5MB');
      }

      const detectedExt = validateImageBuffer(file.buffer);
      const uniqueSuffix = `${Date.now()}-${crypto.randomBytes(4).toString('hex')}`;
      safeFilename = `patient-${patient.id}-${uniqueSuffix}.${detectedExt}`;

      uploadDir = path.join(process.cwd(), 'data', 'uploads', 'photos');
      if (!fs.existsSync(uploadDir)) {
        fs.mkdirSync(uploadDir, { recursive: true });
      }

      targetPath = path.join(uploadDir, safeFilename);
      fs.writeFileSync(targetPath, file.buffer);

      finalPhotoKey = `uploads/photos/${safeFilename}`;
      finalPhotoUrl = `/api/v1/patients/me/photo/file/${safeFilename}`;
    } else if (photoUrl && typeof photoUrl === 'string') {
      validateSafeUrl(photoUrl, 'photoUrl');
      if (photoKey && (photoKey.includes('..') || photoKey.includes('\\') || photoKey.includes('\0'))) {
        throw new BadRequestException('photoKey must not contain path traversal sequences');
      }
    } else {
      throw new BadRequestException('Either an image file (multipart/form-data) or a valid photoUrl must be provided');
    }

    const oldPhotoKey = patient.photoKey;

    try {
      await this.repository.updatePatientPhoto(patient.id, finalPhotoUrl || null, finalPhotoKey || null);
    } catch (dbErr: any) {
      if (targetPath && fs.existsSync(targetPath)) {
        try { fs.unlinkSync(targetPath); } catch {}
      }
      throw dbErr;
    }

    if (oldPhotoKey && oldPhotoKey.startsWith('uploads/photos/')) {
      const oldFilename = path.basename(oldPhotoKey);
      if (oldFilename && safeFilename && oldFilename !== safeFilename) {
        const oldPath = path.join(process.cwd(), 'data', 'uploads', 'photos', oldFilename);
        if (fs.existsSync(oldPath)) {
          try { fs.unlinkSync(oldPath); } catch {}
        }
      }
    }

    await this.repository.createSecurityAuditLog({
      userId,
      action: 'DOCTOR_UPLOADED_PATIENT_PHOTO',
      resource: 'PATIENT_PROFILE',
      resourceId: patient.id,
      result: 'SUCCESS',
      details: `Doctor ${doctor.fullName} (${doctor.id}) uploaded profile photo for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return {
      success: true,
      photoUrl: finalPhotoUrl,
      photoKey: finalPhotoKey,
      message: 'Profile photo uploaded successfully',
    };
  }

  async deletePatientPhotoByDoctor(
    userId: string,
    patientProfileId: string,
    ipAddress?: string,
  ): Promise<any> {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      true,
    );

    const oldPhotoKey = patient.photoKey;

    await this.repository.updatePatientPhoto(patient.id, null, null);

    if (oldPhotoKey && oldPhotoKey.startsWith('uploads/photos/')) {
      const oldFilename = path.basename(oldPhotoKey);
      if (oldFilename) {
        const oldPath = path.join(process.cwd(), 'data', 'uploads', 'photos', oldFilename);
        if (fs.existsSync(oldPath)) {
          try { fs.unlinkSync(oldPath); } catch {}
        }
      }
    }

    await this.repository.createSecurityAuditLog({
      userId,
      action: 'DOCTOR_DELETED_PATIENT_PHOTO',
      resource: 'PATIENT_PROFILE',
      resourceId: patient.id,
      result: 'SUCCESS',
      details: `Doctor ${doctor.fullName} (${doctor.id}) deleted profile photo for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return {
      success: true,
      message: 'Profile photo deleted successfully',
    };
  }

  async getAuthorizedPatients(
    userId: string,
    query: DoctorPatientsQueryDto,
    ipAddress?: string,
  ): Promise<PaginatedResponseDto<DoctorPatientSummaryDto>> {
    const doctor = await this.repository.findProfileByUserId(userId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }
    if (doctor.verificationStatus === 'SUSPENDED') {
      throw new ForbiddenException('Doctor registration is currently suspended');
    }
    if (doctor.verificationStatus === 'REJECTED') {
      throw new ForbiddenException('Doctor registration was rejected');
    }
    if (this.isPureVeterinarian(doctor)) {
      throw new ForbiddenException('Access denied: Veterinarians are not authorized to access human patient clinical records');
    }

    const safePage = Math.max(1, query.page || 1);
    const safeLimit = Math.min(Math.max(1, query.limit || 20), 100);

    // Newly registered / unverified (PENDING) doctors must NEVER inherit
    // facility-wide patients before administrative verification.
    if (doctor.verificationStatus === 'PENDING') {
      return {
        data: [],
        meta: buildPaginationMeta(0, safePage, safeLimit),
      };
    }

    const activeFacilityIds = await this.repository.getDoctorActiveFacilityIds(doctor.id);

    const { items, total } = await this.repository.findAuthorizedPatients(
      doctor.id,
      doctor.userId,
      activeFacilityIds,
      query,
    );

    const mappedData: DoctorPatientSummaryDto[] = items.map((p: any) => {
      let dob: string | null = null;
      if (p.dateOfBirth) {
        const d = new Date(p.dateOfBirth);
        if (!isNaN(d.getTime())) {
          dob = d.toISOString().split('T')[0];
        }
      }

      let createdIso: string;
      if (p.createdAt) {
        const d = new Date(p.createdAt);
        createdIso = !isNaN(d.getTime()) ? d.toISOString() : new Date().toISOString();
      } else {
        createdIso = new Date().toISOString();
      }

      let updatedIso: string;
      if (p.updatedAt) {
        const d = new Date(p.updatedAt);
        updatedIso = !isNaN(d.getTime()) ? d.toISOString() : new Date().toISOString();
      } else {
        updatedIso = new Date().toISOString();
      }

      return {
        id: p.id,
        userId: p.userId,
        patientNumber: p.patientNumber || p.id,
        firstName: p.firstName ?? null,
        lastName: p.lastName ?? null,
        dateOfBirth: dob,
        gender: p.gender ?? null,
        bloodGroup: p.bloodGroup ?? null,
        phone: p.user?.phone ?? null,
        email: p.user?.email ?? null,
        status: p.status || 'ACTIVE',
        accountVerificationStatus: p.user?.accountVerificationStatus ?? null,
        photoUrl: p.photoUrl ?? null,
        authSource: p.authSource || 'AUTHORIZED',
        createdAt: createdIso,
        updatedAt: updatedIso,
        subjectType: 'PATIENT',
        patientProfileId: p.id,
        familyMemberId: null,
        displayName: [p.firstName, p.lastName].filter(Boolean).join(' ').trim() || p.user?.email || p.id,
      };
    });

    // Include authorized FAMILY_MEMBER clinical subjects from this doctor's appointments
    const fmSubjects: DoctorPatientSummaryDto[] = [];
    const searchLower = query.search ? String(query.search).trim().toLowerCase() : '';
    try {
      const fmAppointments = await (this.repository as any).db?.appointment?.findMany({
        where: {
          doctorProfileId: doctor.id,
          recipientType: 'FAMILY_MEMBER',
          familyMemberId: { not: null },
          isDeleted: false,
          status: { notIn: ['CANCELLED', 'NO_SHOW'] },
        },
        include: {
          familyMember: true,
          patientProfile: { include: { user: { select: { email: true, phone: true, accountVerificationStatus: true } } } },
        },
        orderBy: { createdAt: 'desc' },
      });
      const seenFm = new Set<string>();
      for (const appt of fmAppointments || []) {
        const fm = appt.familyMember;
        if (!fm || fm.status === 'ARCHIVED' || fm.archivedAt || seenFm.has(fm.id)) continue;
        seenFm.add(fm.id);
        const pp = appt.patientProfile;
        const bookingName = [pp?.firstName, pp?.lastName].filter(Boolean).join(' ').trim() || pp?.user?.email || 'Patient';
        if (searchLower) {
          const hay = `${fm.fullName || ''} ${bookingName} ${fm.phone || ''} ${fm.relationship || ''}`.toLowerCase();
          if (!hay.includes(searchLower)) continue;
        }
        fmSubjects.push({
          id: pp?.id || appt.patientProfileId,
          userId: pp?.userId || '',
          patientNumber: pp?.patientNumber || fm.id,
          firstName: fm.fullName,
          lastName: '',
          dateOfBirth: null,
          gender: null,
          bloodGroup: null,
          phone: fm.phone || pp?.user?.phone || null,
          email: pp?.user?.email ?? null,
          status: fm.status || 'ACTIVE',
          photoUrl: null,
          authSource: 'FAMILY_MEMBER_APPOINTMENT',
          createdAt: fm.createdAt ? new Date(fm.createdAt).toISOString() : new Date().toISOString(),
          updatedAt: fm.updatedAt ? new Date(fm.updatedAt).toISOString() : new Date().toISOString(),
          subjectType: 'FAMILY_MEMBER',
          patientProfileId: pp?.id || appt.patientProfileId,
          familyMemberId: fm.id,
          displayName: `${fm.fullName} (${bookingName})`,
          bookingUserName: bookingName,
          relationship: fm.relationship,
        } as any);
      }
    } catch (fmErr) {
      this.logger.warn(`Failed to append family member subjects: ${(fmErr as Error)?.message}`);
    }

    const appendedFmCount = fmSubjects.length;
    const adjustedTotal = total + appendedFmCount;

    if (appendedFmCount > 0) {
      const startIdx = (safePage - 1) * safeLimit;
      const remainingSlots = Math.max(0, safeLimit - mappedData.length);
      if (remainingSlots > 0) {
        const fmOffset = startIdx >= total ? startIdx - total : 0;
        const fmSlice = fmSubjects.slice(fmOffset, fmOffset + remainingSlots);
        mappedData.push(...fmSlice);
      }
    }

    try {
      await this.repository.createSecurityAuditLog({
        userId,
        action: 'DOCTOR_PATIENTS_LIST_VIEWED',
        resource: 'PATIENTS',
        result: 'SUCCESS',
        details: `Doctor ${doctor.fullName} (${doctor.id}) viewed authorized patients list (total: ${adjustedTotal})`,
        ipAddress,
      });
    } catch (auditError) {
      this.logger.warn(`Non-blocking audit log creation failed: ${(auditError as Error)?.message}`);
    }

    return {
      data: mappedData,
      meta: buildPaginationMeta(adjustedTotal, safePage, safeLimit),
    };
  }

  async getFamilyMemberClinicalProfile(
    userId: string,
    familyMemberId: string,
    ipAddress?: string,
  ) {
    const doctor = await this.repository.findProfileByUserId(userId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }
    const db = (this.repository as any).db;
    const fm = await db.familyMember.findUnique({
      where: { id: familyMemberId },
      include: {
        patientProfile: {
          include: { user: { select: { id: true, email: true, phone: true } } },
        },
      },
    });
    if (!fm || fm.status === 'ARCHIVED' || fm.archivedAt) {
      throw new NotFoundException('Family member not found or archived');
    }

    // This endpoint returns the entire subject profile, not just a shared record.
    const accessService = this.doctorAccessService || new DoctorPatientAccessService(this.repository, db, this.scopeService);
    await accessService.verifyAccess(userId, fm.patientProfileId, ['DOCTOR'], {
      ipAddress, familyMemberId: fm.id, requireFullAccess: true,
    });

    if (this.scopeService) {
      await this.scopeService.verifySubjectConsentForClinician(
        userId,
        fm.patientProfileId,
        ['DOCTOR'],
        fm.id,
      );
    } else {
      const hasAccess = await db.appointment.findFirst({
        where: {
          doctorProfileId: doctor.id,
          recipientType: 'FAMILY_MEMBER',
          familyMemberId,
          isDeleted: false,
          status: { notIn: ['CANCELLED', 'NO_SHOW'] },
        },
        select: { id: true },
      });
      if (!hasAccess) {
        throw new ForbiddenException('Access denied: You are not authorized to access this family member');
      }
    }

    const activeCats = this.scopeService
      ? await this.scopeService.getActiveFamilyMemberCategories(fm.id)
      : new Set<string>(['MEDICAL_RECORDS', 'DENTAL_RECORDS', 'VISION_RECORDS', 'EMERGENCY_ACCESS']);
    const canMedical = activeCats.has('MEDICAL_RECORDS');
    const canDental = activeCats.has('DENTAL_RECORDS');
    const canVision = activeCats.has('VISION_RECORDS');
    const canEmergency = activeCats.has('EMERGENCY_ACCESS');

    const [records, prescriptions, reports, labs, dentalRecords, visionRecords] = await Promise.all([
      (canMedical || canDental || canVision) && db.medicalRecord?.findMany
        ? db.medicalRecord.findMany({
            where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id, isDeleted: false },
            orderBy: { createdAt: 'desc' },
            include: { encounters: true, diagnoses: true, attachments: { where: { isDeleted: false, patientProfileId: fm.patientProfileId, familyMemberId: fm.id } } },
          })
        : [],
      canMedical && db.prescription?.findMany
        ? db.prescription.findMany({
            where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id },
            orderBy: { prescribedAt: 'desc' },
            include: { items: true, refills: true, doctorProfile: { select: { id: true, fullName: true } } },
          })
        : [],
      canMedical && db.medicalReport?.findMany
        ? db.medicalReport.findMany({
            where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id, isDeleted: false },
            orderBy: { createdAt: 'desc' },
            include: { attachments: true },
          })
        : [],
      canMedical && db.laboratoryReport?.findMany
        ? db.laboratoryReport.findMany({
            where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id },
            orderBy: { reportedDate: 'desc' },
            include: { testItems: true },
          })
        : [],
      canDental && db.dentalRecord?.findMany
        ? db.dentalRecord.findMany({
            where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id, isArchived: false },
            orderBy: { treatmentDate: 'desc' },
          })
        : [],
      canVision && db.visionRecord?.findMany
        ? db.visionRecord.findMany({
            where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id, isArchived: false },
            orderBy: { examinationDate: 'desc' },
          })
        : [],
    ]);

    const filteredRecords = (records || []).filter((r: any) => {
      if (!this.scopeService) return true;
      const needed = this.scopeService.mapRecordCategoryToConsentCategory(r.category || r.recordType);
      return activeCats.has(needed);
    });

    try {
      await this.repository.createSecurityAuditLog({
        userId,
        action: 'DOCTOR_FAMILY_MEMBER_PROFILE_VIEWED',
        resource: 'FAMILY_MEMBER',
        resourceId: fm.id,
        result: 'SUCCESS',
        details: `Doctor ${doctor.fullName} (${doctor.id}) viewed clinical profile for family member ${fm.id}`,
        ipAddress,
      });
    } catch {}

    const pp = fm.patientProfile;
    const bookingUserName =
      [pp?.firstName, pp?.lastName].filter(Boolean).join(' ').trim() ||
      pp?.user?.email ||
      'Patient';
    return {
      data: {
        id: fm.id,
        subjectType: 'FAMILY_MEMBER',
        recipientType: 'FAMILY_MEMBER',
        patientProfileId: fm.patientProfileId,
        familyMemberId: fm.id,
        firstName: fm.fullName,
        lastName: '',
        fullName: fm.fullName,
        displayName: `${fm.fullName} (${bookingUserName})`,
        bookingUserName,
        relationship: fm.relationship,
        phone: canEmergency ? (fm.phone || null) : null,
        email: null,
        dateOfBirth: null,
        gender: null,
        bloodGroup: null,
        status: fm.status || 'ACTIVE',
        medicalRecords: filteredRecords.map((r: any) => this.mapMedicalRecord(r)),
        prescriptions: (prescriptions || []).map((p: any) => ({
          id: p.id,
          patientProfileId: p.patientProfileId,
          familyMemberId: p.familyMemberId ?? fm.id,
          recipientType: 'FAMILY_MEMBER',
          clinicalSubjectName: fm.fullName,
          clinicalSubjectRelationship: fm.relationship || null,
          doctorId: p.doctorId,
          doctorName: p.doctorProfile?.fullName || null,
          title: p.title || (p.diagnosisCode ? `Prescription (${p.diagnosisCode})` : 'Clinical Prescription'),
          diagnosis: p.diagnosis || null,
          diagnosisCode: p.diagnosisCode || null,
          facilityName: p.facilityName || null,
          sourceType: p.sourceType || 'Prescribed by Doctor',
          isVerified: p.isVerified ?? true,
          status: p.status,
          prescribedAt: p.prescribedAt,
          items: p.items || [],
          medications: (p.items || []).map((it: any) => ({
            name: it.drugName,
            dosage: it.dosage,
            frequency: it.frequency,
            duration: `${it.durationDays} days`,
            instructions: it.instructions || undefined,
          })),
        })),
        medicalReports: reports || [],
        laboratoryReports: labs || [],
        dentalRecords: dentalRecords || [],
        visionRecords: visionRecords || [],
      },
    };
  }

  private async verifyFamilyMemberClinicalReadAccess(
    userId: string,
    familyMemberId: string,
    ipAddress?: string,
  ) {
    const doctor = await this.repository.findProfileByUserId(userId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }
    const db = (this.repository as any).db;
    const fm = await db.familyMember.findUnique({
      where: { id: familyMemberId },
      select: { id: true, patientProfileId: true, fullName: true, relationship: true, status: true, archivedAt: true },
    });
    if (!fm || fm.status === 'ARCHIVED' || fm.archivedAt) {
      throw new NotFoundException('Family member not found or archived');
    }
    const accessService = this.doctorAccessService || new DoctorPatientAccessService(this.repository, db, this.scopeService);
    await accessService.verifyAccess(userId, fm.patientProfileId, ['DOCTOR'], {
      ipAddress,
      familyMemberId: fm.id,
      requireFullAccess: false,
    });
    if (this.scopeService) {
      await this.scopeService.verifySubjectConsentForClinician(
        userId,
        fm.patientProfileId,
        ['DOCTOR'],
        fm.id,
      );
    }
    return { doctor, db, fm };
  }

  async getFamilyMemberMedicalRecords(
    userId: string,
    familyMemberId: string,
    query: any = {},
    ipAddress?: string,
  ) {
    const { db, fm } = await this.verifyFamilyMemberClinicalReadAccess(userId, familyMemberId, ipAddress);
    const activeCats = this.scopeService
      ? await this.scopeService.getActiveFamilyMemberCategories(fm.id)
      : new Set<string>(['MEDICAL_RECORDS', 'DENTAL_RECORDS', 'VISION_RECORDS']);
    const allowedCategories: string[] = [];
    if (activeCats.has('MEDICAL_RECORDS')) allowedCategories.push('MEDICAL_RECORDS');
    if (activeCats.has('DENTAL_RECORDS')) allowedCategories.push('DENTAL_RECORDS');
    if (activeCats.has('VISION_RECORDS')) allowedCategories.push('VISION_RECORDS');

    const page = Math.max(1, Number(query?.page) || 1);
    const limit = Math.min(100, Math.max(1, Number(query?.limit) || 20));
    if (allowedCategories.length === 0) {
      return {
        data: [],
        meta: { total: 0, page, limit, totalPages: 1 },
      };
    }
    const where: any = {
      patientProfileId: fm.patientProfileId,
      familyMemberId: fm.id,
      isDeleted: false,
    };
    const allRows = await db.medicalRecord.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      include: {
        encounters: true,
        diagnoses: true,
        vitalSigns: true,
        procedures: true,
        addenda: { orderBy: { createdAt: 'asc' } },
        attachments: {
          where: { isDeleted: false, patientProfileId: fm.patientProfileId, familyMemberId: fm.id },
        },
      },
    });
    const permittedRows = (allRows || []).filter((r: any) => {
      if (!this.scopeService) return true;
      const needed = this.scopeService.mapRecordCategoryToConsentCategory(r.category || r.recordType);
      return activeCats.has(needed);
    });
    const total = permittedRows.length;
    const rows = permittedRows.slice((page - 1) * limit, (page - 1) * limit + limit);

    await this.attachOcrMetadataToRecords(rows || [], db);
    return {
      data: (rows || []).map((r: any) => this.mapMedicalRecord(r)),
      meta: { total, page, limit, totalPages: Math.max(1, Math.ceil(total / limit)) },
    };
  }

  async getFamilyMemberVitals(userId: string, familyMemberId: string, ipAddress?: string) {
    const { db, fm } = await this.verifyFamilyMemberClinicalReadAccess(userId, familyMemberId, ipAddress);
    if (this.scopeService) {
      await this.scopeService.verifyFamilyMemberCategoryAccess(fm.id, 'MEDICAL_RECORDS');
    }
    const rows = db.vitalSign?.findMany
      ? await db.vitalSign.findMany({
          where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id },
          orderBy: { recordedAt: 'desc' },
          take: 50,
        })
      : [];
    return { data: rows };
  }

  async getFamilyMemberPrescriptions(userId: string, familyMemberId: string, ipAddress?: string) {
    const { db, fm } = await this.verifyFamilyMemberClinicalReadAccess(userId, familyMemberId, ipAddress);
    if (this.scopeService) {
      await this.scopeService.verifyFamilyMemberCategoryAccess(fm.id, 'MEDICAL_RECORDS');
    }
    const rows = db.prescription?.findMany
      ? await db.prescription.findMany({
          where: { patientProfileId: fm.patientProfileId, familyMemberId: fm.id },
          orderBy: { prescribedAt: 'desc' },
          include: { items: true, refills: true, doctorProfile: { select: { id: true, fullName: true } } },
        })
      : [];
    return { data: rows };
  }

  async getPatientLegacyUnscopedSummary(
    userId: string,
    patientProfileId: string,
    ipAddress?: string,
  ) {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      null,
    );

    await this.repository.createSecurityAuditLog({
      userId,
      action: 'DOCTOR_LEGACY_UNSCOPED_SUMMARY_VIEWED',
      resource: 'PATIENT_RECORDS',
      resourceId: patient.id,
      result: 'SUCCESS',
      details: `Doctor ${doctor.fullName} (${doctor.id}) viewed legacy unscoped summary for ${patient.id} via ${authSource}`,
      ipAddress,
    });

    if (this.scopeService) {
      return this.scopeService.getLegacyUnscopedSummary(patient.id);
    }

    const scopeFallback = new ClinicalSubjectScopeService((this.repository as any).db);
    return scopeFallback.getLegacyUnscopedSummary(patient.id);
  }

  private normalizePatientSharedFields(raw: unknown): {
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

  async getPatientProfile(
    userId: string,
    patientProfileId: string,
    ipAddress?: string,
  ): Promise<DoctorPatientDetailDto> {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      true,
    );

    const fullPatient = await this.repository.findPatientDetailsForDoctor(patient.id);
    if (!fullPatient) {
      throw new NotFoundException(`Patient details not found for ID: ${patientProfileId}`);
    }

    await this.repository.createSecurityAuditLog({
      userId,
      action: 'DOCTOR_PATIENT_PROFILE_VIEWED',
      resource: 'PATIENT_PROFILE',
      resourceId: fullPatient.id,
      result: 'SUCCESS',
      details: `Doctor ${doctor.fullName} (${doctor.id}) viewed patient profile for ${fullPatient.id} via ${authSource}`,
      ipAddress,
    });

    const sharedFields = this.normalizePatientSharedFields(fullPatient.qrSharedFields);
    const response: Record<string, any> = {
      id: fullPatient.id,
      userId: fullPatient.userId,
      nationality: fullPatient.nationality ?? null,
      occupation: fullPatient.occupation ?? null,
      maritalStatus: fullPatient.maritalStatus ?? null,
      languages: fullPatient.languages || [],
      knownAllergies: fullPatient.knownAllergies || [],
      chronicConditions: fullPatient.chronicConditions || [],
      disabilities: fullPatient.disabilities || [],
      heightCm: fullPatient.heightCm ?? null,
      weightKg: fullPatient.weightKg ?? null,
      currentMedications: Array.isArray(fullPatient.currentMedications) ? fullPatient.currentMedications : [],
      previousSurgeries: Array.isArray(fullPatient.previousSurgeries) ? fullPatient.previousSurgeries : [],
      familyHealthHistory: Array.isArray(fullPatient.familyHealthHistory) ? fullPatient.familyHealthHistory : [],
      prefContactMethod: fullPatient.prefContactMethod ?? null,
      emergencyContact: (() => {
        const primaryEc = fullPatient.emergencyContact || fullPatient.emergencyContacts?.[0];
        return primaryEc ? {
          id: primaryEc.id,
          name: primaryEc.name,
          relationship: primaryEc.relationship,
          phone: primaryEc.phone,
        } : null;
      })(),
      status: fullPatient.status || 'ACTIVE',
      accountVerificationStatus: fullPatient.user?.accountVerificationStatus ?? null,
      authSource,
      qrSharingEnabled: Boolean(fullPatient.qrSharingEnabled),
      sharedFields,
      createdAt: new Date(fullPatient.createdAt).toISOString(),
      updatedAt: new Date(fullPatient.updatedAt).toISOString(),
    };

    if (sharedFields.fullName) {
      response.firstName = fullPatient.firstName ?? null;
      response.lastName = fullPatient.lastName ?? null;
    }
    if (sharedFields.careIdNumber) {
      response.patientNumber = fullPatient.patientNumber || fullPatient.id;
    }
    if (sharedFields.dateOfBirth) {
      response.dateOfBirth = fullPatient.dateOfBirth
        ? new Date(fullPatient.dateOfBirth).toISOString().split('T')[0]
        : null;
    }
    if (sharedFields.gender) {
      response.gender = fullPatient.gender ?? null;
    }
    if (sharedFields.bloodGroup) {
      response.bloodGroup = fullPatient.bloodGroup ?? null;
    }
    if (sharedFields.profilePhoto) {
      response.photoUrl = fullPatient.photoUrl ?? null;
    }
    if (sharedFields.mobileNumber) {
      response.phone = fullPatient.user?.phone ?? null;
    }
    if (sharedFields.emailAddress) {
      response.email = fullPatient.user?.email ?? null;
    }
    if (sharedFields.residentialAddress) {
      response.address = fullPatient.address ?? null;
      response.currentAddress = fullPatient.currentAddressLine1 || fullPatient.currentCity ? {
        line1: fullPatient.currentAddressLine1 ?? null,
        line2: fullPatient.currentAddressLine2 ?? null,
        city: fullPatient.currentCity ?? null,
        state: fullPatient.currentState ?? null,
        district: fullPatient.currentDistrict ?? null,
        postalCode: fullPatient.currentPostalCode ?? null,
        country: fullPatient.currentCountry ?? null,
      } : null;
      response.permanentAddress = fullPatient.permanentAddressLine1 || fullPatient.permanentCity ? {
        line1: fullPatient.permanentAddressLine1 ?? null,
        line2: fullPatient.permanentAddressLine2 ?? null,
        city: fullPatient.permanentCity ?? null,
        state: fullPatient.permanentState ?? null,
        postalCode: fullPatient.permanentPostalCode ?? null,
        country: fullPatient.permanentCountry ?? null,
      } : null;
    }

    return response as DoctorPatientDetailDto;
  }

  async updatePatientClinicalAlerts(
    userId: string,
    patientProfileId: string,
    dto: { knownAllergies?: string[]; chronicConditions?: string[]; disabilities?: string[] },
    ipAddress?: string,
  ): Promise<DoctorPatientDetailDto> {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      true,
    );

    await this.repository.updatePatientClinicalAlerts(patient.id, dto);

    await this.repository.createSecurityAuditLog({
      userId,
      action: 'DOCTOR_PATIENT_CLINICAL_ALERTS_UPDATED',
      resource: 'PATIENT_PROFILE',
      resourceId: patient.id,
      result: 'SUCCESS',
      details: `Doctor ${doctor.fullName} (${doctor.id}) updated clinical alerts (allergies: ${dto.knownAllergies?.join(', ') || 'none'}, chronic: ${dto.chronicConditions?.join(', ') || 'none'}) via ${authSource}`,
      ipAddress,
    });

    return this.getPatientProfile(userId, patient.id, ipAddress);
  }

  async getPatientPrescriptions(
    userId: string,
    patientProfileId: string,
    query: PaginationQueryDto,
    ipAddress?: string,
  ): Promise<PaginatedResponseDto<DoctorPrescriptionResponseDto>> {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
    );

    const safePage = Math.max(1, query.page || 1);
    const safeLimit = Math.min(Math.max(1, query.limit || 20), 100);

    const { items, total } = await this.repository.findPatientPrescriptions(patient.id, {
      page: safePage,
      limit: safeLimit,
    });

    const mappedData = items.map((r: any) => this.mapPrescription(r));

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_PATIENT_PRESCRIPTIONS_VIEWED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) viewed prescriptions for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return {
      data: mappedData,
      meta: buildPaginationMeta(total, safePage, safeLimit),
    };
  }

  async createPatientPrescription(
    userId: string,
    patientProfileId: string,
    dto: CreateDoctorPrescriptionDto,
    ipAddress?: string,
  ): Promise<DoctorPrescriptionResponseDto> {
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
    );

    if (!dto.medications || dto.medications.length === 0) {
      throw new BadRequestException('Prescription must include at least one medication item');
    }

    const created = await this.repository.createPatientPrescription(patient.id, doctor, dto);

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_PRESCRIPTION_CREATED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) created prescription '${dto.title}' for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return this.mapPrescription(created);
  }

  async getPatientVitals(
    userId: string,
    patientProfileId: string,
    query: DoctorSubjectPaginationQueryDto,
    ipAddress?: string,
  ): Promise<PaginatedResponseDto<DoctorVitalSignsResponseDto>> {
    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: query.recipientType,
      familyMemberId: query.familyMemberId,
    });
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: query.recipientType,
          familyMemberId: query.familyMemberId,
        })
      : preSubject;

    const safePage = Math.max(1, query.page || 1);
    const safeLimit = Math.min(Math.max(1, query.limit || 20), 100);

    const { items, total } = await this.repository.findPatientVitals(patient.id, {
      page: safePage,
      limit: safeLimit,
      familyMemberId: resolvedSubject.familyMemberId,
    });

    const mappedData = items.map((v: any) => this.mapVitalSigns(v));

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_PATIENT_VITALS_VIEWED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) viewed vitals for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return {
      data: mappedData,
      meta: buildPaginationMeta(total, safePage, safeLimit),
    };
  }

  async createPatientVitals(
    userId: string,
    patientProfileId: string,
    dto: CreateDoctorVitalsDto,
    ipAddress?: string,
  ): Promise<DoctorVitalSignsResponseDto> {
    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: dto.recipientType,
      familyMemberId: dto.familyMemberId,
    });
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: dto.recipientType,
          familyMemberId: dto.familyMemberId,
        })
      : preSubject;

    const hasAnyMetric =
      dto.heightCm !== undefined ||
      dto.weightKg !== undefined ||
      dto.systolicBp !== undefined ||
      dto.diastolicBp !== undefined ||
      dto.pulseBpm !== undefined ||
      dto.respirationRate !== undefined ||
      dto.temperatureC !== undefined ||
      dto.bloodSugarMgDl !== undefined ||
      dto.oxygenSaturation !== undefined;

    if (!hasAnyMetric) {
      throw new BadRequestException('At least one vital sign metric must be provided');
    }

    const created = await this.repository.createPatientVitals(patient.id, doctor, {
      ...dto,
      familyMemberId: resolvedSubject.familyMemberId ?? undefined,
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_VITALS_RECORDED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) recorded vitals for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return this.mapVitalSigns(created);
  }

  private parsePrescriptionNotes(rawNotes: string | null): {
    cleanNotes: string | null;
    medications: MedicationItemDto[];
    refills: PrescriptionRefillItemDto[];
    discontinuation: {
      isDiscontinued: boolean;
      discontinuedAt: string | null;
      discontinuedBy: string | null;
      discontinueReason: string | null;
    };
    pickupReminder: {
      enabled: boolean;
      hours: number;
      collected?: boolean;
      collectedAt?: string | null;
    };
  } {
    let medications: MedicationItemDto[] = [];
    let refills: PrescriptionRefillItemDto[] = [];
    let discontinuation = {
      isDiscontinued: false,
      discontinuedAt: null as string | null,
      discontinuedBy: null as string | null,
      discontinueReason: null as string | null,
    };
    let pickupReminder: {
      enabled: boolean;
      hours: number;
      collected?: boolean;
      collectedAt?: string | null;
    } = {
      enabled: false,
      hours: 2,
      collected: false,
      collectedAt: null,
    };

    if (!rawNotes) {
      return { cleanNotes: null, medications, refills, discontinuation, pickupReminder };
    }

    if (rawNotes.trim().startsWith('{') && rawNotes.trim().endsWith('}')) {
      try {
        const obj = JSON.parse(rawNotes.trim());
        if (Array.isArray(obj.medications)) medications = obj.medications;
        if (Array.isArray(obj.refills)) refills = obj.refills;
        if (obj.discontinuation) {
          discontinuation = {
            isDiscontinued: !!obj.discontinuation.isDiscontinued,
            discontinuedAt: obj.discontinuation.discontinuedAt || null,
            discontinuedBy: obj.discontinuation.discontinuedBy || null,
            discontinueReason: obj.discontinuation.discontinueReason || obj.discontinuation.reason || null,
          };
        }
        if (obj.pickupReminder) {
          const isCollected = !!obj.pickupReminder.collected;
          pickupReminder = {
            enabled: !!obj.pickupReminder.enabled && !isCollected,
            hours: obj.pickupReminder.hours || 2,
            collected: isCollected,
            collectedAt: obj.pickupReminder.collectedAt || null,
          };
        }
        return {
          cleanNotes: obj.userNotes || null,
          medications,
          refills,
          discontinuation,
          pickupReminder,
        };
      } catch {}
    }

    if (rawNotes.includes('[JSON_MEDICATIONS]:')) {
      try {
        const after = rawNotes.split('[JSON_MEDICATIONS]:')[1];
        const jsonStr = after.split(/\[JSON_REFILLS\]:|\[DISCONTINUED\]:/)[0].trim();
        medications = JSON.parse(jsonStr);
      } catch {
        medications = [];
      }
    }

    if (rawNotes.includes('[JSON_REFILLS]:')) {
      try {
        const after = rawNotes.split('[JSON_REFILLS]:')[1];
        const jsonStr = after.split(/\[JSON_MEDICATIONS\]:|\[DISCONTINUED\]:/)[0].trim();
        refills = JSON.parse(jsonStr);
      } catch {
        refills = [];
      }
    }

    if (rawNotes.includes('[DISCONTINUED]:')) {
      try {
        const after = rawNotes.split('[DISCONTINUED]:')[1];
        const jsonStr = after.split(/\[JSON_MEDICATIONS\]:|\[JSON_REFILLS\]:|\[PICKUP_REMINDER\]:/)[0].trim();
        const parsed = JSON.parse(jsonStr);
        discontinuation = {
          isDiscontinued: true,
          discontinuedAt: parsed.discontinuedAt || null,
          discontinuedBy: parsed.discontinuedBy || null,
          discontinueReason: parsed.reason || parsed.discontinueReason || null,
        };
      } catch {
        discontinuation.isDiscontinued = true;
      }
    }

    if (rawNotes.includes('[PICKUP_REMINDER]:')) {
      try {
        const after = rawNotes.split('[PICKUP_REMINDER]:')[1];
        const jsonStr = after.split(/\[JSON_MEDICATIONS\]:|\[JSON_REFILLS\]:|\[DISCONTINUED\]:/)[0].trim();
        const parsed = JSON.parse(jsonStr);
        const isCollected = !!parsed.collected;
        pickupReminder = {
          enabled: !!parsed.enabled && !isCollected,
          hours: parsed.hours || 2,
          collected: isCollected,
          collectedAt: parsed.collectedAt || null,
        };
      } catch {
        pickupReminder = { enabled: true, hours: 2, collected: false, collectedAt: null };
      }
    }

    const cleanNotes = rawNotes
      .split(/\[JSON_MEDICATIONS\]:|\[JSON_REFILLS\]:|\[DISCONTINUED\]:|\[PICKUP_REMINDER\]:/)[0]
      .trim();

    return {
      cleanNotes: cleanNotes || null,
      medications,
      refills,
      discontinuation,
      pickupReminder,
    };
  }

  private buildPrescriptionNotes(
    userNotes: string | null,
    medications: any[],
    refills: any[],
    discontinuation?: any,
    pickupReminder?: any,
  ): string {
    let result = (userNotes || '').trim();
    if (medications && medications.length > 0) {
      result += `\n[JSON_MEDICATIONS]:${JSON.stringify(medications)}`;
    }
    if (refills && refills.length > 0) {
      result += `\n[JSON_REFILLS]:${JSON.stringify(refills)}`;
    }
    if (discontinuation && discontinuation.isDiscontinued) {
      result += `\n[DISCONTINUED]:${JSON.stringify(discontinuation)}`;
    }
    if (pickupReminder) {
      result += `\n[PICKUP_REMINDER]:${JSON.stringify(pickupReminder)}`;
    }
    return result.trim();
  }

  private mapPrescription(r: any): DoctorPrescriptionResponseDto {
    const { cleanNotes, medications, discontinuation, pickupReminder } = this.parsePrescriptionNotes(r.notes);
    const familyMemberId = r.familyMemberId ?? null;
    const recipientType = familyMemberId ? 'FAMILY_MEMBER' : 'SELF';
    const patientName = [r.patientProfile?.firstName, r.patientProfile?.lastName].filter(Boolean).join(' ').trim();
    const clinicalSubjectName = familyMemberId
      ? (r.familyMember?.fullName || 'Family Member')
      : (patientName || 'Self (Account Holder)');
    const isVerified = r.isVerified !== undefined && r.isVerified !== null
      ? Boolean(r.isVerified)
      : r.verificationStatus === 'VERIFIED';

    return {
      id: r.id,
      patientProfileId: r.patientProfileId,
      familyMemberId,
      recipientType,
      clinicalSubjectName,
      clinicalSubjectRelationship: familyMemberId ? (r.familyMember?.relationship || null) : null,
      sourceType: r.sourceType || 'Prescribed by Doctor',
      isVerified,
      isAmbiguousOwnership: r.isAmbiguousOwnership ?? (!familyMemberId && r.category === 'PRESCRIPTION' && r.isLegacyMedicalReport === true),
      title: r.title,
      description: r.description ?? null,
      category: r.category || 'PRESCRIPTION',
      status: discontinuation.isDiscontinued ? 'DISCONTINUED' : r.status,
      reportDate: r.reportDate ? new Date(r.reportDate).toISOString() : null,
      prescribedBy: r.prescribedBy ?? null,
      doctorName: r.doctorName ?? null,
      providerName: r.providerName ?? null,
      facilityName: r.facilityName ?? null,
      medications,
      tags: r.tags || [],
      notes: cleanNotes,
      verificationStatus: r.verificationStatus || (isVerified ? 'VERIFIED' : 'UNVERIFIED'),
      verifiedBy: r.verifiedBy ?? null,
      verifiedAt: r.verifiedAt ? new Date(r.verifiedAt).toISOString() : null,
      attachments: r.attachments || [],
      pickupReminderEnabled: pickupReminder?.enabled,
      pickupReminderHours: pickupReminder?.hours,
      collected: pickupReminder?.collected || false,
      collectedAt: pickupReminder?.collectedAt || null,
      createdAt: new Date(r.createdAt).toISOString(),
      updatedAt: new Date(r.updatedAt).toISOString(),
    } as any;
  }

  private mapPrescriptionDetails(r: any): PrescriptionDetailDto {
    const { cleanNotes, medications, refills, discontinuation, pickupReminder } = this.parsePrescriptionNotes(r.notes);
    const familyMemberId = r.familyMemberId ?? null;
    const recipientType = familyMemberId ? 'FAMILY_MEMBER' : 'SELF';
    const patientName = [r.patientProfile?.firstName, r.patientProfile?.lastName].filter(Boolean).join(' ').trim();
    const clinicalSubjectName = familyMemberId
      ? (r.familyMember?.fullName || 'Family Member')
      : (patientName || 'Self (Account Holder)');
    const isVerified = r.isVerified !== undefined && r.isVerified !== null
      ? Boolean(r.isVerified)
      : r.verificationStatus === 'VERIFIED';

    return {
      id: r.id,
      patientProfileId: r.patientProfileId,
      familyMemberId,
      recipientType,
      clinicalSubjectName,
      clinicalSubjectRelationship: familyMemberId ? (r.familyMember?.relationship || null) : null,
      sourceType: r.sourceType || 'Prescribed by Doctor',
      isVerified,
      isAmbiguousOwnership: r.isAmbiguousOwnership ?? false,
      title: r.title,
      description: r.description ?? null,
      category: r.category || 'PRESCRIPTION',
      status: discontinuation.isDiscontinued ? 'DISCONTINUED' : r.status,
      reportDate: r.reportDate ? new Date(r.reportDate).toISOString() : null,
      prescribedBy: r.prescribedBy ?? null,
      doctorName: r.doctorName ?? null,
      providerName: r.providerName ?? null,
      facilityName: r.facilityName ?? null,
      medications,
      tags: r.tags || [],
      notes: cleanNotes,
      pickupReminderEnabled: pickupReminder?.enabled,
      pickupReminderHours: pickupReminder?.hours,
      collected: pickupReminder?.collected || false,
      collectedAt: pickupReminder?.collectedAt || null,
      verificationStatus: r.verificationStatus || (isVerified ? 'VERIFIED' : 'UNVERIFIED'),
      verifiedBy: r.verifiedBy ?? null,
      verifiedAt: r.verifiedAt ? new Date(r.verifiedAt).toISOString() : null,
      attachments: r.attachments || [],
      createdAt: new Date(r.createdAt).toISOString(),
      updatedAt: new Date(r.updatedAt).toISOString(),
      refills,
      refillCount: refills.length,
      maxRefills: (r as any).maxRefills ?? null,
      isDiscontinued: discontinuation.isDiscontinued,
      discontinuedAt: discontinuation.discontinuedAt,
      discontinuedBy: discontinuation.discontinuedBy,
      discontinueReason: discontinuation.discontinueReason,
    } as any;
  }

  async getPrescriptionDetails(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<PrescriptionDetailDto> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    const isDoctor = roles.includes('DOCTOR') || roles.includes('PRACTITIONER');
    const isAdmin = roles.includes('ADMIN') || roles.includes('STAFF') || roles.includes('SUPER_ADMIN');
    const isPatient = roles.includes('PATIENT');

    if (isDoctor) {
      if (prescription.verifiedBy !== userId) {
        await this.verifyDoctorPatientAccess(
          userId,
          prescription.patientProfileId,
          ipAddress,
          false,
          prescription.familyMemberId ?? null,
        );
      }
    } else if (isAdmin) {
      // Authorized administrative access
    } else if (isPatient) {
      if (
        prescription.patientProfile?.userId !== userId &&
        prescription.patientProfileId !== userId
      ) {
        throw new ForbiddenException('Access denied: You do not have permission to view this prescription');
      }
      if (String(prescription.status || '').toUpperCase() === 'DRAFT') {
        throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
      }
    } else {
      throw new ForbiddenException('Access denied: You do not have permission to view this prescription');
    }

    await this.repository.createMedicalRecordAuditLog({
      action: 'PRESCRIPTION_VIEWED',
      performedBy: userId,
      details: `User ${userId} viewed prescription ${prescriptionId}`,
      ipAddress,
    });

    return this.mapPrescriptionDetails(prescription);
  }

  async updatePrescription(
    userId: string,
    prescriptionId: string,
    dto: UpdatePrescriptionDto,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<PrescriptionDetailDto> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    if (prescription.status === 'DISCONTINUED') {
      throw new BadRequestException('Cannot update a discontinued prescription');
    }
    if (prescription.status !== 'DRAFT') {
      throw new BadRequestException('Only unissued prescription drafts can be edited');
    }

    const { cleanNotes, medications, refills, discontinuation } = this.parsePrescriptionNotes(prescription.notes);
    if (discontinuation.isDiscontinued) {
      throw new BadRequestException('Cannot update a discontinued prescription');
    }

    if (prescription.verifiedBy !== userId) {
      await this.verifyDoctorPatientAccess(
        userId,
        prescription.patientProfileId,
        ipAddress,
        false,
        prescription.familyMemberId ?? null,
      );
    }

    const updatedMeds = dto.medications && dto.medications.length > 0 ? dto.medications : medications;
    const updatedUserNotes = dto.notes !== undefined ? dto.notes : cleanNotes;
    const newNotes = this.buildPrescriptionNotes(updatedUserNotes, updatedMeds, refills, discontinuation);

    const updateData: any = {
      notes: newNotes,
      updatedAt: new Date(),
    };
    if (dto.title) updateData.title = dto.title;
    if (dto.description) updateData.description = dto.description;
    if (dto.facilityName) updateData.facilityName = dto.facilityName;
    if (dto.medications && dto.medications.length > 0) {
      const tags = dto.medications.map((m) => m.name);
      if (dto.diagnosis) tags.push(dto.diagnosis);
      updateData.tags = tags;
    }

    const updated = await this.repository.updatePrescription(prescriptionId, updateData);

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_PRESCRIPTION_UPDATED',
      performedBy: userId,
      details: `Doctor ${userId} updated prescription ${prescriptionId}`,
      ipAddress,
    });

    return this.mapPrescriptionDetails(updated);
  }

  async sendPrescriptionToPatient(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<{ notificationId: string; alreadySent: boolean; deliveryStatus: string; patientProfileId: string }> {
    const details = await this.getPrescriptionDetails(userId, prescriptionId, roles, ipAddress);
    const raw = await this.repository.findPrescriptionById(prescriptionId);
    const recipientUserId = raw?.patientProfile?.userId;
    if (!recipientUserId) {
      throw new BadRequestException('Patient user account not linked to this prescription.');
    }

    const medSummary =
      details.medications.length > 0
        ? details.medications.map((m) => `${m.name} ${m.dosage}`).join(', ')
        : details.title;
    const result = await this.repository.sendPrescriptionNotification({
      prescriptionId,
      recipientUserId,
      title: 'New Prescription Available',
      message: `${details.prescribedBy || 'Your doctor'} shared "${details.title}" (${medSummary}).`,
      metadata: JSON.stringify({
        prescriptionId,
        patientProfileId: details.patientProfileId,
        type: 'PRESCRIPTION',
      }),
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'PRESCRIPTION_SENT_TO_PATIENT',
      performedBy: userId,
      details: `Doctor ${userId} sent prescription ${prescriptionId} to patient ${details.patientProfileId} (alreadySent=${result.alreadySent})`,
      ipAddress,
    });

    return {
      notificationId: result.notificationId,
      alreadySent: result.alreadySent,
      deliveryStatus: result.status,
      patientProfileId: details.patientProfileId,
    };
  }

  async savePrescriptionToRecords(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<{ medicalRecordId: string; alreadySaved: boolean; patientProfileId: string; familyMemberId?: string | null }> {
    const details = await this.getPrescriptionDetails(userId, prescriptionId, roles, ipAddress);
    const raw = await this.repository.findPrescriptionById(prescriptionId);
    const resolvedFmId = raw?.familyMemberId ?? (details as any).familyMemberId ?? null;
    const medLines = details.medications.map(
      (m, idx) =>
        `${idx + 1}. ${m.name} ${m.dosage} — ${m.frequency} (${m.duration})${m.instructions ? ` • ${m.instructions}` : ''}`,
    );
    const clinicalNotes = [
      details.description || details.title,
      ...(medLines.length > 0 ? medLines : []),
      ...(details.notes ? [`Notes: ${details.notes}`] : []),
    ]
      .filter(Boolean)
      .join('\n');

    const result = await this.repository.savePrescriptionToMedicalRecord({
      prescriptionId,
      patientProfileId: details.patientProfileId,
      familyMemberId: resolvedFmId,
      sourceType: 'Prescribed by Doctor',
      isVerified: true,
      title: details.title,
      chiefComplaint: details.title,
      clinicalNotes,
      treatmentPlan: medLines.join('; '),
      createdById: userId,
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'PRESCRIPTION_SAVED_TO_RECORDS',
      performedBy: userId,
      details: `Doctor ${userId} saved prescription ${prescriptionId} to medical record ${result.medicalRecordId} (alreadySaved=${result.alreadySaved})`,
      ipAddress,
    });

    return {
      medicalRecordId: result.medicalRecordId,
      alreadySaved: result.alreadySaved,
      patientProfileId: details.patientProfileId,
      familyMemberId: resolvedFmId,
    };
  }

  async finalizePrescription(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<PrescriptionDetailDto> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    if (prescription.verifiedBy !== userId) {
      await this.verifyDoctorPatientAccess(
        userId,
        prescription.patientProfileId,
        ipAddress,
        false,
        prescription.familyMemberId ?? null,
      );
    }

    if (prescription.status === 'DISCONTINUED') {
      throw new BadRequestException('Cannot finalize a discontinued prescription');
    }

    // Legacy finalization has no authoritative screening evidence contract.
    // Fail closed rather than treating a status update as clinical issuance.
    if (prescription.status !== 'VERIFIED') {
      throw new BadRequestException('Prescription finalization requires verified clinical safety screening');
    }
    return this.mapPrescriptionDetails(prescription);
  }

  async refillPrescription(
    userId: string,
    prescriptionId: string,
    dto: PrescriptionRefillDto,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<PrescriptionDetailDto> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    if (prescription.status === 'DISCONTINUED') {
      throw new BadRequestException('Cannot refill a discontinued prescription');
    }
    if (String(prescription.status || '').toUpperCase() === 'DRAFT') {
      throw new BadRequestException('Cannot refill an unissued draft prescription');
    }

    const { cleanNotes, medications, refills, discontinuation } = this.parsePrescriptionNotes(prescription.notes);
    if (discontinuation.isDiscontinued) {
      throw new BadRequestException('Cannot refill a discontinued prescription');
    }

    const designatedMaxRefills = (prescription as any).maxRefills;
    if (typeof designatedMaxRefills === 'number' && refills.length >= designatedMaxRefills) {
      throw new BadRequestException(`Maximum refills (${designatedMaxRefills}) reached for this prescription`);
    }

    const isDoctor = roles.includes('DOCTOR') || roles.includes('PRACTITIONER');
    const isAdmin = roles.includes('ADMIN') || roles.includes('STAFF') || roles.includes('SUPER_ADMIN');
    const isPatient = roles.includes('PATIENT');

    if (isDoctor) {
      if (prescription.verifiedBy !== userId) {
        await this.verifyDoctorPatientAccess(
          userId,
          prescription.patientProfileId,
          ipAddress,
          false,
          prescription.familyMemberId ?? null,
        );
      }
    } else if (isAdmin) {
      // Authorized administrative access
    } else if (isPatient) {
      if (
        prescription.patientProfile?.userId !== userId &&
        prescription.patientProfileId !== userId
      ) {
        throw new ForbiddenException('Access denied: You do not have permission to refill this prescription');
      }
    } else {
      throw new ForbiddenException('Access denied: You do not have permission to refill this prescription');
    }

    const refillQty = dto?.quantity !== undefined && dto?.quantity !== null ? Number(dto.quantity) : 1;
    if (isNaN(refillQty) || refillQty <= 0) {
      throw new BadRequestException('Refill quantity must be a positive integer');
    }

    // Duplicate request protection (Idempotency / Anti-replay within 30 seconds)
    const thirtySecondsAgo = new Date(Date.now() - 30 * 1000).toISOString();
    const duplicate = refills.find(
      (r) =>
        r.refilledBy === userId &&
        r.quantity === refillQty &&
        r.refilledAt >= thirtySecondsAgo,
    );
    if (duplicate) {
      throw new ConflictException(
        `Duplicate refill request detected. Refill #${duplicate.refillNumber} was already recorded at ${duplicate.refilledAt}.`,
      );
    }

    let callerName: string | undefined;
    try {
      if (isDoctor) {
        const doc = await this.repository.findProfileByUserId(userId);
        if (doc) callerName = doc.fullName;
      } else if (isPatient) {
        const patProfile = prescription.patientProfile;
        const patUser = patProfile?.user;
        const fName = patProfile?.firstName || patUser?.firstName || '';
        const lName = patProfile?.lastName || patUser?.lastName || '';
        if (fName || lName) callerName = `${fName} ${lName}`.trim();
      }
    } catch {
      // ignore
    }

    const newRefill: PrescriptionRefillItemDto = {
      id: randomUUID(),
      refillNumber: refills.length + 1,
      refilledAt: new Date().toISOString(),
      refilledBy: userId,
      refilledByName: callerName || 'Authorized User',
      quantity: refillQty,
      notes: dto?.notes || 'Standard prescription refill authorized',
    };

    const updatedRefills = [...refills, newRefill];
    const newNotes = this.buildPrescriptionNotes(cleanNotes, medications, updatedRefills, discontinuation);

    const auditData = {
      action: 'PRESCRIPTION_REFILLED',
      performedBy: userId,
      details: `Prescription ${prescriptionId} refilled (Refill #${newRefill.refillNumber}, Qty: ${newRefill.quantity}) by user ${userId}`,
      ipAddress,
    };

    let updated: any;
    if (typeof this.repository.refillPrescriptionAtomic === 'function') {
      updated = await this.repository.refillPrescriptionAtomic(prescriptionId, newNotes, auditData);
    } else {
      updated = await this.repository.updatePrescription(prescriptionId, {
        notes: newNotes,
        updatedAt: new Date(),
      });
      try {
        await this.repository.createMedicalRecordAuditLog(auditData);
      } catch {}
    }

    return this.mapPrescriptionDetails(updated);
  }

  async discontinuePrescription(
    userId: string,
    prescriptionId: string,
    dto: DiscontinuePrescriptionDto,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<PrescriptionDetailDto> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    if (!dto.reason || dto.reason.trim() === '') {
      throw new BadRequestException('Clinical reason is required to discontinue a prescription');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    if (prescription.status === 'DRAFT') {
      throw new BadRequestException('Cannot discontinue an unissued draft prescription');
    }

    if (prescription.status === 'DISCONTINUED') {
      throw new BadRequestException('Prescription is already discontinued');
    }

    const { cleanNotes, medications, refills, discontinuation } = this.parsePrescriptionNotes(prescription.notes);
    if (discontinuation.isDiscontinued) {
      throw new BadRequestException('Prescription is already discontinued');
    }

    if (prescription.verifiedBy !== userId) {
      await this.verifyDoctorPatientAccess(
        userId,
        prescription.patientProfileId,
        ipAddress,
        false,
        prescription.familyMemberId ?? null,
      );
    }

    const newDiscontinuation = {
      isDiscontinued: true,
      discontinuedAt: new Date().toISOString(),
      discontinuedBy: userId,
      discontinueReason: dto.reason,
      notes: dto.notes || null,
    };

    const newNotes = this.buildPrescriptionNotes(cleanNotes, medications, refills, newDiscontinuation);

    const updated = await this.repository.updatePrescription(prescriptionId, {
      notes: newNotes,
      updatedAt: new Date(),
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'PRESCRIPTION_DISCONTINUED',
      performedBy: userId,
      details: `Prescription ${prescriptionId} discontinued by doctor ${userId}. Reason: ${dto.reason}`,
      ipAddress,
    });

    return this.mapPrescriptionDetails(updated);
  }

  // ─── CR-08 Prescription Collection Lifecycle ───────────────────────────────

  async markPrescriptionCollected(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<PrescriptionDetailDto> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    if (prescription.verifiedBy !== userId) {
      await this.verifyDoctorPatientAccess(
        userId,
        prescription.patientProfileId,
        ipAddress,
        true,
        (prescription as any).familyMemberId ?? null,
      );
    }

    if (!['ACTIVE', 'VERIFIED'].includes(prescription.status)) {
      throw new BadRequestException('Collection requires an issued prescription');
    }

    const { cleanNotes, medications, refills, discontinuation, pickupReminder } = this.parsePrescriptionNotes(prescription.notes);

    const now = new Date().toISOString();
    const updatedPickupReminder = {
      enabled: false, // CR-08: Terminates further automated reminders
      hours: pickupReminder.hours || 2,
      collected: true,
      collectedAt: now,
    };

    const newNotes = this.buildPrescriptionNotes(
      cleanNotes,
      medications,
      refills,
      discontinuation,
      updatedPickupReminder,
    );

    const updated = await this.repository.updatePrescription(prescriptionId, {
      notes: newNotes,
      updatedAt: new Date(),
    });

    try {
      await this.repository.createMedicalRecordAuditLog({
        action: 'PRESCRIPTION_COLLECTED',
        performedBy: userId,
        details: `Prescription ${prescriptionId} marked as collected by user ${userId}. Automated pharmacy pickup reminders terminated.`,
        ipAddress,
      });
    } catch {}

    return this.mapPrescriptionDetails(updated);
  }

  async exportPrescription(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<PrescriptionExportResponseDto> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    if (prescription.status === 'DRAFT') {
      throw new BadRequestException('An unissued draft cannot be exported as an official prescription');
    }

    const isDoctor = roles.includes('DOCTOR') || roles.includes('PRACTITIONER');
    const isAdmin = roles.includes('ADMIN') || roles.includes('STAFF') || roles.includes('SUPER_ADMIN');
    const isPatient = roles.includes('PATIENT');

    if (isDoctor) {
      if (prescription.verifiedBy !== userId) {
        await this.verifyDoctorPatientAccess(
          userId,
          prescription.patientProfileId,
          ipAddress,
          false,
          prescription.familyMemberId ?? null,
        );
      }
    } else if (isAdmin) {
      // Authorized administrative access
    } else if (isPatient) {
      if (
        prescription.patientProfile?.userId !== userId &&
        prescription.patientProfileId !== userId
      ) {
        throw new ForbiddenException('Access denied: You do not have permission to export this prescription');
      }
      if (String(prescription.status || '').toUpperCase() === 'DRAFT') {
        throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
      }
    } else {
      throw new ForbiddenException('Access denied: You do not have permission to export this prescription');
    }

    const { cleanNotes, medications, refills, discontinuation } = this.parsePrescriptionNotes(prescription.notes);

    const patProfile = prescription.patientProfile;
    const patUser = patProfile?.user;
    const fName = patProfile?.firstName || patUser?.firstName || '';
    const lName = patProfile?.lastName || patUser?.lastName || '';
    const patientFullName = (fName || lName) ? `${fName} ${lName}`.trim() : 'Patient';

    await this.repository.createMedicalRecordAuditLog({
      action: 'PRESCRIPTION_EXPORTED',
      performedBy: userId,
      details: `Prescription ${prescriptionId} exported by user ${userId}`,
      ipAddress,
    });

    return {
      prescriptionId: prescription.id,
      rxNumber: `RX-${prescription.id.substring(0, 8).toUpperCase()}`,
      issuedAt: prescription.reportDate
        ? new Date(prescription.reportDate).toISOString()
        : new Date(prescription.createdAt).toISOString(),
      patient: {
        id: prescription.patientProfile?.id,
        patientNumber: prescription.patientProfile?.patientNumber,
        fullName: patientFullName,
        phone: patUser?.phone || null,
        email: patUser?.email || null,
        gender: patProfile?.gender || null,
        dateOfBirth: patProfile?.dateOfBirth ? new Date(patProfile.dateOfBirth).toISOString() : null,
      },
      prescriber: {
        fullName: prescription.prescribedBy || prescription.doctorName || null,
        specialization: prescription.providerName || null,
        verifiedBy: prescription.verifiedBy,
      },
      facilityName: prescription.facilityName || null,
      medications,
      instructions: cleanNotes,
      refillCount: refills.length,
      maxRefills: (prescription as any).maxRefills ?? null,
      status: discontinuation.isDiscontinued ? 'DISCONTINUED' : prescription.status,
      disclaimer: 'Clinically verified digital prescription generated by CareID. Valid with participating pharmacies and health networks.',
    };
  }

  async exportPrescriptionPdf(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<Buffer> {
    const data = await this.exportPrescription(userId, prescriptionId, roles, ipAddress);
    const raw = await this.repository.findPrescriptionById(prescriptionId);
    const pdfMedications =
      Array.isArray(raw?.pdfMedications) && raw.pdfMedications.length > 0
        ? raw.pdfMedications
        : data.medications;

    return ClinicalPdfBuilder.generatePrescriptionPdf({
      ...data,
      title: raw?.title || null,
      diagnosis: raw?.diagnosis || null,
      diagnosisCode: raw?.diagnosisCode || null,
      // Do NOT arbitrarily assign a doctor's first active facility when the prescription itself has none
      facilityName: raw?.ownFacilityName ?? null,
      prescriber: {
        ...data.prescriber,
        licenseNumber: raw?.doctorLicenseNumber || null,
        providerIdentifier: raw?.doctorProviderIdentifier || null,
      },
      medications: pdfMedications,
    });
  }

  async getPrescriptionRefills(
    userId: string,
    prescriptionId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<{ prescriptionId: string; refillCount: number; maxRefills?: number | null; refills: PrescriptionRefillItemDto[] }> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(prescriptionId)) {
      throw new BadRequestException('Invalid prescription ID format. Must be a valid UUID.');
    }

    const prescription = await this.repository.findPrescriptionById(prescriptionId);
    if (!prescription) {
      throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
    }

    const isDoctor = roles.includes('DOCTOR') || roles.includes('PRACTITIONER');
    const isAdmin = roles.includes('ADMIN') || roles.includes('STAFF') || roles.includes('SUPER_ADMIN');
    const isPatient = roles.includes('PATIENT');

    if (isDoctor) {
      if (prescription.verifiedBy !== userId) {
        await this.verifyDoctorPatientAccess(
          userId,
          prescription.patientProfileId,
          ipAddress,
          false,
          prescription.familyMemberId ?? null,
        );
      }
    } else if (isAdmin) {
      // Admin access granted
    } else if (isPatient) {
      if (
        prescription.patientProfile?.userId !== userId &&
        prescription.patientProfileId !== userId
      ) {
        throw new ForbiddenException('Access denied');
      }
      if (String(prescription.status || '').toUpperCase() === 'DRAFT') {
        throw new NotFoundException(`Prescription with ID ${prescriptionId} not found`);
      }
    } else {
      throw new ForbiddenException('Access denied');
    }

    const { refills } = this.parsePrescriptionNotes(prescription.notes);
    return {
      prescriptionId: prescription.id,
      refillCount: refills.length,
      maxRefills: (prescription as any).maxRefills ?? null,
      refills,
    };
  }

  async getPatientAdmissions(
    userId: string,
    patientProfileId: string,
    query: DoctorSubjectPaginationQueryDto,
    ipAddress?: string,
  ): Promise<PaginatedResponseDto<HospitalAdmissionResponseDto>> {
    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: query.recipientType,
      familyMemberId: query.familyMemberId,
    });
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: query.recipientType,
          familyMemberId: query.familyMemberId,
        })
      : preSubject;

    const safePage = Math.max(1, query.page || 1);
    const safeLimit = Math.min(Math.max(1, query.limit || 20), 100);

    const { items, total } = await this.repository.findPatientAdmissions(patient.id, {
      page: safePage,
      limit: safeLimit,
      familyMemberId: resolvedSubject.familyMemberId,
    });

    const mappedData: HospitalAdmissionResponseDto[] = items.map((enc: any) => ({
      id: enc.id,
      medicalRecordId: enc.medicalRecordId,
      patientProfileId: enc.medicalRecord?.patientProfileId || patient.id,
      title: enc.medicalRecord?.title || 'Hospital Admission',
      encounterType: enc.encounterType,
      encounterDate: new Date(enc.encounterDate).toISOString(),
      facilityName: enc.facilityName ?? null,
      providerName: enc.providerName ?? null,
      chiefComplaint: enc.medicalRecord?.chiefComplaint ?? null,
      clinicalNotes: enc.medicalRecord?.clinicalNotes ?? null,
      treatmentPlan: enc.medicalRecord?.treatmentPlan ?? null,
      status: enc.medicalRecord?.status || 'FINAL',
      diagnoses: enc.medicalRecord?.diagnoses || [],
      createdAt: new Date(enc.createdAt).toISOString(),
      updatedAt: new Date(enc.updatedAt).toISOString(),
    }));

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_PATIENT_ADMISSIONS_VIEWED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) viewed admissions for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return {
      data: mappedData,
      meta: buildPaginationMeta(total, safePage, safeLimit),
    };
  }

  async createPatientAdmission(
    userId: string,
    patientProfileId: string,
    dto: CreateHospitalAdmissionDto,
    ipAddress?: string,
  ): Promise<HospitalAdmissionResponseDto> {
    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: dto.recipientType,
      familyMemberId: dto.familyMemberId,
    });
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: dto.recipientType,
          familyMemberId: dto.familyMemberId,
        })
      : preSubject;

    if (!dto.reasonForAdmission && !dto.admittingDiagnosis && !dto.title) {
      throw new BadRequestException('Admission must specify a reason, admitting diagnosis, or title');
    }

    const admDate = dto.admissionDate ? new Date(dto.admissionDate) : new Date();
    if (isNaN(admDate.getTime())) {
      throw new BadRequestException('Invalid admission date format');
    }
    if (dto.dischargeDate) {
      const disDate = new Date(dto.dischargeDate);
      if (isNaN(disDate.getTime())) {
        throw new BadRequestException('Invalid discharge date format');
      }
      if (disDate < admDate) {
        throw new BadRequestException('Discharge date cannot be earlier than admission date');
      }
    }

    const created = await this.repository.createPatientAdmission(patient.id, doctor, {
      ...dto,
      familyMemberId: resolvedSubject.familyMemberId ?? undefined,
    });

    await this.repository.createMedicalRecordAuditLog({
      action: 'DOCTOR_ADMISSION_CREATED',
      performedBy: userId,
      details: `Doctor ${doctor.fullName} (${doctor.id}) recorded admission for patient ${patient.id} via ${authSource}`,
      ipAddress,
    });

    return {
      id: created.id,
      medicalRecordId: created.medicalRecordId,
      patientProfileId: created.medicalRecord?.patientProfileId || patient.id,
      title: created.medicalRecord?.title || 'Hospital Admission',
      encounterType: created.encounterType,
      encounterDate: new Date(created.encounterDate).toISOString(),
      facilityName: created.facilityName ?? null,
      providerName: created.providerName ?? null,
      chiefComplaint: created.medicalRecord?.chiefComplaint ?? null,
      clinicalNotes: created.medicalRecord?.clinicalNotes ?? null,
      treatmentPlan: created.medicalRecord?.treatmentPlan ?? null,
      status: created.medicalRecord?.status || 'FINAL',
      diagnoses: created.medicalRecord?.diagnoses || [],
      createdAt: new Date(created.createdAt).toISOString(),
      updatedAt: new Date(created.updatedAt).toISOString(),
    };
  }

  private mapVitalSigns(v: any): DoctorVitalSignsResponseDto {
    const bp =
      v.systolicBp && v.diastolicBp ? `${v.systolicBp}/${v.diastolicBp} mmHg` : null;

    return {
      id: v.id,
      medicalRecordId: v.medicalRecordId,
      heightCm: v.heightCm ?? null,
      weightKg: v.weightKg ?? null,
      bmi: v.bmi ?? null,
      systolicBp: v.systolicBp ?? null,
      diastolicBp: v.diastolicBp ?? null,
      bloodPressure: bp,
      pulseBpm: v.pulseBpm ?? null,
      respirationRate: v.respirationRate ?? null,
      temperatureC: v.temperatureC ?? null,
      bloodSugarMgDl: v.bloodSugarMgDl ?? null,
      oxygenSaturation: v.oxygenSaturation ?? null,
      recordedAt: new Date(v.recordedAt).toISOString(),
      recordedBy: v.medicalRecord?.createdById
        ? { id: v.medicalRecord.createdById }
        : null,
    };
  }

  async exportPatientMedicalRecords(
    userId: string,
    patientProfileId: string,
    format: string = 'JSON',
    roles: string[] = [],
    ipAddress?: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<{ format: string; buffer?: Buffer; data?: any }> {
    const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (!UUID_REGEX.test(patientProfileId)) {
      throw new BadRequestException('Invalid patient profile ID format. Must be a valid UUID.');
    }

    const preSubject = await this.resolveDoctorSubject(patientProfileId, {
      recipientType: subject?.recipientType,
      familyMemberId: subject?.familyMemberId,
    });
    const { doctor, patient, authSource } = await this.verifyDoctorPatientAccess(
      userId,
      patientProfileId,
      ipAddress,
      false,
      preSubject.familyMemberId,
    );
    const resolvedSubject = patient?.id && patient.id !== patientProfileId
      ? await this.resolveDoctorSubject(patient.id, {
          recipientType: subject?.recipientType,
          familyMemberId: subject?.familyMemberId,
        })
      : preSubject;

    const [prescriptionsRes, recordsRes, timelineRes, admissionsRes] = await Promise.all([
      this.repository.findPatientPrescriptions(patient.id, {
        page: 1,
        limit: 50,
        familyMemberId: resolvedSubject.familyMemberId,
      }),
      this.repository.findPatientMedicalRecords(patient.id, {
        page: 1,
        limit: 50,
        familyMemberId: resolvedSubject.familyMemberId,
        excludePet: true,
      }),
      this.repository.getPatientTimeline(patient.id, {
        page: 1,
        limit: 50,
        familyMemberId: resolvedSubject.familyMemberId,
        excludePet: true,
      }),
      this.repository.findPatientAdmissions(patient.id, {
        page: 1,
        limit: 50,
        familyMemberId: resolvedSubject.familyMemberId,
      }),
    ]);

    const mappedPrescriptions = (prescriptionsRes?.items || []).map((p: any) => this.mapPrescription(p));
    const mappedRecords = (recordsRes?.items || []).map((r: any) => ({
      id: r.id,
      title: r.title,
      encounterDate: r.encounterDate,
      chiefComplaint: r.chiefComplaint,
      clinicalNotes: r.clinicalNotes,
      treatmentPlan: r.treatmentPlan,
      status: r.status,
      diagnoses: r.diagnoses || [],
    }));
    const mappedAdmissions = (admissionsRes?.items || []).map((a: any) => ({
      id: a.id,
      encounterDate: a.encounterDate,
      facilityName: a.facilityName,
      chiefComplaint: a.medicalRecord?.chiefComplaint,
      status: a.medicalRecord?.status,
    }));

    await this.repository.createMedicalRecordAuditLog({
      action: 'CLINICAL_EXPORT_GENERATED',
      performedBy: userId,
      details: `Unified clinical record exported (Format: ${format.toUpperCase()}) for patient ${patient.id} by doctor ${doctor.fullName} via ${authSource}`,
      ipAddress,
    });

    const isPdf = format.toUpperCase() === 'PDF';
    if (isPdf) {
      const buffer = ClinicalPdfBuilder.generateUnifiedClinicalRecordPdf({
        patient,
        doctor,
        prescriptions: mappedPrescriptions,
        medicalRecords: mappedRecords,
        timeline: timelineRes?.items || [],
        admissions: mappedAdmissions,
      });
      return { format: 'PDF', buffer };
    }

    return {
      format: 'JSON',
      data: {
        exportedAt: new Date().toISOString(),
        patient: {
          id: patient.id,
          patientNumber: patient.patientNumber,
          fullName: patient.user ? `${patient.user.firstName || ''} ${patient.user.lastName || ''}`.trim() : patient.fullName,
          dateOfBirth: patient.user?.dateOfBirth || patient.dateOfBirth,
          gender: patient.user?.gender || patient.gender,
          phone: patient.user?.phone || patient.phone,
          email: patient.user?.email || patient.email,
        },
        clinician: {
          id: doctor.id,
          fullName: doctor.fullName,
          specialization: doctor.primarySpecialization,
        },
        prescriptions: mappedPrescriptions,
        medicalRecords: mappedRecords,
        timeline: timelineRes?.items || [],
        admissions: mappedAdmissions,
      },
    };
  }

  // ─── Specialties Catalogue Management ─────────────────────────────────────

  async getActiveClinicalPracticeTypes(): Promise<any[]> {
    const db = (this.repository as any).db;
    if (db?.clinicalPracticeType) {
      return db.clinicalPracticeType.findMany({
        where: {
          isDeleted: false,
          status: 'ACTIVE',
        },
        orderBy: [{ sortOrder: 'asc' }, { displayName: 'asc' }],
      });
    }
    return [];
  }

  async getSpecialties(activeOnly = true, search?: string, practiceType?: string): Promise<any[]> {
    if (this.repository.getSpecialties) {
      return this.repository.getSpecialties(activeOnly, search, practiceType);
    }
    return [];
  }

  async addSpecialty(name: string, description?: string, callerUserId?: string): Promise<any> {
    if (!name || typeof name !== 'string' || name.trim().length < 2) {
      throw new BadRequestException('Specialty name must be at least 2 characters');
    }
    if (this.repository.addSpecialty) {
      return this.repository.addSpecialty(name, description);
    }
    throw new BadRequestException('Specialties catalogue repository not configured');
  }

  async updateSpecialty(id: string, data: any, callerUserId?: string): Promise<any> {
    if (this.repository.updateSpecialty) {
      return this.repository.updateSpecialty(id, data);
    }
    throw new BadRequestException('Specialties catalogue repository not configured');
  }

  async deleteSpecialty(id: string, callerUserId?: string): Promise<any> {
    if (this.repository.deleteSpecialty) {
      return this.repository.deleteSpecialty(id);
    }
    throw new BadRequestException('Specialties catalogue repository not configured');
  }

  // ─── Doctor Photo Upload & Serving ────────────────────────────────────────

  async uploadDoctorPhoto(
    doctorId: string,
    callerUserId: string,
    roles: string[] = [],
    file?: any,
  ): Promise<any> {
    const doctor = await this.repository.findDoctorById(doctorId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found in Master Registry');
    }

    const isSuperAdmin = roles.includes('SUPER_ADMIN');
    const isAdmin = roles.includes('ADMIN');
    const isOwner = doctor.userId === callerUserId;

    if (!isSuperAdmin && !isAdmin && !isOwner) {
      throw new ForbiddenException('You are not authorized to upload photo for another doctor');
    }

    if (!file || !file.buffer) {
      throw new BadRequestException('Image file is required');
    }

    if (file.size > 2 * 1024 * 1024) {
      throw new BadRequestException(`Profile photo size exceeds maximum limit of 2MB (${file.size} bytes provided)`);
    }

    const mime = (file.mimetype || '').toLowerCase();
    const allowedMimes = ['image/jpeg', 'image/jpg', 'image/png', 'application/octet-stream', ''];
    if (!allowedMimes.includes(mime)) {
      throw new BadRequestException('Only JPG, JPEG and PNG image files are supported.');
    }

    let detectedExt: string;
    try {
      detectedExt = validateImageBuffer(file.buffer);
    } catch {
      throw new BadRequestException('Only JPG, JPEG and PNG image files are supported.');
    }
    if (!['jpg', 'jpeg', 'png'].includes(detectedExt.toLowerCase())) {
      throw new BadRequestException('Only JPG, JPEG and PNG image files are supported.');
    }

    const safeExt = detectedExt.toLowerCase() === 'png' ? 'png' : 'jpg';
    const safeFilename = `doctor-${doctor.id}-${Date.now()}.${safeExt}`;
    const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'photos');

    if (!fs.existsSync(uploadDir)) {
      fs.mkdirSync(uploadDir, { recursive: true });
    }

    const targetDiskPath = path.join(uploadDir, safeFilename);
    fs.writeFileSync(targetDiskPath, file.buffer);

    const photoUrl = `/api/v1/doctors/photo/file/${safeFilename}`;

    const updated = await this.repository.updateDoctor(doctor.id, {
      profilePhotoUrl: photoUrl,
    });

    const prisma = (this.repository as any).db;
    if (prisma?.user?.update && doctor.userId) {
      try {
        await prisma.user.update({
          where: { id: doctor.userId },
          data: { avatarUrl: photoUrl },
        });
      } catch (err) {
        this.logger.warn({ msg: 'Failed to sync users.avatarUrl on doctor photo upload', err });
      }
    }

    await this.repository.createAuditLog({
      doctorProfileId: doctor.id,
      action: 'PHOTO_UPLOADED',
      performedBy: callerUserId,
      details: `Doctor profile photo uploaded (${safeFilename})`,
    });

    return {
      success: true,
      photoUrl,
      doctor: this.mapDoctor(updated),
    };
  }

  async serveDoctorPhotoFile(filename: string, res: any): Promise<void> {
    if (!filename || !/^doctor-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$/i.test(filename)) {
      throw new BadRequestException('Invalid filename format or disallowed extension');
    }

    const cleanFilename = path.basename(filename);
    const filePath = path.join(process.cwd(), 'data', 'uploads', 'photos', cleanFilename);

    if (!fs.existsSync(filePath)) {
      throw new NotFoundException('Profile photo file not found');
    }

    const ext = path.extname(cleanFilename).toLowerCase();
    const mimeTypes: Record<string, string> = {
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.webp': 'image/webp',
    };
    const contentType = mimeTypes[ext] || 'image/jpeg';

    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'public, max-age=86400');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Accept-Ranges', 'bytes');

    fs.createReadStream(filePath).pipe(res);
  }

  async getDoctorRatings(doctorProfileId: string, callerUserId?: string) {
    const doctor = await this.repository.findDoctorById(doctorProfileId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }
    let patientProfileId: string | null = null;
    if (callerUserId && this.repository.findPatientProfileByUserId) {
      const pp = await this.repository.findPatientProfileByUserId(callerUserId);
      patientProfileId = pp?.id || null;
    }
    if (!this.repository.getDoctorRatingSummary) {
      return { doctorProfileId, averageRating: null, totalRatings: 0, myRating: null };
    }
    return this.repository.getDoctorRatingSummary(doctorProfileId, patientProfileId);
  }

  async submitDoctorRating(doctorProfileId: string, callerUserId: string, rating: number) {
    if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
      throw new BadRequestException('Rating must be an integer between 1 and 5');
    }
    const doctor = await this.repository.findDoctorById(doctorProfileId);
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }
    const patient = this.repository.findPatientProfileByUserId
      ? await this.repository.findPatientProfileByUserId(callerUserId)
      : null;
    if (!patient) {
      throw new ForbiddenException('Only patients with an active profile can rate a doctor');
    }
    if (!this.repository.upsertDoctorRating) {
      throw new BadRequestException('Rating persistence not available');
    }
    return this.repository.upsertDoctorRating(doctorProfileId, patient.id, rating);
  }

  // ─── Primary Facility Gallery (Read-Only for Patient App) ─────────────────

  private async resolvePrimaryFacility(
    doctorProfileId: string,
  ): Promise<{ facilityId: string; facilityName: string | null } | null> {
    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    if (!prisma?.doctorFacility?.findFirst) {
      return null;
    }

    const mapping = await prisma.doctorFacility.findFirst({
      where: {
        doctorId: doctorProfileId,
        assignmentType: 'PRIMARY',
        isActive: true,
        facility: { isDeleted: false },
      },
      select: {
        facilityId: true,
        facility: { select: { name: true } },
      },
      orderBy: { createdAt: 'asc' },
    });

    if (!mapping?.facilityId) {
      return null;
    }
    return {
      facilityId: mapping.facilityId,
      facilityName: mapping.facility?.name || null,
    };
  }

  async getPrimaryFacilityGallery(doctorProfileId: string): Promise<{
    facilityId: string | null;
    facilityName: string | null;
    images: Array<{
      id: string;
      caption: string | null;
      mimeType: string;
      sortOrder: number;
      url: string;
    }>;
  }> {
    const primary = await this.resolvePrimaryFacility(doctorProfileId);
    if (!primary) {
      return { facilityId: null, facilityName: null, images: [] };
    }

    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    if (!prisma?.facilityImage?.findMany) {
      return { facilityId: primary.facilityId, facilityName: primary.facilityName, images: [] };
    }

    const rows = await prisma.facilityImage.findMany({
      where: { facilityId: primary.facilityId, isDeleted: false },
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      select: {
        id: true,
        caption: true,
        mimeType: true,
        sortOrder: true,
      },
    });

    return {
      facilityId: primary.facilityId,
      facilityName: primary.facilityName,
      images: (rows || []).map((img: any) => ({
        id: img.id,
        caption: img.caption || null,
        mimeType: img.mimeType || 'image/jpeg',
        sortOrder: img.sortOrder ?? 0,
        url: `/api/v1/doctors/${encodeURIComponent(doctorProfileId)}/primary-facility-gallery/${encodeURIComponent(img.id)}/file`,
      })),
    };
  }

  async servePrimaryFacilityGalleryImage(
    doctorProfileId: string,
    imageId: string,
    res: any,
  ): Promise<void> {
    const primary = await this.resolvePrimaryFacility(doctorProfileId);
    if (!primary) {
      throw new NotFoundException('Primary facility gallery image not found');
    }

    const prisma = (this.repository as any).db || (this.repository as any).prisma;
    const img = prisma?.facilityImage?.findFirst
      ? await prisma.facilityImage.findFirst({
          where: {
            id: imageId,
            facilityId: primary.facilityId,
            isDeleted: false,
          },
          select: { id: true, storageKey: true, mimeType: true },
        })
      : null;

    if (!img?.storageKey) {
      throw new NotFoundException('Primary facility gallery image not found');
    }

    const safeName = path.basename(String(img.storageKey).trim());
    if (!safeName || !/^[a-zA-Z0-9._-]+\.(jpg|jpeg|png|webp)$/i.test(safeName)) {
      throw new NotFoundException('Primary facility gallery image unavailable');
    }

    const galleryDir = path.resolve(process.cwd(), 'data', 'uploads', 'facilities', 'gallery');
    const fullPath = path.join(galleryDir, safeName);
    if (!fullPath.startsWith(galleryDir + path.sep) || !fs.existsSync(fullPath)) {
      throw new NotFoundException('Primary facility gallery image file not found');
    }

    const ext = path.extname(safeName).toLowerCase();
    const mimeTypes: Record<string, string> = {
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.webp': 'image/webp',
    };
    const contentType = img.mimeType || mimeTypes[ext] || 'image/jpeg';

    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.setHeader('X-Content-Type-Options', 'nosniff');

    fs.createReadStream(fullPath).pipe(res);
  }
}
