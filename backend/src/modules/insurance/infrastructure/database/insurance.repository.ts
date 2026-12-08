import { Injectable } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { IInsuranceRepository } from '../../domain/repositories/insurance.repository.interface';
import {
  InsuranceProviderEntity,
  InsurancePlanEntity,
  InsurancePolicyEntity,
  InsuranceClaimDraftEntity,
  InsuranceHistoryEntity,
  InsuranceAuditLogEntity,
} from '../../domain/entities/insurance.entity';

@Injectable()
export class InsuranceRepository implements IInsuranceRepository {
  constructor(private readonly db: DatabaseService) {}

  async findProfileByUserId(userId: string): Promise<{ id: string } | null> {
    return this.db.patientProfile.findUnique({ where: { userId }, select: { id: true } });
  }

  async findAttachmentById(attachmentId: string) {
    return this.db.medicalAttachment.findFirst({
      where: { id: attachmentId, isDeleted: false },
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

  async createProvider(data: any): Promise<InsuranceProviderEntity> {
    return (await this.db.insuranceProvider.create({
      data: {
        name: data.name,
        code: data.code,
        contactEmail: data.contactEmail || null,
        contactPhone: data.contactPhone || null,
        address: data.address || null,
        networkType: data.networkType || 'PPO',
        isActive: data.isActive ?? true,
      },
    })) as unknown as InsuranceProviderEntity;
  }

  async findProviders(): Promise<InsuranceProviderEntity[]> {
    return (await this.db.insuranceProvider.findMany({
      where: { isActive: true },
      orderBy: { name: 'asc' },
    })) as unknown as InsuranceProviderEntity[];
  }

  async findProviderById(id: string): Promise<InsuranceProviderEntity | null> {
    if (!id || typeof id !== 'string') return null;
    return (await this.db.insuranceProvider.findUnique({
      where: { id },
    })) as unknown as InsuranceProviderEntity | null;
  }

  async createPlan(data: any): Promise<InsurancePlanEntity> {
    return (await this.db.insurancePlan.create({
      data: {
        providerId: data.providerId,
        name: data.name,
        planCode: data.planCode,
        planType: data.planType || 'COMPREHENSIVE',
        deductibleAmount: data.deductibleAmount || 0,
        copayAmount: data.copayAmount || 0,
        maxCoverageLimit: data.maxCoverageLimit || 100000,
        preAuthRequired: data.preAuthRequired ?? false,
        waitingPeriodDays: data.waitingPeriodDays || 0,
      },
    })) as unknown as InsurancePlanEntity;
  }

  async findPlans(providerId?: string): Promise<InsurancePlanEntity[]> {
    return (await this.db.insurancePlan.findMany({
      where: providerId ? { providerId } : {},
      orderBy: { name: 'asc' },
    })) as unknown as InsurancePlanEntity[];
  }

  async createPolicy(patientProfileId: string, providerName: string, policyNumber: string, coverageDetails?: string, memberName?: string): Promise<InsurancePolicyEntity> {
    const policy = await this.db.insurancePolicy.create({
      data: {
        patientProfileId,
        providerName,
        policyNumber,
        memberName: memberName?.trim() || null,
        coverageDetails: coverageDetails || null,
        status: 'ACTIVE',
        verificationStatus: 'PENDING',
      },
      include: { beneficiaries: true, claimDrafts: true, history: true },
    });

    await this.createHistory(policy.id, {
      action: 'CREATED',
      newStatus: 'ACTIVE',
      reason: 'Initial policy creation during onboarding',
    });

    return policy as unknown as InsurancePolicyEntity;
  }

  async createFullPolicy(data: any): Promise<InsurancePolicyEntity> {
    const isPrimaryValue = data.isPrimary === undefined ? null : data.isPrimary;

    const policy = await this.db.$transaction(async (tx) => {
      if (isPrimaryValue === true) {
        await tx.insurancePolicy.updateMany({
          where: {
            patientProfileId: data.patientProfileId,
            isDeleted: false,
            isPrimary: true,
          },
          data: { isPrimary: false },
        });
      }

      const created = await tx.insurancePolicy.create({
        data: {
          patientProfileId: data.patientProfileId,
          providerId: data.providerId || null,
          planId: data.planId || null,
          providerName: data.providerName,
          policyNumber: data.policyNumber,
          memberName: data.memberName ?? null,
          groupNumber: data.groupNumber ?? null,
          insuranceType: data.insuranceType ?? null,
          isPrimary: isPrimaryValue,
          attachmentId: data.attachmentId ?? null,
          documentUrl: data.documentUrl ?? null,
          documentName: data.documentName ?? null,
          documentMimeType: data.documentMimeType ?? null,
          backAttachmentId: data.backAttachmentId ?? null,
          backDocumentUrl: data.backDocumentUrl ?? null,
          backDocumentName: data.backDocumentName ?? null,
          backDocumentMimeType: data.backDocumentMimeType ?? null,
          status: data.status || 'ACTIVE',
          coverageDetails: data.coverageDetails ?? null,
          startDate: data.startDate ? new Date(data.startDate) : null,
          expiryDate: data.expiryDate ? new Date(data.expiryDate) : null,
          verificationStatus: 'PENDING',
          copayAmount: data.copayAmount ?? null,
          deductibleAmount: data.deductibleAmount ?? null,
          maxLimit: data.maxLimit ?? null,
          preAuthRequired: data.preAuthRequired ?? false,
          secondaryProvider: data.secondaryProvider ?? null,
          secondaryPolicyNumber: data.secondaryPolicyNumber ?? null,
          secondaryCoverage: data.secondaryCoverage ?? null,
          beneficiaries: data.beneficiaries ? {
            create: data.beneficiaries.map((b: any) => ({
              fullName: b.fullName,
              relationship: b.relationship,
              dateOfBirth: b.dateOfBirth ? new Date(b.dateOfBirth) : null,
              isPrimary: b.isPrimary ?? false,
            })),
          } : undefined,
        },
        include: { beneficiaries: true, claimDrafts: true, history: true },
      });

      await tx.insuranceHistory.create({
        data: {
          policyId: created.id,
          action: 'CREATED',
          previousStatus: null,
          newStatus: created.status,
          reason: 'Created full policy',
          performedBy: data.createdById || null,
        },
      });

      return created;
    });

    return policy as unknown as InsurancePolicyEntity;
  }

  async findPolicyById(id: string, includeDeleted = false): Promise<InsurancePolicyEntity | null> {
    return (await this.db.insurancePolicy.findFirst({
      where: { id, ...(includeDeleted ? {} : { isDeleted: false }) },
      include: { beneficiaries: true, claimDrafts: true, history: { orderBy: { createdAt: 'desc' } } },
    })) as unknown as InsurancePolicyEntity | null;
  }

  async findPolicyByProfileId(patientProfileId: string, includeDeleted = false): Promise<InsurancePolicyEntity | null> {
    return (await this.db.insurancePolicy.findFirst({
      where: {
        patientProfileId,
        ...(includeDeleted ? {} : { isDeleted: false, status: { not: 'ARCHIVED' } }),
      },
      orderBy: [{ isPrimary: { sort: 'desc', nulls: 'last' } }, { createdAt: 'desc' }],
      include: { beneficiaries: true, claimDrafts: true, history: { orderBy: { createdAt: 'desc' } } },
    })) as unknown as InsurancePolicyEntity | null;
  }

  async findPoliciesByProfile(patientProfileId: string, includeDeleted = false): Promise<InsurancePolicyEntity[]> {
    return (await this.db.insurancePolicy.findMany({
      where: {
        patientProfileId,
        ...(includeDeleted ? {} : { isDeleted: false, status: { not: 'ARCHIVED' } }),
      },
      include: { beneficiaries: true, claimDrafts: true, history: { orderBy: { createdAt: 'desc' } } },
      orderBy: [{ isPrimary: { sort: 'desc', nulls: 'last' } }, { createdAt: 'desc' }],
    })) as unknown as InsurancePolicyEntity[];
  }

  async updatePolicy(id: string, providerName: string, policyNumber: string, coverageDetails?: string, memberName?: string): Promise<InsurancePolicyEntity> {
    return (await this.db.insurancePolicy.update({
      where: { id },
      data: {
        providerName,
        policyNumber,
        ...(memberName !== undefined ? { memberName: memberName?.trim() || null } : {}),
        coverageDetails: coverageDetails || undefined,
      },
      include: { beneficiaries: true, claimDrafts: true, history: { orderBy: { createdAt: 'desc' } } },
    })) as unknown as InsurancePolicyEntity;
  }

  async updatePolicyDetails(id: string, data: any): Promise<InsurancePolicyEntity> {
    return (await this.db.$transaction(async (tx) => {
      if (data.isPrimary === true) {
        const existing = await tx.insurancePolicy.findUnique({
          where: { id },
          select: { patientProfileId: true },
        });
        if (existing) {
          await tx.insurancePolicy.updateMany({
            where: {
              patientProfileId: existing.patientProfileId,
              id: { not: id },
              isDeleted: false,
              isPrimary: true,
            },
            data: { isPrimary: false },
          });
        }
      }

      const updateData: any = {};
      if (data.providerName !== undefined && data.providerName !== null) updateData.providerName = data.providerName;
      if (data.policyNumber !== undefined && data.policyNumber !== null) updateData.policyNumber = data.policyNumber;
      if (data.memberName !== undefined) updateData.memberName = data.memberName;
      if (data.providerId !== undefined) updateData.providerId = data.providerId;
      if (data.planId !== undefined) updateData.planId = data.planId;
      if (data.groupNumber !== undefined) updateData.groupNumber = data.groupNumber;
      if (data.insuranceType !== undefined) updateData.insuranceType = data.insuranceType;
      if (data.isPrimary !== undefined) updateData.isPrimary = data.isPrimary;
      if (data.attachmentId !== undefined) updateData.attachmentId = data.attachmentId;
      if (data.documentUrl !== undefined) updateData.documentUrl = data.documentUrl;
      if (data.documentName !== undefined) updateData.documentName = data.documentName;
      if (data.documentMimeType !== undefined) updateData.documentMimeType = data.documentMimeType;
      if (data.backAttachmentId !== undefined) updateData.backAttachmentId = data.backAttachmentId;
      if (data.backDocumentUrl !== undefined) updateData.backDocumentUrl = data.backDocumentUrl;
      if (data.backDocumentName !== undefined) updateData.backDocumentName = data.backDocumentName;
      if (data.backDocumentMimeType !== undefined) updateData.backDocumentMimeType = data.backDocumentMimeType;
      if (data.status !== undefined && data.status !== null) updateData.status = data.status;
      if (data.coverageDetails !== undefined) updateData.coverageDetails = data.coverageDetails;
      if (data.startDate !== undefined) updateData.startDate = data.startDate ? new Date(data.startDate) : null;
      if (data.expiryDate !== undefined) updateData.expiryDate = data.expiryDate ? new Date(data.expiryDate) : null;
      if (data.verificationStatus !== undefined && data.verificationStatus !== null) updateData.verificationStatus = data.verificationStatus;
      if (data.verifiedBy !== undefined) updateData.verifiedBy = data.verifiedBy;
      if (data.verifiedAt !== undefined) updateData.verifiedAt = data.verifiedAt ? new Date(data.verifiedAt) : null;
      if (data.copayAmount !== undefined) updateData.copayAmount = data.copayAmount;
      if (data.deductibleAmount !== undefined) updateData.deductibleAmount = data.deductibleAmount;
      if (data.maxLimit !== undefined) updateData.maxLimit = data.maxLimit;
      if (data.preAuthRequired !== undefined && data.preAuthRequired !== null) updateData.preAuthRequired = data.preAuthRequired;
      if (data.secondaryProvider !== undefined) updateData.secondaryProvider = data.secondaryProvider;
      if (data.secondaryPolicyNumber !== undefined) updateData.secondaryPolicyNumber = data.secondaryPolicyNumber;
      if (data.secondaryCoverage !== undefined) updateData.secondaryCoverage = data.secondaryCoverage;
      if (data.isDeleted !== undefined && data.isDeleted !== null) updateData.isDeleted = data.isDeleted;
      if (data.deletedAt !== undefined) updateData.deletedAt = data.deletedAt ? new Date(data.deletedAt) : null;

      return tx.insurancePolicy.update({
        where: { id },
        data: updateData,
        include: { beneficiaries: true, claimDrafts: true, history: { orderBy: { createdAt: 'desc' } } },
      });
    })) as unknown as InsurancePolicyEntity;
  }

  async softDeletePolicy(id: string): Promise<void> {
    await this.db.insurancePolicy.update({
      where: { id },
      data: { isDeleted: true, deletedAt: new Date(), status: 'ARCHIVED' },
    });
  }

  async searchPolicies(query: string): Promise<InsurancePolicyEntity[]> {
    const q = query.toLowerCase();
    return (await this.db.insurancePolicy.findMany({
      where: {
        isDeleted: false,
        OR: [
          { providerName: { contains: q, mode: 'insensitive' } },
          { policyNumber: { contains: q, mode: 'insensitive' } },
          { groupNumber: { contains: q, mode: 'insensitive' } },
        ],
      },
      include: { beneficiaries: true, claimDrafts: true, history: true },
      orderBy: { createdAt: 'desc' },
      take: 50,
    })) as unknown as InsurancePolicyEntity[];
  }

  async createClaimDraft(data: any): Promise<InsuranceClaimDraftEntity> {
    const claimNumber = `CLM-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
    return (await this.db.insuranceClaimDraft.create({
      data: {
        policyId: data.policyId,
        patientProfileId: data.patientProfileId,
        claimNumber,
        status: 'DRAFT',
        totalAmount: data.totalAmount,
        diagnosisCodes: data.diagnosisCodes || [],
        treatmentDate: data.treatmentDate ? new Date(data.treatmentDate) : new Date(),
        notes: data.notes || null,
        attachedRecordIds: data.attachedRecordIds || [],
        attachedReportIds: data.attachedReportIds || [],
        createdById: data.createdById || null,
      },
    })) as unknown as InsuranceClaimDraftEntity;
  }

  async findClaimDraftsByProfile(patientProfileId: string): Promise<InsuranceClaimDraftEntity[]> {
    return (await this.db.insuranceClaimDraft.findMany({
      where: { patientProfileId },
      orderBy: { createdAt: 'desc' },
    })) as unknown as InsuranceClaimDraftEntity[];
  }

  async createHistory(policyId: string, data: {
    action: string;
    previousStatus?: string;
    newStatus: string;
    reason?: string;
    performedBy?: string;
  }): Promise<InsuranceHistoryEntity> {
    return (await this.db.insuranceHistory.create({
      data: {
        policyId,
        action: data.action,
        previousStatus: data.previousStatus || null,
        newStatus: data.newStatus,
        reason: data.reason || null,
        performedBy: data.performedBy || null,
      },
    })) as unknown as InsuranceHistoryEntity;
  }

  async createAuditLog(data: {
    policyId: string;
    action: string;
    performedBy?: string;
    details?: string;
  }): Promise<InsuranceAuditLogEntity> {
    return (await this.db.insuranceAuditLog.create({
      data: {
        policyId: data.policyId,
        action: data.action,
        performedBy: data.performedBy || null,
        details: data.details || null,
      },
    })) as unknown as InsuranceAuditLogEntity;
  }

  async saveOcrRecord(patientProfileId: string, imageUrl: string, extractedData: string) {
    return this.db.insuranceOcrRecord.create({
      data: { patientProfileId, imageUrl, extractedData, isConfirmed: false },
    });
  }

  async findOcrRecordById(id: string) {
    if (!id || typeof id !== 'string') return null;
    return this.db.insuranceOcrRecord.findUnique({ where: { id } });
  }

  async updateOcrRecord(id: string, data: any) {
    return this.db.insuranceOcrRecord.update({
      where: { id },
      data: {
        isConfirmed: data.isConfirmed !== undefined ? data.isConfirmed : true,
        extractedData: data.extractedData || undefined,
      },
    });
  }

  async createManualReview(data: {
    ocrRecordId: string;
    reviewedBy: string;
    reviewStatus: string;
    reviewNotes?: string;
    correctedData?: any;
  }) {
    const existing = await this.findOcrRecordById(data.ocrRecordId);
    let currentData: any = {};
    if (existing && existing.extractedData) {
      try {
        currentData = JSON.parse(existing.extractedData);
      } catch (e) {
        currentData = { raw: existing.extractedData };
      }
    }

    const reviewEntry = {
      reviewedBy: data.reviewedBy,
      reviewStatus: data.reviewStatus,
      reviewNotes: data.reviewNotes || null,
      reviewedAt: new Date().toISOString(),
    };

    const reviewHistory = Array.isArray(currentData.reviewHistory)
      ? currentData.reviewHistory
      : (currentData.review ? [currentData.review] : []);
    reviewHistory.push(reviewEntry);

    const mergedData = {
      ...currentData,
      ...(data.correctedData && typeof data.correctedData === 'object' ? data.correctedData : {}),
      review: reviewEntry,
      reviewHistory,
    };

    return this.updateOcrRecord(data.ocrRecordId, {
      isConfirmed: data.reviewStatus === 'APPROVED',
      extractedData: JSON.stringify(mergedData),
    });
  }

  async getStatistics() {
    const totalPolicies = await this.db.insurancePolicy.count({ where: { isDeleted: false } });
    const activePolicies = await this.db.insurancePolicy.count({ where: { status: 'ACTIVE', isDeleted: false } });
    const verifiedPolicies = await this.db.insurancePolicy.count({ where: { verificationStatus: 'VERIFIED', isDeleted: false } });
    const totalClaimDrafts = await this.db.insuranceClaimDraft.count();
    const totalProviders = await this.db.insuranceProvider.count({ where: { isActive: true } });

    return {
      totalPolicies,
      activePolicies,
      verifiedPolicies,
      totalClaimDrafts,
      totalProviders,
    };
  }
}
