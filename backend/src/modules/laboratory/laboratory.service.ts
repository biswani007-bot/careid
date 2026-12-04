import { Injectable, NotFoundException, ForbiddenException, BadRequestException, Optional } from '@nestjs/common';
import { LaboratoryRepository } from './laboratory.repository';
import {
  CreateLaboratoryReportDto,
  UpdateLaboratoryReportDto,
  LaboratoryReportResponseDto,
  LaboratoryTestItemResponseDto,
} from './dto/laboratory.dto';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';

@Injectable()
export class LaboratoryService {
  constructor(
    private readonly repo: LaboratoryRepository,
    private readonly accessService: DoctorPatientAccessService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

  private normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
  }

  private async resolveSubject(
    patientProfileId: string,
    input?: { recipientType?: string | null; familyMemberId?: string | null },
    requireActiveMember = true,
  ): Promise<{
    recipientType: 'SELF' | 'FAMILY_MEMBER';
    familyMemberId: string | null;
    clinicalSubjectName: string;
    clinicalSubjectRelationship: string | null;
  }> {
    if (this.scopeService) {
      const resolved = await this.scopeService.resolveSubjectScope(
        patientProfileId,
        { recipientType: input?.recipientType, familyMemberId: input?.familyMemberId },
        { requireActiveMember },
      );
      return {
        recipientType: resolved.recipientType,
        familyMemberId: resolved.familyMemberId,
        clinicalSubjectName: resolved.clinicalSubjectName,
        clinicalSubjectRelationship: resolved.clinicalSubjectRelationship,
      };
    }

    const rt = input?.recipientType ? String(input.recipientType).trim().toUpperCase() : undefined;
    const fm =
      input?.familyMemberId !== undefined && input?.familyMemberId !== null
        ? String(input.familyMemberId).trim()
        : undefined;
    if (rt && rt !== 'SELF' && rt !== 'FAMILY_MEMBER') {
      throw new BadRequestException(`Invalid recipientType '${input?.recipientType}'. Must be SELF or FAMILY_MEMBER.`);
    }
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
      clinicalSubjectName: isSelfSentinel ? 'Self (Account Holder)' : 'Family Member',
      clinicalSubjectRelationship: null,
    };
  }

  private async verifyClinicalPatientAccess(
    userId: string,
    patientProfileId: string,
    roles: string[] = [],
    familyMemberId?: string | null,
  ): Promise<void> {
    const upper = this.normalizeRoles(roles);
    if (upper.includes('ADMIN') || upper.includes('SUPER_ADMIN')) {
      return;
    }
    await this.accessService.verifyAccess(userId, patientProfileId, upper, {
      requireFullAccess: true,
      ...(this.scopeService ? { familyMemberId: familyMemberId ?? null } : {}),
    });
  }

  private mapDto(r: any): LaboratoryReportResponseDto {
    const familyMemberId = r.familyMemberId ?? null;
    const recipientType: 'SELF' | 'FAMILY_MEMBER' = familyMemberId ? 'FAMILY_MEMBER' : 'SELF';
    const isVerified = r.isVerified !== undefined && r.isVerified !== null ? Boolean(r.isVerified) : true;
    const sourceType = r.sourceType || 'Prescribed by Doctor';
    const ownership = this.scopeService
      ? this.scopeService.computeAmbiguousOwnership({
          familyMemberId,
          sourceType,
          title: r.laboratoryName,
        })
      : {
          isAmbiguousOwnership: familyMemberId === null,
          ownershipStatus: familyMemberId ? 'ATTRIBUTED' : 'LEGACY_UNSCOPED',
        };

    return {
      id: r.id,
      patientProfileId: r.patientProfileId,
      familyMemberId,
      recipientType,
      clinicalSubjectName: familyMemberId
        ? r.familyMember?.fullName || 'Family Member'
        : 'Self (Account Holder)',
      clinicalSubjectRelationship: familyMemberId ? r.familyMember?.relationship || null : null,
      sourceType,
      isVerified,
      isAmbiguousOwnership: ownership.isAmbiguousOwnership,
      ownershipStatus: ownership.ownershipStatus,
      doctorId: r.doctorId || undefined,
      laboratoryName: r.laboratoryName,
      specimenType: r.specimenType || undefined,
      collectedDate: r.collectedDate instanceof Date ? r.collectedDate.toISOString() : new Date(r.collectedDate).toISOString(),
      reportedDate: r.reportedDate instanceof Date ? r.reportedDate.toISOString() : new Date(r.reportedDate).toISOString(),
      status: r.status,
      overallNotes: r.overallNotes || undefined,
      attachmentId: r.attachmentId || undefined,
      createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : new Date(r.createdAt).toISOString(),
      updatedAt: r.updatedAt instanceof Date ? r.updatedAt.toISOString() : new Date(r.updatedAt).toISOString(),
      testItems: (r.testItems || []).map((ti: any): LaboratoryTestItemResponseDto => ({
        id: ti.id,
        reportId: ti.reportId,
        testName: ti.testName,
        testCategory: ti.testCategory || undefined,
        numericValue: ti.numericValue !== null ? Number(ti.numericValue) : undefined,
        textValue: ti.textValue || undefined,
        unit: ti.unit || undefined,
        referenceRange: ti.referenceRange,
        referenceLow: ti.referenceLow !== null ? Number(ti.referenceLow) : undefined,
        referenceHigh: ti.referenceHigh !== null ? Number(ti.referenceHigh) : undefined,
        flag: ti.flag,
        status: ti.status,
      })),
      attachment: r.attachment
        ? {
            id: r.attachment.id,
            fileName: r.attachment.fileName,
            originalName: r.attachment.originalName,
            fileSize: r.attachment.fileSize,
            mimeType: r.attachment.mimeType,
            storageUrl: r.attachment.storageUrl,
          }
        : undefined,
    };
  }

  async createForPatient(
    userId: string,
    patientProfileId: string,
    dto: CreateLaboratoryReportDto,
    roles: string[] = [],
  ): Promise<LaboratoryReportResponseDto> {
    const upper = this.normalizeRoles(roles);
    const isAuthorized = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isVet = upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r));
    if (!isAuthorized || isVet) {
      throw new ForbiddenException('Only healthcare professionals or lab staff may record laboratory results');
    }

    const patient = await this.repo.findPatientProfile(patientProfileId);
    if (!patient) {
      throw new NotFoundException(`Patient profile '${patientProfileId}' not found`);
    }

    const resolvedSubject = await this.resolveSubject(
      patient.id,
      { recipientType: dto.recipientType, familyMemberId: dto.familyMemberId },
      true,
    );
    if (dto.appointmentId && this.scopeService) {
      await this.scopeService.validateAppointmentSubjectConsistency(
        patient.id,
        resolvedSubject.familyMemberId,
        dto.appointmentId,
      );
    }

    await this.verifyClinicalPatientAccess(userId, patient.id, upper, resolvedSubject.familyMemberId);

    if (!dto.testItems || dto.testItems.length === 0) {
      throw new BadRequestException('A structured laboratory report must contain at least one discrete test item');
    }

    let doctorId: string | undefined = undefined;
    const docProfile = await this.repo.findDoctorProfileByUserId(userId);
    if (docProfile) {
      doctorId = docProfile.id;
    }

    const created = await this.repo.createReport({
      patientProfileId: patient.id,
      familyMemberId: resolvedSubject.familyMemberId,
      doctorId,
      laboratoryName: dto.laboratoryName,
      specimenType: dto.specimenType,
      collectedDate: dto.collectedDate ? new Date(dto.collectedDate) : new Date(),
      reportedDate: dto.reportedDate ? new Date(dto.reportedDate) : new Date(),
      status: dto.status || 'FINAL',
      overallNotes: dto.overallNotes,
      sourceType: 'Prescribed by Doctor',
      isVerified: true,
      attachmentId: dto.attachmentId,
      testItems: dto.testItems,
    });

    return this.mapDto(created);
  }

  async getMyLabResults(
    userId: string,
    roles: string[] = [],
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<LaboratoryReportResponseDto[]> {
    const patient = await this.repo.findPatientProfile(userId);
    if (!patient) {
      throw new NotFoundException(`Patient profile for user '${userId}' not found`);
    }
    return this.getPatientLabResults(userId, patient.id, roles, subject);
  }

  async getPatientLabResults(
    userId: string,
    patientProfileId: string,
    roles: string[] = [],
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<LaboratoryReportResponseDto[]> {
    const patient = await this.repo.findPatientProfile(patientProfileId);
    if (!patient) {
      throw new NotFoundException(`Patient profile '${patientProfileId}' not found`);
    }

    const upper = this.normalizeRoles(roles);
    const isVet = upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r));
    if (isVet) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const resolvedSubject = await this.resolveSubject(
      patient.id,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );

    if (patient.userId === userId && !isClinicianOrAdmin) {
      const list = await this.repo.findReportsByPatient(patient.id, resolvedSubject.familyMemberId);
      return list.map((item) => this.mapDto(item));
    }
    if (!isClinicianOrAdmin) {
      throw new ForbiddenException('Access to patient laboratory results denied');
    }

    if (patient.userId !== userId) {
      await this.verifyClinicalPatientAccess(userId, patient.id, upper, resolvedSubject.familyMemberId);
    }

    const list = await this.repo.findReportsByPatient(patient.id, resolvedSubject.familyMemberId);
    return list.map((item) => this.mapDto(item));
  }

  async getById(id: string, userId: string, roles: string[] = []): Promise<LaboratoryReportResponseDto> {
    const report = await this.repo.findReportById(id);
    if (!report) {
      throw new NotFoundException(`Laboratory report '${id}' not found`);
    }

    const upper = this.normalizeRoles(roles);
    const isVet = upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r));
    if (isVet) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isClinicianOrAdmin) {
      const patient = await this.repo.findPatientProfile(report.patientProfileId);
      if (!patient || patient.userId !== userId) {
        throw new ForbiddenException('Access to laboratory report denied');
      }
    } else {
      await this.verifyClinicalPatientAccess(
        userId,
        report.patientProfileId,
        upper,
        (report as any).familyMemberId ?? null,
      );
    }

    return this.mapDto(report);
  }

  async update(id: string, dto: UpdateLaboratoryReportDto, userId: string, roles: string[] = []): Promise<LaboratoryReportResponseDto> {
    const existing = await this.repo.findReportById(id);
    if (!existing) {
      throw new NotFoundException(`Laboratory report '${id}' not found`);
    }

    const upper = this.normalizeRoles(roles);
    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isVet = upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r));
    if (!isClinicianOrAdmin || isVet) {
      throw new ForbiddenException('Only authorized clinicians may update laboratory results');
    }
    await this.verifyClinicalPatientAccess(
      userId,
      existing.patientProfileId,
      upper,
      (existing as any).familyMemberId ?? null,
    );

    const updated = await this.repo.updateReport(id, {
      ...(dto.laboratoryName !== undefined ? { laboratoryName: dto.laboratoryName } : {}),
      ...(dto.specimenType !== undefined ? { specimenType: dto.specimenType } : {}),
      ...(dto.overallNotes !== undefined ? { overallNotes: dto.overallNotes } : {}),
      ...(dto.status !== undefined ? { status: dto.status } : {}),
    });

    return this.mapDto(updated);
  }
}

