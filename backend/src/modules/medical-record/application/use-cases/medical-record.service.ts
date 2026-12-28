import { Injectable, NotFoundException, BadRequestException, ForbiddenException, InternalServerErrorException, Inject } from '@nestjs/common';
import * as fs from 'fs';
import * as path from 'path';
import * as crypto from 'crypto';
import { pipeline } from 'stream';
import { IMedicalRecordRepository } from '../../domain/repositories/medical-record.repository.interface';
import { CreateMedicalRecordDto, UpdateMedicalRecordDto, ProcedureDto, VitalSignsDto } from '../../presentation/dto/create-medical-record.dto';
import { CreateAttachmentDto, UpdateAttachmentDto } from '../../presentation/dto/create-attachment.dto';
import {
  MedicalRecordResponseDto,
  MedicalAttachmentResponseDto,
  AttachmentVersionResponseDto,
  MedicalTimelineItemDto,
} from '../../presentation/dto/medical-record-response.dto';
import { validateFileSecurity, validateDocumentBuffer, validateImageBuffer } from '@common/utils/file-security.util';
import { PresignedDownloadResult } from '@modules/storage/infrastructure/b2-storage.service';

const ALLOWED_MIME_TYPES = [
  'image/jpeg',
  'image/png',
  'image/webp',
  'application/pdf',
  'application/dicom',
  'image/tiff',
];
const MAX_FILE_SIZE = 15 * 1024 * 1024; // 15MB

import { QrService } from '@modules/qr/application/use-cases/qr.service';
import { QrEntityType } from '@modules/qr/presentation/dto/generate-qr.dto';
import { AntivirusScannerService } from '@modules/storage/infrastructure/antivirus-scanner.service';
import { B2StorageService } from '@modules/storage/infrastructure/b2-storage.service';
import { ClinicalPdfBuilder } from '@common/utils/clinical-pdf.builder';
import { Optional } from '@nestjs/common';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';
import { MedicalAttachmentEntity, MedicalRecordEntity } from '../../domain/entities/medical-record.entity';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';

@Injectable()
export class MedicalRecordService {
  constructor(
    @Inject('IMedicalRecordRepository')
    private readonly repository: IMedicalRecordRepository,
    private readonly qrService: QrService,
    @Optional()
    private readonly antivirusScanner?: AntivirusScannerService,
    @Optional()
    private readonly b2StorageService?: B2StorageService,
    @Optional()
    private readonly doctorAccessService?: DoctorPatientAccessService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}


