import { Injectable, NotFoundException, ForbiddenException, BadRequestException, Optional } from '@nestjs/common';
import { DentalRepository } from './dental.repository';
import { CreateDentalRecordDto, UpdateDentalRecordDto, DentalRecordResponseDto } from './dto/dental.dto';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';

@Injectable()
export class DentalService {
  constructor(
    private readonly repo: DentalRepository,
    private readonly accessService: DoctorPatientAccessService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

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

  private mapDto(r: any): DentalRecordResponseDto {
    const familyMemberId = r.familyMemberId ?? null;
    const recipientType: 'SELF' | 'FAMILY_MEMBER' = familyMemberId ? 'FAMILY_MEMBER' : 'SELF';
    const ownership = this.scopeService
      ? this.scopeService.computeAmbiguousOwnership({
          familyMemberId,
          sourceType: 'Prescribed by Doctor',
          title: r.procedureName,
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
      sourceType: 'Prescribed by Doctor',
      isVerified: true,
      isAmbiguousOwnership: ownership.isAmbiguousOwnership,
      ownershipStatus: ownership.ownershipStatus,
      doctorId: r.doctorId,
      toothNumber: r.toothNumber || undefined,
      toothSurface: r.toothSurface || undefined,
      procedureName: r.procedureName,
      procedureCode: r.procedureCode || undefined,
      clinicalFindings: r.clinicalFindings || undefined,
      treatmentDate: r.treatmentDate instanceof Date ? r.treatmentDate.toISOString() : new Date(r.treatmentDate).toISOString(),
      followUpDate: r.followUpDate ? (r.followUpDate instanceof Date ? r.followUpDate.toISOString() : new Date(r.followUpDate).toISOString()) : undefined,
      status: r.status,
      isArchived: r.isArchived,
      createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : new Date(r.createdAt).toISOString(),
      updatedAt: r.updatedAt instanceof Date ? r.updatedAt.toISOString() : new Date(r.updatedAt).toISOString(),
      attachments: (r.attachments || []).map((att: any) => ({
        id: att.id,
        fileName: att.fileName,
        originalName: att.originalName,
        fileSize: att.fileSize,
        mimeType: att.mimeType,
        category: att.category,
        storageUrl: att.storageUrl,
      })),
    };
  }

  private normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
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
      ...(this.scopeService || familyMemberId ? { familyMemberId: familyMemberId ?? null } : {}),
    });
  }

  async createForPatient(
    userId: string,
    patientProfileId: string,
    dto: CreateDentalRecordDto,
    roles: string[] = [],
  ): Promise<DentalRecordResponseDto> {
    const upper = this.normalizeRoles(roles);
    const isClinician = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'ADMIN', 'SUPER_ADMIN'].includes(r),
    );
    const isVet = upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r));
    if (!isClinician || isVet) {
      throw new ForbiddenException('Only clinicians may author dental treatment records');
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

    let doctorId = userId;
    const docProfile = await this.repo.findDoctorProfileByUserId(userId);
    if (docProfile) {
      doctorId = docProfile.id;
    }

    const created = await this.repo.create({
      patientProfileId: patient.id,
      familyMemberId: resolvedSubject.familyMemberId,
      doctorId,
      toothNumber: dto.toothNumber,
      toothSurface: dto.toothSurface,
      procedureName: dto.procedureName,
      procedureCode: dto.procedureCode,
      clinicalFindings: dto.clinicalFindings,
      treatmentDate: dto.treatmentDate ? new Date(dto.treatmentDate) : new Date(),
      followUpDate: dto.followUpDate ? new Date(dto.followUpDate) : undefined,
      status: dto.status || 'COMPLETED',
    });

    return this.mapDto(created);
  }

  async getMyDentalRecords(
    userId: string,
    roles: string[] = [],
    includeArchived = false,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<DentalRecordResponseDto[]> {
    const patient = await this.repo.findPatientProfile(userId);
    if (!patient) {
      throw new NotFoundException(`Patient profile for user '${userId}' not found`);
    }
    return this.getPatientDentalRecords(userId, patient.id, roles, includeArchived, subject);
  }

  async getPatientDentalRecords(
    userId: string,
    patientProfileId: string,
    roles: string[] = [],
    includeArchived = false,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<DentalRecordResponseDto[]> {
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
      if (resolvedSubject.familyMemberId && this.scopeService) {
        await this.scopeService.verifyFamilyMemberCategoryAccess(
          resolvedSubject.familyMemberId,
          'DENTAL_RECORDS',
        );
      }
      const list = await this.repo.findByPatient(
        patient.id,
        includeArchived,
        resolvedSubject.familyMemberId,
      );
      return list.map((item) => this.mapDto(item));
    }
    if (!isClinicianOrAdmin) {
      throw new ForbiddenException('You do not have access to this patient dental timeline');
    }

    if (patient.userId !== userId) {
      await this.verifyClinicalPatientAccess(userId, patient.id, upper, resolvedSubject.familyMemberId);
      if (resolvedSubject.familyMemberId && this.scopeService) {
        await this.scopeService.verifyFamilyMemberCategoryAccess(
          resolvedSubject.familyMemberId,
          'DENTAL_RECORDS',
        );
      }
    }

    const list = await this.repo.findByPatient(
      patient.id,
      includeArchived,
      resolvedSubject.familyMemberId,
    );
    return list.map((item) => this.mapDto(item));
  }

  async getById(id: string, userId: string, roles: string[] = []): Promise<DentalRecordResponseDto> {
    const rec = await this.repo.findById(id);
    if (!rec) {
      throw new NotFoundException(`Dental record '${id}' not found`);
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
    const fmId = (rec as any).familyMemberId ?? null;
    if (!isClinicianOrAdmin) {
      const patient = await this.repo.findPatientProfile(rec.patientProfileId);
      if (!patient || patient.userId !== userId) {
        throw new ForbiddenException('Access to dental record denied');
      }
      if (fmId && this.scopeService) {
        await this.scopeService.verifyFamilyMemberCategoryAccess(fmId, 'DENTAL_RECORDS');
      }
    } else {
      await this.verifyClinicalPatientAccess(userId, rec.patientProfileId, upper, fmId);
      if (fmId && this.scopeService) {
        await this.scopeService.verifyFamilyMemberCategoryAccess(fmId, 'DENTAL_RECORDS');
      }
    }

    return this.mapDto(rec);
  }

  async update(id: string, dto: UpdateDentalRecordDto, userId: string, roles: string[] = []): Promise<DentalRecordResponseDto> {
    const existing = await this.repo.findById(id);
    if (!existing) {
      throw new NotFoundException(`Dental record '${id}' not found`);
    }

    const upper = this.normalizeRoles(roles);
    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isVet = upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r));
    if (!isClinicianOrAdmin || isVet) {
      throw new ForbiddenException('Only authorized clinicians may update dental records');
    }
    await this.verifyClinicalPatientAccess(userId, existing.patientProfileId, upper, (existing as any).familyMemberId ?? null);

    if (existing.isArchived) {
      throw new BadRequestException('Archived dental records cannot be modified. Restore record first.');
    }

    const updated = await this.repo.update(id, {
      ...(dto.toothNumber !== undefined ? { toothNumber: dto.toothNumber } : {}),
      ...(dto.toothSurface !== undefined ? { toothSurface: dto.toothSurface } : {}),
      ...(dto.procedureName !== undefined ? { procedureName: dto.procedureName } : {}),
      ...(dto.procedureCode !== undefined ? { procedureCode: dto.procedureCode } : {}),
      ...(dto.clinicalFindings !== undefined ? { clinicalFindings: dto.clinicalFindings } : {}),
      ...(dto.followUpDate !== undefined ? { followUpDate: dto.followUpDate ? new Date(dto.followUpDate) : null } : {}),
      ...(dto.status !== undefined ? { status: dto.status } : {}),
    });

    return this.mapDto(updated);
  }

  async setArchiveStatus(id: string, isArchived: boolean, userId: string, roles: string[] = []): Promise<DentalRecordResponseDto> {
    const existing = await this.repo.findById(id);
    if (!existing) {
      throw new NotFoundException(`Dental record '${id}' not found`);
    }

    const upper = this.normalizeRoles(roles);
    const isClinicianOrAdmin = upper.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isVet = upper.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r));
    if (!isClinicianOrAdmin || isVet) {
      throw new ForbiddenException('Only authorized clinicians may archive or restore dental records');
    }
    await this.verifyClinicalPatientAccess(
      userId,
      existing.patientProfileId,
      upper,
      (existing as any).familyMemberId ?? null,
    );

    const updated = await this.repo.setArchived(id, isArchived);
    return this.mapDto(updated);
  }
}

