import {
  Injectable,
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  ConflictException,
  Inject,
  Optional,
} from '@nestjs/common';
import { randomBytes } from 'crypto';
import { DatabaseService } from '@database/database.service';
import { IFinancingRepository } from '../../domain/repositories/financing.repository.interface';
import {
  ApplyFinancingDto,
  UpdateApplicationStatusDto,
  FinancingOptionResponseDto,
  FinancingApplicationResponseDto,
  CalculateFinancingPlanDto,
  AcceptFinancingAgreementDto,
} from '../../presentation/dto/financing.dto';
import { FinancingApplication, FinancingOption } from '../../domain/entities/financing.entity';
import { TreatmentOfferService } from '@modules/treatment-offer/application/use-cases/treatment-offer.service';
import { calculateFinancingBreakdown } from '../utils/financing-calculator.util';
import { FinancingPdfBuilder } from '../utils/financing-pdf.builder';

@Injectable()
export class FinancingService {
  constructor(
    @Inject('IFinancingRepository')
    private readonly financingRepo: IFinancingRepository,
    @Optional()
    private readonly treatmentOfferService?: TreatmentOfferService,
    @Optional()
    private readonly db?: DatabaseService,
  ) {}

  private isStaffOrAdmin(roles: string[]): boolean {
    return roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'STAFF', 'FACILITY_ADMIN'].includes(r.toUpperCase()));
  }

  private mapOptionToDto(o: FinancingOption): FinancingOptionResponseDto {
    return {
      id: o.id,
      partnerName: o.partnerName,
      name: o.name,
      description: o.description,
      minAmount: o.minAmount,
      maxAmount: o.maxAmount,
      tenureMonths: o.tenureMonths,
      interestRate: o.interestRate,
      processingFee: o.processingFee,
      features: o.features,
      isDemonstrationCatalog: true,
      disclaimer: 'Demonstration catalog only. Real lender integration and credit underwriting subject to partner onboarding.',
    };
  }

  private mapApplicationToDto(a: FinancingApplication): FinancingApplicationResponseDto {
    return {
      id: a.id,
      applicationNumber: a.applicationNumber,
      userId: a.userId,
      optionId: a.optionId,
      partnerName: a.partnerName,
      treatmentName: a.treatmentName || undefined,
      treatmentOfferId: a.treatmentOfferId ?? null,
      offerNumber: a.offerNumber ?? null,
      financingOfferId: a.financingOfferId ?? null,
      facilityId: a.facilityId ?? null,
      facilityName: a.facilityName ?? null,
      patientName: a.patientName ?? null,
      requestedAmount: a.requestedAmount,
      tenureMonths: a.tenureMonths,
      monthlyEstimatedEmi: a.monthlyEstimatedEmi,
      status: a.status,
      adminNotes: a.adminNotes || undefined,
      createdAt: a.createdAt.toISOString(),
      updatedAt: a.updatedAt.toISOString(),
      isDemonstrationStorage: true,
      storageNotice: 'Operating on staging demonstration persistence. Dedicated PostgreSQL schema migration pending approval.',
    };
  }

  async getOptions(): Promise<FinancingOptionResponseDto[]> {
    const list = await this.financingRepo.getAvailableOptions();
    return list.map((o) => this.mapOptionToDto(o));
  }

  async getOffers(userId: string): Promise<any[]> {
    if (this.treatmentOfferService) {
      try {
        const finOffers = await this.treatmentOfferService.getFinancingOffers(userId);
        if (finOffers && finOffers.length > 0) {
          return finOffers;
        }
      } catch {}
    }
    // If no verified partner pre-approved offers exist, return empty availability response
    return [];
  }

  async getOfferById(id: string, userId: string): Promise<any> {
    if (this.treatmentOfferService) {
      try {
        return await this.treatmentOfferService.getFinancingOfferById(userId, id);
      } catch {}
    }

    const option = await this.financingRepo.getOptionById(id);
    if (option) return this.mapOptionToDto(option);
    const app = await this.financingRepo.findApplicationById(id);
    if (app) return this.mapApplicationToDto(app);
    throw new NotFoundException(`Financing offer '${id}' not found`);
  }

  async apply(
    userId: string,
    userEmail: string | undefined,
    userName: string | undefined,
    dto: ApplyFinancingDto,
  ): Promise<FinancingApplicationResponseDto> {
    const option = await this.financingRepo.getOptionById(dto.optionId);
    if (!option) {
      throw new BadRequestException(`Financing option ${dto.optionId} does not exist`);
    }

    let resolvedFacilityId: string | null = dto.facilityId || null;
    let resolvedTreatmentName: string | null = dto.treatmentName || null;

    if (dto.treatmentOfferId) {
      if (!this.db) {
        throw new BadRequestException('Database service unavailable for treatment offer verification');
      }

      const offer = await this.db.treatmentOffer.findUnique({
        where: { id: dto.treatmentOfferId },
        include: { procedures: true },
      });
      if (!offer) {
        throw new NotFoundException(`Treatment offer ${dto.treatmentOfferId} not found`);
      }

      const patientProfile = await this.db.patientProfile.findUnique({
        where: { userId },
        select: { id: true },
      });
      if (!patientProfile || offer.patientProfileId !== patientProfile.id) {
        throw new ForbiddenException('You do not have permission to apply for financing on this treatment offer');
      }

      if (!['RATIFIED_ACCEPTED', 'ACCEPTED'].includes(offer.status)) {
        throw new BadRequestException('Treatment offer must be accepted before submitting a financing application.');
      }

      if (!offer.financingEligible) {
        throw new BadRequestException('This treatment offer is not eligible for financing.');
      }

      const existingActive = await this.db.financingApplication.findFirst({
        where: {
          treatmentOfferId: dto.treatmentOfferId,
          status: { in: ['PENDING', 'UNDER_REVIEW', 'APPROVED', 'DISBURSED'] },
        },
      });
      if (existingActive) {
        throw new ConflictException(
          'An active or approved financing application already exists for this treatment offer.',
        );
      }

      const offerNetPayable = Number(offer.netPayable);
      const maxAllowed = offerNetPayable > 0 ? Math.min(offerNetPayable, option.maxAmount) : option.maxAmount;
      if (dto.requestedAmount < 1 || dto.requestedAmount > maxAllowed) {
        throw new BadRequestException(`Requested amount must be between 1 and ${maxAllowed}`);
      }

      resolvedFacilityId = dto.facilityId || offer.facilityId || null;
      resolvedTreatmentName = dto.treatmentName || offer.procedures?.[0]?.procedureName || offer.offerNumber || null;
    } else if (dto.requestedAmount < option.minAmount || dto.requestedAmount > option.maxAmount) {
      throw new BadRequestException(
        `Requested amount must be between ${option.minAmount} and ${option.maxAmount}`,
      );
    }

    if (!option.tenureMonths.includes(dto.tenureMonths)) {
      throw new BadRequestException(
        `Selected tenure must be one of: ${option.tenureMonths.join(', ')} months`,
      );
    }

    // Calculate monthly estimated EMI
    let monthlyEstimatedEmi: number;
    if (option.interestRate === 0) {
      monthlyEstimatedEmi = Math.round(dto.requestedAmount / dto.tenureMonths);
    } else {
      const monthlyRate = option.interestRate / 12 / 100;
      const emi =
        (dto.requestedAmount * monthlyRate * Math.pow(1 + monthlyRate, dto.tenureMonths)) /
        (Math.pow(1 + monthlyRate, dto.tenureMonths) - 1);
      monthlyEstimatedEmi = Math.round(emi);
    }

    const application = await this.financingRepo.createApplication({
      userId,
      userEmail,
      userName,
      optionId: option.id,
      partnerName: option.partnerName,
      facilityId: resolvedFacilityId,
      treatmentOfferId: dto.treatmentOfferId || null,
      financingOfferId: dto.financingOfferId || null,
      treatmentName: resolvedTreatmentName,
      requestedAmount: dto.requestedAmount,
      tenureMonths: dto.tenureMonths,
      monthlyEstimatedEmi,
      monthlyIncome: dto.monthlyIncome || null,
      employmentType: dto.employmentType || null,
      panOrNationalId: dto.panOrNationalId || null,
      notes: dto.notes || null,
      status: 'PENDING',
      adminNotes: null,
    });

    return this.mapApplicationToDto(application);
  }

  async getApplications(
    userId: string,
    roles: string[],
    query: { status?: string; partnerName?: string; search?: string; page?: number; limit?: number },
  ): Promise<{ data: FinancingApplicationResponseDto[]; total: number; page: number; limit: number }> {
    const isStaff = this.isStaffOrAdmin(roles);
    const filterUserId = isStaff ? undefined : userId;

    const res = await this.financingRepo.findApplications({
      userId: filterUserId,
      status: query.status,
      partnerName: query.partnerName,
      search: query.search,
      page: query.page,
      limit: query.limit,
    });

    return {
      data: res.data.map((a) => this.mapApplicationToDto(a)),
      total: res.total,
      page: res.page,
      limit: res.limit,
    };
  }

  async getApplicationById(id: string, userId: string, roles: string[]): Promise<FinancingApplicationResponseDto> {
    const app = await this.financingRepo.findApplicationById(id);
    if (!app) {
      throw new NotFoundException(`Financing application with ID ${id} not found`);
    }

    if (!this.isStaffOrAdmin(roles) && app.userId !== userId) {
      throw new ForbiddenException('You do not have permission to view this financing application');
    }

    return this.mapApplicationToDto(app);
  }

  async updateStatus(
    id: string,
    roles: string[],
    dto: UpdateApplicationStatusDto,
    userId?: string,
  ): Promise<FinancingApplicationResponseDto> {
    if (!this.isStaffOrAdmin(roles)) {
      throw new ForbiddenException('Only administrators or staff can update financing application status');
    }

    const app = await this.financingRepo.findApplicationById(id);
    if (!app) {
      throw new NotFoundException(`Financing application with ID ${id} not found`);
    }

    const allowedStatuses = ['PENDING', 'UNDER_REVIEW', 'APPROVED', 'REJECTED', 'DISBURSED'];
    const targetStatus = dto.status.toUpperCase();
    if (!allowedStatuses.includes(targetStatus)) {
      throw new BadRequestException(`Invalid status '${dto.status}'. Allowed: ${allowedStatuses.join(', ')}`);
    }

    if (['REJECTED', 'DISBURSED'].includes(app.status) && targetStatus !== app.status) {
      throw new BadRequestException(`Cannot change status of an application in terminal '${app.status}' state`);
    }

    const primaryRole =
      roles.find((r) => ['ADMIN', 'SUPER_ADMIN', 'STAFF', 'FACILITY_ADMIN'].includes(r.toUpperCase()))?.toUpperCase() ||
      roles[0]?.toUpperCase() ||
      'ADMIN';

    const updated = await this.financingRepo.updateApplicationStatus(
      id,
      targetStatus as any,
      dto.notes,
      userId,
      primaryRole,
    );

    if (!updated) {
      throw new NotFoundException(`Financing application with ID ${id} not found`);
    }

    return this.mapApplicationToDto(updated);
  }

  async acceptOffer(offerId: string, userId: string, dto?: any): Promise<any> {
    // 1. Check verified FinancingOffer
    if (this.treatmentOfferService) {
      try {
        const finOffer = await this.treatmentOfferService.getFinancingOfferById(userId, offerId);
        if (finOffer) {
          if (finOffer.status === 'ACCEPTED') {
            throw new BadRequestException('Financing offer has already been accepted');
          }
          if (finOffer.status === 'REJECTED' || finOffer.status === 'EXPIRED') {
            throw new BadRequestException(`Cannot accept financing offer in '${finOffer.status}' status`);
          }

          const created = await this.financingRepo.createApplication({
            userId,
            optionId: finOffer.id,
            partnerName: finOffer.partnerName,
            treatmentName: finOffer.treatmentOfferNumber ? `Treatment Offer ${finOffer.treatmentOfferNumber}` : 'Clinical Treatment',
            requestedAmount: finOffer.maxApprovedAmount,
            tenureMonths: finOffer.tenureMonths?.[0] || 12,
            monthlyEstimatedEmi: finOffer.monthlyEstimatedEmi || Math.round(finOffer.maxApprovedAmount / 12),
            status: 'UNDER_REVIEW',
            notes: dto?.notes || 'Patient accepted verified financing offer terms. Underwriting review initiated.',
          });
          return this.mapApplicationToDto(created);
        }
      } catch (err: any) {
        if (err instanceof BadRequestException || err instanceof ForbiddenException || err instanceof ConflictException) {
          throw err;
        }
      }
    }

    // 2. Check existing FinancingApplication
    let app = await this.financingRepo.findApplicationById(offerId);
    if (app) {
      if (app.userId !== userId) {
        throw new ForbiddenException('You do not have permission to accept this financing offer');
      }
      if (app.status === 'REJECTED' || app.status === 'DISBURSED') {
        throw new BadRequestException(`Cannot accept financing offer in '${app.status}' status`);
      }
      const updated = await this.financingRepo.updateApplicationStatus(
        app.id,
        'UNDER_REVIEW',
        'Patient accepted financing offer terms. Underwriting review in progress.',
      );
      return this.mapApplicationToDto(updated!);
    }

    // 3. Check catalog FinancingOption
    const option = await this.financingRepo.getOptionById(offerId);
    if (!option) {
      throw new NotFoundException(`Financing offer '${offerId}' not found`);
    }

    const created = await this.financingRepo.createApplication({
      userId,
      optionId: option.id,
      partnerName: option.partnerName,
      treatmentName: 'General Healthcare Service',
      requestedAmount: option.minAmount,
      tenureMonths: option.tenureMonths[0],
      monthlyEstimatedEmi: Math.round(option.minAmount / option.tenureMonths[0]),
      status: 'UNDER_REVIEW',
      notes: 'Patient accepted pre-approved financing offer terms. Underwriting review initiated.',
    });
    return this.mapApplicationToDto(created);
  }

  async rejectOffer(offerId: string, userId: string, reason?: string): Promise<any> {
    // 1. Check verified FinancingOffer
    if (this.treatmentOfferService) {
      try {
        const finOffer = await this.treatmentOfferService.getFinancingOfferById(userId, offerId);
        if (finOffer) {
          if (finOffer.status === 'REJECTED') {
            throw new BadRequestException('Financing offer is already rejected');
          }
          const created = await this.financingRepo.createApplication({
            userId,
            optionId: finOffer.id,
            partnerName: finOffer.partnerName,
            treatmentName: finOffer.treatmentOfferNumber ? `Treatment Offer ${finOffer.treatmentOfferNumber}` : 'Clinical Treatment',
            requestedAmount: finOffer.maxApprovedAmount,
            tenureMonths: finOffer.tenureMonths?.[0] || 12,
            monthlyEstimatedEmi: finOffer.monthlyEstimatedEmi || Math.round(finOffer.maxApprovedAmount / 12),
            status: 'REJECTED',
            notes: reason || 'Patient declined verified financing offer',
          });
          return this.mapApplicationToDto(created);
        }
      } catch (err: any) {
        if (err instanceof BadRequestException || err instanceof ForbiddenException || err instanceof ConflictException) {
          throw err;
        }
      }
    }

    // 2. Check existing FinancingApplication
    let app = await this.financingRepo.findApplicationById(offerId);
    if (app) {
      if (app.userId !== userId) {
        throw new ForbiddenException('You do not have permission to reject this financing offer');
      }
      if (app.status === 'REJECTED') {
        throw new BadRequestException('Financing offer is already rejected');
      }
      if (app.status === 'DISBURSED') {
        throw new BadRequestException('Cannot reject a disbursed financing application');
      }
      const updated = await this.financingRepo.updateApplicationStatus(
        app.id,
        'REJECTED',
        reason || 'Patient declined financing offer',
      );
      return this.mapApplicationToDto(updated!);
    }

    // 3. Check catalog FinancingOption
    const option = await this.financingRepo.getOptionById(offerId);
    if (!option) {
      throw new NotFoundException(`Financing offer '${offerId}' not found`);
    }

    const created = await this.financingRepo.createApplication({
      userId,
      optionId: option.id,
      partnerName: option.partnerName,
      treatmentName: 'General Healthcare Service',
      requestedAmount: option.minAmount,
      tenureMonths: option.tenureMonths[0],
      monthlyEstimatedEmi: Math.round(option.minAmount / option.tenureMonths[0]),
      status: 'REJECTED',
      notes: reason || 'Patient declined pre-approved financing offer',
    });
    return this.mapApplicationToDto(created);
  }

  // ─── Admin Financing Package Management ────────────────────────────────────

  async getAllPackages(): Promise<any[]> {
    if (!this.db) return [];
    try {
      return await (this.db as any).financingPackage.findMany({
        orderBy: { createdAt: 'desc' },
      });
    } catch {
      return [];
    }
  }

  async createPackage(dto: any): Promise<any> {
    if (!this.db) throw new ConflictException('Database connection unavailable');
    const existing = await (this.db as any).financingPackage.findUnique({
      where: { code: dto.code },
    });
    if (existing) {
      throw new ConflictException(`Financing package code '${dto.code}' already exists`);
    }

    return (this.db as any).financingPackage.create({
      data: {
        code: dto.code,
        name: dto.name,
        provider: dto.provider,
        description: dto.description || null,
        apr: dto.apr !== undefined ? Number(dto.apr) : 0,
        minDownPaymentPercent: dto.minDownPaymentPercent !== undefined ? Number(dto.minDownPaymentPercent) : 10,
        maxLoanMultiplier: dto.maxLoanMultiplier !== undefined ? Number(dto.maxLoanMultiplier) : 1.5,
        minCreditScore: dto.minCreditScore !== undefined ? Number(dto.minCreditScore) : 600,
        tenureMonths: dto.tenureMonths || [6, 12, 24],
        processingFee: dto.processingFee !== undefined ? Number(dto.processingFee) : 0,
        facilityId: dto.facilityId || null,
        isActive: dto.isActive !== undefined ? Boolean(dto.isActive) : true,
      },
    });
  }

  async updatePackage(id: string, dto: any): Promise<any> {
    if (!this.db) throw new ConflictException('Database connection unavailable');
    const pkg = await (this.db as any).financingPackage.findUnique({
      where: { id },
    });
    if (!pkg) throw new NotFoundException(`Financing package '${id}' not found`);

    return (this.db as any).financingPackage.update({
      where: { id },
      data: {
        name: dto.name !== undefined ? dto.name : undefined,
        provider: dto.provider !== undefined ? dto.provider : undefined,
        description: dto.description !== undefined ? dto.description : undefined,
        apr: dto.apr !== undefined ? Number(dto.apr) : undefined,
        minDownPaymentPercent: dto.minDownPaymentPercent !== undefined ? Number(dto.minDownPaymentPercent) : undefined,
        maxLoanMultiplier: dto.maxLoanMultiplier !== undefined ? Number(dto.maxLoanMultiplier) : undefined,
        minCreditScore: dto.minCreditScore !== undefined ? Number(dto.minCreditScore) : undefined,
        tenureMonths: dto.tenureMonths !== undefined ? dto.tenureMonths : undefined,
        processingFee: dto.processingFee !== undefined ? Number(dto.processingFee) : undefined,
        facilityId: dto.facilityId !== undefined ? dto.facilityId : undefined,
        isActive: dto.isActive !== undefined ? Boolean(dto.isActive) : undefined,
      },
    });
  }

  async togglePackageStatus(id: string, isActive: boolean): Promise<any> {
    return this.updatePackage(id, { isActive });
  }

  async deletePackage(id: string): Promise<any> {
    if (!this.db) throw new ConflictException('Database connection unavailable');
    const pkg = await (this.db as any).financingPackage.findUnique({ where: { id } });
    if (!pkg) throw new NotFoundException(`Financing package '${id}' not found`);

    // Check if in use
    try {
      const inUseOffers = await (this.db as any).financingOffer.count({
        where: { packageCode: pkg.code },
      });
      if (inUseOffers > 0) {
        throw new ConflictException(
          `Cannot delete financing package '${pkg.code}': Assigned to ${inUseOffers} active financing offers. Please deactivate instead.`,
        );
      }
    } catch {}

    await (this.db as any).financingPackage.delete({ where: { id } });
    return { success: true, message: `Financing package '${pkg.code}' deleted successfully.` };
  }

  // ─── Dynamic Patient Treatment Financing Flow ──────────────────────────────

  private mapAgreement(a: any) {
    return {
      id: a.id,
      confirmationReference: a.confirmationReference,
      userId: a.userId,
      patientProfileId: a.patientProfileId,
      patientName: a.patientName,
      procedureId: a.procedureId,
      procedureCode: a.procedureCode,
      procedureName: a.procedureName,
      procedureCategory: a.procedureCategory,
      facilityId: a.facilityId,
      facilityName: a.facilityName,
      packageId: a.packageId,
      packageCode: a.packageCode,
      packageName: a.packageName,
      financingProvider: a.financingProvider,
      offerId: a.offerId || null,
      offerNumber: a.offerNumber || null,
      offerDiscountAmount: Number(a.offerDiscountAmount),
      currency: a.currency,
      standardCharge: Number(a.standardCharge),
      facilityAdjustedCharge: Number(a.facilityAdjustedCharge),
      discountedTreatmentCost: Number(a.discountedTreatmentCost),
      apr: Number(a.apr),
      processingFee: Number(a.processingFee),
      downPaymentPercent: Number(a.downPaymentPercent),
      downPaymentAmount: Number(a.downPaymentAmount),
      financedPrincipal: Number(a.financedPrincipal),
      tenureMonths: a.tenureMonths,
      estimatedMonthlyInstallment: Number(a.estimatedMonthlyInstallment),
      totalFinancingInterest: Number(a.totalFinancingInterest),
      totalRepayment: Number(a.totalRepayment),
      totalPatientPayable: Number(a.totalPatientPayable),
      status: a.status,
      termsType: 'CONFIRMED_ACCEPTANCE_PENDING_REVIEW',
      termsSummary: a.termsSummary,
      acceptedAt: a.acceptedAt instanceof Date ? a.acceptedAt.toISOString() : new Date(a.acceptedAt).toISOString(),
    };
  }

  async getFinancingCatalogue(userId: string) {
    if (!this.db) {
      throw new ConflictException('Database connection unavailable');
    }
    const now = new Date();
    const db = this.db as any;

    const [procedures, facilities, facilityPrices, packages, patientOffers] = await Promise.all([
      db.procedureCatalogue.findMany({
        where: { status: 'ACTIVE' },
        orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      }),
      db.facility.findMany({
        where: {
          isDeleted: false,
          verificationStatus: { not: 'REJECTED' },
        },
        select: {
          id: true,
          name: true,
          facilityCode: true,
          facilityType: true,
          city: true,
          state: true,
          billingCurrency: true,
          verificationStatus: true,
        },
        orderBy: [{ verificationStatus: 'desc' }, { name: 'asc' }],
      }),
      db.facilityProcedurePrice.findMany({
        where: {
          isActive: true,
          effectiveFrom: { lte: now },
          OR: [{ effectiveTo: null }, { effectiveTo: { gte: now } }],
        },
        orderBy: { effectiveFrom: 'desc' },
      }),
      db.financingPackage.findMany({
        where: { isActive: true },
        orderBy: [{ apr: 'asc' }, { name: 'asc' }],
      }),
      db.treatmentOffer.findMany({
        where: {
          patient: { userId },
          validUntil: { gte: now },
          status: { in: ['DISPATCHED', 'PATIENT_REVIEWING', 'RATIFIED_ACCEPTED'] },
        },
        select: {
          id: true,
          offerNumber: true,
          facilityId: true,
          clinicalIndication: true,
          grossEstimate: true,
          discountAmount: true,
          netPayable: true,
          currency: true,
          status: true,
          validUntil: true,
        },
        orderBy: { createdAt: 'desc' },
      }),
    ]);

    return {
      procedures: procedures.map((p: any) => ({
        id: p.id,
        code: p.code,
        name: p.name,
        category: p.category,
        description: p.description || '',
        standardCharge: Number(p.standardCharge),
        currency: p.currency || 'USD',
        status: p.status,
      })),
      facilities: facilities.map((f: any) => ({
        id: f.id,
        name: f.name,
        facilityCode: f.facilityCode,
        facilityType: f.facilityType,
        city: f.city,
        state: f.state,
        billingCurrency: f.billingCurrency || 'USD',
        verificationStatus: f.verificationStatus,
      })),
      facilityPrices: facilityPrices.map((fp: any) => ({
        id: fp.id,
        procedureId: fp.procedureId,
        facilityId: fp.facilityId,
        price: Number(fp.price),
        currency: fp.currency || 'USD',
        effectiveFrom: fp.effectiveFrom instanceof Date ? fp.effectiveFrom.toISOString() : fp.effectiveFrom,
        effectiveTo: fp.effectiveTo ? (fp.effectiveTo instanceof Date ? fp.effectiveTo.toISOString() : fp.effectiveTo) : null,
        isActive: fp.isActive,
      })),
      packages: packages.map((pkg: any) => ({
        id: pkg.id,
        code: pkg.code,
        name: pkg.name,
        provider: pkg.provider,
        description: pkg.description || '',
        apr: Number(pkg.apr),
        minDownPaymentPercent: Number(pkg.minDownPaymentPercent),
        maxLoanMultiplier: Number(pkg.maxLoanMultiplier),
        minCreditScore: Number(pkg.minCreditScore),
        tenureMonths: pkg.tenureMonths || [6, 12, 24],
        processingFee: Number(pkg.processingFee),
        facilityId: pkg.facilityId || null,
        isActive: pkg.isActive,
      })),
      applicableOffers: patientOffers.map((o: any) => ({
        id: o.id,
        offerNumber: o.offerNumber,
        facilityId: o.facilityId,
        clinicalIndication: o.clinicalIndication,
        grossEstimate: Number(o.grossEstimate),
        discountAmount: Number(o.discountAmount),
        netPayable: Number(o.netPayable),
        currency: o.currency,
        status: o.status,
        validUntil: o.validUntil instanceof Date ? o.validUntil.toISOString() : o.validUntil,
      })),
    };
  }

  async calculatePlan(userId: string, dto: CalculateFinancingPlanDto) {
    if (!this.db) {
      throw new ConflictException('Database connection unavailable');
    }
    const now = new Date();
    const db = this.db as any;

    const procedure = await db.procedureCatalogue.findUnique({
      where: { code: dto.procedureCode.trim() },
    });
    if (!procedure || procedure.status !== 'ACTIVE') {
      throw new BadRequestException(`Procedure '${dto.procedureCode}' is not active or does not exist`);
    }

    const facility = await db.facility.findFirst({
      where: {
        id: dto.facilityId,
        isDeleted: false,
        verificationStatus: { not: 'REJECTED' },
      },
    });
    if (!facility) {
      throw new BadRequestException(`Facility '${dto.facilityId}' is not active or does not exist`);
    }

    const override = await db.facilityProcedurePrice.findFirst({
      where: {
        procedureId: procedure.id,
        facilityId: facility.id,
        isActive: true,
        effectiveFrom: { lte: now },
        OR: [{ effectiveTo: null }, { effectiveTo: { gte: now } }],
      },
      orderBy: { effectiveFrom: 'desc' },
    });

    const procCurrency = (procedure.currency || 'USD').toUpperCase();
    const effectiveCurrency = (override?.currency || procCurrency).toUpperCase();
    if (override && effectiveCurrency !== procCurrency) {
      throw new BadRequestException(
        `Currency mismatch between procedure (${procCurrency}) and facility chargemaster (${effectiveCurrency})`,
      );
    }

    const pkg = await db.financingPackage.findFirst({
      where: {
        OR: [{ id: dto.packageId }, { code: dto.packageId }],
      },
    });
    if (!pkg || !pkg.isActive) {
      throw new BadRequestException('Selected financing package is inactive or unavailable');
    }
    if (pkg.facilityId && pkg.facilityId !== facility.id) {
      throw new BadRequestException('Selected financing package is not eligible for this facility');
    }

    const tenureMonths = Number(dto.tenureMonths);
    const availableTenures: number[] = Array.isArray(pkg.tenureMonths) ? pkg.tenureMonths : [];
    if (!availableTenures.includes(tenureMonths)) {
      throw new BadRequestException(
        `Selected tenure (${tenureMonths} months) is not available for package '${pkg.name}'`,
      );
    }

    let selectedOffer: any = null;
    let offerDiscountAmount = 0;
    if (dto.offerId) {
      selectedOffer = await db.treatmentOffer.findUnique({
        where: { id: dto.offerId },
        include: { patient: { select: { userId: true } } },
      });
      if (!selectedOffer) {
        throw new NotFoundException(`Offer '${dto.offerId}' not found`);
      }
      if (selectedOffer.patient?.userId !== userId) {
        throw new ForbiddenException('You do not have permission to apply this offer');
      }
      if (new Date(selectedOffer.validUntil) < now) {
        throw new BadRequestException('Selected offer has expired');
      }
      if ((selectedOffer.currency || '').toUpperCase() !== effectiveCurrency) {
        throw new BadRequestException(
          `Offer currency (${selectedOffer.currency}) does not match facility charge currency (${effectiveCurrency})`,
        );
      }
      if (selectedOffer.facilityId && selectedOffer.facilityId !== facility.id) {
        throw new BadRequestException('Selected offer is not valid for this facility');
      }
      offerDiscountAmount = Number(selectedOffer.discountAmount || 0);
    }

    const facilityAdjustedCharge = override ? Number(override.price) : Number(procedure.standardCharge);
    const calc = calculateFinancingBreakdown({
      standardCharge: Number(procedure.standardCharge),
      facilityAdjustedCharge,
      offerDiscountAmount,
      downPaymentPercent: Number(pkg.minDownPaymentPercent),
      processingFee: Number(pkg.processingFee),
      apr: Number(pkg.apr),
      tenureMonths,
      currency: effectiveCurrency,
    });

    return {
      termsType: 'ESTIMATED',
      disclaimer:
        'Estimated financing terms based on current Admin catalogue and chargemaster rates. Subject to explicit patient acceptance; does not constitute lender approval or funds disbursement.',
      procedure: {
        id: procedure.id,
        code: procedure.code,
        name: procedure.name,
        category: procedure.category,
        description: procedure.description || '',
      },
      facility: {
        id: facility.id,
        name: facility.name,
        facilityCode: facility.facilityCode,
        isOverrideApplied: Boolean(override),
      },
      package: {
        id: pkg.id,
        code: pkg.code,
        name: pkg.name,
        provider: pkg.provider,
        availableTenures,
      },
      offer: selectedOffer
        ? {
            id: selectedOffer.id,
            offerNumber: selectedOffer.offerNumber,
            discountAmount: calc.offerDiscountAmount,
          }
        : null,
      breakdown: calc,
    };
  }

  async acceptFinancingAgreement(userId: string, dto: AcceptFinancingAgreementDto) {
    if (!this.db) {
      throw new ConflictException('Database connection unavailable');
    }
    if (!dto.patientConfirmed) {
      throw new BadRequestException('Explicit patient confirmation is required to accept this financing plan');
    }
    const idempotencyKey = dto.idempotencyKey?.trim();
    if (!idempotencyKey) {
      throw new BadRequestException('idempotencyKey is required');
    }
    const db = this.db as any;

    const existingByKey = await db.financingAgreement.findUnique({
      where: { idempotencyKey },
    });
    if (existingByKey) {
      if (existingByKey.userId !== userId) {
        throw new ConflictException('Idempotency key belongs to another user');
      }
      return this.mapAgreement(existingByKey);
    }

    const plan = await this.calculatePlan(userId, dto);
    const b = plan.breakdown;

    const profile = await db.patientProfile.findFirst({
      where: { userId },
      include: { user: { select: { email: true, phone: true } } },
    });
    const patientName =
      profile && (profile.firstName || profile.lastName)
        ? `${profile.firstName || ''} ${profile.lastName || ''}`.trim()
        : profile?.user?.email || profile?.user?.phone || 'CareID Patient';

    const now = new Date();
    const dateStamp = `${now.getUTCFullYear()}${String(now.getUTCMonth() + 1).padStart(2, '0')}${String(
      now.getUTCDate(),
    ).padStart(2, '0')}`;
    const confirmationReference = `FIN-${dateStamp}-${randomBytes(3).toString('hex').toUpperCase()}`;
    const termsSummary = `${plan.package.provider} ${plan.package.name} (${b.apr}% APR, ${b.tenureMonths} mo, Down Payment ${b.currency} ${b.downPaymentAmount.toFixed(2)}, Est. Monthly ${b.currency} ${b.estimatedMonthlyInstallment.toFixed(2)})`;

    const created = await db.$transaction(async (tx: any) => {
      const again = await tx.financingAgreement.findUnique({
        where: { idempotencyKey },
      });
      if (again) {
        return again;
      }
      return tx.financingAgreement.create({
        data: {
          confirmationReference,
          idempotencyKey,
          userId,
          patientProfileId: profile?.id || null,
          patientName,
          procedureId: plan.procedure.id,
          procedureCode: plan.procedure.code,
          procedureName: plan.procedure.name,
          procedureCategory: plan.procedure.category,
          facilityId: plan.facility.id,
          facilityName: plan.facility.name,
          packageId: plan.package.id,
          packageCode: plan.package.code,
          packageName: plan.package.name,
          financingProvider: plan.package.provider,
          offerId: plan.offer?.id || null,
          offerNumber: plan.offer?.offerNumber || null,
          offerDiscountAmount: b.offerDiscountAmount,
          currency: b.currency,
          standardCharge: b.standardCharge,
          facilityAdjustedCharge: b.facilityAdjustedCharge,
          discountedTreatmentCost: b.discountedTreatmentCost,
          apr: b.apr,
          processingFee: b.processingFee,
          downPaymentPercent: b.downPaymentPercent,
          downPaymentAmount: b.downPaymentAmount,
          financedPrincipal: b.financedPrincipal,
          tenureMonths: b.tenureMonths,
          estimatedMonthlyInstallment: b.estimatedMonthlyInstallment,
          totalFinancingInterest: b.totalFinancingInterest,
          totalRepayment: b.totalRepayment,
          totalPatientPayable: b.totalPatientPayable,
          status: 'ACCEPTED_PENDING_REVIEW',
          termsSummary,
          acceptedAt: now,
        },
      });
    });

    return this.mapAgreement(created);
  }

  async getPatientAgreements(userId: string) {
    if (!this.db) return [];
    const list = await (this.db as any).financingAgreement.findMany({
      where: { userId },
      orderBy: { acceptedAt: 'desc' },
    });
    return list.map((a: any) => this.mapAgreement(a));
  }

  async getPatientAgreementById(userId: string, id: string) {
    if (!this.db) {
      throw new NotFoundException(`Financing agreement '${id}' not found`);
    }
    const agreement = await (this.db as any).financingAgreement.findUnique({
      where: { id },
    });
    if (!agreement) {
      throw new NotFoundException(`Financing agreement '${id}' not found`);
    }
    if (agreement.userId !== userId) {
      throw new ForbiddenException('You do not have permission to access this financing agreement');
    }
    return this.mapAgreement(agreement);
  }

  async generateConfirmationPdf(userId: string, id: string) {
    const agreement = await this.getPatientAgreementById(userId, id);
    const buffer = FinancingPdfBuilder.buildConfirmationPdf(agreement);
    const safeRef = agreement.confirmationReference.replace(/[^A-Za-z0-9_-]/g, '');
    return {
      buffer,
      filename: `careid-financing-${safeRef}.pdf`,
      agreement,
    };
  }
}