  private async resolveProfile(userId: string): Promise<string> {
    const profile = await this.repository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found. Please complete registration first.');
    }
    return profile.id;
  }

  private async checkPetRecordBoundary(record: MedicalRecordEntity, userId: string, roles: string[]): Promise<void> {
    if (!record.petId || roles.some((role) => ['ADMIN', 'SUPER_ADMIN'].includes(role))) return;
    const pet = await this.repository.findPetById?.(record.petId);
    if (pet?.ownerUserId !== userId || record.familyMemberId || await this.resolveProfile(userId) !== record.patientProfileId) {
      throw new ForbiddenException('Animal record access requires the exact authorized animal and owner');
    }
  }

  private async checkPetAttachmentBoundary(attachment: MedicalAttachmentEntity, userId: string, roles: string[]): Promise<void> {
    if (!attachment.medicalRecordId) return;
    const parent = await this.repository.findRecordById(attachment.medicalRecordId, true);
    if (!parent) throw new ForbiddenException('Attachment record ownership unavailable');
    if (!parent.petId) return;
    if (parent.isDeleted || attachment.patientProfileId !== parent.patientProfileId || attachment.familyMemberId) {
      throw new ForbiddenException('Animal attachment subject cannot be verified');
    }
    await this.checkPetRecordBoundary(parent, userId, roles);
  }

  private isVeterinaryClinicalRecord(record: any): boolean {
    if (!record) return false;
    if (record.petId) return true;
    const cat = String(record.category || '').trim().toUpperCase();
    if (['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'].includes(cat)) {
      return true;
    }
    const encounters: any[] = Array.isArray(record.encounters) ? record.encounters : [];
    if (
      encounters.some((enc) =>
        ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'].includes(
          String(enc?.encounterType || '').trim().toUpperCase(),
        ),
      )
    ) {
      return true;
    }
    const attachments: any[] = Array.isArray(record.attachments) ? record.attachments : [];
    if (
      attachments.some((att) =>
        ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'].includes(
          String(att?.category || '').trim().toUpperCase(),
        ),
      )
    ) {
      return true;
    }
    const title = String(record.title || '');
    if (/\b(veterinary|animal\s+clinic|animal\s+hospital)\b/i.test(title)) {
      return true;
    }
    const facilityNames = encounters.map((e) => String(e?.facilityName || '')).join(' ');
    if (/\b(veterinary|animal\s+clinic|animal\s+hospital)\b/i.test(facilityNames)) {
      return true;
    }
    const notes = String(record.clinicalNotes || '');
    if (
      /\b(Species:\s*(Canine|Feline|Avian|Equine|Rabbit|Reptile)|Patient\s+ID:\s*PET-|prescribingDoctor:.*\bDVM\b|veterinary\s+hospital|animal\s+clinic)\b/i.test(
        notes,
      )
    ) {
      return true;
    }
    return false;
  }

  private calculateBmi(heightCm?: number, weightKg?: number): number | undefined {
    if (heightCm && weightKg && heightCm > 0) {
      const heightM = heightCm / 100;
      return Math.round((weightKg / (heightM * heightM)) * 10) / 10;
    }
    return undefined;
  }

  private sanitizeFilename(filename: string): string {
    return filename.replace(/[^a-zA-Z0-9._-]/g, '_');
  }

  private normalizeRoles(roles: any[] = []): string[] {
    return (roles || [])
      .map((r) => (typeof r === 'string' ? r : r?.name))
      .filter(Boolean)
      .map((r) => String(r).toUpperCase());
  }

  private normalizeRecordCategory(raw?: string): string {
    const token = (raw || '').trim().toUpperCase();
    if (!token) return 'GENERAL_MEDICAL';
    if (token.startsWith('DENTAL')) return 'DENTAL';
    if (
      token.startsWith('VISION') ||
      token.startsWith('OPHTHAL') ||
      token.startsWith('EYE_') ||
      token.startsWith('RETINAL') ||
      token.startsWith('OPTICAL') ||
      token.startsWith('CONTACT_LENS')
    ) {
      return 'VISION';
    }
    if (token.startsWith('PET') || token.startsWith('VETERINAR')) return 'PET';
    if (['LAB_REPORT', 'LAB_REPORTS', 'LAB_RESULT', 'LABORATORY'].includes(token)) return 'LAB_REPORT';
    if (['IMAGING_RECORD', 'IMAGING', 'RADIOLOGY', 'MRI', 'XRAY', 'X-RAY', 'CT_SCAN', 'ULTRASOUND'].includes(token)) {
      return 'IMAGING_RECORD';
    }
    if (['CLINICAL_REPORT', 'CLINICAL_REPORTS', 'MEDICAL_REPORT'].includes(token)) {
      return 'CLINICAL_REPORT';
    }
    if (['CLINICAL_NOTE', 'CLINICAL_NOTES', 'CLINICAL', 'SOAP', 'PROGRESS_NOTE'].includes(token)) {
      return 'CLINICAL_NOTE';
    }
    return 'GENERAL_MEDICAL';
  }

  private normalizeAttachmentCategory(raw?: string): string {
    const token = (raw || '').trim().toUpperCase();
    if (!token) return 'OTHER';
    if (token === 'PROFILE_PHOTO') return 'IMAGE';

    const validPrismaCategories = new Set([
      'IMAGE',
      'PDF',
      'DICOM',
      'SCANNED_DOC',
      'PRESCRIPTION',
      'REFERRAL_LETTER',
      'LAB_RESULT',
      'RADIOLOGY',
      'CLINICAL_NOTE',
      'OTHER',
      'GENERAL_MEDICAL_REPORT',
      'MEDICAL_CERTIFICATE',
      'DISCHARGE_SUMMARY',
      'OTHER_MEDICAL',
      'DENTAL_REPORT',
      'DENTAL_IMAGING',
      'DENTAL_XRAY',
      'DENTAL_TREATMENT_RECORD',
      'DENTAL_PRESCRIPTION',
      'VISION_EXAMINATION',
      'EYE_TEST_REPORT',
      'RETINAL_IMAGING',
      'OPTICAL_PRESCRIPTION',
      'CONTACT_LENS_RECORD',
      'PET_HEALTH_RECORD',
      'PET_VACCINATION_RECORD',
      'DOCTOR_CREDENTIAL',
      'INSURANCE_DOCUMENT',
      'REFERRAL_ATTACHMENT',
    ]);
    if (validPrismaCategories.has(token)) return token;

    const aliases: Record<string, string> = {
      LAB_REPORT: 'LAB_RESULT',
      LABORATORY: 'LAB_RESULT',
      IMAGING_RECORD: 'RADIOLOGY',
      IMAGING: 'RADIOLOGY',
      CLINICAL_REPORT: 'GENERAL_MEDICAL_REPORT',
      DENTAL: 'DENTAL_REPORT',
      VISION: 'VISION_EXAMINATION',
      OPHTHALMOLOGY: 'VISION_EXAMINATION',
      PET: 'PET_HEALTH_RECORD',
      VETERINARY: 'PET_HEALTH_RECORD',
      GENERAL_MEDICAL: 'GENERAL_MEDICAL_REPORT',
      MEDICAL: 'GENERAL_MEDICAL_REPORT',
      CLINICAL: 'CLINICAL_NOTE',
    };
    return aliases[token] || 'OTHER';
  }

  private deriveUploadFileCategory(normalizedRecordCategory: string, recordType?: string, explicitFileCategory?: string): string {
    if (explicitFileCategory && explicitFileCategory.trim().length > 0) {
      return this.normalizeAttachmentCategory(explicitFileCategory);
    }
    const sub = (recordType || '').trim().toUpperCase();
    if (normalizedRecordCategory === 'PET') {
      return sub.includes('VACCIN') ? 'PET_VACCINATION_RECORD' : 'PET_HEALTH_RECORD';
    }
    if (normalizedRecordCategory === 'DENTAL') {
      if (sub.includes('PRESCRIPTION')) return 'DENTAL_PRESCRIPTION';
      if (sub.includes('X-RAY') || sub.includes('XRAY')) return 'DENTAL_XRAY';
      if (sub.includes('TREATMENT')) return 'DENTAL_TREATMENT_RECORD';
      if (sub.includes('IMAG')) return 'DENTAL_IMAGING';
      return 'DENTAL_REPORT';
    }
    if (normalizedRecordCategory === 'VISION') {
      if (sub.includes('PRESCRIPTION') || sub.includes('GLASSES RX')) return 'OPTICAL_PRESCRIPTION';
      if (sub.includes('RETINAL')) return 'RETINAL_IMAGING';
      if (sub.includes('LAB') || sub.includes('OPTOMETRY') || sub.includes('EYE')) return 'EYE_TEST_REPORT';
      if (sub.includes('CONTACT')) return 'CONTACT_LENS_RECORD';
      return 'VISION_EXAMINATION';
    }
    if (normalizedRecordCategory === 'LAB_REPORT' || sub.includes('LAB')) {
      return 'LAB_RESULT';
    }
    if (normalizedRecordCategory === 'IMAGING_RECORD' || sub.includes('IMAGING') || sub.includes('RADIOLOGY')) {
      return 'RADIOLOGY';
    }
    if (normalizedRecordCategory === 'CLINICAL_REPORT' || sub.includes('CLINICAL REPORT') || sub.includes('DISCHARGE')) {
      return 'GENERAL_MEDICAL_REPORT';
    }
    if (normalizedRecordCategory === 'CLINICAL_NOTE' || sub.includes('CLINICAL NOTE')) {
      return 'CLINICAL_NOTE';
    }
    if (sub.includes('PRESCRIPTION')) {
      return 'PRESCRIPTION';
    }
    if (sub.includes('IMMUNIZ') || sub.includes('VACCIN') || sub.includes('MEDICAL RECORD')) {
      return 'GENERAL_MEDICAL_REPORT';
    }
    return 'SCANNED_DOC';
  }

  private deriveCategory(r: any): string {
    const encTypes = (r.encounters || []).map((e: any) => (e.encounterType || '').toUpperCase()).join(' ');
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
      encTypes.includes('IMAGING_RECORD') ||
      encTypes.includes('IMAGING') ||
      encTypes.includes('RADIOLOGY') ||
      attCats.some((c: string) => ['RADIOLOGY', 'DICOM', 'IMAGING_RECORD', 'IMAGING'].includes(c))
    ) {
      return 'IMAGING_RECORD';
    }
    if (
      encTypes.includes('CLINICAL_REPORT') ||
      attCats.some((c: string) => ['CLINICAL_REPORT', 'GENERAL_MEDICAL_REPORT', 'DISCHARGE_SUMMARY', 'MEDICAL_CERTIFICATE'].includes(c))
    ) {
      return 'CLINICAL_REPORT';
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

  private async resolveSubject(
    patientProfileId: string,
    input?: { recipientType?: string | null; familyMemberId?: string | null; petId?: string | null; userId?: string },
    requireActiveMember = true,
  ): Promise<{
    recipientType: 'SELF' | 'FAMILY_MEMBER' | 'PET';
    familyMemberId: string | null;
    petId: string | null;
    clinicalSubjectName: string;
    clinicalSubjectRelationship: string | null;
  }> {
    const rt = input?.recipientType ? String(input.recipientType).trim().toUpperCase() : undefined;
    const fm =
      input?.familyMemberId !== undefined && input?.familyMemberId !== null
        ? String(input.familyMemberId).trim()
        : undefined;
    const pid =
      input?.petId !== undefined && input?.petId !== null
        ? String(input.petId).trim()
        : undefined;

    const hasFm = Boolean(fm && fm.toUpperCase() !== 'SELF' && fm.toLowerCase() !== 'null');
    const hasPet = Boolean(pid && pid.toLowerCase() !== 'null');

    if (hasFm && hasPet) {
      throw new BadRequestException('Cannot specify both familyMemberId and petId on the same record.');
    }

    if (rt === 'PET' || hasPet) {
      if (rt && rt !== 'PET') {
        throw new BadRequestException(`petId must not be provided when recipientType is ${rt}`);
      }
      if (!hasPet) {
        throw new BadRequestException('petId is required when recipientType is PET');
      }
      if (typeof this.repository.findPetById === 'function') {
        const pet = await this.repository.findPetById(pid!);
        if (!pet) {
          throw new NotFoundException(`Pet '${pid}' not found`);
        }
        if (input?.userId && pet.ownerUserId !== input.userId) {
          throw new ForbiddenException('You do not have permission to access this pet profile.');
        }
        return {
          recipientType: 'PET',
          familyMemberId: null,
          petId: pet.id,
          clinicalSubjectName: pet.name,
          clinicalSubjectRelationship: pet.species,
        };
      }
      return {
        recipientType: 'PET',
        familyMemberId: null,
        petId: pid!,
        clinicalSubjectName: 'Pet',
        clinicalSubjectRelationship: null,
      };
    }

    if (this.scopeService) {
      const resolved = await this.scopeService.resolveSubjectScope(
        patientProfileId,
        { recipientType: input?.recipientType, familyMemberId: input?.familyMemberId },
        { requireActiveMember },
      );
      return {
        recipientType: resolved.recipientType,
        familyMemberId: resolved.familyMemberId,
        petId: null,
        clinicalSubjectName: resolved.clinicalSubjectName,
        clinicalSubjectRelationship: resolved.clinicalSubjectRelationship,
      };
    }

    if (rt && rt !== 'SELF' && rt !== 'FAMILY_MEMBER') {
      throw new BadRequestException(`Invalid recipientType '${input?.recipientType}'. Must be SELF, FAMILY_MEMBER, or PET.`);
    }
    const isSelfSentinel = !hasFm;
    if (rt === 'FAMILY_MEMBER' && isSelfSentinel) {
      throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
    }
    if (rt === 'SELF' && !isSelfSentinel) {
      throw new BadRequestException('familyMemberId must not be provided when recipientType is SELF');
    }
    return {
      recipientType: isSelfSentinel ? 'SELF' : 'FAMILY_MEMBER',
      familyMemberId: isSelfSentinel ? null : fm!,
      petId: null,
      clinicalSubjectName: isSelfSentinel ? 'Self (Account Holder)' : 'Family Member',
      clinicalSubjectRelationship: null,
    };
  }

  private mapRecord(r: any, isFav = false): MedicalRecordResponseDto {
    const category = this.deriveCategory(r);
    const familyMemberId = r.familyMemberId ?? null;
    const petId = r.petId ?? null;
    const recipientType: 'SELF' | 'FAMILY_MEMBER' | 'PET' = petId
      ? 'PET'
      : (familyMemberId ? 'FAMILY_MEMBER' : 'SELF');
    const isVerified = r.isVerified !== undefined && r.isVerified !== null ? Boolean(r.isVerified) : false;
    const sourceType = r.sourceType || (isVerified ? 'Prescribed by Doctor' : 'Uploaded by Patient');
    const ownership = this.scopeService
      ? this.scopeService.computeAmbiguousOwnership({
          familyMemberId,
          sourceType: r.sourceType,
          title: r.title,
        })
      : {
          isAmbiguousOwnership:
            !familyMemberId &&
            !petId &&
            (!r.sourceType || String(r.title || '').toLowerCase().includes('family supporting document')),
          ownershipStatus: (familyMemberId || petId) ? ('SCOPED' as const) : ('SELF_VERIFIED' as const),
        };
    const patientName = [r.patientProfile?.firstName, r.patientProfile?.lastName].filter(Boolean).join(' ').trim();
    const clinicalSubjectName = petId
      ? r.pet?.name || 'Pet'
      : (familyMemberId
          ? r.familyMember?.fullName || 'Family Member'
          : patientName || 'Self (Account Holder)');

    return {
      id: r.id,
      patientProfileId: r.patientProfileId,
      familyMemberId,
      petId,
      recipientType,
      clinicalSubjectName,
      clinicalSubjectRelationship: petId
        ? r.pet?.species || 'PET'
        : (familyMemberId ? r.familyMember?.relationship || null : null),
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
      subCategory: r.encounters?.[0]?.encounterType || undefined,
      status: r.status,
      isDeleted: r.isDeleted,
      deletedAt: r.deletedAt?.toISOString() || undefined,
      encounters: r.encounters || [],
      diagnoses: r.diagnoses || [],
      vitalSigns: r.vitalSigns || [],
      procedures: r.procedures || [],
      addenda: (Array.isArray(r.addenda) ? r.addenda : []).map((add: any) => ({
        id: add.id,
        medicalRecordId: add.medicalRecordId,
        authorDoctorId: add.authorDoctorId,
        authorName: add.authorName,
        addendumNotes: add.addendumNotes,
        reason: add.reason || undefined,
        createdAt: add.createdAt instanceof Date ? add.createdAt.toISOString() : new Date(add.createdAt).toISOString(),
      })),
      attachments: r.attachments?.map((a: any) => this.mapAttachment(a)) || [],
      ocrJobId: r._ocrMeta?.ocrJobId || undefined,
      ocrStatus: r._ocrMeta?.ocrStatus || undefined,
      ocrText: r._ocrMeta?.ocrText || undefined,
      ocrConfidence: r._ocrMeta?.ocrConfidence ?? undefined,
      ocrDocumentType: r._ocrMeta?.ocrDocumentType || undefined,
      ocrExtractedFields: Array.isArray(r._ocrMeta?.extractedFields)
        ? r._ocrMeta.extractedFields
        : undefined,
      isFavorite: isFav,
      createdAt: r.createdAt.toISOString(),
      updatedAt: r.updatedAt.toISOString(),
    };
  }

  private mapAttachment(a: any): MedicalAttachmentResponseDto {
    const familyMemberId = a.familyMemberId ?? null;
    return {
      id: a.id,
      medicalRecordId: a.medicalRecordId || undefined,
      patientProfileId: a.patientProfileId,
      familyMemberId,
      recipientType: familyMemberId ? 'FAMILY_MEMBER' : 'SELF',
      clinicalSubjectName: familyMemberId ? a.familyMember?.fullName || 'Family Member' : undefined,
      fileName: a.fileName,
      originalName: a.originalName,
      fileSize: a.fileSize,
      mimeType: a.mimeType,
      category: a.category,
      storageKey: a.storageKey,
      storageUrl: a.storageUrl,
      checksum: a.checksum || undefined,
      version: a.version,
      isDeleted: a.isDeleted,
      virusScanStatus: a.virusScanStatus,
      ...(a._ocrMeta
        ? {
            ocrJobId: a._ocrMeta.ocrJobId || undefined,
            ocrStatus: a._ocrMeta.ocrStatus || undefined,
            ocrText: a._ocrMeta.ocrText || undefined,
            ocrConfidence: a._ocrMeta.ocrConfidence ?? undefined,
            ocrDocumentType: a._ocrMeta.ocrDocumentType || undefined,
            ocrExtractedFields: Array.isArray(a._ocrMeta.extractedFields)
              ? a._ocrMeta.extractedFields
              : undefined,
          }
        : {}),
      createdAt: a.createdAt.toISOString(),
      updatedAt: a.updatedAt.toISOString(),
    };
  }

  // ─── Medical Records Lifecycle ────────────────────────────────────────────

  async createRecord(
    userId: string,
    dto: CreateMedicalRecordDto,
    roles: string[] = [],
  ): Promise<MedicalRecordResponseDto> {
    const isStaffOrDoctorOrAdmin = roles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r.toUpperCase()),
    );

    let profileId: string;
    if (isStaffOrDoctorOrAdmin && (dto.patientProfileId || dto.patientId)) {
      const targetIdentifier = dto.patientProfileId || dto.patientId;
      const targetPatient = await this.repository.findPatientProfileById(targetIdentifier!);
      if (!targetPatient) {
        throw new NotFoundException(`Patient profile '${targetIdentifier}' not found`);
      }
      profileId = targetPatient.id;
    } else {
      profileId = await this.resolveProfile(userId);
    }

    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: dto.recipientType, familyMemberId: dto.familyMemberId, petId: dto.petId, userId },
      true,
    );

    const isVetCategoryOrEncounter =
      ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'].includes(
        String(dto.category || '').trim().toUpperCase(),
      ) ||
      ['PET', 'VETERINARY', 'PET_HEALTH_RECORD', 'PET_VACCINATION_RECORD'].includes(
        String(dto.encounter?.encounterType || '').trim().toUpperCase(),
      ) ||
      /\b(veterinary|animal\s+clinic|animal\s+hospital)\b/i.test(
        `${dto.title || ''} ${dto.encounter?.facilityName || ''}`,
      );

    if (isVetCategoryOrEncounter && !resolvedSubject.petId) {
      throw new BadRequestException('Veterinary clinical records require a valid petId association.');
    }

    if (this.scopeService && dto.appointmentId && resolvedSubject.recipientType !== 'PET') {
      await this.scopeService.validateAppointmentSubjectConsistency(
        profileId,
        resolvedSubject.familyMemberId,
        dto.appointmentId,
      );
    }

    const upperRoles = this.normalizeRoles(roles);
    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    if (isStaffOrDoctorOrAdmin && !isAdmin && this.doctorAccessService) {
      await this.doctorAccessService.verifyAccess(userId, profileId, upperRoles, {
        familyMemberId: resolvedSubject.familyMemberId,
      });
    }

    // Calculate BMI if vitals provided
    if (dto.vitalSigns && dto.vitalSigns.heightCm && dto.vitalSigns.weightKg) {
      (dto.vitalSigns as any).bmi = this.calculateBmi(dto.vitalSigns.heightCm, dto.vitalSigns.weightKg);
    }

    const recordPayload: any = {
      ...dto,
      familyMemberId: resolvedSubject.familyMemberId,
      petId: resolvedSubject.petId,
      sourceType: isStaffOrDoctorOrAdmin ? 'Prescribed by Doctor' : 'Uploaded by Patient',
      isVerified: isStaffOrDoctorOrAdmin ? true : false,
      createdById: userId,
    };

    // Normalize category (e.g. DENTAL, VISION, PET, LAB_REPORT, CLINICAL_NOTE) into encounterType
    if (dto.category) {
      const normalizedCat = this.normalizeRecordCategory(dto.category);
      if (normalizedCat !== 'GENERAL_MEDICAL') {
        if (!recordPayload.encounter) {
          recordPayload.encounter = {
            encounterType: normalizedCat,
            encounterDate: new Date().toISOString(),
          };
        } else if (!recordPayload.encounter.encounterType || recordPayload.encounter.encounterType === 'CONSULTATION') {
          recordPayload.encounter.encounterType = normalizedCat;
        }
      }
    }

    const record = await this.repository.createRecord(profileId, recordPayload);

    await this.repository.createAuditLog({
      medicalRecordId: record.id,
      action: 'CREATED',
      performedBy: userId,
      details: `Created medical record: ${record.title} [${dto.category || 'GENERAL_MEDICAL'}]`,
    });

    return this.mapRecord(record);
  }

  async getRecords(
    userId: string,
    category?: string,
    onlyFavorites = false,
    subject?: { familyMemberId?: string; petId?: string; recipientType?: string },
  ): Promise<MedicalRecordResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const resolvedSubject = await this.resolveSubject(
      profileId,
      {
        recipientType: subject?.recipientType,
        familyMemberId: subject?.familyMemberId,
        petId: subject?.petId,
        userId,
      },
      true,
    );
    if (resolvedSubject.familyMemberId && this.scopeService) {
      const catUpper = (category || '').trim().toUpperCase();
      const consentCat =
        catUpper === 'DENTAL'
          ? 'DENTAL_RECORDS'
          : catUpper === 'VISION'
            ? 'VISION_RECORDS'
            : 'MEDICAL_RECORDS';
      await this.scopeService.verifyFamilyMemberCategoryAccess(
        resolvedSubject.familyMemberId,
        consentCat,
      );
    }
    const records = await this.repository.findRecordsByProfile(
      profileId,
      true,
      resolvedSubject.familyMemberId,
      resolvedSubject.petId,
    );
    const scopedRawRecords = resolvedSubject.petId
      ? records.filter((r) => r.petId === resolvedSubject.petId)
      : records.filter((r) => !this.isVeterinaryClinicalRecord(r));
    const favIds = (typeof this.repository.getFavoriteRecordIds === 'function' ? await this.repository.getFavoriteRecordIds(profileId, userId) : []) || [];
    await this.attachOcrMetadata(scopedRawRecords);
    let mapped = scopedRawRecords.map((r) => this.mapRecord(r, favIds.includes(r.id)));

    if (onlyFavorites) {
      mapped = mapped.filter((r) => r.isFavorite);
    }

    if (category) {
      const catUpper = category.trim().toUpperCase();
      if (catUpper !== 'ALL' && catUpper !== 'ALL_RECORDS') {
        const normalized = this.normalizeRecordCategory(catUpper);
        if (normalized === 'DENTAL') {
          mapped = mapped.filter((r) => r.category === 'DENTAL');
        } else if (normalized === 'VISION') {
          mapped = mapped.filter((r) => r.category === 'VISION');
        } else if (normalized === 'PET') {
          mapped = mapped.filter((r) => r.category === 'PET');
        } else if (normalized === 'LAB_REPORT') {
          mapped = mapped.filter(
            (r) =>
              r.category === 'LAB_REPORT' ||
              (r.attachments || []).some((a) => ['LAB_RESULT', 'LAB_REPORT', 'LABORATORY'].includes((a.category || '').toUpperCase())),
          );
        } else if (normalized === 'IMAGING_RECORD') {
          mapped = mapped.filter(
            (r) =>
              r.category === 'IMAGING_RECORD' ||
              (r.attachments || []).some((a) => ['RADIOLOGY', 'DICOM', 'IMAGING_RECORD', 'IMAGING'].includes((a.category || '').toUpperCase())),
          );
        } else if (normalized === 'CLINICAL_REPORT') {
          mapped = mapped.filter(
            (r) =>
              r.category === 'CLINICAL_REPORT' ||
              (r.attachments || []).some((a) => ['CLINICAL_REPORT', 'GENERAL_MEDICAL_REPORT', 'DISCHARGE_SUMMARY', 'MEDICAL_CERTIFICATE'].includes((a.category || '').toUpperCase())),
          );
        } else if (normalized === 'CLINICAL_NOTE') {
          mapped = mapped.filter(
            (r) =>
              r.category === 'CLINICAL_NOTE' ||
              (r.subCategory || '').toUpperCase() === 'CONSULTATION',
          );
        } else if (catUpper === 'PRESCRIPTION' || catUpper === 'PRESCRIPTIONS') {
          mapped = mapped.filter(
            (r) => r.category === 'PRESCRIPTION' || (r.subCategory || '').toUpperCase().includes('PRESCRIP'),
          );
        } else if (catUpper === 'MEDICAL' || catUpper === 'GENERAL_MEDICAL' || normalized === 'GENERAL_MEDICAL') {
          mapped = mapped.filter((r) =>
            ['GENERAL_MEDICAL', 'LAB_REPORT', 'CLINICAL_NOTE', 'CLINICAL_REPORT', 'IMAGING_RECORD', 'PRESCRIPTION', 'IMMUNIZATION'].includes(r.category || ''),
          );
        }
      }
    }

    return mapped;
  }

  async setFavoriteRecord(userId: string, recordId: string, isFav: boolean): Promise<{ success: boolean; isFavorite: boolean }> {
    const profileId = await this.resolveProfile(userId);
    const record = await this.repository.findRecordById(recordId);
    if (!record) {
      throw new NotFoundException(`Medical record '${recordId}' not found`);
    }
    if (record.patientProfileId !== profileId) {
      throw new ForbiddenException('Access denied');
    }
    await this.repository.setFavoriteRecord(record.id, userId, isFav);
    return { success: true, isFavorite: isFav };
  }

  async getFavoriteRecords(
    userId: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<MedicalRecordResponseDto[]> {
    return this.getRecords(userId, undefined, true, subject);
  }

  async exportRecordsPdf(
    userId: string,
    recordIds?: string[],
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<Buffer> {
    const profile = await this.repository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found. Please complete registration first.');
    }
    const resolvedSubject = await this.resolveSubject(
      profile.id,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );
    let records = await this.repository.findRecordsByProfile(profile.id, true, resolvedSubject.familyMemberId);
    if (recordIds && recordIds.length > 0) {
      records = records.filter((r) => recordIds.includes(r.id));
    }

    if (recordIds && recordIds.length === 1) {
      let target: any = records[0];
      if (!target) {
        const direct = await this.repository.findRecordById(recordIds[0]);
        if (
          direct &&
          direct.patientProfileId === profile.id &&
          !direct.isDeleted &&
          (direct.familyMemberId ?? null) === (resolvedSubject.familyMemberId ?? null) &&
          (direct.petId ?? null) === (resolvedSubject.petId ?? null)
        ) {
          target = direct;
        }
      }
      if (!target) {
        throw new NotFoundException('Requested clinical record not found.');
      }
      const recordSubject = target.petId
        ? {
            recipientType: 'PET',
            clinicalSubjectName: target.pet?.name || 'Pet',
            clinicalSubjectRelationship: target.pet?.species || 'PET',
          }
        : target.familyMemberId
          ? {
              recipientType: 'FAMILY_MEMBER',
              clinicalSubjectName: target.familyMember?.fullName || 'Family Member',
              clinicalSubjectRelationship: target.familyMember?.relationship || null,
            }
          : resolvedSubject;

      const buffer = ClinicalPdfBuilder.generateSingleRecordPdf({
        record: { ...target, category: this.deriveCategory(target) },
        patient: profile,
        subject: recordSubject,
      });

      await this.repository.createAuditLog({
        action: 'PATIENT_EXPORT_PDF_GENERATED',
        performedBy: userId,
        details: `Patient exported single clinical record PDF (${target.id})`,
      });

      return buffer;
    }

    const mappedRecords = records.map((r: any) => ({
      title: r.title,
      encounterDate: r.encounters?.[0]?.encounterDate || r.createdAt,
      chiefComplaint: r.chiefComplaint,
      clinicalNotes: r.clinicalNotes,
      status: r.status,
      isVerified: Boolean(r.isVerified),
    }));

    const timeline = await this.getTimeline(userId, subject);

    const buffer = ClinicalPdfBuilder.generateUnifiedClinicalRecordPdf({
      patient: profile,
      doctor: { fullName: 'CareID Self-Service Export', primarySpecialization: 'Personal Health Records' },
      prescriptions: [],
      medicalRecords: mappedRecords,
      timeline: timeline || [],
      admissions: [],
      subject: resolvedSubject,
    });

    await this.repository.createAuditLog({
      action: 'PATIENT_EXPORT_PDF_GENERATED',
      performedBy: userId,
      details: `Patient exported ${mappedRecords.length} clinical records as unified PDF`,
    });

    return buffer;
  }

  async getRecordById(userId: string, recordId: string, roles: string[] = []): Promise<MedicalRecordResponseDto> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    const record = await this.repository.findRecordById(recordId);

    if (!record) throw new NotFoundException('Medical record not found');
    await this.checkPetRecordBoundary(record, userId, upperRoles);

    if (this.isVeterinaryClinicalRecord(record) && (!record.petId || isClinicianOrStaff)) {
      throw new ForbiddenException(
        'Veterinary clinical records cannot be accessed via human medical record endpoints',
      );
    }

    if (isAdmin) {
      await this.attachOcrMetadata([record]);
      return this.mapRecord(record, false);
    }

    if (isClinicianOrStaff) {
      if (this.doctorAccessService) {
        await this.doctorAccessService.verifyAccess(userId, record.patientProfileId, upperRoles, {
          recordId: record.id,
          familyMemberId: (record as any).familyMemberId ?? null,
        });
      } else {
        const hasAccess = await this.repository.verifyDoctorAccessToPatient(
          userId,
          record.patientProfileId,
        );
        if (!hasAccess) {
          throw new ForbiddenException(
            'Access denied: You do not have valid clinical authorization to view this medical record',
          );
        }
      }
      if (record.familyMemberId && this.scopeService) {
        const cat = this.deriveCategory(record);
        const consentCat =
          cat === 'DENTAL'
            ? 'DENTAL_RECORDS'
            : cat === 'VISION'
              ? 'VISION_RECORDS'
              : 'MEDICAL_RECORDS';
        await this.scopeService.verifyFamilyMemberCategoryAccess(record.familyMemberId, consentCat);
      }
      await this.attachOcrMetadata([record]);
      return this.mapRecord(record, false);
    }

    const profileId = await this.resolveProfile(userId);
    if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (record.familyMemberId && this.scopeService) {
      const cat = this.deriveCategory(record);
      const consentCat =
        cat === 'DENTAL'
          ? 'DENTAL_RECORDS'
          : cat === 'VISION'
            ? 'VISION_RECORDS'
            : 'MEDICAL_RECORDS';
      await this.scopeService.verifyFamilyMemberCategoryAccess(record.familyMemberId, consentCat);
    }
    const favIds = (typeof this.repository.getFavoriteRecordIds === 'function' ? await this.repository.getFavoriteRecordIds(profileId, userId) : []) || [];
    await this.attachOcrMetadata([record]);
    return this.mapRecord(record, favIds.includes(record.id));
  }

  private async attachOcrMetadata(records: any[]): Promise<void> {
    if (typeof (this.repository as any).findOcrMetadataForAttachmentIds !== 'function') return;
    const attachmentIds = records
      .flatMap((r) => (Array.isArray(r?.attachments) ? r.attachments : []))
      .map((a: any) => a?.id)
      .filter((id: any): id is string => typeof id === 'string' && id.length > 0);
    if (attachmentIds.length === 0) return;
    const ocrMap: Map<
      string,
      {
        ocrJobId: string;
        ocrStatus: string;
        ocrText: string | null;
        ocrConfidence?: number | null;
        ocrDocumentType?: string | null;
        extractedFields?: any[];
      }
    > = await (this.repository as any).findOcrMetadataForAttachmentIds(attachmentIds);
    for (const r of records) {
      const atts = Array.isArray(r?.attachments) ? r.attachments : [];
      let primaryMeta: any = null;
      for (const a of atts) {
        const meta = a?.id ? ocrMap.get(a.id) : undefined;
        if (meta) {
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

  async updateRecord(
    userId: string,
    recordId: string,
    dto: UpdateMedicalRecordDto,
    roles: string[] = [],
  ): Promise<MedicalRecordResponseDto> {
    const isStaffOrAdmin = roles.some((r) =>
      ['STAFF', 'ADMIN', 'SUPER_ADMIN'].includes(r.toUpperCase()),
    );
    const record = await this.repository.findRecordById(recordId);

    if (!record) throw new NotFoundException('Medical record not found');
    if (!isStaffOrAdmin) {
      const profileId = await this.resolveProfile(userId);
      if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    }
    if (record.status === 'ARCHIVED' && !isStaffOrAdmin) {
      throw new BadRequestException('Archived medical records are immutable and cannot be updated. Restore it first.');
    }

    const updated = await this.repository.updateRecord(recordId, dto);

    await this.repository.createAuditLog({
      medicalRecordId: recordId,
      action: 'UPDATED',
      performedBy: userId,
      details: `Updated medical record fields`,
    });

    return this.mapRecord(updated);
  }

  async softDeleteRecord(userId: string, recordId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const record = await this.repository.findRecordById(recordId);

    if (!record) throw new NotFoundException('Medical record not found');
    if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (record.status === 'ARCHIVED') {
      throw new ForbiddenException('Archived clinical records are retained and cannot be deleted.');
    }
    if (
      record.isVerified === true ||
      record.sourceType === 'Prescribed by Doctor'
    ) {
      throw new ForbiddenException(
        'Doctor-authored or clinically verified records cannot be deleted.',
      );
    }

    await this.repository.softDeleteRecord(recordId);

    await this.repository.createAuditLog({
      medicalRecordId: recordId,
      action: 'SOFT_DELETED',
      performedBy: userId,
    });

    return { message: 'Medical record soft-deleted successfully' };
  }

  async archiveRecord(
    userId: string,
    recordId: string,
    roles: string[] = [],
  ): Promise<MedicalRecordResponseDto> {
    const isStaffOrAdmin = roles.some((r) =>
      ['STAFF', 'ADMIN', 'SUPER_ADMIN'].includes(r.toUpperCase()),
    );
    const record = await this.repository.findRecordById(recordId);

    if (!record) throw new NotFoundException('Medical record not found');
    if (!isStaffOrAdmin) {
      const profileId = await this.resolveProfile(userId);
      if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    }
    if (record.status === 'ARCHIVED') throw new BadRequestException('Record is already archived');

    const updated = await this.repository.updateRecord(recordId, { status: 'ARCHIVED' });

    await this.repository.createAuditLog({
      medicalRecordId: recordId,
      action: 'ARCHIVED',
      performedBy: userId,
    });

    return this.mapRecord(updated);
  }

  async restoreRecord(
    userId: string,
    recordId: string,
    roles: string[] = [],
  ): Promise<MedicalRecordResponseDto> {
    const isStaffOrAdmin = roles.some((r) =>
      ['STAFF', 'ADMIN', 'SUPER_ADMIN'].includes(r.toUpperCase()),
    );
    const record = await this.repository.findRecordById(recordId, true);

    if (!record) throw new NotFoundException('Medical record not found');
    if (!isStaffOrAdmin) {
      const profileId = await this.resolveProfile(userId);
      if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    }
    if (!record.isDeleted && record.status !== 'ARCHIVED') {
      throw new BadRequestException('Record is not deleted or archived');
    }

    const restored = await this.repository.restoreRecord(recordId);

    await this.repository.createAuditLog({
      medicalRecordId: recordId,
      action: 'RESTORED',
      performedBy: userId,
    });

    return this.mapRecord(restored);
  }

  async searchRecords(
    userId: string,
    query: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<MedicalRecordResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    if (!query || query.trim().length === 0) {
      return this.getRecords(userId, undefined, false, subject);
    }
    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );
    const records = await this.repository.searchRecords(profileId, query.trim(), resolvedSubject.familyMemberId);
    return records.map((r) => this.mapRecord(r));
  }

  async getTimeline(
    userId: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<MedicalTimelineItemDto[]> {
    const profileId = await this.resolveProfile(userId);
    const resolvedSubject = await this.resolveSubject(
      profileId,
      { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
      true,
    );
    const rawEvents = await this.repository.getTimeline(profileId, resolvedSubject.familyMemberId);
    return rawEvents.map((e) => ({
      id: e.id,
      eventType: e.eventType,
      title: e.title,
      status: e.status || undefined,
      category: e.category || undefined,
      date: new Date(e.date).toISOString(),
      details: e.details,
    }));
  }

  // ─── Attachments Infrastructure ──────────────────────────────────────────

  private validateUploadedBinaryFile(file: any, isProfilePhoto: boolean): string | undefined {
    if (!file) return undefined;
    if (typeof file.size !== 'number' || file.size <= 0) {
      throw new BadRequestException('Uploaded file is empty');
    }
    if (isProfilePhoto) {
      if (file.size > 5 * 1024 * 1024) {
        throw new BadRequestException(`Profile photo size exceeds maximum limit of 5MB (${file.size} bytes provided)`);
      }
      const photoExt = path.extname(file.originalname || '').toLowerCase();
      const allowedPhotoExts = ['.jpg', '.jpeg', '.png', '.webp'];
      if (!allowedPhotoExts.includes(photoExt)) {
        throw new BadRequestException(`Profile photo extension '${photoExt}' is not supported. Allowed: ${allowedPhotoExts.join(', ')}`);
      }
      const photoMime = file.mimetype || '';
      if (!['image/jpeg', 'image/png', 'image/webp'].includes(photoMime)) {
        throw new BadRequestException('Profile photo must be a valid JPEG, PNG, or WebP image');
      }
      if (file.buffer) {
        validateImageBuffer(file.buffer);
        return crypto.createHash('sha256').update(file.buffer).digest('hex');
      }
      return undefined;
    }

    if (file.size > MAX_FILE_SIZE) {
      throw new BadRequestException(`File size exceeds maximum limit of 15MB (${file.size} bytes provided)`);
    }
    const rawExt = path.extname(file.originalname || '').toLowerCase();
    const allowedExts = ['.pdf', '.jpg', '.jpeg', '.png', '.webp', '.tiff', '.dcm'];
    if (!allowedExts.includes(rawExt)) {
      throw new BadRequestException(`File extension '${rawExt}' is not supported. Allowed: ${allowedExts.join(', ')}`);
    }
    const rawMime = (file.mimetype || '').toLowerCase();
    if (rawMime && rawMime !== 'application/octet-stream' && !ALLOWED_MIME_TYPES.includes(rawMime)) {
      throw new BadRequestException(`File MIME type '${file.mimetype}' is not supported. Allowed: ${ALLOWED_MIME_TYPES.join(', ')}`);
    }
    if (file.buffer) {
      validateDocumentBuffer(file.buffer);
      return crypto.createHash('sha256').update(file.buffer).digest('hex');
    }
    return undefined;
  }

  async uploadAttachment(
    userId: string,
    recordId: string | null,
    dto: any,
    roles: string[] = [],
    file?: any,
  ): Promise<MedicalAttachmentResponseDto> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const isStaffOrDoctorOrAdmin = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );

    let targetProfileId: string;
    let existingRecord: any = null;
    if (recordId) {
      existingRecord = await this.repository.findRecordById(recordId);
      if (!existingRecord) throw new NotFoundException('Target medical record not found');
      await this.checkPetRecordBoundary(existingRecord, userId, upperRoles);
    }

    if (!isStaffOrDoctorOrAdmin) {
      const callerProfile = await this.repository.findProfileByUserId(userId);
      if (!callerProfile) {
        throw new NotFoundException('Patient profile not found. Please complete registration first.');
      }
      if (dto?.patientProfileId && dto.patientProfileId !== callerProfile.id && dto.patientProfileId !== userId) {
        throw new ForbiddenException('Patients may only upload attachments for their own profile');
      }
      targetProfileId = callerProfile.id;
    } else {
      let targetIdentifier = dto?.patientProfileId || dto?.patientId;
      if (!targetIdentifier && existingRecord?.patientProfileId) {
        targetIdentifier = existingRecord.patientProfileId;
      }
      if (!targetIdentifier) {
        throw new BadRequestException('patientProfileId or recordId is required for clinical attachment uploads');
      }
      const targetPatient = await this.repository.findPatientProfileById(targetIdentifier);
      if (!targetPatient) {
        throw new NotFoundException(`Patient profile '${targetIdentifier}' not found`);
      }
      targetProfileId = targetPatient.id;
    }

    if (existingRecord && existingRecord.patientProfileId !== targetProfileId) {
      throw new ForbiddenException('Access denied');
    }

    const resolvedSubject = await this.resolveSubject(
      targetProfileId,
      {
        recipientType: dto?.recipientType,
        familyMemberId:
          dto?.familyMemberId !== undefined
            ? dto.familyMemberId
            : existingRecord?.familyMemberId ?? undefined,
      },
      true,
    );

    if (existingRecord && (existingRecord.familyMemberId ?? null) !== resolvedSubject.familyMemberId) {
      throw new BadRequestException('Attachment familyMemberId does not match target medical record subject');
    }

    if (isStaffOrDoctorOrAdmin) {
      const isSuperOrAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
      const isClinicianOrStaff = upperRoles.some((r) =>
        ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
      );
      if (isClinicianOrStaff && !isSuperOrAdmin) {
        if (this.doctorAccessService) {
          await this.doctorAccessService.verifyAccess(userId, targetProfileId, upperRoles, {
            ...(recordId ? { recordId } : {}),
            familyMemberId: resolvedSubject.familyMemberId,
          });
        } else {
          const hasAccess = await this.repository.verifyDoctorAccessToPatient(userId, targetProfileId);
          if (!hasAccess) {
            throw new ForbiddenException('Access denied: You are not authorized to upload attachments for this patient');
          }
          if (this.scopeService) {
            await this.scopeService.verifySubjectConsentForClinician(
              userId,
              targetProfileId,
              upperRoles,
              resolvedSubject.familyMemberId,
            );
          }
        }
      }
    }

    let fileName: string;
    let originalName: string;
    let fileSize: number;
    let mimeType: string;
    let storageKey: string;
    let storageUrl: string;
    let checksum: string | undefined = dto?.checksum;
    let targetDiskPath: string | undefined;

    const isProfilePhoto = dto?.category?.toUpperCase() === 'PROFILE_PHOTO';

    if (file) {
      const computedChecksum = this.validateUploadedBinaryFile(file, isProfilePhoto);
      if (computedChecksum) {
        checksum = computedChecksum;
      }

      originalName = (file.originalname || 'document').replace(/[\0\r\n]/g, '');
      const safeOriginal = originalName.replace(/[^a-zA-Z0-9_.-]/g, '_');
      fileName = `att-${targetProfileId}-${Date.now()}-${safeOriginal}`;
      fileSize = file.size;
      mimeType = file.mimetype || 'application/octet-stream';
      storageKey = `attachments/${fileName}`;
      storageUrl = `/api/v1/attachments/file/${fileName}`;

      const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'attachments');
      if (!fs.existsSync(uploadDir)) {
        fs.mkdirSync(uploadDir, { recursive: true });
      }
      targetDiskPath = path.join(uploadDir, fileName);
      if (file.buffer) {
        fs.writeFileSync(targetDiskPath, file.buffer);

        if (this.b2StorageService?.isConfigured()) {
          try {
            await this.b2StorageService.uploadFile({
              key: storageKey,
              buffer: file.buffer,
              contentType: mimeType,
              metadata: {
                patientProfileId: targetProfileId,
                originalName: safeOriginal,
              },
            });
          } catch (b2Err: any) {
            if (targetDiskPath && fs.existsSync(targetDiskPath)) {
              try {
                fs.unlinkSync(targetDiskPath);
              } catch {}
            }
            throw new InternalServerErrorException(`Failed to upload attachment to object storage: ${b2Err.message}`);
          }
        }
      }
    } else {
      if (isProfilePhoto) {
        if (dto.fileSize && dto.fileSize > 5 * 1024 * 1024) {
          throw new BadRequestException('Profile photo size exceeds maximum limit of 5MB');
        }
        if (dto.mimeType && !['image/jpeg', 'image/png', 'image/webp'].includes(dto.mimeType)) {
          throw new BadRequestException('Profile photo must be a valid JPEG, PNG, or WebP image');
        }
      }

      validateFileSecurity({
        fileName: dto.fileName,
        mimeType: dto.mimeType,
        fileSize: dto.fileSize,
        storageKey: dto.storageKey,
        storageUrl: dto.storageUrl,
        allowedMimeTypes: isProfilePhoto ? ['image/jpeg', 'image/png', 'image/webp'] : ALLOWED_MIME_TYPES,
      });

      fileName = this.sanitizeFilename(dto.fileName);
      originalName = dto.originalName;
      fileSize = dto.fileSize;
      mimeType = dto.mimeType;
      storageKey = dto.storageKey;
      storageUrl = dto.storageUrl;
    }

    const sanitizedCategory = isProfilePhoto
      ? 'IMAGE'
      : this.normalizeAttachmentCategory(dto?.category);

    let attachment: any;
    try {
      attachment = await this.repository.createAttachment({
        medicalRecordId: recordId,
        patientProfileId: targetProfileId,
        familyMemberId: resolvedSubject.familyMemberId,
        fileName,
        originalName,
        fileSize,
        mimeType,
        category: sanitizedCategory,
        storageKey,
        storageUrl,
        checksum,
        virusScanStatus: 'PENDING',
        createdById: userId,
      });

      if (isProfilePhoto && this.repository.updatePatientProfilePhoto) {
        await this.repository.updatePatientProfilePhoto(targetProfileId, storageUrl, storageKey);
      }
    } catch (dbErr: any) {
      if (targetDiskPath && fs.existsSync(targetDiskPath)) {
        try {
          fs.unlinkSync(targetDiskPath);
        } catch {}
      }
      if (this.b2StorageService?.isConfigured() && storageKey) {
        await this.b2StorageService.deleteFile(storageKey).catch(() => {});
      }
      throw dbErr;
    }

    await this.repository.createAuditLog({
      medicalRecordId: recordId || undefined,
      attachmentId: attachment.id,
      action: 'ATTACHMENT_UPLOADED',
      performedBy: userId,
      details: `Uploaded attachment: ${fileName} for patient ${targetProfileId}`,
    });

    if (this.antivirusScanner && attachment?.id) {
      this.antivirusScanner.scanAttachment(attachment.id).catch(() => {});
    }

    const mapped = this.mapAttachment(attachment);
    if (isProfilePhoto) {
      mapped.category = 'PROFILE_PHOTO' as any;
    }
    return mapped;
  }

  async serveAttachmentFile(
    filename: string,
    callerUserId?: string,
    roles: string[] = [],
    res?: any,
  ): Promise<void> {
    if (
      !filename ||
      filename.includes('..') ||
      filename.includes('/') ||
      filename.includes('\\') ||
      !/^att-[a-zA-Z0-9_.-]+$/i.test(filename)
    ) {
      throw new BadRequestException('Invalid filename format or path traversal attempt detected');
    }

    const uploadDir = path.resolve(process.cwd(), 'data', 'uploads', 'attachments');
    const filePath = path.resolve(uploadDir, filename);
    if (!filePath.startsWith(uploadDir)) {
      throw new BadRequestException('Path traversal attempt detected');
    }

    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    if (!callerUserId) {
      throw new ForbiddenException('Authentication required');
    }

    const attachment =
      typeof this.repository.findAttachmentByFileName === 'function'
        ? await this.repository.findAttachmentByFileName(filename)
        : null;

    if (!attachment) throw new NotFoundException('Attachment not found');
    await this.checkPetAttachmentBoundary(attachment, callerUserId, upperRoles);
    let effectiveScanStatus = attachment.virusScanStatus;
    if ((effectiveScanStatus === 'PENDING' || effectiveScanStatus === 'SCAN_FAILED') && this.antivirusScanner) {
      try {
        const rescan = await this.antivirusScanner.scanAttachment(attachment.id, true);
        effectiveScanStatus = rescan.status;
      } catch {
        effectiveScanStatus = attachment.virusScanStatus;
      }
    }
    if (effectiveScanStatus !== 'CLEAN') throw new ForbiddenException('Original attachment unavailable pending successful security scanning');
    if (attachment.category === 'SCANNED_DOC' && !attachment.checksum) throw new ForbiddenException('Original scanned document lacks integrity evidence');

    // The persisted attachment owner is authoritative; a filename is never identity evidence.
    const fileTargetProfileId = attachment.patientProfileId;
    if (!fileTargetProfileId) throw new ForbiddenException('Attachment ownership unavailable');

    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isAdmin) {
      if (isClinicianOrStaff) {
        if (!fileTargetProfileId) {
          throw new ForbiddenException('Access denied: You do not have permission to view this attachment');
        }
        if (this.doctorAccessService) {
          await this.doctorAccessService.verifyAccess(callerUserId, fileTargetProfileId, upperRoles, {
            ...(attachment?.id ? { attachmentId: attachment.id } : {}),
            fileName: filename,
            familyMemberId: attachment?.familyMemberId ?? null,
          });
        } else {
          const hasAccess = await this.repository.verifyDoctorAccessToPatient(callerUserId, fileTargetProfileId);
          if (!hasAccess) {
            throw new ForbiddenException('Access denied: You do not have permission to view this attachment');
          }
          if (this.scopeService) {
            await this.scopeService.verifySubjectConsentForClinician(
              callerUserId,
              fileTargetProfileId,
              upperRoles,
              attachment?.familyMemberId ?? null,
            );
          }
        }
      } else {
        let callerProfileId: string | null = null;
        try {
          callerProfileId = await this.resolveProfile(callerUserId);
        } catch {
          callerProfileId = null;
        }
        if (!callerProfileId || !fileTargetProfileId || fileTargetProfileId !== callerProfileId) {
          throw new ForbiddenException('Access denied: You do not have permission to view this attachment');
        }
      }
    }

    const ext = path.extname(filename).toLowerCase();
    const mimeMap: Record<string, string> = {
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.webp': 'image/webp',
      '.pdf': 'application/pdf',
      '.tiff': 'image/tiff',
      '.dcm': 'application/dicom',
    };

    if (!fs.existsSync(filePath)) {
      if (this.b2StorageService?.isConfigured()) {
        try {
          const { stream, contentType } = await this.b2StorageService.getObjectStream(`attachments/${filename}`);
          if (res) {
            res.setHeader('Cache-Control', 'private, no-store, max-age=0, must-revalidate');
            res.setHeader('Pragma', 'no-cache');
            res.setHeader('Expires', '0');
            res.setHeader('Content-Type', contentType || mimeMap[ext] || 'application/octet-stream');
            res.setHeader('X-Content-Type-Options', 'nosniff');
            res.setHeader('Content-Disposition', `inline; filename="${filename}"`);

            const onAbort = () => {
              if (stream && typeof stream.destroy === 'function' && !res.writableEnded) {
                stream.destroy();
              }
            };
            res.on('close', onAbort);

            pipeline(stream, res, (err) => {
              res.removeListener('close', onAbort);
              if (err && !res.headersSent) {
                res.status(502).end();
              }
            });
            return;
          }
        } catch (err: any) {
          if (res && !res.headersSent) {
            if (err instanceof NotFoundException || err.status === 404) {
              res.status(404).json({ success: false, message: 'Attachment file not found' });
              return;
            }
            res.status(502).json({ success: false, message: `Storage stream unavailable: ${err.message}` });
            return;
          }
          throw err;
        }
      }
      throw new NotFoundException('Attachment file not found');
    }

    if (res) {
      res.setHeader('Cache-Control', 'private, no-store, max-age=0, must-revalidate');
      res.setHeader('Pragma', 'no-cache');
      res.setHeader('Expires', '0');
      res.setHeader('Content-Type', mimeMap[ext] || 'application/octet-stream');
      res.setHeader('X-Content-Type-Options', 'nosniff');
      res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
      res.setHeader('Access-Control-Allow-Origin', '*');
      res.setHeader('Content-Disposition', `inline; filename="${filename}"`);

      const fileStream = fs.createReadStream(filePath);
      const onAbort = () => {
        if (!res.writableEnded) {
          fileStream.destroy();
        }
      };
      res.on('close', onAbort);

      pipeline(fileStream, res, (err) => {
        res.removeListener('close', onAbort);
        if (err && !res.headersSent) {
          res.status(500).end();
        }
      });
    }
  }

  async uploadRecordWithFile(
    userId: string,
    dto: {
      category?: string;
      title?: string;
      recordType?: string;
      serviceDate?: string;
      doctorName?: string;
      facilityName?: string;
      department?: string;
      notes?: string;
      chiefComplaint?: string;
      fileCategory?: string;
      patientProfileId?: string;
      patientId?: string;
      recipientType?: 'SELF' | 'FAMILY_MEMBER' | 'PET';
      familyMemberId?: string;
      petId?: string;
      appointmentId?: string;
    },
    roles: string[] = [],
    file?: any,
  ): Promise<MedicalRecordResponseDto> {
    const category = this.normalizeRecordCategory(dto?.category);
    const derivedFileCategory = this.deriveUploadFileCategory(category, dto?.recordType, dto?.fileCategory);
    const isProfilePhoto = derivedFileCategory.toUpperCase() === 'PROFILE_PHOTO';

    // Validate file presence, size, MIME, extension, and magic-bytes BEFORE creating any DB record
    // so invalid uploads (e.g. missing file, text/html, or corrupted PNG) fail cleanly with 400 and zero orphan rows.
    if (!file || !file.buffer) {
      throw new BadRequestException('Document or image file is required for upload');
    }
    this.validateUploadedBinaryFile(file, isProfilePhoto);

    const cleanTitle = dto?.title?.trim() || (file?.originalname ? `Record: ${file.originalname}` : `${category} Clinical Record`);
    const serviceDate = dto?.serviceDate ? new Date(dto.serviceDate).toISOString() : new Date().toISOString();

    const subToken = (dto?.recordType || '').trim().toUpperCase().replace(/[^A-Z0-9]+/g, '_');
    const encounterType = subToken ? `${category}_${subToken}` : category;

    const targetPatientId = dto?.patientProfileId || dto?.patientId;
    const createdRecord = await this.createRecord(userId, {
      title: cleanTitle,
      category: category as any,
      subCategory: dto?.recordType,
      patientProfileId: targetPatientId,
      patientId: targetPatientId,
      recipientType: dto?.recipientType,
      familyMemberId: dto?.familyMemberId,
      petId: dto?.petId,
      appointmentId: dto?.appointmentId,
      chiefComplaint: dto?.chiefComplaint || undefined,
      clinicalNotes: dto?.notes || undefined,
      encounter: {
        providerName: dto?.doctorName,
        facilityName: dto?.facilityName,
        encounterDate: serviceDate,
        encounterType,
      },
    } as CreateMedicalRecordDto, roles);

    if (file) {
      try {
        await this.uploadAttachment(
          userId,
          createdRecord.id,
          {
            category: derivedFileCategory,
            patientProfileId: createdRecord.patientProfileId,
            recipientType: createdRecord.recipientType === 'FAMILY_MEMBER' ? 'FAMILY_MEMBER' : 'SELF',
            familyMemberId: createdRecord.familyMemberId ?? undefined,
          },
          roles,
          file,
        );
      } catch (attErr) {
        if (typeof this.repository.hardDeleteRecord === 'function') {
          await this.repository.hardDeleteRecord(createdRecord.id).catch(() => {});
        } else {
          await this.repository.softDeleteRecord(createdRecord.id).catch(() => {});
        }
        throw attErr;
      }
    }

    return this.getRecordById(userId, createdRecord.id, roles);
  }

  async getRecordAttachments(
    userId: string,
    recordId: string,
    roles: string[] = [],
  ): Promise<MedicalAttachmentResponseDto[]> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const record = await this.repository.findRecordById(recordId);
    if (!record) throw new NotFoundException('Medical record not found');
    await this.checkPetRecordBoundary(record, userId, upperRoles);

    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );

    if (this.isVeterinaryClinicalRecord(record) && (!record.petId || isClinicianOrStaff)) {
      throw new ForbiddenException(
        'Veterinary clinical records cannot be accessed via human medical record endpoints',
      );
    }

    if (!isAdmin) {
      if (isClinicianOrStaff) {
        if (this.doctorAccessService) {
          await this.doctorAccessService.verifyAccess(userId, record.patientProfileId, upperRoles, {
            recordId: record.id,
            familyMemberId: record.familyMemberId ?? null,
          });
        } else {
          const hasAccess = await this.repository.verifyDoctorAccessToPatient(userId, record.patientProfileId);
          if (!hasAccess) throw new ForbiddenException('Access denied');
          if (this.scopeService) {
            await this.scopeService.verifySubjectConsentForClinician(
              userId,
              record.patientProfileId,
              upperRoles,
              record.familyMemberId ?? null,
            );
          }
        }
      } else {
        const profileId = await this.resolveProfile(userId);
        if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
      }
    }

    if (record.familyMemberId && this.scopeService) {
      const cat = this.deriveCategory(record);
      const consentCat =
        cat === 'DENTAL'
          ? 'DENTAL_RECORDS'
          : cat === 'VISION'
            ? 'VISION_RECORDS'
            : 'MEDICAL_RECORDS';
      await this.scopeService.verifyFamilyMemberCategoryAccess(record.familyMemberId, consentCat);
    }

    const attachments = await this.repository.findAttachmentsByRecord(recordId);
    return attachments.map((a) => this.mapAttachment(a));
  }

  async getAttachmentById(
    userId: string,
    attachmentId: string,
    roles: string[] = [],
  ): Promise<MedicalAttachmentResponseDto> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const attachment = await this.repository.findAttachmentById(attachmentId);
    if (!attachment) throw new NotFoundException('Attachment not found');

    await this.checkPetAttachmentBoundary(attachment, userId, upperRoles);
    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );

    if (!isAdmin) {
      if (isClinicianOrStaff) {
        if (this.doctorAccessService) {
          await this.doctorAccessService.verifyAccess(userId, attachment.patientProfileId, upperRoles, {
            attachmentId: attachment.id,
            familyMemberId: attachment.familyMemberId ?? null,
          });
        } else {
          const hasAccess = await this.repository.verifyDoctorAccessToPatient(userId, attachment.patientProfileId);
          if (!hasAccess) throw new ForbiddenException('Access denied');
          if (this.scopeService) {
            await this.scopeService.verifySubjectConsentForClinician(
              userId,
              attachment.patientProfileId,
              upperRoles,
              attachment.familyMemberId ?? null,
            );
          }
        }
      } else {
        const profileId = await this.resolveProfile(userId);
        if (attachment.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
      }
    }

    if (attachment.familyMemberId && this.scopeService) {
      const parentRecord = attachment.medicalRecordId
        ? await this.repository.findRecordById(attachment.medicalRecordId)
        : null;
      const consentCat = this.scopeService.mapRecordCategoryToConsentCategory(
        parentRecord ? this.deriveCategory(parentRecord) : attachment.category,
      );
      await this.scopeService.verifyFamilyMemberCategoryAccess(attachment.familyMemberId, consentCat);
    }

    return this.mapAttachment(attachment);
  }

  async updateAttachment(userId: string, attachmentId: string, dto: UpdateAttachmentDto): Promise<MedicalAttachmentResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const attachment = await this.repository.findAttachmentById(attachmentId);

    if (!attachment) throw new NotFoundException('Attachment not found');
    if (attachment.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const updated = await this.repository.updateAttachment(attachmentId, {
      ...dto,
      createdById: userId,
    });

    await this.repository.createAuditLog({
      attachmentId,
      action: 'ATTACHMENT_UPDATED',
      performedBy: userId,
      details: dto.storageKey ? 'Uploaded new attachment version' : 'Updated attachment metadata',
    });

    return this.mapAttachment(updated);
  }

  async softDeleteAttachment(userId: string, attachmentId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const attachment = await this.repository.findAttachmentById(attachmentId);

    if (!attachment) throw new NotFoundException('Attachment not found');
    if (attachment.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    await this.repository.softDeleteAttachment(attachmentId);

    await this.repository.createAuditLog({
      attachmentId,
      action: 'ATTACHMENT_DELETED',
      performedBy: userId,
    });

    return { message: 'Attachment soft-deleted successfully' };
  }

  async restoreAttachment(userId: string, attachmentId: string): Promise<MedicalAttachmentResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const attachment = await this.repository.findAttachmentById(attachmentId, true);

    if (!attachment) throw new NotFoundException('Attachment not found');
    if (attachment.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!attachment.isDeleted) throw new BadRequestException('Attachment is not deleted');

    const restored = await this.repository.restoreAttachment(attachmentId);

    await this.repository.createAuditLog({
      attachmentId,
      action: 'ATTACHMENT_RESTORED',
      performedBy: userId,
    });

    return this.mapAttachment(restored);
  }

  async getAttachmentVersions(userId: string, attachmentId: string): Promise<AttachmentVersionResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const attachment = await this.repository.findAttachmentById(attachmentId, true);

    if (!attachment) throw new NotFoundException('Attachment not found');
    if (attachment.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const versions = await this.repository.findAttachmentVersions(attachmentId);
    return versions.map((v) => ({
      id: v.id,
      attachmentId: v.attachmentId,
      version: v.version,
      storageKey: v.storageKey,
      storageUrl: v.storageUrl,
      fileSize: v.fileSize,
      createdById: v.createdById || undefined,
      createdAt: v.createdAt.toISOString(),
    }));
  }

  async getPresignedAttachmentUrl(
    attachmentId: string,
    callerUserId: string,
    roles: string[] = [],
    expiresInSeconds?: number,
  ): Promise<PresignedDownloadResult> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const attachment = await this.repository.findAttachmentById(attachmentId);
    if (!attachment) {
      throw new NotFoundException('Attachment not found');
    }
    await this.checkPetAttachmentBoundary(attachment, callerUserId, upperRoles);
    let effectiveScanStatus = attachment.virusScanStatus;
    if ((effectiveScanStatus === 'PENDING' || effectiveScanStatus === 'SCAN_FAILED') && this.antivirusScanner) {
      try {
        const rescan = await this.antivirusScanner.scanAttachment(attachment.id, true);
        effectiveScanStatus = rescan.status;
      } catch {
        effectiveScanStatus = attachment.virusScanStatus;
      }
    }
    if (effectiveScanStatus !== 'CLEAN') throw new ForbiddenException('Original attachment unavailable pending successful security scanning');
    if (attachment.category === 'SCANNED_DOC' && !attachment.checksum) throw new ForbiddenException('Original scanned document lacks integrity evidence');

    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isAdmin) {
      if (isClinicianOrStaff) {
        if (this.doctorAccessService) {
          await this.doctorAccessService.verifyAccess(callerUserId, attachment.patientProfileId, upperRoles, {
            attachmentId: attachment.id,
            familyMemberId: attachment.familyMemberId ?? null,
          });
        } else {
          const hasAccess = await this.repository.verifyDoctorAccessToPatient(callerUserId, attachment.patientProfileId);
          if (!hasAccess) {
            throw new ForbiddenException('Access denied: You do not have permission to download this attachment');
          }
          if (this.scopeService) {
            await this.scopeService.verifySubjectConsentForClinician(
              callerUserId,
              attachment.patientProfileId,
              upperRoles,
              attachment.familyMemberId ?? null,
            );
          }
        }
      } else {
        let profileId: string | null = null;
        try {
          profileId = await this.resolveProfile(callerUserId);
        } catch {
          profileId = null;
        }
        if (!profileId || attachment.patientProfileId !== profileId) {
          throw new ForbiddenException('Access denied: You do not have permission to download this attachment');
        }
      }
    }
    if (!isAdmin && attachment.familyMemberId && this.scopeService) {
      const parentRecord = attachment.medicalRecordId
        ? await this.repository.findRecordById(attachment.medicalRecordId)
        : null;
      const consentCat = this.scopeService.mapRecordCategoryToConsentCategory(
        parentRecord ? this.deriveCategory(parentRecord) : attachment.category,
      );
      await this.scopeService.verifyFamilyMemberCategoryAccess(attachment.familyMemberId, consentCat);
    }

    if (!this.b2StorageService || !this.b2StorageService.isConfigured()) {
      const uploadDir = path.resolve(process.cwd(), 'data', 'uploads', 'attachments');
      const localPath = path.resolve(uploadDir, attachment.fileName);
      if (!localPath.startsWith(uploadDir) || !fs.existsSync(localPath)) {
        throw new NotFoundException('Attachment file not found');
      }
      return {
        downloadUrl: `/api/v1/attachments/file/${attachment.fileName}`,
        storageKey: attachment.storageKey,
        expiresInSeconds: expiresInSeconds || 900,
      } as any;
    }

    return this.b2StorageService.generatePresignedDownloadUrl({
      storageKey: attachment.storageKey,
      storageUrl: attachment.storageUrl,
      fileName: attachment.originalName || attachment.fileName,
      expiresInSeconds,
    });
  }

  private async resolveAndAuthorizeEncounterRecord(
    userId: string,
    encounterOrRecordId: string,
    actionLabel: string,
  ): Promise<{ targetRecordId: string; encounter: any }> {
    const encounter = await this.repository.findEncounterById(encounterOrRecordId);
    let targetRecordId: string;
    let targetRecord: any;
    if (encounter) {
      targetRecordId = encounter.medicalRecordId;
      targetRecord = await this.repository.findRecordById(targetRecordId);
    } else {
      const record = await this.repository.findRecordById(encounterOrRecordId);
      if (!record) {
        throw new NotFoundException(`Encounter or Medical Record '${encounterOrRecordId}' not found`);
      }
      targetRecordId = record.id;
      targetRecord = record;
    }
    if (!targetRecord) {
      throw new NotFoundException(`Medical Record '${targetRecordId}' not found`);
    }
    await this.checkPetRecordBoundary(targetRecord, userId, ['DOCTOR']);
    const hasAccess = await this.repository.verifyDoctorAccessToPatient(userId, targetRecord.patientProfileId);
    if (!hasAccess) {
      throw new ForbiddenException(`You are not authorized to ${actionLabel} on this clinical record`);
    }
    return { targetRecordId, encounter };
  }

  // ─── Stage 17: Document Procedure Details (Cath Lab / Intra-Op) ────────────
  async addEncounterProcedure(
    userId: string,
    encounterOrRecordId: string,
    dto: ProcedureDto,
  ): Promise<any> {
    const { targetRecordId, encounter } = await this.resolveAndAuthorizeEncounterRecord(
      userId,
      encounterOrRecordId,
      'document procedures',
    );

    const created = await this.repository.addProcedureToRecord(targetRecordId, dto);

    try {
      await this.repository.createAuditLog({
        medicalRecordId: targetRecordId,
        action: 'PROCEDURE_DOCUMENTED',
        performedBy: userId,
        details: `Documented procedure: ${dto.name} (${dto.code || 'NO_CODE'})`,
      });
    } catch {}

    return {
      id: created.id,
      encounterId: encounter?.id || null,
      medicalRecordId: created.medicalRecordId,
      name: created.name,
      code: created.code,
      performedAt: created.performedAt ? new Date(created.performedAt).toISOString() : null,
      notes: created.notes,
      createdAt: created.createdAt ? new Date(created.createdAt).toISOString() : new Date().toISOString(),
    };
  }

  // ─── Stage 18: Record Hemodynamic Vitals (Cath Lab / Intra-Op) ──────────────
  async addEncounterHemodynamics(
    userId: string,
    encounterOrRecordId: string,
    dto: VitalSignsDto,
  ): Promise<any> {
    const { targetRecordId, encounter } = await this.resolveAndAuthorizeEncounterRecord(
      userId,
      encounterOrRecordId,
      'record hemodynamics',
    );

    const created = await this.repository.addVitalSignsToRecord(targetRecordId, dto);

    try {
      await this.repository.createAuditLog({
        medicalRecordId: targetRecordId,
        action: 'HEMODYNAMICS_DOCUMENTED',
        performedBy: userId,
        details: `Intra-op vitals recorded: BP ${dto.systolicBp}/${dto.diastolicBp}, Pulse ${dto.pulseBpm}, SpO2 ${dto.oxygenSaturation}%`,
      });
    } catch {}

    return {
      id: created.id,
      encounterId: encounter?.id || null,
      medicalRecordId: created.medicalRecordId,
      systolicBp: created.systolicBp,
      diastolicBp: created.diastolicBp,
      pulseBpm: created.pulseBpm,
      respirationRate: created.respirationRate,
      temperatureC: created.temperatureC,
      oxygenSaturation: created.oxygenSaturation,
      recordedAt: created.recordedAt ? new Date(created.recordedAt).toISOString() : new Date().toISOString(),
    };
  }

  // ─── Clinical Addenda (Priority 2) ────────────────────────────────────────

  async createAddendum(
    userId: string,
    recordId: string,
    dto: { addendumNotes: string; reason?: string },
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<any> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const record = await this.repository.findRecordById(recordId);
    if (!record) {
      throw new NotFoundException(`Medical record '${recordId}' not found`);
    }
    await this.checkPetRecordBoundary(record, userId, upperRoles);


    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isAdmin && !isClinicianOrStaff) {
      throw new ForbiddenException('Only clinicians and authorized staff may append clinical addenda');
    }

    let accessResult: any = null;
    if (!isAdmin && isClinicianOrStaff) {
      if (this.doctorAccessService) {
        accessResult = await this.doctorAccessService.verifyAccess(userId, record.patientProfileId, upperRoles, {
          recordId: record.id,
          familyMemberId: (record as any).familyMemberId ?? null,
          ipAddress,
        });
      } else {
        const hasAccess = await this.repository.verifyDoctorAccessToPatient(userId, record.patientProfileId);
        if (!hasAccess) {
          throw new ForbiddenException('Access denied: You do not have permission to append addenda to this record');
        }
      }
    }

    let authorName: string | null = null;
    if (accessResult?.doctor?.fullName) {
      authorName = accessResult.doctor.fullName;
    } else {
      try {
        const callerProfile: any = await this.repository.findProfileByUserId(userId);
        if (callerProfile) {
          authorName =
            callerProfile.fullName ||
            `${callerProfile.firstName || ''} ${callerProfile.lastName || ''}`.trim() ||
            null;
        }
      } catch {}
    }
    const resolvedAuthorName = authorName || userId;

    const addendum = await this.repository.createAddendum({
      medicalRecordId: record.id,
      authorDoctorId: userId,
      authorName: resolvedAuthorName,
      addendumNotes: dto.addendumNotes,
      reason: dto.reason,
    });

    try {
      await this.repository.createAuditLog({
        medicalRecordId: record.id,
        action: 'ADDENDUM_APPENDED',
        performedBy: userId,
        details: `Clinical addendum appended by ${resolvedAuthorName} (${userId})`,
      });
    } catch {}

    return {
      id: addendum.id,
      medicalRecordId: addendum.medicalRecordId,
      authorDoctorId: addendum.authorDoctorId,
      authorName: addendum.authorName,
      addendumNotes: addendum.addendumNotes,
      reason: addendum.reason || undefined,
      createdAt: addendum.createdAt.toISOString(),
    };
  }

  async getAddenda(userId: string, recordId: string, roles: string[] = []): Promise<any[]> {
    const upperRoles = this.normalizeRoles(roles);
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }

    const record = await this.repository.findRecordById(recordId);
    if (!record) {
      throw new NotFoundException(`Medical record '${recordId}' not found`);
    }
    await this.checkPetRecordBoundary(record, userId, upperRoles);


    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    if (!isAdmin) {
      if (isClinicianOrStaff) {
        if (this.doctorAccessService) {
          await this.doctorAccessService.verifyAccess(userId, record.patientProfileId, upperRoles, {
            recordId: record.id,
            familyMemberId: (record as any).familyMemberId ?? null,
          });
        } else {
          const hasAccess = await this.repository.verifyDoctorAccessToPatient(userId, record.patientProfileId);
          if (!hasAccess) {
            throw new ForbiddenException('Access to medical record addenda denied');
          }
        }
      } else {
        const callerProfile = await this.repository.findProfileByUserId(userId);
        if (!callerProfile || callerProfile.id !== record.patientProfileId) {
          throw new ForbiddenException('Access to medical record addenda denied');
        }
      }
    }

    const list = await this.repository.findAddendaByRecordId(record.id);
    return list.map((a: any) => ({
      id: a.id,
      medicalRecordId: a.medicalRecordId,
      authorDoctorId: a.authorDoctorId,
      authorName: a.authorName,
      addendumNotes: a.addendumNotes,
      reason: a.reason || undefined,
      createdAt: a.createdAt.toISOString(),
    }));
  }

  // ─── Record Share Grants (Priority 9) ─────────────────────────────────────

  private assertNotVeterinarian(upperRoles: string[]): void {
    if (upperRoles.some((r) => ['VETERINARIAN', 'DOCTOR_VET', 'VET'].includes(r))) {
      throw new ForbiddenException(
        'Access denied: Veterinarians are not authorized to access human patient clinical records',
      );
    }
  }

  private async verifyRecordShareAccess(
    userId: string,
    record: { id: string; patientProfileId: string },
    upperRoles: string[],
    ipAddress?: string,
    deniedMessage = 'You do not have permission to share this record',
  ): Promise<void> {
    const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
    if (isAdmin) {
      return;
    }

    const isClinicianOrStaff = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    if (isClinicianOrStaff) {
      if (this.doctorAccessService) {
        await this.doctorAccessService.verifyAccess(userId, record.patientProfileId, upperRoles, {
          recordId: record.id,
          familyMemberId: (record as any).familyMemberId ?? null,
          ipAddress,
        });
      } else {
        const hasAccess = await this.repository.verifyDoctorAccessToPatient(userId, record.patientProfileId);
        if (!hasAccess) {
          throw new ForbiddenException(deniedMessage);
        }
      }
      return;
    }

    const callerProfile = await this.repository.findProfileByUserId(userId);
    if (!callerProfile || callerProfile.id !== record.patientProfileId) {
      throw new ForbiddenException(deniedMessage);
    }
  }

  async createShareGrant(
    userId: string,
    recordId: string,
    dto: { recipientType: string; recipientTarget: string; purpose: string; expiryHours?: number },
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<any> {
    const upperRoles = this.normalizeRoles(roles);
    this.assertNotVeterinarian(upperRoles);

    const record = await this.repository.findRecordById(recordId);
    if (!record) {
      throw new NotFoundException(`Medical record '${recordId}' not found`);
    }
    await this.checkPetRecordBoundary(record, userId, upperRoles);


    await this.verifyRecordShareAccess(
      userId,
      record,
      upperRoles,
      ipAddress,
      'You do not have permission to share this record',
    );

    const hours = Math.min(Math.max(1, dto.expiryHours || 72), 720);
    const expiresAt = new Date(Date.now() + hours * 3600 * 1000);
    const shareToken = `csg_${crypto.randomBytes(24).toString('hex')}`;

    const grant = await this.repository.createShareGrant({
      medicalRecordId: record.id,
      grantedByDoctorId: userId,
      recipientType: dto.recipientType.toUpperCase(),
      recipientTarget: dto.recipientTarget,
      purpose: dto.purpose,
      shareToken,
      expiresAt,
    });

    try {
      await this.repository.createAuditLog({
        medicalRecordId: record.id,
        action: 'RECORD_SHARED',
        performedBy: userId,
        details: `Share grant created for ${grant.recipientType} (${grant.recipientTarget}). Purpose: ${grant.purpose}`,
      });
    } catch {}

    const baseUrl = process.env.PUBLIC_API_URL || process.env.BASE_URL || '';
    return {
      id: grant.id,
      medicalRecordId: grant.medicalRecordId,
      grantedByDoctorId: grant.grantedByDoctorId,
      recipientType: grant.recipientType,
      recipientTarget: grant.recipientTarget,
      purpose: grant.purpose,
      shareToken: grant.shareToken,
      shareUrl: `${baseUrl}/api/v1/shares/${grant.shareToken}`,
      expiresAt: grant.expiresAt.toISOString(),
      isRevoked: grant.isRevoked,
      revokedAt: grant.revokedAt ? grant.revokedAt.toISOString() : undefined,
      accessCount: grant.accessCount,
      createdAt: grant.createdAt.toISOString(),
    };
  }

  async getShareGrants(userId: string, recordId: string, roles: string[] = []): Promise<any[]> {
    const upperRoles = this.normalizeRoles(roles);
    this.assertNotVeterinarian(upperRoles);

    const record = await this.repository.findRecordById(recordId);
    if (!record) {
      throw new NotFoundException(`Medical record '${recordId}' not found`);
    }
    await this.checkPetRecordBoundary(record, userId, upperRoles);


    await this.verifyRecordShareAccess(
      userId,
      record,
      upperRoles,
      undefined,
      'You do not have permission to view share grants for this record',
    );

    const grants = await this.repository.findShareGrantsByRecordId(record.id);
    const baseUrl = process.env.PUBLIC_API_URL || process.env.BASE_URL || '';
    return grants.map((g: any) => ({
      id: g.id,
      medicalRecordId: g.medicalRecordId,
      grantedByDoctorId: g.grantedByDoctorId,
      recipientType: g.recipientType,
      recipientTarget: g.recipientTarget,
      purpose: g.purpose,
      shareToken: g.shareToken,
      shareUrl: `${baseUrl}/api/v1/shares/${g.shareToken}`,
      expiresAt: g.expiresAt.toISOString(),
      isRevoked: g.isRevoked,
      revokedAt: g.revokedAt ? g.revokedAt.toISOString() : undefined,
      accessCount: g.accessCount,
      createdAt: g.createdAt.toISOString(),
    }));
  }

  async revokeShareGrant(
    userId: string,
    recordId: string,
    grantId: string,
    roles: string[] = [],
    ipAddress?: string,
  ): Promise<{ message: string; revokedAt: string }> {
    const upperRoles = this.normalizeRoles(roles);
    this.assertNotVeterinarian(upperRoles);

    const record = await this.repository.findRecordById(recordId);
    if (!record) {
      throw new NotFoundException(`Medical record '${recordId}' not found`);
    }
    await this.checkPetRecordBoundary(record, userId, upperRoles);


    await this.verifyRecordShareAccess(
      userId,
      record,
      upperRoles,
      ipAddress,
      'You do not have permission to revoke share grants for this record',
    );

    const revoked = await this.repository.revokeShareGrant(recordId, grantId);
    if (!revoked) {
      throw new NotFoundException(`Share grant '${grantId}' not found for medical record '${recordId}'`);
    }

    try {
      await this.repository.createAuditLog({
        medicalRecordId: recordId,
        action: 'RECORD_SHARE_REVOKED',
        performedBy: userId,
        details: `Share grant ${grantId} revoked by user ${userId}`,
      });
    } catch {}

    return {
      message: 'Record share grant revoked successfully',
      revokedAt: new Date().toISOString(),
    };
  }

  async accessSharedRecord(shareToken: string): Promise<any> {
    const grant = await this.repository.findShareGrantByToken(shareToken);
    if (!grant) {
      throw new NotFoundException('Invalid or non-existent record share link');
    }
    if (grant.isRevoked) {
      throw new ForbiddenException('This record share link has been revoked by the clinician');
    }
    if (new Date() > new Date(grant.expiresAt)) {
      throw new ForbiddenException('This record share link has expired');
    }

    await this.repository.incrementShareAccessCount(grant.id);

    const rec = grant.medicalRecord;
    return {
      shareMetadata: {
        shareId: grant.id,
        recipientType: grant.recipientType,
        recipientTarget: grant.recipientTarget,
        purpose: grant.purpose,
        expiresAt: grant.expiresAt.toISOString(),
        accessCount: grant.accessCount + 1,
      },
      medicalRecord: {
        id: rec.id,
        title: rec.title,
        chiefComplaint: rec.chiefComplaint,
        clinicalNotes: rec.clinicalNotes,
        treatmentPlan: rec.treatmentPlan,
        followUpInstructions: rec.followUpInstructions,
        status: rec.status,
        createdAt: rec.createdAt.toISOString(),
        encounters: rec.encounters || [],
        diagnoses: rec.diagnoses || [],
        vitalSigns: rec.vitalSigns || [],
        procedures: rec.procedures || [],
        attachments: (rec.attachments || []).map((att: any) => ({
          id: att.id,
          fileName: att.fileName,
          originalName: att.originalName,
          fileSize: att.fileSize,
          mimeType: att.mimeType,
          category: att.category,
        })),
        addenda: (rec.addenda || []).map((add: any) => ({
          id: add.id,
          authorName: add.authorName,
          addendumNotes: add.addendumNotes,
          reason: add.reason,
          createdAt: add.createdAt.toISOString(),
        })),
      },
    };
  }
}
