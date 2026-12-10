import * as crypto from 'crypto';
import {
  Injectable,
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  ConflictException,
  Inject,
  Optional,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { ClearanceService } from '@modules/clearance/clearance.service';
import { SmsGatewayService } from '@modules/notifications/infrastructure/sms-gateway.service';
import { ClinicalDataSanitizer } from '../../domain/clinical-data-sanitizer';
import { ITreatmentOfferRepository } from '../../domain/repositories/treatment-offer.repository.interface';
import {
  TreatmentOfferPdfAudience,
  TreatmentOfferPdfBuilder,
} from '../utils/treatment-offer-pdf.builder';
import {
  CreateTreatmentOfferDto,
  UpdateTreatmentOfferDto,
  DispatchTreatmentOfferDto,
  CancelTreatmentOfferDto,
  AcceptTreatmentOfferDto,
  RejectTreatmentOfferDto,
  TreatmentOfferQueryDto,
  TreatmentOfferSummaryDto,
  TreatmentOfferDetailDto,
  TreatmentOfferStatusResponseDto,
  FinancingOfferResponseDto,
  TreatmentOfferStatus,
  SubmitClinicalReviewDto,
  ClinicalReviewResponseDto,
  ClinicalReviewAction,
  SubmitClinicianAttestationDto,
  ClinicianAttestationResponseDto,
  FinancingPreviewDto,
  FinancingPreviewResponseDto,
  BindFinancingDto,
  ApproveDiscountDto,
  DiscountApprovalResponseDto,
  FacilityPricingRulesResponseDto,
  ResendOfferNotificationDto,
  ResendNotificationResponseDto,
} from '../../presentation/dto/treatment-offer.dto';

export interface ClinicalReviewEligibilityResult {
  eligible: boolean;
  status: ClinicalReviewAction;
  reason?: string;
  isOutdatedVersion?: boolean;
  offerVersion?: number;
  reviewedBy?: string;
  reviewerRole?: string;
  reviewerName?: string;
  reviewedAt?: string;
  comments?: string;
  reviewCriteria?: string[];
}

export const CONFIGURED_FINANCING_PARTNERS = [
  {
    partnerName: 'CareCredit Health',
    name: 'Zero-Cost Medical EMI',
    minAmount: 5000,
    maxAmount: 200000,
    supportedTenures: [3, 6, 9, 12],
    interestRate: 0,
    processingFee: 0,
    requiresCreditApproval: true,
  },
  {
    partnerName: 'MediLend Financial',
    name: 'Surgery & Inpatient Care Assist',
    minAmount: 25000,
    maxAmount: 1000000,
    supportedTenures: [12, 18, 24, 36],
    interestRate: 8.99,
    processingFee: 999,
    requiresCreditApproval: true,
  },
  {
    partnerName: 'HealthVault Direct',
    name: 'Diagnostics & Wellness Micro-Credit',
    minAmount: 1000,
    maxAmount: 50000,
    supportedTenures: [1, 2, 3, 6],
    interestRate: 0,
    processingFee: 0,
    requiresCreditApproval: false,
  },
];

@Injectable()
export class TreatmentOfferService {
  constructor(
    @Inject('ITreatmentOfferRepository')
    private readonly repo: ITreatmentOfferRepository,
    private readonly db: DatabaseService,
    @Optional() private readonly smsGatewayService?: SmsGatewayService,
    @Optional() private readonly clearanceService?: ClearanceService,
  ) {}

  private isAdmin(roles: string[]): boolean {
    return roles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r.toUpperCase()));
  }

  private isStaff(roles: string[]): boolean {
    return roles.some((r) => ['STAFF', 'FACILITY_ADMIN'].includes(r.toUpperCase()));
  }

  private async resolveStaffFacilities(userId: string): Promise<string[]> {
    const staff = await this.db.staffMember.findFirst({
      where: { userId, isDeleted: false },
      select: { primaryFacilityId: true, secondaryFacilityId: true },
    });
    if (!staff) {
      throw new ForbiddenException('Staff member profile not found for authenticated user');
    }
    return [staff.primaryFacilityId, staff.secondaryFacilityId].filter(Boolean) as string[];
  }

  private async resolveDoctorProfile(userId: string): Promise<string> {
    const doctor = await this.db.doctorProfile.findUnique({
      where: { userId },
      select: {
        id: true,
        isDeleted: true,
        verificationStatus: true,
        user: { select: { status: true } },
      },
    });
    if (!doctor || doctor.isDeleted) {
      throw new ForbiddenException('Access denied: Caller is not a registered doctor');
    }
    if (doctor.user?.status && doctor.user.status !== 'ACTIVE') {
      throw new ForbiddenException(`Access denied: Doctor user account is inactive (${doctor.user.status})`);
    }
    if (doctor.verificationStatus !== 'VERIFIED') {
      throw new ForbiddenException(
        `Access denied: Doctor account must have VERIFIED status to perform clinical operations (current status: ${doctor.verificationStatus})`,
      );
    }
    return doctor.id;
  }

  private async resolvePatientProfile(userId: string, roles: string[] = []): Promise<string> {
    const isFamilyMember = roles.some((r) => r.toUpperCase() === 'FAMILY_MEMBER');
    const patient = await this.db.patientProfile.findUnique({
      where: { userId },
      select: { id: true },
    });
    if (!patient) {
      if (isFamilyMember) {
        throw new ForbiddenException(
          'Family member / guardian access to treatment proposals is unsupported without an explicit verified dependent context. The patient must access and ratify their treatment proposal directly.',
        );
      }
      throw new NotFoundException('Patient profile not found for authenticated user');
    }
    return patient.id;
  }

  private toNumber(val: any): number {
    if (val === null || val === undefined) return 0;
    if (typeof val === 'number') return val;
    return Number(val.toString());
  }

  private mapSummary(o: any): TreatmentOfferSummaryDto {
    const validUntilDate = new Date(o.validUntil);
    let status = o.status as TreatmentOfferStatus;
    if (new Date() > validUntilDate && [TreatmentOfferStatus.DISPATCHED, TreatmentOfferStatus.PATIENT_REVIEWING].includes(status as any)) {
      status = TreatmentOfferStatus.EXPIRED;
    }

    const gross = this.toNumber(o.grossEstimate);
    const discount = this.toNumber(o.discountAmount);
    const discountPercent = gross > 0 ? Math.round((discount / gross) * 100 * 10) / 10 : 0;
    const primaryProc = o.procedures?.[0];

    return {
      id: o.id,
      offerNumber: o.offerNumber,
      doctorProfileId: o.doctorProfileId,
      doctorName: o.doctor?.fullName,
      patientProfileId: o.patientProfileId,
      patientName: o.patient ? `${o.patient.firstName || ''} ${o.patient.lastName || ''}`.trim() : undefined,
      facilityId: o.facilityId,
      facilityName: o.facility?.name,
      procedureCode: primaryProc?.procedureCode,
      procedureName: primaryProc?.procedureName,
      procedureCategory: primaryProc?.category,
      clinicalNotes: o.clinicalNotes || undefined,
      clinicalIndication: ClinicalDataSanitizer.parseClinicalIndication(
        o.clinicalIndication,
        o.procedures?.[0]?.procedureName,
      ).cleanClinicalIndication,
      grossEstimate: gross,
      discountAmount: discount,
      discountPercent,
      netPayable: this.toNumber(o.netPayable),
      currency: o.currency || 'PKR',
      financingEligible: Boolean(o.financingEligible),
      recommendedTenureMonths: o.recommendedTenureMonths || undefined,
      status,
      validUntil: validUntilDate.toISOString(),
      dispatchedAt: o.dispatchedAt ? new Date(o.dispatchedAt).toISOString() : undefined,
      patientViewedAt: o.patientViewedAt ? new Date(o.patientViewedAt).toISOString() : undefined,
      patientRespondedAt: o.patientRespondedAt ? new Date(o.patientRespondedAt).toISOString() : undefined,
      cancellationReason: o.cancellationReason || undefined,
      version: o.version || 1,
      createdAt: new Date(o.createdAt).toISOString(),
      updatedAt: new Date(o.updatedAt).toISOString(),
    };
  }

  private mapDetail(o: any): TreatmentOfferDetailDto {
    const summary = this.mapSummary(o);
    return {
      ...summary,
      encounterId: o.encounterId || undefined,
      clinicalNotes: o.clinicalNotes || undefined,
      termsAndConditions: o.termsAndConditions || undefined,
      patientResponseNotes: o.patientResponseNotes || undefined,
      procedures: (o.procedures || []).map((p: any) => ({
        id: p.id,
        procedureCode: p.procedureCode,
        procedureName: p.procedureName,
        category: p.category,
        quantity: p.quantity,
        unitCost: this.toNumber(p.unitCost),
        totalCost: this.toNumber(p.totalCost),
        isOptional: p.isOptional,
        sequenceOrder: p.sequenceOrder,
        clinicalJustification: p.clinicalJustification || undefined,
      })),
      history: (o.history || []).map((h: any) => ({
        id: h.id,
        previousStatus: h.previousStatus || undefined,
        newStatus: h.newStatus,
        action: h.action,
        performedBy: h.performedBy,
        performerRole: h.performerRole || undefined,
        notes: h.notes || undefined,
        createdAt: new Date(h.createdAt).toISOString(),
      })),
    };
  }

  private mapFinancingOffer(fo: any): FinancingOfferResponseDto {
    const maxAmount = this.toNumber(fo.maxApprovedAmount);
    const tenure = fo.tenureMonths && fo.tenureMonths.length > 0 ? fo.tenureMonths[0] : 12;
    const rate = this.toNumber(fo.interestRate);
    let monthlyEmi: number;
    if (rate === 0) {
      monthlyEmi = Math.round(maxAmount / tenure);
    } else {
      const r = rate / 12 / 100;
      monthlyEmi = Math.round((maxAmount * r * Math.pow(1 + r, tenure)) / (Math.pow(1 + r, tenure) - 1));
    }

    return {
      id: fo.id,
      offerNumber: fo.offerNumber,
      treatmentOfferId: fo.treatmentOfferId,
      treatmentOfferNumber: fo.treatmentOffer?.offerNumber,
      patientProfileId: fo.patientProfileId,
      partnerName: fo.partnerName,
      creditTier: fo.creditTier || undefined,
      maxApprovedAmount: maxAmount,
      minDownPayment: this.toNumber(fo.minDownPayment),
      tenureMonths: fo.tenureMonths,
      interestRate: rate,
      processingFee: this.toNumber(fo.processingFee),
      status: fo.status,
      expiresAt: fo.expiresAt && !isNaN(new Date(fo.expiresAt).getTime()) ? new Date(fo.expiresAt).toISOString() : new Date().toISOString(),
      monthlyEstimatedEmi: monthlyEmi,
      createdAt: fo.createdAt && !isNaN(new Date(fo.createdAt).getTime()) ? new Date(fo.createdAt).toISOString() : new Date().toISOString(),
      updatedAt: fo.updatedAt && !isNaN(new Date(fo.updatedAt).getTime()) ? new Date(fo.updatedAt).toISOString() : new Date().toISOString(),
    };
  }

  // ─── 1. Doctor Creates Treatment Offer Draft ──────────────────────────────
  async createOffer(userId: string, dto: CreateTreatmentOfferDto): Promise<TreatmentOfferDetailDto> {
    const doctorProfileId = await this.resolveDoctorProfile(userId);

    // Verify patient profile
    const patient = await this.db.patientProfile.findUnique({
      where: { id: dto.patientProfileId },
      select: { id: true },
    });
    if (!patient) {
      throw new NotFoundException(`Patient profile with ID '${dto.patientProfileId}' not found`);
    }

    // Verify facility
    const facility = await this.db.facility.findUnique({
      where: { id: dto.facilityId },
      select: { id: true },
    });
    if (!facility) {
      throw new NotFoundException(`Facility with ID '${dto.facilityId}' not found`);
    }

    // Verify doctor clinical privileges at facility
    const privilege = await this.db.doctorFacility.findFirst({
      where: {
        doctorId: doctorProfileId,
        facilityId: dto.facilityId,
        isActive: true,
      },
    });
    if (!privilege) {
      throw new ForbiddenException('Doctor does not have active clinical privileges at the specified facility');
    }

    // Verify procedures
    if (!dto.procedures || dto.procedures.length === 0) {
      throw new BadRequestException('At least one itemized procedure is required to create a treatment offer');
    }

    const validUntil = new Date(dto.validUntil);
    if (isNaN(validUntil.getTime()) || validUntil <= new Date()) {
      throw new BadRequestException('Valid-until date must be a valid future timestamp');
    }

    // Calculate gross estimate
    let grossEstimate = 0;
    const proceduresWithTotals = dto.procedures.map((p: any, idx: number) => {
      const q = p.quantity && p.quantity > 0 ? p.quantity : 1;
      const unit = p.unitCost >= 0 ? p.unitCost : 0;
      const total = Math.round(q * unit * 100) / 100;
      grossEstimate += total;
      return {
        procedureCode: p.procedureCode,
        procedureName: p.procedureName,
        category: p.category,
        quantity: q,
        unitCost: unit,
        totalCost: total,
        isOptional: Boolean(p.isOptional),
        sequenceOrder: idx,
        clinicalJustification: p.clinicalJustification,
      };
    });

    let maxDiscountPercent = 30;
    let defaultCurrency = 'USD';
    let facilityCurrency = 'USD';
    let facilityPolicy = 'REQUIRE_EXPLICIT_PRICE';

    try {
      const maxConf = await (this.db as any).systemConfiguration.findUnique({
        where: { key: 'DISCOUNT_MAX_DOCTOR_PERCENT' },
      });
      if (maxConf?.value) maxDiscountPercent = Number(maxConf.value);

      const currConf = await (this.db as any).systemConfiguration.findUnique({
        where: { key: 'FINANCIAL_DEFAULT_CURRENCY' },
      });
      if (currConf?.value) defaultCurrency = currConf.value;
      facilityCurrency = defaultCurrency;

      if (dto.facilityId) {
        const fac = await (this.db as any).facility.findUnique({
          where: { id: dto.facilityId },
        });
        if (fac) {
          if (fac.billingCurrency) facilityCurrency = fac.billingCurrency;
          if (fac.unconfiguredPricingPolicy) facilityPolicy = fac.unconfiguredPricingPolicy;
        }
      }
    } catch {}

    // Currency Protection: Enforce facility-specific billing currency
    const requestedCurrency = (dto as any).currency ? (dto as any).currency.toUpperCase().trim() : facilityCurrency;
    if (requestedCurrency !== facilityCurrency) {
      throw new BadRequestException(
        `Currency mismatch: Facility operates in ${facilityCurrency}, but offer was submitted with currency ${requestedCurrency}.`
      );
    }

    // Facility Pricing Precedence & Fallback Policy Enforcement
    if (this.db && dto.facilityId && dto.procedures) {
      for (const p of dto.procedures) {
        const pCode = p.procedureCode;
        if (!pCode) continue;

        const proc = await (this.db as any).procedureCatalogue.findFirst({
          where: { code: pCode },
        });

        const override = proc
          ? await (this.db as any).facilityProcedurePrice.findFirst({
              where: {
                facilityId: dto.facilityId,
                procedureId: proc.id,
                isActive: true,
                effectiveFrom: { lte: new Date() },
                OR: [{ effectiveTo: null }, { effectiveTo: { gte: new Date() } }],
              },
            })
          : null;

        if (!override) {
          if (facilityPolicy === 'REQUIRE_EXPLICIT_PRICE') {
            throw new BadRequestException(
              `Procedure '${pCode}' does not have an approved explicit facility chargemaster price. Facility policy requires explicit configuration before offer submission.`
            );
          } else if (facilityPolicy === 'ALLOW_COMPATIBLE_CATALOGUE') {
            const procCur = (proc as any)?.currency || 'USD';
            if (procCur !== facilityCurrency) {
              throw new BadRequestException(
                `Currency incompatibility for procedure '${pCode}': Catalogue currency is ${procCur} but facility bills in ${facilityCurrency}. Explicit override required.`
              );
            }
          }
        }
      }
    }

    const discount = dto.discountAmount && dto.discountAmount > 0 ? dto.discountAmount : 0;
    if (discount > grossEstimate) {
      throw new BadRequestException('Discount amount cannot exceed gross procedure estimate');
    }
    if (grossEstimate > 0 && discount > 0) {
      const discountPercent = (discount / grossEstimate) * 100;
      if (discountPercent > maxDiscountPercent) {
        throw new BadRequestException(`Discount cannot exceed maximum ceiling of ${maxDiscountPercent}%`);
      }
    }
    const netPayable = Math.round((grossEstimate - discount) * 100) / 100;

    const tempNumber = `DRAFT-${Date.now().toString(36).toUpperCase()}`;

    const offer = await this.repo.createOffer({
      offerNumber: tempNumber,
      doctorProfileId,
      patientProfileId: dto.patientProfileId,
      facilityId: dto.facilityId,
      encounterId: dto.encounterId,
      clinicalIndication: ClinicalDataSanitizer.parseClinicalIndication(
        dto.clinicalIndication,
        dto.procedures?.[0]?.procedureName,
      ).cleanClinicalIndication,
      grossEstimate,
      discountAmount: discount,
      netPayable,
      currency: facilityCurrency,
      financingEligible: Boolean(dto.financingEligible),
      recommendedTenureMonths: dto.recommendedTenureMonths,
      validUntil,
      clinicalNotes: dto.clinicalNotes,
      termsAndConditions: dto.termsAndConditions,
      procedures: proceduresWithTotals,
      createdById: userId,
      performerRole: 'DOCTOR',
    });

    return this.mapDetail(offer);
  }

  // ─── 2. Doctor Lists Authored Treatment Offers ────────────────────────────
  async getDoctorOffers(
    userId: string,
    query: TreatmentOfferQueryDto,
    roles: string[] = [],
  ): Promise<{ data: TreatmentOfferSummaryDto[]; total: number; page: number; limit: number }> {
    const page = query.page && query.page > 0 ? Number(query.page) : 1;
    const limit = query.limit && query.limit > 0 ? Number(query.limit) : 20;

    if (this.isAdmin(roles)) {
      const where: any = {};
      if (query.status) where.status = query.status;
      if (query.patientId) where.patientProfileId = query.patientId;
      if (query.search) {
        where.OR = [
          { offerNumber: { contains: query.search, mode: 'insensitive' } },
          { clinicalIndication: { contains: query.search, mode: 'insensitive' } },
        ];
      }
      const [items, total] = await Promise.all([
        this.db.treatmentOffer.findMany({
          where,
          include: {
            doctor: { select: { id: true, fullName: true, primarySpecialization: true } },
            patient: { select: { id: true, firstName: true, lastName: true, patientNumber: true } },
            facility: { select: { id: true, name: true, city: true } },
          },
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * limit,
          take: limit,
        }),
        this.db.treatmentOffer.count({ where }),
      ]);
      return {
        data: items.map((i) => this.mapSummary(i)),
        total,
        page,
        limit,
      };
    }

    if (this.isStaff(roles)) {
      const staffFacilities = await this.resolveStaffFacilities(userId);
      const where: any = { facilityId: { in: staffFacilities } };
      if (query.status) where.status = query.status;
      if (query.patientId) where.patientProfileId = query.patientId;
      if (query.search) {
        where.OR = [
          { offerNumber: { contains: query.search, mode: 'insensitive' } },
          { clinicalIndication: { contains: query.search, mode: 'insensitive' } },
        ];
      }
      const [items, total] = await Promise.all([
        this.db.treatmentOffer.findMany({
          where,
          include: {
            doctor: { select: { id: true, fullName: true, primarySpecialization: true } },
            patient: { select: { id: true, firstName: true, lastName: true, patientNumber: true } },
            facility: { select: { id: true, name: true, city: true } },
          },
          orderBy: { createdAt: 'desc' },
          skip: (page - 1) * limit,
          take: limit,
        }),
        this.db.treatmentOffer.count({ where }),
      ]);
      return {
        data: items.map((i) => this.mapSummary(i)),
        total,
        page,
        limit,
      };
    }

    const doctorProfileId = await this.resolveDoctorProfile(userId);
    const res = await this.repo.findOffersForDoctor(doctorProfileId, {
      status: query.status,
      patientId: query.patientId,
      search: query.search,
      page,
      limit,
    });

    return {
      data: res.items.map((i) => this.mapSummary(i)),
      total: res.total,
      page,
      limit,
    };
  }

  // ─── 3. Doctor Reads Treatment Offer Details ──────────────────────────────
  async getDoctorOfferById(userId: string, offerId: string, roles: string[] = []): Promise<TreatmentOfferDetailDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (!this.isAdmin(roles)) {
      if (this.isStaff(roles)) {
        const staffFacilities = await this.resolveStaffFacilities(userId);
        if (!staffFacilities.includes(offer.facilityId)) {
          throw new ForbiddenException('Access denied: You are not authorized to view treatment offers for this facility');
        }
      } else {
        const doctorProfileId = await this.resolveDoctorProfile(userId);
        if (offer.doctorProfileId !== doctorProfileId) {
          throw new ForbiddenException('You do not have permission to view this treatment offer');
        }
      }
    }

    // Check expiration on read
    if (new Date() > new Date(offer.validUntil) && [TreatmentOfferStatus.DISPATCHED, TreatmentOfferStatus.PATIENT_REVIEWING].includes(offer.status)) {
      const expired = await this.repo.expireOffer(offer.id);
      return this.mapDetail(expired);
    }

    return this.mapDetail(offer);
  }

  // ─── 4. Doctor Updates Draft Treatment Offer ──────────────────────────────
  async updateOffer(userId: string, offerId: string, dto: UpdateTreatmentOfferDto): Promise<TreatmentOfferDetailDto> {
    const doctorProfileId = await this.resolveDoctorProfile(userId);
    const existing = await this.repo.findOfferById(offerId);
    if (!existing) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (existing.doctorProfileId !== doctorProfileId) {
      throw new ForbiddenException('You can only edit your own treatment offers');
    }

    if (existing.status !== TreatmentOfferStatus.DRAFT) {
      throw new ConflictException(`Cannot edit offer in '${existing.status}' status. Only DRAFT offers can be edited.`);
    }

    let grossEstimate = this.toNumber(existing.grossEstimate);
    let proceduresWithTotals: any = undefined;

    if (dto.procedures) {
      if (dto.procedures.length === 0) {
        throw new BadRequestException('Procedures list cannot be empty');
      }
      grossEstimate = 0;
      proceduresWithTotals = dto.procedures.map((p: any, idx: number) => {
        const q = p.quantity && p.quantity > 0 ? p.quantity : 1;
        const unit = p.unitCost >= 0 ? p.unitCost : 0;
        const total = Math.round(q * unit * 100) / 100;
        grossEstimate += total;
        return {
          procedureCode: p.procedureCode,
          procedureName: p.procedureName,
          category: p.category,
          quantity: q,
          unitCost: unit,
          totalCost: total,
          isOptional: Boolean(p.isOptional),
          sequenceOrder: idx,
          clinicalJustification: p.clinicalJustification,
        };
      });
    }

    const discount = dto.discountAmount !== undefined ? dto.discountAmount : this.toNumber(existing.discountAmount);
    if (discount > grossEstimate) {
      throw new BadRequestException('Discount amount cannot exceed gross procedure estimate');
    }
    if (grossEstimate > 0 && discount > 0) {
      const discountPercent = (discount / grossEstimate) * 100;
      if (discountPercent > 30) {
        throw new BadRequestException('Discount cannot exceed maximum ceiling of 30%');
      }
    }
    const netPayable = Math.round((grossEstimate - discount) * 100) / 100;

    let validUntil: Date | undefined = undefined;
    if (dto.validUntil) {
      validUntil = new Date(dto.validUntil);
      if (isNaN(validUntil.getTime()) || validUntil <= new Date()) {
        throw new BadRequestException('Valid-until date must be a valid future timestamp');
      }
    }

    const updated = await this.repo.updateOffer(offerId, {
      clinicalIndication: dto.clinicalIndication !== undefined
        ? ClinicalDataSanitizer.parseClinicalIndication(
            dto.clinicalIndication,
            dto.procedures?.[0]?.procedureName,
          ).cleanClinicalIndication
        : undefined,
      grossEstimate,
      discountAmount: discount,
      netPayable,
      financingEligible: dto.financingEligible,
      recommendedTenureMonths: dto.recommendedTenureMonths,
      validUntil,
      clinicalNotes: dto.clinicalNotes,
      termsAndConditions: dto.termsAndConditions,
      procedures: proceduresWithTotals,
      updatedById: userId,
      performerRole: 'DOCTOR',
      expectedVersion: dto.expectedVersion,
    });

    return this.mapDetail(updated);
  }

  // ─── 5. Doctor Dispatches Treatment Offer ─────────────────────────────────
  async dispatchOffer(userId: string, offerId: string, dto?: DispatchTreatmentOfferDto): Promise<TreatmentOfferDetailDto> {
    const doctorProfileId = await this.resolveDoctorProfile(userId);
    const existing = await this.repo.findOfferById(offerId);
    if (!existing) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (existing.doctorProfileId !== doctorProfileId) {
      throw new ForbiddenException('You can only dispatch your own treatment offers');
    }

    if (existing.status !== TreatmentOfferStatus.DRAFT) {
      throw new ConflictException(`Offer cannot be dispatched from status '${existing.status}'. Must be DRAFT.`);
    }

    if (dto?.expectedVersion !== undefined && existing.version !== dto.expectedVersion) {
      throw new ConflictException('The treatment offer was modified concurrently by another session. Please refresh.');
    }

    if (new Date() >= new Date(existing.validUntil)) {
      throw new BadRequestException('Cannot dispatch an offer whose valid-until date has already passed. Please update the validity date.');
    }

    if (!existing.procedures || existing.procedures.length === 0) {
      throw new BadRequestException('At least one procedure is required to dispatch a treatment offer');
    }

    // Verify doctor clinical privileges at facility
    const privilege = await this.db.doctorFacility.findFirst({
      where: {
        doctorId: doctorProfileId,
        facilityId: existing.facilityId,
        isActive: true,
      },
    });
    if (!privilege) {
      throw new ForbiddenException('Doctor does not have active clinical privileges at the specified facility');
    }

    // Validate procedure and facility pricing requirements (Phase 5 Requirement 6, Phase 11 TEST 18)
    let facilityPolicy = 'REQUIRE_EXPLICIT_PRICE';
    let facilityCurrency = existing.currency || 'USD';
    try {
      if (existing.facilityId) {
        const fac = await (this.db as any).facility?.findUnique({
          where: { id: existing.facilityId },
        });
        if (fac) {
          if (fac.billingCurrency) facilityCurrency = fac.billingCurrency;
          if (fac.unconfiguredPricingPolicy) facilityPolicy = fac.unconfiguredPricingPolicy;
        }
      }
    } catch {}

    if (this.db && existing.facilityId && existing.procedures) {
      for (const p of existing.procedures) {
        const pCode = p.procedureCode;
        if (!pCode) continue;

        const proc = (this.db as any).procedureCatalogue?.findFirst
          ? await (this.db as any).procedureCatalogue.findFirst({
              where: { code: pCode },
            })
          : null;

        const override = proc && (this.db as any).facilityProcedurePrice?.findFirst
          ? await (this.db as any).facilityProcedurePrice.findFirst({
              where: {
                facilityId: existing.facilityId,
                procedureId: proc.id,
                isActive: true,
                effectiveFrom: { lte: new Date() },
                OR: [{ effectiveTo: null }, { effectiveTo: { gte: new Date() } }],
              },
            })
          : null;

        if (!override) {
          if (facilityPolicy === 'REQUIRE_EXPLICIT_PRICE') {
            throw new ConflictException(
              `Procedure '${pCode}' does not have an approved explicit facility chargemaster price. Facility policy requires active price configuration prior to dispatch.`,
            );
          } else if (facilityPolicy === 'ALLOW_COMPATIBLE_CATALOGUE') {
            const procCur = (proc as any)?.currency || 'USD';
            if (procCur !== facilityCurrency) {
              throw new ConflictException(
                `Currency incompatibility for procedure '${pCode}': Catalogue currency is ${procCur} but facility bills in ${facilityCurrency}. Explicit override required.`,
              );
            }
          }
        }
      }
    }

    // Verify discount approval if discount exceeds 15%
    const gross = this.toNumber(existing.grossEstimate);
    const discount = this.toNumber(existing.discountAmount);
    if (gross > 0 && discount > 0) {
      const discountPercent = (discount / gross) * 100;
      if (discountPercent > 30) {
        throw new BadRequestException('Offer discount exceeds maximum ceiling of 30%');
      }
      if (discountPercent > 15) {
        const discountApproval = await this.repo.findLatestOfferHistoryByAction(offerId, 'DISCOUNT_APPROVED');
        if (!discountApproval || !(discountApproval.metadata as any)?.approved) {
          throw new ConflictException(
            `Offer discount of ${Math.round(discountPercent)}% exceeds the 15% supervisor threshold. Supervisor approval (FACILITY_ADMIN/ADMIN) is required prior to dispatch.`,
          );
        }
      }
    }

    // Verify clinical review status (Mandatory: must exist and be APPROVED)
    const reviewEligibility = await this.evaluateClinicalReviewEligibility(offerId, existing);
    if (!reviewEligibility.eligible) {
      throw new ConflictException(reviewEligibility.reason);
    }

    // Verify clinician attestation (Must exist and match current proposal version)
    const latestAttestation = await this.repo.findLatestOfferHistoryByAction(offerId, 'CLINICIAN_ATTESTATION');
    const attestationValidForVersion =
      latestAttestation && (latestAttestation.metadata as any)?.offerVersion === existing.version;

    if (!attestationValidForVersion) {
      if (dto?.attestationStatement) {
        const doctor = await this.db.doctorProfile.findUnique({
          where: { id: doctorProfileId },
          select: { licenseNumber: true },
        });
        await this.submitAttestation(userId, offerId, {
          statement: dto.attestationStatement,
          licenseNumber: doctor?.licenseNumber,
          confirmTruthfulness: true,
        });
      } else {
        const reason = latestAttestation
          ? `Prior attestation was for offer version ${(latestAttestation.metadata as any)?.offerVersion}, but current offer is at version ${existing.version}. Re-attestation is required for the modified proposal.`
          : 'Prior clinician attestation is required.';
        throw new ConflictException(
          `Cannot dispatch treatment offer: ${reason} Please submit attestation via POST /api/v1/doctors/treatment-offers/:offerId/attest or provide attestationStatement in the dispatch request.`,
        );
      }
    }

    const officialNumber = await this.repo.generateOfferNumber();
    const dispatched = await this.repo.dispatchOffer(offerId, officialNumber, userId, 'DOCTOR', dto?.expectedVersion);
    return this.mapDetail(dispatched);
  }

  // ─── 6. Doctor / Staff / Patient Status Check ─────────────────────────────
  async getOfferStatus(userId: string, offerId: string, roles: string[] = []): Promise<TreatmentOfferStatusResponseDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (!this.isAdmin(roles)) {
      if (this.isStaff(roles)) {
        const staffFacilities = await this.resolveStaffFacilities(userId);
        if (!staffFacilities.includes(offer.facilityId)) {
          throw new ForbiddenException('Access denied: You are not authorized to view treatment offer status for this facility');
        }
      } else {
        const isDoctor = roles.some((r) => ['DOCTOR', 'PRACTITIONER'].includes(r.toUpperCase()));
        if (isDoctor) {
          const doctorProfileId = await this.resolveDoctorProfile(userId);
          if (offer.doctorProfileId !== doctorProfileId) {
            throw new ForbiddenException('Access denied: You do not have permission to inspect this offer status');
          }
        } else {
          const patientProfileId = await this.resolvePatientProfile(userId, roles);
          if (offer.patientProfileId !== patientProfileId) {
            throw new ForbiddenException('Access denied: You do not have permission to inspect this offer status');
          }
        }
      }
    }

    const validUntilDate = new Date(offer.validUntil);
    const isExpired = new Date() > validUntilDate;
    let status = offer.status as TreatmentOfferStatus;
    if (isExpired && [TreatmentOfferStatus.DISPATCHED, TreatmentOfferStatus.PATIENT_REVIEWING].includes(status as any)) {
      status = TreatmentOfferStatus.EXPIRED;
    }

    return {
      id: offer.id,
      offerNumber: offer.offerNumber,
      status,
      isExpired,
      validUntil: validUntilDate.toISOString(),
      dispatchedAt: offer.dispatchedAt ? new Date(offer.dispatchedAt).toISOString() : undefined,
      patientViewedAt: offer.patientViewedAt ? new Date(offer.patientViewedAt).toISOString() : undefined,
      patientRespondedAt: offer.patientRespondedAt ? new Date(offer.patientRespondedAt).toISOString() : undefined,
      patientResponseNotes: offer.patientResponseNotes || undefined,
      cancellationReason: offer.cancellationReason || undefined,
      version: offer.version,
    };
  }

  // ─── 7. Doctor / Staff Cancels Treatment Offer ────────────────────────────
  async cancelOffer(userId: string, offerId: string, roles: string[] = [], dto: CancelTreatmentOfferDto): Promise<TreatmentOfferDetailDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (!this.isAdmin(roles)) {
      if (this.isStaff(roles)) {
        const staffFacilities = await this.resolveStaffFacilities(userId);
        if (!staffFacilities.includes(offer.facilityId)) {
          throw new ForbiddenException('Access denied: You are not authorized to cancel treatment offers for this facility');
        }
      } else {
        const doctorProfileId = await this.resolveDoctorProfile(userId);
        if (offer.doctorProfileId !== doctorProfileId) {
          throw new ForbiddenException('You can only cancel your own treatment offers');
        }
      }
    }

    if (['RATIFIED_ACCEPTED', 'DECLINED', 'CANCELLED', 'EXPIRED'].includes(offer.status)) {
      throw new ConflictException(`Cannot cancel treatment offer in terminal '${offer.status}' status`);
    }

    if (dto.expectedVersion !== undefined && offer.version !== dto.expectedVersion) {
      throw new ConflictException('The treatment offer was modified concurrently by another session. Please refresh.');
    }

    const cancelled = await this.repo.cancelOffer(
      offerId,
      dto.cancellationReason,
      userId,
      this.isAdmin(roles) ? 'ADMIN' : this.isStaff(roles) ? 'STAFF' : 'DOCTOR',
      dto.expectedVersion,
    );
    return this.mapDetail(cancelled);
  }

  // ─── 8. Patient Lists Received Treatment Offers ───────────────────────────
  async getPatientOffers(
    userId: string,
    query: TreatmentOfferQueryDto,
    roles: string[] = [],
  ): Promise<{ data: TreatmentOfferSummaryDto[]; total: number; page: number; limit: number }> {
    const patientProfileId = await this.resolvePatientProfile(userId, roles);
    const page = query.page && query.page > 0 ? Number(query.page) : 1;
    const limit = query.limit && query.limit > 0 ? Number(query.limit) : 20;

    const res = await this.repo.findOffersForPatient(patientProfileId, {
      status: query.status,
      search: query.search,
      page,
      limit,
    });

    return {
      data: res.items.map((i) => this.mapSummary(i)),
      total: res.total,
      page,
      limit,
    };
  }

  // ─── 9. Patient Reads Offer (Triggers PATIENT_REVIEWING) ───────────────────
  async getPatientOfferById(userId: string, offerId: string, roles: string[] = []): Promise<TreatmentOfferDetailDto> {
    const patientProfileId = await this.resolvePatientProfile(userId, roles);
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (offer.patientProfileId !== patientProfileId) {
      throw new ForbiddenException('You do not have permission to view this treatment offer');
    }

    if (offer.status === TreatmentOfferStatus.DRAFT) {
      throw new NotFoundException('Treatment offer is not available yet');
    }

    // Check expiration
    if (new Date() > new Date(offer.validUntil) && [TreatmentOfferStatus.DISPATCHED, TreatmentOfferStatus.PATIENT_REVIEWING].includes(offer.status)) {
      const expired = await this.repo.expireOffer(offer.id);
      return this.mapDetail(expired);
    }

    // Auto-transition DISPATCHED -> PATIENT_REVIEWING
    if (offer.status === TreatmentOfferStatus.DISPATCHED) {
      const reviewing = await this.repo.markOfferReviewing(offerId, userId);
      return this.mapDetail(reviewing);
    }

    return this.mapDetail(offer);
  }

  // ─── 10. Patient Accepts Treatment Offer (RATIFIED_ACCEPTED) ──────────────
  async ratifyOffer(
    userId: string,
    offerId: string,
    dto: AcceptTreatmentOfferDto,
    roles: string[] = [],
  ): Promise<TreatmentOfferDetailDto> {
    const patientProfileId = await this.resolvePatientProfile(userId, roles);
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (offer.patientProfileId !== patientProfileId) {
      throw new ForbiddenException('You do not have permission to accept this treatment offer');
    }

    if (!dto.signatureConsent) {
      throw new BadRequestException('Informed consent acceptance is mandatory to ratify treatment');
    }

    if (offer.status === TreatmentOfferStatus.RATIFIED_ACCEPTED) {
      throw new BadRequestException('Treatment offer has already been accepted');
    }

    if (![TreatmentOfferStatus.DISPATCHED, TreatmentOfferStatus.PATIENT_REVIEWING].includes(offer.status)) {
      throw new BadRequestException(`Cannot accept offer in '${offer.status}' status`);
    }

    if (dto.expectedVersion !== undefined && offer.version !== dto.expectedVersion) {
      throw new ConflictException('The treatment offer was modified concurrently by another session. Please refresh.');
    }

    if (new Date() > new Date(offer.validUntil)) {
      await this.repo.expireOffer(offer.id);
      throw new BadRequestException('Treatment offer has expired and can no longer be accepted');
    }

    const ratified = await this.repo.ratifyOffer(offerId, dto.patientResponseNotes, userId, dto.expectedVersion);
    return this.mapDetail(ratified);
  }

  // ─── 11. Patient Rejects Treatment Offer (DECLINED) ───────────────────────
  async declineOffer(
    userId: string,
    offerId: string,
    dto: RejectTreatmentOfferDto,
    roles: string[] = [],
  ): Promise<TreatmentOfferDetailDto> {
    const patientProfileId = await this.resolvePatientProfile(userId, roles);
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (offer.patientProfileId !== patientProfileId) {
      throw new ForbiddenException('You do not have permission to decline this treatment offer');
    }

    if (offer.status === TreatmentOfferStatus.DECLINED) {
      throw new BadRequestException('Treatment offer has already been declined');
    }

    if (![TreatmentOfferStatus.DISPATCHED, TreatmentOfferStatus.PATIENT_REVIEWING].includes(offer.status)) {
      throw new BadRequestException(`Cannot decline offer in '${offer.status}' status`);
    }

    if (dto.expectedVersion !== undefined && offer.version !== dto.expectedVersion) {
      throw new ConflictException('The treatment offer was modified concurrently by another session. Please refresh.');
    }

    const declined = await this.repo.declineOffer(offerId, dto.declineReason, userId, dto.expectedVersion);
    return this.mapDetail(declined);
  }

  // ─── 12. Patient Lists Financing Offers ───────────────────────────────────
  async getFinancingOffers(userId: string): Promise<FinancingOfferResponseDto[]> {
    const patientProfileId = await this.resolvePatientProfile(userId);
    const offers = await this.repo.findFinancingOffersForPatient(patientProfileId);
    return offers.map((f) => this.mapFinancingOffer(f));
  }

  // ─── 13. Patient Reads Financing Offer Details ────────────────────────────
  async getFinancingOfferById(userId: string, id: string): Promise<FinancingOfferResponseDto> {
    const patientProfileId = await this.resolvePatientProfile(userId);
    const offer = await this.repo.findFinancingOfferById(id);
    if (!offer) {
      throw new NotFoundException(`Financing offer '${id}' not found`);
    }

    if (offer.patientProfileId !== patientProfileId) {
      throw new ForbiddenException('You do not have permission to view this financing offer');
    }

    return this.mapFinancingOffer(offer);
  }

  // ─── 14. Offer Acceptance Certificate (Stage 8) ─────────────────────────
  async getAcceptanceCertificate(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<any> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    // Must be in RATIFIED_ACCEPTED (or legacy ACCEPTED) status
    if (
      offer.status !== TreatmentOfferStatus.RATIFIED_ACCEPTED &&
      offer.status !== ('ACCEPTED' as any)
    ) {
      throw new BadRequestException(
        `Acceptance certificate is only available for accepted treatment offers. Current status: ${offer.status}`,
      );
    }

    const patientRespondedAt = offer.patientRespondedAt || offer.updatedAt || new Date();
    const respondedIso = new Date(patientRespondedAt).toISOString();

    const verificationHash = crypto
      .createHash('sha256')
      .update(`${offer.id}:${offer.patientProfileId}:${respondedIso}`)
      .digest('hex');

    return {
      certificateId: `CERT-${offer.offerNumber}`,
      certificateStatus: 'VALID',
      issuedAt: new Date().toISOString(),
      verificationHash,
      offerId: offer.id,
      offerNumber: offer.offerNumber,
      status: offer.status,
      clinicalIndication: offer.clinicalIndication,
      patient: {
        id: offer.patient?.id || offer.patientProfileId,
        firstName: offer.patient?.firstName || null,
        lastName: offer.patient?.lastName || null,
        fullName: [offer.patient?.firstName, offer.patient?.lastName].filter(Boolean).join(' ') || 'Patient',
      },
      doctor: {
        id: offer.doctor?.id || offer.doctorProfileId,
        fullName: offer.doctor?.fullName || 'Doctor',
        primarySpecialization: offer.doctor?.primarySpecialization || null,
      },
      facility: {
        id: offer.facility?.id || offer.facilityId,
        name: offer.facility?.name || 'Facility',
        city: offer.facility?.city || null,
      },
      financialBreakdown: {
        grossEstimate: Number(offer.grossEstimate),
        discountAmount: Number(offer.discountAmount),
        netPayable: Number(offer.netPayable),
        currency: offer.currency,
        financingEligible: Boolean(offer.financingEligible),
        recommendedTenureMonths: offer.recommendedTenureMonths ?? null,
      },
      procedures: (offer.procedures || []).map((p: any) => ({
        id: p.id,
        procedureCode: p.procedureCode,
        procedureName: p.procedureName,
        category: p.category,
        quantity: p.quantity,
        unitCost: Number(p.unitCost),
        totalCost: Number(p.totalCost),
        sequenceOrder: p.sequenceOrder,
      })),
      termsAndConditions: offer.termsAndConditions,
      patientRespondedAt: respondedIso,
      patientResponseNotes: offer.patientResponseNotes,
    };
  }

  async generateOfferPdf(
    userId: string,
    offerId: string,
    audience: TreatmentOfferPdfAudience,
    roles: string[] = [],
  ): Promise<{ buffer: Buffer; filename: string }> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (audience === 'DOCTOR') {
      await this.authorizeDoctorOrStaffForOffer(userId, offer, roles);
    } else if (!this.isAdmin(roles)) {
      const patientProfileId = await this.resolvePatientProfile(userId, roles);
      if (offer.patientProfileId !== patientProfileId) {
        throw new ForbiddenException(
          'Access denied: You do not have permission to access this treatment offer document',
        );
      }
    }

    if (
      offer.status !== TreatmentOfferStatus.RATIFIED_ACCEPTED &&
      offer.status !== ('ACCEPTED' as any)
    ) {
      throw new BadRequestException(
        `Treatment offer PDF is only available after patient acceptance. Current status: ${offer.status}`,
      );
    }

    const attestationsRaw = await this.repo.findOfferHistoryByAction(
      offerId,
      'CLINICIAN_ATTESTATION',
    );
    const attestations = (attestationsRaw || []).map((item: any) => {
      const m = (item.metadata as any) || {};
      return {
        statement: m.statement || item.notes || '',
        licenseNumber: m.licenseNumber || null,
        attestedAt: m.attestedAt || (item.createdAt ? new Date(item.createdAt).toISOString() : ''),
        digitalSignatureHash: m.cryptographicAttestationHash || m.digitalSignatureHash || null,
      };
    });

    const respondedAt = offer.patientRespondedAt || offer.updatedAt || new Date();
    const respondedIso = new Date(respondedAt).toISOString();
    const acceptanceVerificationHash = crypto
      .createHash('sha256')
      .update(`${offer.id}:${offer.patientProfileId}:${respondedIso}`)
      .digest('hex');

    const grossEstimate = Number(offer.grossEstimate || 0);
    const discountAmount = Number(offer.discountAmount || 0);
    const netPayable = Number(offer.netPayable || 0);
    const discountPercent =
      grossEstimate > 0 ? Number(((discountAmount / grossEstimate) * 100).toFixed(2)) : 0;

    const latestFinancingApp = Array.isArray(offer.financingApplications)
      ? offer.financingApplications[0]
      : null;
    const latestFinancingOffer = Array.isArray(offer.financingOffers)
      ? offer.financingOffers[0]
      : null;

    const patientFullName =
      [offer.patient?.firstName, offer.patient?.lastName].filter(Boolean).join(' ') || 'Patient';
    const patientIdentifier =
      offer.patient?.patientNumber || offer.patient?.id || offer.patientProfileId;

    const buffer = TreatmentOfferPdfBuilder.build({
      audience,
      offerId: offer.id,
      offerNumber: offer.offerNumber,
      status: offer.status,
      version: offer.version ?? 1,
      generatedAt: new Date(),
      patientName: patientFullName,
      patientIdentifier,
      familyMemberName: offer.familyMember?.fullName || null,
      doctorName: offer.doctor?.fullName || 'Doctor',
      doctorSpecialization: offer.doctor?.primarySpecialization || null,
      facilityName: offer.facility?.name || 'CareID Partner Facility',
      facilityCity: offer.facility?.city || null,
      clinicalIndication: offer.clinicalIndication || '',
      clinicalNotes: offer.clinicalNotes || null,
      termsAndConditions: offer.termsAndConditions || null,
      currency: offer.currency || 'USD',
      grossEstimate,
      discountAmount,
      discountPercent,
      netPayable,
      financingEligible: Boolean(offer.financingEligible),
      recommendedTenureMonths: offer.recommendedTenureMonths ?? null,
      financingPartner:
        latestFinancingApp?.partnerName || latestFinancingOffer?.partnerName || null,
      financingPackageName: latestFinancingApp?.treatmentName || null,
      financingApplicationStatus:
        latestFinancingApp?.status || latestFinancingOffer?.status || null,
      createdAt: offer.createdAt,
      dispatchedAt: offer.dispatchedAt,
      validUntil: offer.validUntil,
      patientViewedAt: offer.patientViewedAt,
      patientRespondedAt: respondedAt,
      patientResponseNotes: offer.patientResponseNotes || null,
      acceptanceVerificationHash,
      procedures: (offer.procedures || []).map((p: any) => ({
        procedureCode: p.procedureCode || '',
        procedureName: p.procedureName || '',
        category: p.category || null,
        quantity: Number(p.quantity || 1),
        unitCost: Number(p.unitCost || 0),
        totalCost: Number(p.totalCost || 0),
      })),
      attestations,
    });

    const safeRef = String(offer.offerNumber || offer.id).replace(/[^A-Za-z0-9_-]/g, '');
    const suffix = audience === 'DOCTOR' ? 'clinician' : 'patient';
    return {
      buffer,
      filename: `careid-treatment-offer-${safeRef}-${suffix}.pdf`,
    };
  }

  // ─── 14b. Post-Acceptance Clinical Handoff & Linked Appointments ─────────
  private async authorizeDoctorOrStaffForOffer(userId: string, offer: any, roles: string[] = []) {
    if (this.isAdmin(roles)) return;
    if (this.isStaff(roles)) {
      const staffFacilities = await this.resolveStaffFacilities(userId);
      if (!staffFacilities.includes(offer.facilityId)) {
        throw new ForbiddenException('Access denied: You are not authorized for this facility');
      }
      return;
    }
    const doctorProfileId = await this.resolveDoctorProfile(userId);
    if (offer.doctorProfileId !== doctorProfileId) {
      throw new ForbiddenException('Access denied: You are not the issuing clinician for this treatment offer');
    }
  }

  async getClinicalHandoff(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<any> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }
    await this.authorizeDoctorOrStaffForOffer(userId, offer, roles);

    const isAccepted = ['RATIFIED_ACCEPTED', 'ACCEPTED'].includes(offer.status as string);
    const latestHandoff = (offer.history || []).find(
      (h: any) => h.action === 'CLINICAL_HANDOFF_RECORDED',
    );
    const meta = (latestHandoff?.metadata as any) || {};

    return {
      offerId: offer.id,
      offerNumber: offer.offerNumber,
      offerStatus: offer.status,
      isAccepted,
      handoffStatus: latestHandoff ? 'RECORDED' : 'PENDING',
      handoffRecorded: Boolean(latestHandoff),
      recordedAt: latestHandoff?.createdAt ? new Date(latestHandoff.createdAt).toISOString() : null,
      recordedBy: meta.recordedByName || null,
      clinicalSummary: meta.clinicalSummary || offer.clinicalIndication || null,
      handoffNotes: meta.handoffNotes || null,
      careTeam: Array.isArray(meta.careTeam) ? meta.careTeam : [],
      procedurePriority: meta.procedurePriority || 'ELECTIVE',
      preOpInstructions: meta.preOpInstructions || null,
      allergyAlerts: meta.allergyAlerts || null,
    };
  }

  async recordClinicalHandoff(
    userId: string,
    offerId: string,
    dto: any,
    roles: string[] = [],
  ): Promise<any> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }
    await this.authorizeDoctorOrStaffForOffer(userId, offer, roles);

    if (!['RATIFIED_ACCEPTED', 'ACCEPTED'].includes(offer.status as string)) {
      throw new BadRequestException(
        `Clinical handoff is locked until the patient accepts the treatment offer (current status: ${offer.status}).`,
      );
    }
    if (offer.validUntil && new Date(offer.validUntil) < new Date()) {
      throw new BadRequestException('Cannot record clinical handoff: Treatment offer has expired.');
    }

    let recordedByName = 'Attending Clinician';
    const doctor = await this.db.doctorProfile.findUnique({
      where: { userId },
      select: { fullName: true },
    });
    if (doctor?.fullName) {
      recordedByName = doctor.fullName;
    }

    const metadata = {
      clinicalSummary: dto?.clinicalSummary || offer.clinicalIndication || null,
      handoffNotes: dto?.handoffNotes || '',
      careTeam: Array.isArray(dto?.careTeam) ? dto.careTeam : [],
      procedurePriority: dto?.procedurePriority || 'ELECTIVE',
      preOpInstructions: dto?.preOpInstructions || null,
      allergyAlerts: dto?.allergyAlerts || null,
      recordedByUserId: userId,
      recordedByName,
    };

    await this.db.treatmentOfferHistory.create({
      data: {
        treatmentOfferId: offer.id,
        action: 'CLINICAL_HANDOFF_RECORDED',
        performedBy: userId,
        performerRole: roles[0] || 'DOCTOR',
        previousStatus: offer.status,
        newStatus: offer.status,
        notes: dto?.handoffNotes || 'Clinical handoff recorded after patient acceptance.',
        metadata,
      },
    });

    return this.getClinicalHandoff(userId, offerId, roles);
  }

  async getOfferAppointments(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<any[]> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }
    await this.authorizeDoctorOrStaffForOffer(userId, offer, roles);

    const appointments = await this.db.appointment.findMany({
      where: {
        isDeleted: false,
        OR: [
          { procedureLinks: { some: { treatmentOfferId: offer.id } } },
          { notes: { contains: offer.id } },
        ],
      },
      include: {
        facility: { select: { id: true, name: true } },
        doctorProfile: { select: { id: true, fullName: true, primarySpecialization: true } },
        patientProfile: { select: { id: true, firstName: true, lastName: true } },
      },
      orderBy: [{ appointmentDate: 'desc' }, { startTime: 'desc' }],
    });

    return appointments.map((a: any) => ({
      id: a.id,
      appointmentNumber: a.appointmentNumber,
      status: a.status,
      appointmentDate: a.appointmentDate instanceof Date ? a.appointmentDate.toISOString().split('T')[0] : a.appointmentDate,
      startTime: a.startTime,
      endTime: a.endTime,
      durationMinutes: a.durationMinutes,
      timezone: a.timezone,
      type: a.type,
      facilityId: a.facilityId,
      facilityName: a.facility?.name || null,
      doctorProfileId: a.doctorProfileId,
      doctorName: a.doctorProfile?.fullName || null,
      patientProfileId: a.patientProfileId,
      patientName: [a.patientProfile?.firstName, a.patientProfile?.lastName].filter(Boolean).join(' ') || null,
      createdAt: a.createdAt instanceof Date ? a.createdAt.toISOString() : a.createdAt,
    }));
  }

  // ─── 15. Multidisciplinary Clearance (Stage 9) ──────────────────────────
  async getClearance(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<any> {
    if (this.clearanceService) {
      return this.clearanceService.getOfferClearance(userId, offerId, roles);
    }

    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const latestClearance = (offer.history || []).find(
      (h: any) => h.action === 'PRE_OP_CLEARANCE_UPDATE',
    );

    if (latestClearance && latestClearance.metadata) {
      return latestClearance.metadata;
    }

    return {
      treatmentOfferId: offer.id,
      offerNumber: offer.offerNumber,
      overallStatus: 'PENDING',
      cardiologyClearance: { status: 'PENDING', clearedBy: null, clearedAt: null, notes: null },
      anesthesiaClearance: { status: 'PENDING', clearedBy: null, clearedAt: null, notes: null },
      medicalClearance: { status: 'PENDING', clearedBy: null, clearedAt: null, notes: null },
      surgicalClearance: { status: 'PENDING', clearedBy: null, clearedAt: null, notes: null },
      labClearance: { status: 'PENDING', clearedBy: null, clearedAt: null, notes: null },
      lastUpdatedBy: null,
      lastUpdatedAt: null,
    };
  }

  async updateClearance(
    userId: string,
    offerId: string,
    dto: any,
    roles: string[] = [],
  ): Promise<any> {
    if (this.clearanceService) {
      return this.clearanceService.updateOfferClearance(userId, offerId, dto, roles);
    }

    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }
    if (!['RATIFIED_ACCEPTED', 'ACCEPTED'].includes(offer.status as string)) {
      throw new BadRequestException(
        `Cannot update clinical clearance: Treatment offer is currently ${offer.status}. Patient acceptance is required.`,
      );
    }

    const current = await this.getClearance(userId, offerId, roles);
    const now = new Date().toISOString();

    const normalizeDomain = (val: any) => {
      if (!val) return undefined;
      if (typeof val === 'string') return { status: val };
      return val;
    };

    const cardVal = normalizeDomain(dto.cardiologyClearance);
    const anesVal = normalizeDomain(dto.anesthesiaClearance);
    const medVal = normalizeDomain(dto.medicalClearance);
    const surgVal = normalizeDomain(dto.surgicalClearance);
    const labVal = normalizeDomain(dto.labClearance);

    const updatedCardiology = cardVal
      ? {
          ...current.cardiologyClearance,
          ...cardVal,
          clearedAt: cardVal.status === 'CLEARED' ? (cardVal.clearedAt || now) : null,
          clearedBy: cardVal.status === 'CLEARED' ? (cardVal.clearedBy || userId) : null,
        }
      : current.cardiologyClearance;

    const updatedAnesthesia = anesVal
      ? {
          ...current.anesthesiaClearance,
          ...anesVal,
          clearedAt: anesVal.status === 'CLEARED' ? (anesVal.clearedAt || now) : null,
          clearedBy: anesVal.status === 'CLEARED' ? (anesVal.clearedBy || userId) : null,
        }
      : current.anesthesiaClearance;

    const updatedMedical = medVal
      ? {
          ...current.medicalClearance,
          ...medVal,
          clearedAt: medVal.status === 'CLEARED' ? (medVal.clearedAt || now) : null,
          clearedBy: medVal.status === 'CLEARED' ? (medVal.clearedBy || userId) : null,
        }
      : current.medicalClearance;

    const updatedSurgical = surgVal
      ? {
          ...current.surgicalClearance,
          ...surgVal,
          clearedAt: surgVal.status === 'CLEARED' ? (surgVal.clearedAt || now) : null,
          clearedBy: surgVal.status === 'CLEARED' ? (surgVal.clearedBy || userId) : null,
        }
      : current.surgicalClearance;

    const updatedLab = labVal
      ? {
          ...current.labClearance,
          ...labVal,
          clearedAt: labVal.status === 'CLEARED' ? (labVal.clearedAt || now) : null,
          clearedBy: labVal.status === 'CLEARED' ? (labVal.clearedBy || userId) : null,
        }
      : current.labClearance;

    const domainStatuses = [
      updatedCardiology.status,
      updatedAnesthesia.status,
      updatedMedical.status,
      updatedSurgical.status,
      updatedLab.status,
    ];

    let overallStatus = 'PENDING';
    if (domainStatuses.some((s) => s === 'REJECTED')) {
      overallStatus = 'REJECTED';
    } else if (domainStatuses.every((s) => s === 'CLEARED' || s === 'NOT_REQUIRED')) {
      overallStatus = 'CLEARED';
    } else if (domainStatuses.some((s) => s === 'CLEARED')) {
      overallStatus = 'PARTIALLY_CLEARED';
    }

    const result = {
      treatmentOfferId: offer.id,
      offerNumber: offer.offerNumber,
      overallStatus,
      cardiologyClearance: updatedCardiology,
      anesthesiaClearance: updatedAnesthesia,
      medicalClearance: updatedMedical,
      surgicalClearance: updatedSurgical,
      labClearance: updatedLab,
      lastUpdatedBy: userId,
      lastUpdatedAt: now,
    };

    await this.repo.createHistory(
      offer.id,
      'PRE_OP_CLEARANCE_UPDATE',
      offer.status,
      offer.status,
      userId,
      roles[0] || 'CLINICIAN',
      dto.notes || `Clearance status updated to ${overallStatus}`,
      result,
    );

    return result;
  }

  // ─── 17. Clinical Review (Stages 1–6) ─────────────────────────────────────
  async evaluateClinicalReviewEligibility(
    offerId: string,
    existingOffer?: any,
  ): Promise<ClinicalReviewEligibilityResult> {
    const offer = existingOffer || (await this.repo.findOfferById(offerId));
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const latestReview = await this.repo.findLatestOfferHistoryByAction(offer.id, 'CLINICAL_REVIEW');
    if (!latestReview || !latestReview.metadata) {
      return {
        eligible: false,
        status: ClinicalReviewAction.PENDING,
        reason:
          'Treatment offer cannot be dispatched: Clinical review is missing. A multidisciplinary clinical review (APPROVED) must be documented prior to patient dispatch.',
        offerVersion: offer.version,
        isOutdatedVersion: false,
        comments: 'A multidisciplinary clinical review is required prior to patient dispatch.',
      };
    }

    const m = latestReview.metadata as any;
    const reviewStatus = (m.reviewStatus as ClinicalReviewAction) || ClinicalReviewAction.PENDING;
    const reviewedBy = m.reviewedBy || latestReview.performedBy;
    const reviewerRole = m.reviewerRole || latestReview.performerRole;
    const reviewerName = m.reviewerName;
    const reviewedAt =
      m.reviewedAt || (latestReview.createdAt ? new Date(latestReview.createdAt).toISOString() : new Date().toISOString());
    const comments = m.comments || latestReview.notes || '';
    const reviewCriteria = m.criteria || [];

    // 1. Status must be APPROVED
    if (reviewStatus !== ClinicalReviewAction.APPROVED) {
      let reason = `Treatment offer cannot be dispatched: Clinical review status '${reviewStatus}' is invalid. Must be APPROVED.`;
      if (reviewStatus === ClinicalReviewAction.REJECTED) {
        reason = 'Treatment offer cannot be dispatched because clinical review was REJECTED';
      } else if (reviewStatus === ClinicalReviewAction.NEEDS_INFORMATION) {
        reason =
          'Treatment offer cannot be dispatched because clinical review is pending additional information (NEEDS_INFORMATION)';
      }
      return {
        eligible: false,
        status: reviewStatus,
        reason,
        offerVersion: m.offerVersion ?? offer.version,
        isOutdatedVersion: false,
        reviewedBy,
        reviewerRole,
        reviewerName,
        reviewedAt,
        comments,
        reviewCriteria,
      };
    }

    // 2. Patient match validation
    if (m.patientProfileId && m.patientProfileId !== offer.patientProfileId) {
      return {
        eligible: false,
        status: reviewStatus,
        reason: `Treatment offer cannot be dispatched: Clinical review belongs to a different patient (${m.patientProfileId}) and cannot authorize this offer.`,
        offerVersion: m.offerVersion ?? offer.version,
        isOutdatedVersion: false,
        reviewedBy,
        reviewerRole,
        reviewerName,
        reviewedAt,
        comments,
        reviewCriteria,
      };
    }

    // 3. Offer version validation (Outdated version re-review requirement)
    if (m.offerVersion !== undefined && m.offerVersion !== offer.version) {
      return {
        eligible: false,
        status: reviewStatus,
        isOutdatedVersion: true,
        reason: `Treatment offer cannot be dispatched: Prior clinical review was approved for offer version ${m.offerVersion}, but current offer is at version ${offer.version}. Re-review is required for the modified proposal.`,
        offerVersion: m.offerVersion,
        reviewedBy,
        reviewerRole,
        reviewerName,
        reviewedAt,
        comments,
        reviewCriteria,
      };
    }

    // 4. Procedure coverage validation
    if (m.procedureCodes && Array.isArray(m.procedureCodes) && m.procedureCodes.length > 0) {
      const currentCodes: string[] = offer.procedures?.map((p: any) => p.procedureCode) || [];
      const missingProcs = currentCodes.filter((c) => !m.procedureCodes.includes(c));
      if (missingProcs.length > 0) {
        return {
          eligible: false,
          status: reviewStatus,
          reason: `Treatment offer cannot be dispatched: Clinical review does not cover procedure(s) [${missingProcs.join(', ')}]. Re-review is required.`,
          offerVersion: m.offerVersion ?? offer.version,
          isOutdatedVersion: false,
          reviewedBy,
          reviewerRole,
          reviewerName,
          reviewedAt,
          comments,
          reviewCriteria,
        };
      }
    }

    // 5. Scope isolation (Human vs Veterinary)
    const offerDoctorScope = offer.doctor?.clinicalPracticeType || 'HUMAN_HEALTHCARE';
    if (m.clinicalPracticeType && m.clinicalPracticeType !== offerDoctorScope) {
      return {
        eligible: false,
        status: reviewStatus,
        reason: `Treatment offer cannot be dispatched: Clinical review scope (${m.clinicalPracticeType}) does not match treatment offer scope (${offerDoctorScope}).`,
        offerVersion: m.offerVersion ?? offer.version,
        isOutdatedVersion: false,
        reviewedBy,
        reviewerRole,
        reviewerName,
        reviewedAt,
        comments,
        reviewCriteria,
      };
    }

    // 6. Reviewer authorization check
    const authorizedRoles = ['DOCTOR', 'PRACTITIONER', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'];
    if (reviewerRole && !authorizedRoles.includes(reviewerRole.toUpperCase())) {
      return {
        eligible: false,
        status: reviewStatus,
        reason: `Treatment offer cannot be dispatched: Clinical review was conducted by unauthorized role '${reviewerRole}'.`,
        offerVersion: m.offerVersion ?? offer.version,
        isOutdatedVersion: false,
        reviewedBy,
        reviewerRole,
        reviewerName,
        reviewedAt,
        comments,
        reviewCriteria,
      };
    }

    // Genuinely eligible and APPROVED
    return {
      eligible: true,
      status: ClinicalReviewAction.APPROVED,
      offerVersion: m.offerVersion ?? offer.version,
      isOutdatedVersion: false,
      reviewedBy,
      reviewerRole,
      reviewerName,
      reviewedAt,
      comments,
      reviewCriteria,
    };
  }

  async submitClinicalReview(
    userId: string,
    offerId: string,
    dto: SubmitClinicalReviewDto,
    roles: string[] = [],
  ): Promise<ClinicalReviewResponseDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }
    if (offer.status !== TreatmentOfferStatus.DRAFT) {
      throw new ConflictException(
        `Clinical review can only be recorded for offers in DRAFT status (current status: ${offer.status})`,
      );
    }

    // Role and Scope authorization check
    const authorizedRoles = ['DOCTOR', 'PRACTITIONER', 'ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'];
    const matchingRole = roles.map((r) => r.toUpperCase()).find((r) => authorizedRoles.includes(r));
    if (!matchingRole) {
      throw new ForbiddenException(`User is not authorized to submit clinical reviews`);
    }
    const reviewerRole = matchingRole;

    // Scope check: Cross-scope review rejection (TEST 12)
    const reviewerDoctor = (this.db as any).doctorProfile?.findFirst
      ? await (this.db as any).doctorProfile.findFirst({
          where: { userId, isDeleted: false },
        })
      : (this.db as any).doctorProfile?.findUnique
      ? await (this.db as any).doctorProfile.findUnique({
          where: { userId },
        })
      : null;
    const offerDoctorScope = offer.doctor?.clinicalPracticeType || 'HUMAN_HEALTHCARE';

    if (reviewerDoctor && reviewerDoctor.clinicalPracticeType) {
      if (reviewerDoctor.clinicalPracticeType !== offerDoctorScope) {
        throw new ForbiddenException(
          `Cross-scope clinical review is prohibited: A ${reviewerDoctor.clinicalPracticeType} practitioner cannot review a ${offerDoctorScope} treatment offer`,
        );
      }
    }

    const reviewerName = reviewerDoctor?.fullName || undefined;
    const reviewedAt = new Date().toISOString();
    const procedureCodes = offer.procedures?.map((p: any) => p.procedureCode) || [];
    const metadata = {
      offerVersion: offer.version,
      patientProfileId: offer.patientProfileId,
      facilityId: offer.facilityId,
      procedureCodes,
      clinicalPracticeType: offerDoctorScope,
      reviewStatus: dto.action,
      comments: dto.comments,
      criteria: dto.reviewCriteria || [],
      reviewedBy: userId,
      reviewerRole,
      reviewerName,
      reviewedAt,
    };

    await this.repo.createHistory(
      offer.id,
      'CLINICAL_REVIEW',
      offer.status,
      offer.status,
      userId,
      reviewerRole,
      dto.comments,
      metadata,
    );

    return {
      treatmentOfferId: offer.id,
      status: dto.action,
      comments: dto.comments,
      reviewCriteria: dto.reviewCriteria,
      reviewedBy: userId,
      reviewerRole,
      reviewerName,
      reviewedAt,
      eligibleForDispatch: dto.action === ClinicalReviewAction.APPROVED,
      offerVersion: offer.version,
      isOutdatedVersion: false,
    };
  }

  async getClinicalReview(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<ClinicalReviewResponseDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const eligibility = await this.evaluateClinicalReviewEligibility(offerId, offer);

    return {
      treatmentOfferId: offer.id,
      status: eligibility.status,
      comments: eligibility.comments || '',
      reviewCriteria: eligibility.reviewCriteria,
      reviewedBy: eligibility.reviewedBy,
      reviewerRole: eligibility.reviewerRole,
      reviewerName: eligibility.reviewerName,
      reviewedAt: eligibility.reviewedAt,
      eligibleForDispatch: eligibility.eligible,
      eligibilityReason: eligibility.reason,
      offerVersion: eligibility.offerVersion ?? offer.version,
      isOutdatedVersion: eligibility.isOutdatedVersion ?? false,
    };
  }

  // ─── 18. Clinician Attestation (Stages 1–6) ───────────────────────────────
  async submitAttestation(
    userId: string,
    offerId: string,
    dto: SubmitClinicianAttestationDto,
  ): Promise<ClinicianAttestationResponseDto> {
    if (!dto.confirmTruthfulness) {
      throw new BadRequestException('Clinician must explicitly confirm the truthfulness and accuracy of the attestation');
    }

    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const doctorProfileId = await this.resolveDoctorProfile(userId);
    if (offer.doctorProfileId !== doctorProfileId) {
      throw new ForbiddenException('You can only submit clinical attestation for your authored treatment offers');
    }

    let licenseNumber = dto.licenseNumber;
    if (!licenseNumber) {
      const doctor = await this.db.doctorProfile.findFirst({
        where: { id: doctorProfileId },
        select: { licenseNumber: true },
      });
      licenseNumber = doctor?.licenseNumber || undefined;
    }

    const termsVersion = dto.termsVersion || '2026.1';
    const attestedAt = new Date().toISOString();

    // Compute cryptographic SHA-256 integrity checksum over offer context, version, terms version, clinician ID and statement
    const integrityChecksum = crypto
      .createHash('sha256')
      .update(`${offer.id}:v${offer.version}:terms_${termsVersion}:${doctorProfileId}:${userId}:${dto.statement}:${attestedAt}`)
      .digest('hex');

    const metadata = {
      statement: dto.statement,
      licenseNumber,
      offerVersion: offer.version,
      termsVersion,
      cryptographicAttestationHash: integrityChecksum,
      digitalSignatureHash: integrityChecksum, // Retained as backward-compatible alias
      hashAlgorithm: 'SHA-256',
      attestationType: 'EXPLICIT_PHYSICIAN_INTEGRITY_ATTESTATION',
      attestedBy: userId,
      attestedAt,
    };

    const history = await this.repo.createHistory(
      offer.id,
      'CLINICIAN_ATTESTATION',
      offer.status,
      offer.status,
      userId,
      'DOCTOR',
      dto.statement,
      metadata,
    );

    return {
      id: history.id,
      treatmentOfferId: offer.id,
      statement: dto.statement,
      licenseNumber,
      offerVersion: offer.version,
      termsVersion,
      cryptographicAttestationHash: integrityChecksum,
      digitalSignatureHash: integrityChecksum,
      attestedBy: userId,
      attestedAt,
    };
  }

  async getAttestations(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<ClinicianAttestationResponseDto[]> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const items = await this.repo.findOfferHistoryByAction(offerId, 'CLINICIAN_ATTESTATION');
    return items.map((item) => {
      const m = (item.metadata as any) || {};
      const hash = m.cryptographicAttestationHash || m.digitalSignatureHash || '';
      return {
        id: item.id,
        treatmentOfferId: offer.id,
        statement: m.statement || item.notes || '',
        licenseNumber: m.licenseNumber,
        offerVersion: m.offerVersion,
        termsVersion: m.termsVersion,
        cryptographicAttestationHash: hash,
        digitalSignatureHash: hash,
        attestedBy: item.performedBy,
        attestedAt: m.attestedAt || item.createdAt.toISOString(),
      };
    });
  }

  // ─── 19. Facility Pricing & Discount Approval (Stages 1–6) ────────────────
  async approveDiscount(
    userId: string,
    offerId: string,
    dto: ApproveDiscountDto,
    roles: string[] = [],
  ): Promise<DiscountApprovalResponseDto> {
    if (!this.isAdmin(roles) && !this.isStaff(roles)) {
      throw new ForbiddenException('Only facility supervisors or administrators can approve discounts exceeding threshold');
    }

    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (!this.isAdmin(roles) && this.isStaff(roles) && offer.facilityId) {
      const staff = await this.db.staffMember.findFirst({
        where: { userId, isDeleted: false },
        select: { primaryFacilityId: true, secondaryFacilityId: true },
      });
      if (staff) {
        const staffFacilities = [staff.primaryFacilityId, staff.secondaryFacilityId].filter(Boolean) as string[];
        if (!staffFacilities.includes(offer.facilityId)) {
          throw new ForbiddenException('Access denied: You are not authorized to approve discounts for this facility');
        }
      }
    }

    const doctorProfileId = await this.resolveDoctorProfile(userId).catch(() => null);
    if (doctorProfileId && offer.doctorProfileId === doctorProfileId && !this.isAdmin(roles)) {
      throw new ForbiddenException('Attending physician cannot self-approve a discount exceeding 15%. Supervisor approval is required.');
    }

    const gross = this.toNumber(offer.grossEstimate);
    const discount = this.toNumber(offer.discountAmount);
    const discountPercent = gross > 0 ? Math.round((discount / gross) * 100 * 10) / 10 : 0;

    if (discountPercent > 30) {
      throw new BadRequestException('Cannot approve discount: exceeds platform maximum ceiling of 30%');
    }

    const now = new Date().toISOString();
    const action = dto.approved ? 'DISCOUNT_APPROVED' : 'DISCOUNT_REJECTED';
    const notes = dto.comments || (dto.approved ? 'Supervisor approved discount' : 'Supervisor rejected discount');

    const metadata = {
      approved: dto.approved,
      discountPercent: dto.approvedDiscountPercent || discountPercent,
      approvedBy: userId,
      approvedAt: now,
      comments: notes,
    };

    await this.repo.createHistory(
      offer.id,
      action,
      offer.status,
      offer.status,
      userId,
      roles[0] || 'SUPERVISOR',
      notes,
      metadata,
    );

    return {
      treatmentOfferId: offer.id,
      grossEstimate: gross,
      discountAmount: discount,
      discountPercent,
      requiresSupervisorApproval: discountPercent > 15,
      isApproved: dto.approved,
      approvalStatus: dto.approved ? 'APPROVED' : 'REJECTED',
      approvedBy: userId,
      approvedAt: now,
      comments: notes,
      maxAllowedDiscountPercent: 30,
      supervisorThresholdPercent: 15,
    };
  }

  async getDiscountStatus(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<DiscountApprovalResponseDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    if (!this.isAdmin(roles) && !this.isStaff(roles)) {
      const isDoctor = roles.some((r) => ['DOCTOR', 'PRACTITIONER'].includes(r.toUpperCase()));
      if (isDoctor) {
        const doctorProfileId = await this.resolveDoctorProfile(userId).catch(() => null);
        if (offer.doctorProfileId !== doctorProfileId) {
          throw new ForbiddenException('You do not have permission to view discount status for this treatment offer');
        }
      }
    }

    const gross = this.toNumber(offer.grossEstimate);
    const discount = this.toNumber(offer.discountAmount);
    const discountPercent = gross > 0 ? Math.round((discount / gross) * 100 * 10) / 10 : 0;
    const requiresSupervisorApproval = discountPercent > 15;

    if (!requiresSupervisorApproval) {
      return {
        treatmentOfferId: offer.id,
        grossEstimate: gross,
        discountAmount: discount,
        discountPercent,
        requiresSupervisorApproval: false,
        isApproved: true,
        approvalStatus: 'NOT_REQUIRED',
        maxAllowedDiscountPercent: 30,
        supervisorThresholdPercent: 15,
      };
    }

    const approvedRecord = await this.repo.findLatestOfferHistoryByAction(offerId, 'DISCOUNT_APPROVED');
    const rejectedRecord = await this.repo.findLatestOfferHistoryByAction(offerId, 'DISCOUNT_REJECTED');

    if (rejectedRecord && (!approvedRecord || new Date(rejectedRecord.createdAt) > new Date(approvedRecord.createdAt))) {
      const m = (rejectedRecord.metadata as any) || {};
      return {
        treatmentOfferId: offer.id,
        grossEstimate: gross,
        discountAmount: discount,
        discountPercent,
        requiresSupervisorApproval: true,
        isApproved: false,
        approvalStatus: 'REJECTED',
        approvedBy: m.approvedBy || rejectedRecord.performedBy,
        approvedAt: m.approvedAt || new Date(rejectedRecord.createdAt).toISOString(),
        comments: m.comments || rejectedRecord.notes,
        maxAllowedDiscountPercent: 30,
        supervisorThresholdPercent: 15,
      };
    }

    if (approvedRecord) {
      const m = (approvedRecord.metadata as any) || {};
      return {
        treatmentOfferId: offer.id,
        grossEstimate: gross,
        discountAmount: discount,
        discountPercent,
        requiresSupervisorApproval: true,
        isApproved: true,
        approvalStatus: 'APPROVED',
        approvedBy: m.approvedBy || approvedRecord.performedBy,
        approvedAt: m.approvedAt || new Date(approvedRecord.createdAt).toISOString(),
        comments: m.comments || approvedRecord.notes,
        maxAllowedDiscountPercent: 30,
        supervisorThresholdPercent: 15,
      };
    }

    return {
      treatmentOfferId: offer.id,
      grossEstimate: gross,
      discountAmount: discount,
      discountPercent,
      requiresSupervisorApproval: true,
      isApproved: false,
      approvalStatus: 'PENDING',
      maxAllowedDiscountPercent: 30,
      supervisorThresholdPercent: 15,
    };
  }

  // ─── 20. Financing Simulation & Binding (Stages 1–6) ──────────────────────
  async getFinancingPreview(
    userId: string,
    offerId: string,
    dto?: FinancingPreviewDto,
  ): Promise<FinancingPreviewResponseDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const netPayable = this.toNumber(offer.netPayable);
    const requestedPartner = dto?.partnerName || 'CareCredit Health';
    const partnerConfig = CONFIGURED_FINANCING_PARTNERS.find(
      (p) => p.partnerName.toLowerCase() === requestedPartner.toLowerCase(),
    );
    if (!partnerConfig) {
      throw new BadRequestException(
        `Financing partner '${requestedPartner}' is not configured. Supported partners: ${CONFIGURED_FINANCING_PARTNERS.map((p) => p.partnerName).join(', ')}`,
      );
    }

    const downPercent = dto?.downPaymentPercent !== undefined ? dto.downPaymentPercent : 10;
    const downPayment = Math.round((netPayable * downPercent) / 100);
    const principal = netPayable - downPayment;
    const rate = dto?.interestRate !== undefined ? dto.interestRate : partnerConfig.interestRate;
    const inputTenures = dto?.tenureMonths
      ? (Array.isArray(dto.tenureMonths) ? dto.tenureMonths.map(Number) : [Number(dto.tenureMonths)])
      : undefined;
    let tenures = inputTenures && inputTenures.length > 0
      ? inputTenures.filter((t) => partnerConfig.supportedTenures.includes(t))
      : partnerConfig.supportedTenures;
    if (tenures.length === 0) {
      tenures = partnerConfig.supportedTenures;
    }

    const monthlyRate = (rate / 100) / 12;

    const options = tenures.map((t) => {
      let monthlyEmi: number;
      if (monthlyRate === 0) {
        monthlyEmi = Math.round(principal / t);
      } else {
        const factor = Math.pow(1 + monthlyRate, t);
        monthlyEmi = Math.round((principal * (monthlyRate * factor)) / (factor - 1));
      }
      const totalPayable = downPayment + (monthlyEmi * t);
      const totalInterest = totalPayable - netPayable;
      return {
        tenureMonths: t,
        interestRate: rate,
        monthlyEmi,
        downPayment,
        totalPayable,
        totalInterest: totalInterest > 0 ? totalInterest : 0,
      };
    });

    const recommended = options.find((o) => o.tenureMonths === 12) || options[0];

    return {
      treatmentOfferId: offer.id,
      partnerName: partnerConfig.partnerName,
      netPayable,
      downPayment,
      principalAmount: principal,
      simulationEstimateOnly: true,
      disclaimer: 'This financing calculation is an estimate for clinical decision support. Final loan approval and interest rates depend on institutional credit evaluation.',
      options,
      recommendedOption: recommended,
    };
  }

  async bindFinancing(
    userId: string,
    offerId: string,
    dto: BindFinancingDto,
  ): Promise<FinancingOfferResponseDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const doctorProfileId = await this.resolveDoctorProfile(userId);
    if (offer.doctorProfileId !== doctorProfileId) {
      throw new ForbiddenException('You can only configure financing packages for your authored treatment offers');
    }

    const partnerConfig = CONFIGURED_FINANCING_PARTNERS.find(
      (p) => p.partnerName.toLowerCase() === dto.partnerName.toLowerCase(),
    );
    if (!partnerConfig) {
      throw new BadRequestException(
        `Financing partner '${dto.partnerName}' is not configured. Supported partners: ${CONFIGURED_FINANCING_PARTNERS.map((p) => p.partnerName).join(', ')}`,
      );
    }

    const tenureMonths = Array.isArray(dto.tenureMonths)
      ? dto.tenureMonths.map(Number)
      : (dto.tenureMonths !== undefined ? [Number(dto.tenureMonths)] : partnerConfig.supportedTenures);

    const invalidTenures = tenureMonths.filter((t) => !partnerConfig.supportedTenures.includes(t));
    if (invalidTenures.length > 0) {
      throw new BadRequestException(
        `Partner '${partnerConfig.partnerName}' does not support tenure(s): [${invalidTenures.join(', ')}]. Supported: [${partnerConfig.supportedTenures.join(', ')}]`,
      );
    }

    const netPayable = this.toNumber(offer.netPayable);
    if (netPayable < partnerConfig.minAmount || netPayable > partnerConfig.maxAmount) {
      throw new BadRequestException(
        `Proposal amount (${netPayable}) is outside partner limits for '${partnerConfig.partnerName}' (min: ${partnerConfig.minAmount}, max: ${partnerConfig.maxAmount})`,
      );
    }

    // Verify patient profile association
    const patient = await this.db.patientProfile.findUnique({
      where: { id: offer.patientProfileId },
      select: { id: true, userId: true },
    });
    if (!patient) {
      throw new NotFoundException(`Associated patient profile '${offer.patientProfileId}' not found`);
    }

    const offerNumber = await this.repo.generateFinancingOfferNumber();
    const expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000); // 30 days

    // Server-enforced underwriting parameters: do not trust fabricated client approvals
    const requiresExternalUnderwriting = partnerConfig.requiresCreditApproval;
    const initialStatus = requiresExternalUnderwriting ? 'PENDING_UNDERWRITING' : 'AVAILABLE';
    const initialTier = requiresExternalUnderwriting ? 'PENDING_EVALUATION' : 'STANDARD';
    const approvedAmount = Math.min(netPayable, partnerConfig.maxAmount);

    const financingOffer = await this.repo.upsertFinancingOffer(offer.id, {
      offerNumber,
      patientProfileId: offer.patientProfileId,
      partnerName: partnerConfig.partnerName,
      creditTier: initialTier,
      maxApprovedAmount: approvedAmount,
      minDownPayment: dto.minDownPayment !== undefined ? dto.minDownPayment : 0,
      tenureMonths,
      interestRate: partnerConfig.interestRate,
      processingFee: partnerConfig.processingFee,
      status: initialStatus,
      expiresAt,
    });

    // Mark treatment offer financingEligible only if formal underwriting criteria are satisfied
    const isEligible =
      !requiresExternalUnderwriting &&
      netPayable >= partnerConfig.minAmount &&
      netPayable <= partnerConfig.maxAmount;

    await this.db.treatmentOffer.update({
      where: { id: offer.id },
      data: { financingEligible: isEligible },
    });

    return this.mapFinancingOffer(financingOffer);
  }

  async getOfferFinancing(
    userId: string,
    offerId: string,
    roles: string[] = [],
  ): Promise<any> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    const latestApp = await this.db.financingApplication?.findFirst({
      where: { treatmentOfferId: offerId },
      orderBy: { createdAt: 'desc' },
    });

    const financing = await this.repo.findFinancingOfferByTreatmentOfferId(offerId);
    if (!financing && !latestApp) {
      throw new NotFoundException(`No bound financing package or application found for treatment offer '${offerId}'`);
    }

    if (latestApp) {
      const appStatus = String(latestApp.status || 'PENDING').toUpperCase();
      return {
        ...(financing ? this.mapFinancingOffer(financing) : {}),
        id: latestApp.id,
        treatmentOfferId: offerId,
        applicationNumber: latestApp.applicationNumber,
        partnerName: latestApp.partnerName || financing?.partnerName || 'Financing Partner',
        tenureMonths: latestApp.tenureMonths || financing?.tenureMonths || offer.recommendedTenureMonths,
        requestedAmount: Number(latestApp.requestedAmount ?? offer.netPayable),
        status: appStatus,
        isPartnerApproved: ['APPROVED', 'DISBURSED'].includes(appStatus),
        reviewedAt: latestApp.reviewedAt ? new Date(latestApp.reviewedAt).toISOString() : null,
      };
    }

    return {
      ...this.mapFinancingOffer(financing),
      isPartnerApproved: false,
    };
  }

  // ─── 21. Facility Pricing Rules ───────────────────────────────────────────
  async getFacilityPricingRules(facilityId: string): Promise<FacilityPricingRulesResponseDto> {
    const facility = await this.db.facility.findUnique({
      where: { id: facilityId },
      select: { id: true, name: true },
    });
    if (!facility) {
      throw new NotFoundException(`Facility with ID '${facilityId}' not found`);
    }

    let policyConfig = {
      standardDoctorDiscountThresholdPercent: 15,
      supervisorApprovalRequiredThresholdPercent: 15,
      maxDiscountCeilingPercent: 30,
      allowDoctorDiscretion: true,
      supervisorRoles: ['FACILITY_ADMIN', 'ADMIN', 'SUPER_ADMIN'],
    };

    try {
      const policy = await (this.db as any).cmsPolicy.findFirst({
        where: { policyType: 'DISCOUNT_GOVERNANCE', status: 'PUBLISHED', isDeleted: false },
        orderBy: { updatedAt: 'desc' },
      });
      if (policy?.content) {
        try {
          const parsed = JSON.parse(policy.content);
          policyConfig = { ...policyConfig, ...parsed };
        } catch {}
      }
    } catch {}

    return {
      facilityId: facility.id,
      facilityName: facility.name,
      currency: 'PKR',
      rules: policyConfig,
      effectiveDate: (facility as any).updatedAt?.toISOString?.() || null,
    };
  }

  // ─── 22. CMS Treatment Terms ──────────────────────────────────────────────
  async getCmsTreatmentTerms(): Promise<any> {
    try {
      const policy = await (this.db as any).cmsPolicy.findFirst({
        where: { policyType: 'TREATMENT_TERMS', status: 'PUBLISHED', isDeleted: false },
        orderBy: { updatedAt: 'desc' },
      });
      if (policy?.content) {
        try {
          const parsed = JSON.parse(policy.content);
          return {
            ...parsed,
            version: policy.version || '2026.1',
            title: policy.title || 'Institutional Treatment Proposal & Clinical Care Terms',
            effectiveDate: policy.effectiveDate?.toISOString() || policy.updatedAt.toISOString(),
            status: 'APPROVED_INSTITUTIONAL_POLICY',
            isApprovedByInstitution: true,
          };
        } catch {
          return {
            version: policy.version || '2026.1',
            title: policy.title,
            content: policy.content,
            effectiveDate: policy.effectiveDate?.toISOString() || policy.updatedAt.toISOString(),
            status: 'APPROVED_INSTITUTIONAL_POLICY',
            isApprovedByInstitution: true,
          };
        }
      }
    } catch {}

    return {
      version: '2026.1',
      title: 'Institutional Treatment Proposal & Clinical Care Terms',
      lastUpdated: null,
      status: 'SYSTEM_BASELINE_DRAFT',
      isApprovedByInstitution: false,
      sections: [
        {
          id: 'clinical_scope',
          title: 'Scope of Proposed Clinical Care',
          content: 'This treatment proposal represents an itemized estimate based on diagnostic evaluation. Additional intraoperative procedures may be undertaken if medically required.',
        },
        {
          id: 'financial_terms',
          title: 'Financial Responsibilities & Pricing',
          content: 'Estimates are valid until the specified validUntil timestamp. Institutional discounts are subject to supervisor audit. Patient copay or financing obligations remain binding.',
        },
        {
          id: 'cancellation_policy',
          title: 'Procedure Cancellation & Deferral',
          content: 'Elective interventions may be rescheduled or cancelled with clinical justification at least 48 hours prior to scheduled admission.',
        },
        {
          id: 'informed_consent',
          title: 'Informed Consent & Pre-op Clearance',
          content: 'Formal procedure admission requires signed informed consent and completion of all multidisciplinary clearance criteria.',
        },
      ],
    };
  }

  // ─── 23. Notification & SMS Resend (Stage 16) ─────────────────────────────
  async resendOfferNotification(
    userId: string,
    offerId: string,
    dto?: ResendOfferNotificationDto,
    roles: string[] = [],
  ): Promise<ResendNotificationResponseDto> {
    const offer = await this.repo.findOfferById(offerId);
    if (!offer) {
      throw new NotFoundException(`Treatment offer '${offerId}' not found`);
    }

    // Authorization: Authoring doctor, facility admin, or system admin
    if (!this.isAdmin(roles) && !this.isStaff(roles)) {
      const doctorProfileId = await this.resolveDoctorProfile(userId);
      if (offer.doctorProfileId !== doctorProfileId) {
        throw new ForbiddenException('You can only resend notifications for your own treatment proposals');
      }
    }

    // Status validation
    if (offer.status === TreatmentOfferStatus.DRAFT) {
      throw new ConflictException('Offer is still in DRAFT state. Must be dispatched before sending reminders.');
    }
    if (['CANCELLED', 'DECLINED'].includes(offer.status)) {
      throw new ConflictException(`Cannot resend notification for offer in terminal '${offer.status}' state`);
    }
    if (new Date(offer.validUntil).getTime() < Date.now()) {
      throw new ConflictException('Treatment proposal has expired. Cannot resend reminder for expired proposals.');
    }

    // Rate-limiting / cooldown: 60 seconds
    const resentHistory = await this.repo.findOfferHistoryByAction(offer.id, 'NOTIFICATION_RESENT');
    if (resentHistory && resentHistory.length > 0) {
      const latest = resentHistory[resentHistory.length - 1];
      const elapsedMs = Date.now() - new Date(latest.createdAt).getTime();
      if (elapsedMs < 60000) {
        const remainingSec = Math.ceil((60000 - elapsedMs) / 1000);
        throw new ConflictException(`Notification dispatch cooldown active. Please wait ${remainingSec} seconds before requesting another reminder.`);
      }
    }

    // Recipient lookup
    const patient = await this.db.patientProfile.findUnique({
      where: { id: offer.patientProfileId },
      include: { user: { select: { phone: true, email: true } } },
    });
    if (!patient || !patient.user?.phone) {
      throw new BadRequestException('Patient does not have a verified contact phone number on file');
    }

    const maskedPhone = `${patient.user.phone.slice(0, 4)}****${patient.user.phone.slice(-2)}`;
    const messageText = dto?.customMessage ||
      `CareID: Reminder from your doctor regarding formal treatment proposal ${offer.offerNumber}. Please review and ratify before ${new Date(offer.validUntil).toLocaleDateString()}.`;

    let smsResult: { success: boolean; messageId: string; provider: string; error?: string } = {
      success: true,
      messageId: `msg_${crypto.randomUUID()}`,
      provider: 'console-sandbox',
    };

    if (this.smsGatewayService) {
      smsResult = await this.smsGatewayService.sendSms(patient.user.phone, messageText);
    }

    const deliveryStatus: 'SENT' | 'FAILED' = smsResult.success ? 'SENT' : 'FAILED';

    // Record in offer history
    await this.repo.createHistory(
      offer.id,
      'NOTIFICATION_RESENT',
      offer.status,
      offer.status,
      userId,
      this.isAdmin(roles) ? 'ADMIN' : this.isStaff(roles) ? 'STAFF' : 'DOCTOR',
      `Notification reminder resent to patient via SMS. Provider: ${smsResult.provider}, MsgId: ${smsResult.messageId}, Status: ${deliveryStatus}`,
      {
        channel: 'SMS',
        provider: smsResult.provider,
        messageId: smsResult.messageId,
        deliveryStatus,
        recipientMasked: maskedPhone,
        dispatchedAt: new Date().toISOString(),
      },
    );

    // In-app notification creation
    try {
      await this.db.notification.create({
        data: {
          recipientUserId: patient.userId,
          title: 'Treatment Proposal Reminder',
          message: messageText,
          notificationType: 'GENERAL' as any,
          priority: 'HIGH' as any,
          channel: 'IN_APP' as any,
          status: 'PENDING' as any,
          metadata: JSON.stringify({
            treatmentOfferId: offer.id,
            offerNumber: offer.offerNumber,
            facilityId: offer.facilityId,
            resendTimestamp: new Date().toISOString(),
          }),
        },
      });
    } catch {
      // Non-blocking
    }

    // Platform audit log
    try {
      await this.db.securityPlatformAuditLog.create({
        data: {
          userId,
          action: 'RESEND_TREATMENT_OFFER_NOTIFICATION',
          resource: 'treatment_offers',
          resourceId: offer.id,
          result: smsResult.success ? 'SUCCESS' : 'FAILURE',
          details: JSON.stringify({
            offerNumber: offer.offerNumber,
            patientProfileId: offer.patientProfileId,
            channel: 'SMS',
            messageId: smsResult.messageId,
            provider: smsResult.provider,
            deliveryStatus,
          }),
        },
      });
    } catch {
      try {
        await (this.db as any).auditLog.create({
          data: {
            userId,
            action: 'RESEND_TREATMENT_OFFER_NOTIFICATION',
            details: `Resent proposal reminder ${offer.offerNumber} to patient phone via ${smsResult.provider}`,
          },
        });
      } catch {}
    }

    return {
      treatmentOfferId: offer.id,
      offerNumber: offer.offerNumber,
      channel: 'SMS',
      recipientMasked: maskedPhone,
      status: deliveryStatus,
      messageId: smsResult.messageId,
      provider: smsResult.provider,
      dispatchedAt: new Date().toISOString(),
      cooldownSeconds: 60,
    };
  }
}
