import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
  InternalServerErrorException,
  ServiceUnavailableException,
  Inject,
  Optional,
} from '@nestjs/common';
import * as fs from 'fs';
import * as path from 'path';
import * as crypto from 'crypto';
import { validateDocumentBuffer, validateSafeUrl } from '@common/utils/file-security.util';
import { IInsuranceRepository } from '../../domain/repositories/insurance.repository.interface';
import { OnboardInsuranceDto, OnboardInsuranceResponseDto } from '../../presentation/dto/onboard-insurance.dto';
import { InsuranceOcrScanDto, InsuranceOcrScanResponseDto } from '../../presentation/dto/insurance-ocr-scan.dto';
import { InsuranceOcrConfirmDto, InsuranceOcrConfirmResponseDto } from '../../presentation/dto/insurance-ocr-confirm.dto';
import {
  CreateProviderDto, CreatePlanDto, CreateFullPolicyDto, UpdateInsurancePolicyDto, PolicyActionDto, CreateClaimDraftDto,
} from '../../presentation/dto/create-provider.dto';
import {
  InsuranceProviderResponseDto, InsurancePlanResponseDto, InsurancePolicyResponseDto,
  InsuranceClaimDraftResponseDto, InsuranceStatsResponseDto,
} from '../../presentation/dto/insurance-response.dto';
import { QrService } from '@modules/qr/application/use-cases/qr.service';
import { QrEntityType } from '@modules/qr/presentation/dto/generate-qr.dto';
import { B2StorageService } from '@modules/storage/infrastructure/b2-storage.service';
import { Logger } from 'nestjs-pino';
import { OcrWorkerClient, OcrWorkerResponse } from '@modules/ocr/infrastructure/clients/ocr-worker.client';
import { GeminiOcrClient } from '@modules/ocr/infrastructure/clients/gemini-ocr.client';
import { DocumentFieldExtractor } from '@modules/ocr/domain/services/document-field-extractor';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';

@Injectable()
export class InsuranceService {
  constructor(
    @Inject('IInsuranceRepository')
    private readonly repository: IInsuranceRepository,
    private readonly qrService: QrService,
    private readonly logger: Logger,
    @Optional()
    private readonly b2StorageService?: B2StorageService,
    @Optional()
    private readonly ocrWorkerClient?: OcrWorkerClient,
    @Optional()
    private readonly doctorAccessService?: DoctorPatientAccessService,
    @Optional()
    private readonly geminiOcrClient?: GeminiOcrClient,
  ) {}

  private async resolveProfile(userId: string, patientId?: string): Promise<string> {
    const targetId = patientId || userId;
    const profile = await this.repository.findProfileByUserId(targetId);
    if (profile) return profile.id;

    if ((this.repository as any).db?.patientProfile) {
      const direct = await (this.repository as any).db.patientProfile.findUnique({
        where: { id: targetId },
      });
      if (direct) return direct.id;
    }

    throw new NotFoundException('Patient profile not found. Complete demographics onboarding first.');
  }

  private extractRoleFlags(roles: string[] = []): { isAdminOrStaff: boolean; isDoctor: boolean } {
    const upper = (roles || []).map((r) => String(r).toUpperCase());
    return {
      isAdminOrStaff: upper.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'STAFF'].includes(r)),
      isDoctor: upper.some((r) => ['DOCTOR', 'PRACTITIONER', 'VETERINARIAN', 'DOCTOR_VET'].includes(r)),
    };
  }

  private async verifyDoctorPatientInsuranceAccess(
    callerId: string,
    patientProfileId: string,
    roles: string[],
  ): Promise<void> {
    if (!this.doctorAccessService) {
      throw new ForbiddenException('Access denied: Doctor-patient relationship cannot be verified');
    }
    await this.doctorAccessService.verifyClinicalRelationship(callerId, patientProfileId, roles);
  }

  private async resolveProfileOptional(targetId: string): Promise<string | null> {
    const byUser = await this.repository.findProfileByUserId(targetId);
    if (byUser) return byUser.id;

    if ((this.repository as any).db?.patientProfile?.findFirst) {
      const profile = await (this.repository as any).db.patientProfile.findFirst({
        where: { OR: [{ id: targetId }, { userId: targetId }] },
        select: { id: true },
      });
      if (profile) return profile.id;
    } else if ((this.repository as any).db?.patientProfile?.findUnique) {
      const direct = await (this.repository as any).db.patientProfile.findUnique({
        where: { id: targetId },
        select: { id: true },
      });
      if (direct) return direct.id;
    }

    return null;
  }

  private async resolveAndValidateAttachments(
    targetProfileId: string,
    dto: Record<string, any>,
  ): Promise<Record<string, any>> {
    const resolved: Record<string, any> = { ...dto };

    const lookupAttachment = async (id: string) => {
      if (typeof this.repository.findAttachmentById === 'function') {
        return this.repository.findAttachmentById(id);
      }
      if ((this.repository as any).db?.medicalAttachment?.findFirst) {
        return (this.repository as any).db.medicalAttachment.findFirst({
          where: { id, isDeleted: false },
          select: {
            id: true,
            patientProfileId: true,
            storageUrl: true,
            originalName: true,
            fileName: true,
            mimeType: true,
          },
        });
      }
      return undefined;
    };

    if (typeof resolved.attachmentId === 'string' && resolved.attachmentId.trim().length > 0) {
      const att = await lookupAttachment(resolved.attachmentId);
      if (att !== undefined) {
        if (!att) {
          throw new NotFoundException('Attachment not found');
        }
        if (att.patientProfileId !== targetProfileId) {
          throw new ForbiddenException('Access denied: attachment belongs to another patient');
        }
        resolved.documentUrl ??= att.storageUrl;
        resolved.documentName ??= att.originalName || att.fileName;
        resolved.documentMimeType ??= att.mimeType;
      }
    }

    if (typeof resolved.backAttachmentId === 'string' && resolved.backAttachmentId.trim().length > 0) {
      const backAtt = await lookupAttachment(resolved.backAttachmentId);
      if (backAtt !== undefined) {
        if (!backAtt) {
          throw new NotFoundException('Back attachment not found');
        }
        if (backAtt.patientProfileId !== targetProfileId) {
          throw new ForbiddenException('Access denied: back attachment belongs to another patient');
        }
        resolved.backDocumentUrl ??= backAtt.storageUrl;
        resolved.backDocumentName ??= backAtt.originalName || backAtt.fileName;
        resolved.backDocumentMimeType ??= backAtt.mimeType;
      }
    }

    const attachmentIdsForOcr = [resolved.attachmentId, resolved.backAttachmentId]
      .filter((v): v is string => typeof v === 'string' && v.trim().length > 0);
    if ((this.repository as any).db?.oCRJob?.findFirst) {
      let latestJob: any = null;
      if (attachmentIdsForOcr.length > 0) {
        latestJob = await (this.repository as any).db.oCRJob.findFirst({
          where: {
            medicalAttachmentId: { in: attachmentIdsForOcr },
            isDeleted: false,
          },
          orderBy: { createdAt: 'desc' },
          include: {
            verifications: {
              orderBy: { completedAt: 'desc' },
              take: 1,
            },
          },
        });
      }
      if (!latestJob && targetProfileId) {
        const candidateAttIds: string[] = [];
        if (resolved.documentName && (this.repository as any).db?.medicalAttachment?.findMany) {
          const matchingAtts = await (this.repository as any).db.medicalAttachment.findMany({
            where: {
              patientProfileId: targetProfileId,
              originalName: resolved.documentName,
              isDeleted: false,
            },
            select: { id: true },
          });
          for (const m of matchingAtts || []) {
            if (m?.id) candidateAttIds.push(m.id);
          }
        }
        if (candidateAttIds.length > 0) {
          latestJob = await (this.repository as any).db.oCRJob.findFirst({
            where: {
              medicalAttachmentId: { in: candidateAttIds },
              documentType: 'INSURANCE_DOCUMENT',
              isDeleted: false,
            },
            orderBy: { createdAt: 'desc' },
            include: {
              verifications: {
                orderBy: { completedAt: 'desc' },
                take: 1,
              },
            },
          });
        }
        if (!latestJob && resolved.policyNumber) {
          const profileAtts = (this.repository as any).db?.medicalAttachment?.findMany
            ? await (this.repository as any).db.medicalAttachment.findMany({
                where: { patientProfileId: targetProfileId, isDeleted: false },
                select: { id: true },
              })
            : [];
          const profileAttIds = (profileAtts || []).map((a: any) => a.id).filter(Boolean);
          if (profileAttIds.length > 0) {
            latestJob = await (this.repository as any).db.oCRJob.findFirst({
              where: {
                medicalAttachmentId: { in: profileAttIds },
                documentType: 'INSURANCE_DOCUMENT',
                isDeleted: false,
                extractedFields: {
                  some: {
                    fieldName: 'policyNumber',
                    fieldValue: { equals: String(resolved.policyNumber).trim(), mode: 'insensitive' },
                  },
                },
              },
              orderBy: { createdAt: 'desc' },
              include: {
                verifications: {
                  orderBy: { completedAt: 'desc' },
                  take: 1,
                },
              },
            });
          }
        }
      }
      if (latestJob) {
        resolved.ocrJobId = latestJob.id;
        const latestReview = String(latestJob.verifications?.[0]?.reviewStatus || '').toUpperCase();
        const jobStatus = String(latestJob.status || '').toUpperCase();
        resolved.ocrReviewStatus = latestReview || jobStatus;
        if (latestReview === 'REJECTED' || jobStatus === 'FAILED') {
          resolved.ocrStatus = 'REJECTED';
        } else if (jobStatus === 'COMPLETED' || latestReview === 'APPROVED' || latestReview === 'CORRECTED') {
          resolved.ocrStatus = 'APPROVED';
        } else if (jobStatus === 'REVIEW_REQUIRED' && latestReview === 'NEEDS_CORRECTION') {
          resolved.ocrStatus = 'NEEDS_CORRECTION';
        } else if (jobStatus === 'REVIEW_REQUIRED') {
          resolved.ocrStatus = 'AWAITING_REVIEW';
        } else if (jobStatus === 'QUEUED' || jobStatus === 'PREPROCESSING' || jobStatus === 'OCR_RUNNING' || jobStatus === 'EXTRACTING') {
          resolved.ocrStatus = 'PROCESSING';
        } else {
          resolved.ocrStatus = jobStatus || 'PENDING';
        }
      }
    }

    return resolved;
  }

  private mapPolicy(p: any): InsurancePolicyResponseDto {
    return {
      id: p.id,
      patientProfileId: p.patientProfileId,
      providerId: p.providerId || undefined,
      planId: p.planId || undefined,
      providerName: p.providerName,
      policyNumber: p.policyNumber,
      memberName: p.memberName || undefined,
      groupNumber: p.groupNumber || undefined,
      insuranceType: p.insuranceType || undefined,
      isPrimary: p.isPrimary ?? undefined,
      attachmentId: p.attachmentId || undefined,
      documentUrl: p.documentUrl || undefined,
      documentName: p.documentName || undefined,
      documentMimeType: p.documentMimeType || undefined,
      backAttachmentId: p.backAttachmentId || undefined,
      backDocumentUrl: p.backDocumentUrl || undefined,
      backDocumentName: p.backDocumentName || undefined,
      backDocumentMimeType: p.backDocumentMimeType || undefined,
      status: p.status,
      coverageDetails: p.coverageDetails || undefined,
      startDate: p.startDate ? new Date(p.startDate).toISOString().split('T')[0] : undefined,
      expiryDate: p.expiryDate ? new Date(p.expiryDate).toISOString().split('T')[0] : undefined,
      verificationStatus: p.verificationStatus,
      verifiedBy: p.verifiedBy || undefined,
      verifiedAt: p.verifiedAt?.toISOString() || undefined,
      ocrJobId: p.ocrJobId || undefined,
      ocrStatus: p.ocrStatus || undefined,
      ocrReviewStatus: p.ocrReviewStatus || undefined,
      copayAmount: p.copayAmount ?? undefined,
      deductibleAmount: p.deductibleAmount ?? undefined,
      maxLimit: p.maxLimit ?? undefined,
      preAuthRequired: p.preAuthRequired ?? false,
      secondaryProvider: p.secondaryProvider || undefined,
      secondaryPolicyNumber: p.secondaryPolicyNumber || undefined,
      secondaryCoverage: p.secondaryCoverage || undefined,
      isDeleted: p.isDeleted,
      beneficiaries: p.beneficiaries?.map((b: any) => ({
        id: b.id,
        policyId: b.policyId,
        fullName: b.fullName,
        relationship: b.relationship,
        dateOfBirth: b.dateOfBirth ? new Date(b.dateOfBirth).toISOString().split('T')[0] : undefined,
        isPrimary: b.isPrimary,
        createdAt: b.createdAt.toISOString(),
      })) || [],
      createdAt: p.createdAt.toISOString(),
      updatedAt: p.updatedAt.toISOString(),
    };
  }

  private mapClaim(c: any): InsuranceClaimDraftResponseDto {
    return {
      id: c.id,
      policyId: c.policyId,
      patientProfileId: c.patientProfileId,
      claimNumber: c.claimNumber,
      status: c.status,
      totalAmount: c.totalAmount,
      diagnosisCodes: c.diagnosisCodes || [],
      treatmentDate: c.treatmentDate ? new Date(c.treatmentDate).toISOString().split('T')[0] : undefined,
      notes: c.notes || undefined,
      attachedRecordIds: c.attachedRecordIds || [],
      attachedReportIds: c.attachedReportIds || [],
      createdAt: c.createdAt.toISOString(),
    };
  }

  // ─── Patient Onboarding Hook (Step 4 Backward Compatibility) ─────────────

  async onboardInsurance(userId: string, dto: OnboardInsuranceDto): Promise<OnboardInsuranceResponseDto> {
    const profileId = await this.resolveProfile(userId);
    let policy = await this.repository.findPolicyByProfileId(profileId);

    if (!policy) {
      policy = await this.repository.createPolicy(profileId, dto.providerName, dto.policyNumber, dto.coverageDetails, dto.memberName);
      this.logger.log({ msg: 'New insurance policy created during onboarding', policyId: policy.id });
    } else {
      policy = await this.repository.updatePolicy(policy.id, dto.providerName, dto.policyNumber, dto.coverageDetails, dto.memberName);
      this.logger.log({ msg: 'Insurance policy updated during onboarding', policyId: policy.id });
    }

    return {
      policyId: policy.id,
      message: 'Insurance onboarding completed successfully',
      nextStep: 5,
    };
  }

  // ─── Provider & Plan Management ──────────────────────────────────────────

  async createProvider(dto: CreateProviderDto): Promise<InsuranceProviderResponseDto> {
    const provider = await this.repository.createProvider(dto);
    return {
      id: provider.id,
      name: provider.name,
      code: provider.code,
      contactEmail: provider.contactEmail || undefined,
      contactPhone: provider.contactPhone || undefined,
      address: provider.address || undefined,
      networkType: provider.networkType,
      isActive: provider.isActive,
      createdAt: provider.createdAt.toISOString(),
    };
  }

  async getProviders(): Promise<InsuranceProviderResponseDto[]> {
    const providers = await this.repository.findProviders();
    return providers.map((p) => ({
      id: p.id,
      name: p.name,
      code: p.code,
      contactEmail: p.contactEmail || undefined,
      contactPhone: p.contactPhone || undefined,
      address: p.address || undefined,
      networkType: p.networkType,
      isActive: p.isActive,
      createdAt: p.createdAt.toISOString(),
    }));
  }

  async createPlan(dto: CreatePlanDto): Promise<InsurancePlanResponseDto> {
    if (!dto.providerId || typeof dto.providerId !== 'string') {
      throw new BadRequestException('providerId is required');
    }
    const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(dto.providerId);
    if (!isUuid) {
      throw new BadRequestException('Invalid provider ID format. Must be a valid UUID');
    }

    const provider = await this.repository.findProviderById(dto.providerId);
    if (!provider) {
      throw new NotFoundException(`Insurance provider with ID '${dto.providerId}' not found`);
    }

    const plan = await this.repository.createPlan(dto);
    return {
      id: plan.id,
      providerId: plan.providerId,
      name: plan.name,
      planCode: plan.planCode,
      planType: plan.planType,
      deductibleAmount: plan.deductibleAmount,
      copayAmount: plan.copayAmount,
      maxCoverageLimit: plan.maxCoverageLimit,
      preAuthRequired: plan.preAuthRequired,
      waitingPeriodDays: plan.waitingPeriodDays,
      createdAt: plan.createdAt.toISOString(),
    };
  }

  async getPlans(providerId?: string): Promise<InsurancePlanResponseDto[]> {
    const plans = await this.repository.findPlans(providerId);
    return plans.map((p) => ({
      id: p.id,
      providerId: p.providerId,
      name: p.name,
      planCode: p.planCode,
      planType: p.planType,
      deductibleAmount: p.deductibleAmount,
      copayAmount: p.copayAmount,
      maxCoverageLimit: p.maxCoverageLimit,
      preAuthRequired: p.preAuthRequired,
      waitingPeriodDays: p.waitingPeriodDays,
      createdAt: p.createdAt.toISOString(),
    }));
  }

  // ─── Policy Lifecycle ─────────────────────────────────────────────────────

  async createFullPolicy(userId: string, dto: CreateFullPolicyDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const resolvedDto = await this.resolveAndValidateAttachments(profileId, dto);

    const policy = await this.repository.createFullPolicy({
      ...resolvedDto,
      patientProfileId: profileId,
      createdById: userId,
    });

    // Request QR token generation from Enterprise QR Subsystem
    try {
      const qr = await this.qrService.generateQr(userId, {
        entityId: policy.id,
        entityType: QrEntityType.INSURANCE,
      });
      (policy as any).qrToken = qr.token;
    } catch (err) {
      this.logger.warn({ msg: 'QR generation skipped for insurance policy', err });
    }

    await this.repository.createAuditLog({
      policyId: policy.id,
      action: 'CREATED',
      performedBy: userId,
      details: `Issued policy ${policy.policyNumber} with ${policy.providerName}`,
    });

    return this.mapPolicy(policy);
  }

  async getPolicies(userId: string): Promise<InsurancePolicyResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const policies = await this.repository.findPoliciesByProfile(profileId);
    const enriched = await Promise.all(
      policies.map((p) => this.resolveAndValidateAttachments(profileId, p)),
    );
    return enriched.map((p: any) => this.mapPolicy(p));
  }

  async getPolicyById(userId: string, policyId: string): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const enriched = await this.resolveAndValidateAttachments(profileId, policy);
    return this.mapPolicy(enriched);
  }

  async updatePolicyDetails(userId: string, policyId: string, dto: UpdateInsurancePolicyDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (policy.status === 'ARCHIVED') {
      throw new BadRequestException('Archived policies cannot be updated. Restore it first.');
    }

    const resolvedDto = await this.resolveAndValidateAttachments(profileId, dto);
    const updated = await this.repository.updatePolicyDetails(policyId, resolvedDto);

    await this.repository.createAuditLog({
      policyId,
      action: 'UPDATED',
      performedBy: userId,
      details: 'Updated insurance policy parameters',
    });

    return this.mapPolicy(updated);
  }

  async deletePolicy(userId: string, policyId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    await this.repository.softDeletePolicy(policyId);
    await this.repository.createAuditLog({
      policyId,
      action: 'DELETED',
      performedBy: userId,
      details: 'Soft-deleted insurance policy',
    });

    return { message: 'Insurance policy deleted successfully' };
  }

  async activatePolicy(userId: string, policyId: string, dto: PolicyActionDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const prevStatus = policy.status;
    const updated = await this.repository.updatePolicyDetails(policyId, { status: 'ACTIVE' });

    await this.repository.createHistory(policyId, {
      action: 'ACTIVATED',
      previousStatus: prevStatus,
      newStatus: 'ACTIVE',
      reason: dto.reason || 'Policy activated',
      performedBy: userId,
    });

    return this.mapPolicy(updated);
  }

  async renewPolicy(userId: string, policyId: string, dto: PolicyActionDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const newExpiry = new Date(Date.now() + 365 * 24 * 60 * 60 * 1000); // 1 year extension
    const prevStatus = policy.status;
    const updated = await this.repository.updatePolicyDetails(policyId, {
      status: 'ACTIVE',
      expiryDate: newExpiry,
    });

    await this.repository.createHistory(policyId, {
      action: 'RENEWED',
      previousStatus: prevStatus,
      newStatus: 'ACTIVE',
      reason: dto.reason || 'Policy renewed for 1 year',
      performedBy: userId,
    });

    return this.mapPolicy(updated);
  }

  async suspendPolicy(userId: string, policyId: string, dto: PolicyActionDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const prevStatus = policy.status;
    const updated = await this.repository.updatePolicyDetails(policyId, { status: 'SUSPENDED' });

    await this.repository.createHistory(policyId, {
      action: 'SUSPENDED',
      previousStatus: prevStatus,
      newStatus: 'SUSPENDED',
      reason: dto.reason || 'Policy suspended',
      performedBy: userId,
    });

    return this.mapPolicy(updated);
  }

  async cancelPolicy(userId: string, policyId: string, dto: PolicyActionDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const prevStatus = policy.status;
    const updated = await this.repository.updatePolicyDetails(policyId, { status: 'CANCELLED' });

    await this.repository.createHistory(policyId, {
      action: 'CANCELLED',
      previousStatus: prevStatus,
      newStatus: 'CANCELLED',
      reason: dto.reason || 'Policy cancelled',
      performedBy: userId,
    });

    return this.mapPolicy(updated);
  }

  async archivePolicy(userId: string, policyId: string, dto: PolicyActionDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const prevStatus = policy.status;
    const updated = await this.repository.updatePolicyDetails(policyId, { status: 'ARCHIVED' });

    await this.repository.createHistory(policyId, {
      action: 'ARCHIVED',
      previousStatus: prevStatus,
      newStatus: 'ARCHIVED',
      reason: dto.reason || 'Policy archived',
      performedBy: userId,
    });

    return this.mapPolicy(updated);
  }

  async restorePolicy(userId: string, policyId: string, dto: PolicyActionDto): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId, true);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const prevStatus = policy.status;
    const updated = await this.repository.updatePolicyDetails(policyId, {
      status: 'ACTIVE',
      isDeleted: false,
      deletedAt: null,
    });

    await this.repository.createHistory(policyId, {
      action: 'RESTORED',
      previousStatus: prevStatus,
      newStatus: 'ACTIVE',
      reason: dto.reason || 'Policy restored',
      performedBy: userId,
    });

    return this.mapPolicy(updated);
  }

  async verifyPolicy(userId: string, policyId: string): Promise<InsurancePolicyResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const updated = await this.repository.updatePolicyDetails(policyId, {
      verificationStatus: 'VERIFIED',
      verifiedBy: userId,
      verifiedAt: new Date(),
    });

    await this.repository.createAuditLog({
      policyId,
      action: 'VERIFIED',
      performedBy: userId,
      details: 'Policy coverage verified',
    });

    return this.mapPolicy(updated);
  }

  // ─── Claim Draft Preparation ─────────────────────────────────────────────

  async createClaimDraft(userId: string, dto: CreateClaimDraftDto): Promise<InsuranceClaimDraftResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const policy = await this.repository.findPolicyById(dto.policyId);

    if (!policy) throw new NotFoundException('Insurance policy not found');
    if (policy.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const claim = await this.repository.createClaimDraft({
      ...dto,
      patientProfileId: profileId,
      createdById: userId,
    });

    await this.repository.createAuditLog({
      policyId: policy.id,
      action: 'CLAIM_DRAFT_CREATED',
      performedBy: userId,
      details: `Created claim draft ${claim.claimNumber} for amount $${dto.totalAmount}`,
    });

    return this.mapClaim(claim);
  }

  async getClaimDrafts(userId: string): Promise<InsuranceClaimDraftResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const claims = await this.repository.findClaimDraftsByProfile(profileId);
    return claims.map((c) => this.mapClaim(c));
  }

  // ─── Search & Statistics ──────────────────────────────────────────────────

  async searchPolicies(query: string): Promise<InsurancePolicyResponseDto[]> {
    if (!query || query.trim().length === 0) return [];
    const policies = await this.repository.searchPolicies(query.trim());
    return policies.map((p) => this.mapPolicy(p));
  }

  async getStatistics(): Promise<InsuranceStatsResponseDto> {
    return this.repository.getStatistics();
  }

  // ─── OCR Scanning Operations (Step 4 OCR Hook) ──────────────────────────

  async scanInsuranceCard(
    userId: string,
    roles: string[] = [],
    dto?: InsuranceOcrScanDto,
    file?: any,
  ): Promise<InsuranceOcrScanResponseDto> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);

    // Patient authorization guard: a patient can NEVER scan for another patient
    let targetPatientId = userId;
    if (dto?.patientId) {
      if (isAdminOrStaff) {
        targetPatientId = dto.patientId;
      } else if (isDoctor) {
        await this.verifyDoctorPatientInsuranceAccess(userId, dto.patientId, roles);
        targetPatientId = dto.patientId;
      } else {
        const callerProfileId = await this.resolveProfile(userId);
        if (dto.patientId !== callerProfileId && dto.patientId !== userId) {
          throw new ForbiddenException('Patients cannot scan insurance cards for other patients');
        }
        targetPatientId = callerProfileId;
      }
    } else if (isDoctor && !isAdminOrStaff) {
      throw new ForbiddenException('Doctors must specify an authorized patientId when scanning an insurance card');
    }

    const profileId = await this.resolveProfile(targetPatientId);

    let finalImageUrl = dto?.imageUrl;
    let targetPath: string | undefined;
    let safeFilename: string | undefined;

    if (file) {
      if (file.size > 10 * 1024 * 1024) {
        throw new BadRequestException('Insurance card image size exceeds maximum limit of 10MB');
      }

      // Magic bytes verification on document buffer (validates PDF, JPEG, PNG, WEBP)
      const detectedExt = validateDocumentBuffer(file.buffer);

      const uniqueSuffix = `${Date.now()}-${crypto.randomBytes(4).toString('hex')}`;
      safeFilename = `card-${profileId}-${uniqueSuffix}.${detectedExt}`;

      const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'cards');
      if (!fs.existsSync(uploadDir)) {
        fs.mkdirSync(uploadDir, { recursive: true });
      }
      targetPath = path.join(uploadDir, safeFilename);
      fs.writeFileSync(targetPath, file.buffer);

      if (this.b2StorageService?.isConfigured()) {
        try {
          await this.b2StorageService.uploadFile({
            key: `cards/${safeFilename}`,
            buffer: file.buffer,
            contentType: file.mimetype || 'image/jpeg',
            metadata: { patientProfileId: profileId },
          });
        } catch (b2Err: any) {
          if (targetPath && fs.existsSync(targetPath)) {
            try { fs.unlinkSync(targetPath); } catch {}
          }
          throw new InternalServerErrorException(`Failed to upload insurance card to object storage: ${b2Err.message}`);
        }
      }

      finalImageUrl = `/api/v1/insurance/ocr/file/${safeFilename}`;
    } else if (dto?.imageUrl && typeof dto.imageUrl === 'string') {
      // Enterprise SSRF validation against loopback, private networks, cloud metadata, and ports
      validateSafeUrl(dto.imageUrl, 'imageUrl');
      finalImageUrl = dto.imageUrl;
    } else {
      throw new BadRequestException('Insurance card image file or valid imageUrl must be provided for OCR scan');
    }

    let extractedData: {
      providerName: string;
      policyNumber: string;
      coverageDetails: string;
      memberName?: string;
      insuranceType?: string;
      validUpTo?: string;
      groupNumber?: string;
      planName?: string;
      effectiveDate?: string;
    };
    let confidence: number;
    let isSimulated = false;
    let engine = 'PP-OCRv4-Mobile-CPU';
    let disclaimer: string | undefined;

    if (this.geminiOcrClient && this.geminiOcrClient.isConfigured()) {
      try {
        let imageBuffer: Buffer;
        let mimeType = file?.mimetype || 'image/jpeg';

        if (file?.buffer) {
          imageBuffer = file.buffer;
        } else if (targetPath && fs.existsSync(targetPath)) {
          imageBuffer = fs.readFileSync(targetPath);
        } else if (dto?.imageUrl) {
          try {
            const resp = await fetch(dto.imageUrl);
            if (!resp.ok) {
              throw new BadRequestException(`Could not download image from remote URL: status ${resp.status}`);
            }
            const arr = await resp.arrayBuffer();
            imageBuffer = Buffer.from(arr);
            mimeType = resp.headers.get('content-type') || 'image/jpeg';
          } catch (fetchErr: any) {
            if (fetchErr instanceof BadRequestException) throw fetchErr;
            throw new BadRequestException(`Failed to retrieve image from provided imageUrl: ${fetchErr.message}`);
          }
        } else {
          throw new BadRequestException('No source document file available for OCR processing');
        }

        const geminiResult = await this.geminiOcrClient.extractInsuranceCard(imageBuffer, mimeType);
        extractedData = {
          providerName: geminiResult.providerName || '',
          policyNumber: geminiResult.policyNumber || '',
          coverageDetails: geminiResult.copayDetails || '',
          ...(geminiResult.memberName ? { memberName: geminiResult.memberName } : {}),
          ...(geminiResult.insuranceType ? { insuranceType: geminiResult.insuranceType } : {}),
          ...(geminiResult.validUpTo ? { validUpTo: geminiResult.validUpTo } : {}),
          ...(geminiResult.groupNumber ? { groupNumber: geminiResult.groupNumber } : {}),
          ...(geminiResult.planName ? { planName: geminiResult.planName } : {}),
          ...(geminiResult.effectiveDate ? { effectiveDate: geminiResult.effectiveDate } : {}),
        };
        confidence = geminiResult.confidence ?? 0;
        isSimulated = false;
        engine = `Google-Gemini-AI (${this.geminiOcrClient.getModelName()})`;
        disclaimer = undefined;
      } catch (geminiErr: any) {
        if (targetPath && fs.existsSync(targetPath)) {
          try { fs.unlinkSync(targetPath); } catch {}
        }
        if (this.b2StorageService?.isConfigured() && safeFilename) {
          await this.b2StorageService.deleteFile(`cards/${safeFilename}`).catch(() => {});
        }
        throw geminiErr;
      }
    } else if (this.ocrWorkerClient) {
      let workerResult: OcrWorkerResponse;
      try {
        if (typeof this.ocrWorkerClient.isReady === 'function') {
          const ready = await this.ocrWorkerClient.isReady();
          if (!ready) {
            throw new ServiceUnavailableException('OCR worker service is unavailable. Cannot process insurance card.');
          }
        }

        if (file) {
          workerResult = await this.ocrWorkerClient.processBuffer(file.buffer, safeFilename || file.originalname, 'INSURANCE_CARD');
        } else if (targetPath && fs.existsSync(targetPath)) {
          workerResult = await this.ocrWorkerClient.processFile(targetPath, 'INSURANCE_CARD');
        } else if (dto?.imageUrl) {
          try {
            const resp = await fetch(dto.imageUrl);
            if (resp.ok) {
              const arr = await resp.arrayBuffer();
              const buf = Buffer.from(arr);
              workerResult = await this.ocrWorkerClient.processBuffer(buf, path.basename(dto.imageUrl.split('?')[0]) || 'card.jpg', 'INSURANCE_CARD');
            } else {
              throw new BadRequestException(`Could not download image from remote URL: status ${resp.status}`);
            }
          } catch (fetchErr: any) {
            if (fetchErr instanceof BadRequestException) throw fetchErr;
            throw new BadRequestException(`Failed to retrieve image from provided imageUrl: ${fetchErr.message}`);
          }
        } else {
          throw new BadRequestException('No source document file available for OCR processing');
        }

        if (!workerResult.success) {
          throw new ServiceUnavailableException(workerResult.error || 'OCR processing failed on worker');
        }
      } catch (ocrErr: any) {
        if (targetPath && fs.existsSync(targetPath)) {
          try { fs.unlinkSync(targetPath); } catch {}
        }
        if (this.b2StorageService?.isConfigured() && safeFilename) {
          await this.b2StorageService.deleteFile(`cards/${safeFilename}`).catch(() => {});
        }
        if (
          ocrErr instanceof InternalServerErrorException &&
          typeof ocrErr.message === 'string' &&
          ocrErr.message.includes('OCR worker authentication secret is not configured')
        ) {
          throw new ServiceUnavailableException('OCR worker service is unavailable. Cannot process insurance card.');
        }
        throw ocrErr;
      }

      const fields = DocumentFieldExtractor.extractFields(workerResult, 'INSURANCE_CARD');
      const providerField = fields.find((f) => f.name === 'provider_name');
      const policyField = fields.find((f) => f.name === 'policy_number');
      const copayField = fields.find((f) => f.name === 'copay_details');

      extractedData = {
        providerName: providerField?.value || '',
        policyNumber: policyField?.value || '',
        coverageDetails: copayField?.value || '',
      };
      confidence = workerResult.overallConfidence;
      isSimulated = false;
      engine = workerResult.engine || 'PP-OCRv4-Mobile-CPU';
      disclaimer = undefined;
    } else {
      if (targetPath && fs.existsSync(targetPath)) {
        try { fs.unlinkSync(targetPath); } catch {}
      }
      throw new ServiceUnavailableException('OCR worker client service is unavailable. Cannot process insurance card.');
    }

    let record: any;
    try {
      record = await this.repository.saveOcrRecord(
        profileId,
        finalImageUrl,
        JSON.stringify(extractedData),
      );
    } catch (dbErr: any) {
      // Cleanup newly written card file if DB save fails
      if (targetPath && fs.existsSync(targetPath)) {
        try {
          fs.unlinkSync(targetPath);
        } catch (cleanupErr: any) {
          this.logger.warn(`Failed to cleanup card file ${safeFilename} after database failure: ${cleanupErr.message}`);
        }
      }
      if (this.b2StorageService?.isConfigured() && safeFilename) {
        await this.b2StorageService.deleteFile(`cards/${safeFilename}`).catch(() => {});
      }
      throw dbErr;
    }

    return {
      ocrId: record.id,
      extractedData,
      confidence,
      isSimulated,
      engine,
      disclaimer,
    };
  }

  async serveCardFile(
    filename: string,
    callerUserId?: string,
    roles: string[] = [],
    res?: any,
  ): Promise<void> {
    if (!filename || !/^card-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp|pdf)$/i.test(filename)) {
      throw new BadRequestException('Invalid filename format or disallowed extension');
    }

    // Authorization: only the owner patient, authorized doctor, or clinical/administrative staff can view card documents
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);
    if (!isAdminOrStaff) {
      if (!callerUserId) {
        throw new ForbiddenException('You do not have access to view this card document');
      }
      if (isDoctor) {
        const uuidMatch = filename.match(
          /^card-([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})-/i,
        );
        const genericMatch = filename.match(/^card-(.+?)-\d{10,}-[0-9a-f]+\./i);
        const targetProfileId = uuidMatch?.[1] || genericMatch?.[1];
        if (!targetProfileId) {
          throw new ForbiddenException('You do not have access to view this card document');
        }
        await this.verifyDoctorPatientInsuranceAccess(callerUserId, targetProfileId, roles);
      } else {
        const profileId = await this.resolveProfile(callerUserId);
        if (!filename.startsWith(`card-${profileId}-`)) {
          throw new ForbiddenException('You do not have access to view this card document');
        }
      }
    }

    const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'cards');
    const filePath = path.join(uploadDir, filename);

    const ext = path.extname(filename).toLowerCase();
    const mimeMap: Record<string, string> = {
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.webp': 'image/webp',
      '.pdf': 'application/pdf',
    };

    if (!fs.existsSync(filePath)) {
      if (this.b2StorageService?.isConfigured()) {
        try {
          const { stream, contentType } = await this.b2StorageService.getObjectStream(`cards/${filename}`);
          if (res) {
            res.setHeader('Cache-Control', 'private, no-store, max-age=0, must-revalidate');
            res.setHeader('Pragma', 'no-cache');
            res.setHeader('Expires', '0');
            res.setHeader('Content-Type', contentType || mimeMap[ext] || 'application/octet-stream');
            res.setHeader('X-Content-Type-Options', 'nosniff');
            res.setHeader('Content-Disposition', `inline; filename="${filename}"`);
            return stream.pipe(res);
          }
        } catch {
          throw new NotFoundException('Card file not found');
        }
      }
      throw new NotFoundException('Card file not found');
    }

    if (res) {
      res.setHeader('Cache-Control', 'private, no-store, max-age=0, must-revalidate');
      res.setHeader('Pragma', 'no-cache');
      res.setHeader('Expires', '0');
      res.setHeader('Content-Type', mimeMap[ext] || 'application/octet-stream');
      res.setHeader('X-Content-Type-Options', 'nosniff');
      res.setHeader('Content-Disposition', `inline; filename="${filename}"`);
      fs.createReadStream(filePath).pipe(res);
    }
  }

  async confirmOcrScan(
    userId: string,
    roles: string[] = [],
    dto: InsuranceOcrConfirmDto,
  ): Promise<InsuranceOcrConfirmResponseDto> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);

    const ocrRecord = await this.repository.findOcrRecordById(dto.ocrId);
    if (!ocrRecord) {
      throw new NotFoundException('OCR record not found');
    }

    let targetProfileId = ocrRecord.patientProfileId;
    if (!isAdminOrStaff) {
      if (isDoctor) {
        await this.verifyDoctorPatientInsuranceAccess(userId, ocrRecord.patientProfileId, roles);
      } else {
        const callerProfileId = await this.resolveProfile(userId);
        if (ocrRecord.patientProfileId !== callerProfileId) {
          throw new ForbiddenException('You do not have permission to confirm this OCR record');
        }
        targetProfileId = callerProfileId;
      }
    }

    const existingPolicy = await this.repository.findPolicyByProfileId(targetProfileId);
    let policy: any;
    if (existingPolicy) {
      policy = await this.repository.updatePolicy(
        existingPolicy.id,
        dto.confirmedData.providerName,
        dto.confirmedData.policyNumber,
        dto.confirmedData.coverageDetails,
        dto.confirmedData.memberName,
      );
    } else {
      policy = await this.repository.createPolicy(
        targetProfileId,
        dto.confirmedData.providerName,
        dto.confirmedData.policyNumber,
        dto.confirmedData.coverageDetails,
        dto.confirmedData.memberName,
      );
    }

    if (typeof this.repository.updateOcrRecord === 'function') {
      try {
        await this.repository.updateOcrRecord(dto.ocrId, { isConfirmed: true });
      } catch {}
    }

    return {
      policyId: policy.id,
      message: 'Insurance OCR data confirmed and policy saved',
    };
  }

  async getOcrRecord(id: string, userId?: string, roles: string[] = []): Promise<any> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);
    const record = await this.repository.findOcrRecordById(id);
    if (!record) {
      throw new NotFoundException('Insurance OCR record not found');
    }

    if (!isAdminOrStaff) {
      if (!userId) {
        throw new ForbiddenException('You do not have permission to view this OCR record');
      }
      if (isDoctor) {
        await this.verifyDoctorPatientInsuranceAccess(userId, record.patientProfileId, roles);
      } else {
        const callerProfileId = await this.resolveProfile(userId);
        if (record.patientProfileId !== callerProfileId) {
          throw new ForbiddenException('You do not have permission to view this OCR record');
        }
      }
    }
    let extractedData = null;
    try {
      extractedData = record.extractedData ? JSON.parse(record.extractedData) : null;
    } catch {
      extractedData = record.extractedData;
    }
    return {
      id: record.id,
      patientProfileId: record.patientProfileId,
      imageUrl: record.imageUrl,
      extractedData,
      isConfirmed: record.isConfirmed,
      createdAt: record.createdAt,
    };
  }

  async getPatientInsuranceCards(
    callerId: string,
    roles: string[] = [],
    patientId: string,
  ): Promise<InsurancePolicyResponseDto[]> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);

    let profileId: string;
    if (patientId === 'me') {
      profileId = await this.resolveProfile(callerId);
    } else if (isAdminOrStaff) {
      const resolved = await this.resolveProfileOptional(patientId);
      if (!resolved) throw new NotFoundException('Patient profile not found');
      profileId = resolved;
    } else if (isDoctor) {
      const resolved = await this.resolveProfileOptional(patientId);
      if (!resolved) throw new NotFoundException('Patient profile not found');
      await this.verifyDoctorPatientInsuranceAccess(callerId, resolved, roles);
      profileId = resolved;
    } else {
      const callerProfileId = await this.resolveProfile(callerId);
      if (patientId !== callerId && patientId !== callerProfileId) {
        throw new ForbiddenException('Access denied');
      }
      profileId = callerProfileId;
    }

    const policies = await this.repository.findPoliciesByProfile(profileId);
    const enriched = await Promise.all(
      policies.map((p) => this.resolveAndValidateAttachments(profileId, p)),
    );
    return enriched.map((p: any) => this.mapPolicy(p));
  }

  async createPatientInsuranceCard(
    callerId: string,
    roles: string[] = [],
    patientId: string,
    dto: CreateFullPolicyDto,
  ): Promise<InsurancePolicyResponseDto> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);
    if (isDoctor && !isAdminOrStaff) {
      throw new ForbiddenException('Doctors cannot create patient insurance cards');
    }

    let profileId: string;
    if (patientId === 'me') {
      profileId = await this.resolveProfile(callerId);
    } else if (isAdminOrStaff) {
      const resolved = await this.resolveProfileOptional(patientId);
      if (!resolved) throw new NotFoundException('Patient profile not found');
      profileId = resolved;
    } else {
      const callerProfileId = await this.resolveProfile(callerId);
      if (patientId !== callerId && patientId !== callerProfileId) {
        throw new ForbiddenException('Access denied');
      }
      profileId = callerProfileId;
    }

    const resolvedDto = await this.resolveAndValidateAttachments(profileId, dto);
    const created = await this.repository.createFullPolicy({
      ...resolvedDto,
      patientProfileId: profileId,
      createdById: callerId,
    });

    try {
      const qr = await this.qrService.generateQr(callerId, {
        entityId: created.id,
        entityType: QrEntityType.INSURANCE,
      });
      (created as any).qrToken = qr.token;
    } catch (err) {
      this.logger.warn({ msg: 'QR generation skipped for insurance card', err });
    }

    await this.repository.createAuditLog({
      policyId: created.id,
      action: 'CREATED',
      performedBy: callerId,
      details: `Issued insurance card ${created.policyNumber} with ${created.providerName}`,
    });

    return this.mapPolicy(created);
  }

  async getInsuranceCardById(
    callerId: string,
    roles: string[] = [],
    id: string,
  ): Promise<InsurancePolicyResponseDto> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);
    const policy = await this.repository.findPolicyById(id);
    if (!policy) throw new NotFoundException('Insurance card not found');

    if (!isAdminOrStaff) {
      if (isDoctor) {
        await this.verifyDoctorPatientInsuranceAccess(callerId, policy.patientProfileId, roles);
      } else {
        const callerProfileId = await this.resolveProfile(callerId);
        if (policy.patientProfileId !== callerProfileId) {
          throw new ForbiddenException('Access denied');
        }
      }
    }

    return this.mapPolicy(policy);
  }

  async updateInsuranceCard(
    callerId: string,
    roles: string[] = [],
    id: string,
    dto: UpdateInsurancePolicyDto,
  ): Promise<InsurancePolicyResponseDto> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);
    if (isDoctor && !isAdminOrStaff) {
      throw new ForbiddenException('Doctors cannot update patient insurance cards');
    }

    const policy = await this.repository.findPolicyById(id);
    if (!policy) throw new NotFoundException('Insurance card not found');

    if (!isAdminOrStaff) {
      const callerProfileId = await this.resolveProfile(callerId);
      if (policy.patientProfileId !== callerProfileId) {
        throw new ForbiddenException('Access denied');
      }
    }

    if (policy.status === 'ARCHIVED') {
      throw new BadRequestException('Archived policies cannot be updated. Restore it first.');
    }

    const resolvedDto = await this.resolveAndValidateAttachments(policy.patientProfileId, dto);
    const updated = await this.repository.updatePolicyDetails(id, resolvedDto);

    await this.repository.createAuditLog({
      policyId: id,
      action: 'UPDATED',
      performedBy: callerId,
      details: 'Updated insurance card parameters',
    });

    return this.mapPolicy(updated);
  }

  async deleteInsuranceCard(
    callerId: string,
    roles: string[] = [],
    id: string,
  ): Promise<{ message: string }> {
    const { isAdminOrStaff, isDoctor } = this.extractRoleFlags(roles);
    if (isDoctor && !isAdminOrStaff) {
      throw new ForbiddenException('Doctors cannot delete patient insurance cards');
    }

    const policy = await this.repository.findPolicyById(id);
    if (!policy) throw new NotFoundException('Insurance card not found');

    if (!isAdminOrStaff) {
      const callerProfileId = await this.resolveProfile(callerId);
      if (policy.patientProfileId !== callerProfileId) {
        throw new ForbiddenException('Access denied');
      }
    }

    await this.repository.softDeletePolicy(id);

    await this.repository.createAuditLog({
      policyId: id,
      action: 'DELETED',
      performedBy: callerId,
      details: 'Soft-deleted insurance card',
    });

    return { message: 'Insurance card removed successfully' };
  }

  async submitManualReview(
    reviewerId: string,
    roles: string[],
    dto: { ocrRecordId?: string; ocrJobId?: string; reviewStatus?: string; reviewNotes?: string; correctedData?: any },
  ): Promise<any> {
    const isStaffOrAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'STAFF', 'FACILITY_ADMIN'].includes(r));
    if (!isStaffOrAdmin) {
      throw new ForbiddenException('Only staff and administrators may perform insurance manual reviews');
    }

    const ocrRecordId = dto.ocrRecordId || dto.ocrJobId;
    if (!ocrRecordId) {
      throw new BadRequestException('ocrRecordId or ocrJobId is required for manual review');
    }

    const record = await this.repository.findOcrRecordById(ocrRecordId);
    if (!record) {
      throw new NotFoundException(`Insurance OCR record ${ocrRecordId} not found`);
    }

    if (record.isConfirmed) {
      throw new BadRequestException(`Insurance OCR record ${ocrRecordId} has already been reviewed or confirmed`);
    }

    const allowedStatuses = ['APPROVED', 'REJECTED', 'CORRECTED', 'UNDER_REVIEW'];
    const reviewStatus = (dto.reviewStatus || 'APPROVED').toUpperCase();
    if (!allowedStatuses.includes(reviewStatus)) {
      throw new BadRequestException(`Invalid reviewStatus '${dto.reviewStatus}'. Allowed: ${allowedStatuses.join(', ')}`);
    }

    const updated = await this.repository.createManualReview({
      ocrRecordId,
      reviewedBy: reviewerId,
      reviewStatus,
      reviewNotes: dto.reviewNotes,
      correctedData: dto.correctedData,
    });

    return {
      success: true,
      statusCode: 200,
      message: 'Insurance card manual review recorded successfully',
      data: {
        id: updated.id,
        ocrRecordId,
        patientProfileId: record.patientProfileId,
        reviewStatus,
        reviewedBy: reviewerId,
        isConfirmed: updated.isConfirmed,
        reviewedAt: new Date().toISOString(),
      },
    };
  }
}
