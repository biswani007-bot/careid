import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { FacilityService } from '@modules/facility/application/use-cases/facility.service';
import { buildStyledCashDiscountApprovalPdf } from './cash-discount-pdf.builder';
import { NotificationService } from '@modules/notifications/application/use-cases/notification.service';
import {
  ApproveCashDiscountRequestDto,
  CashDiscountPaymentPreferenceDto,
  CounterOfferCashDiscountRequestDto,
  CreateCashDiscountRequestDto,
  RejectCashDiscountRequestDto,
  SupervisorCashDiscountDecisionDto,
} from '../../presentation/dto/cash-discount.dto';

function roundCents(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

function generateRequestNumber(): string {
  const now = new Date();
  const y = now.getUTCFullYear();
  const m = String(now.getUTCMonth() + 1).padStart(2, '0');
  const d = String(now.getUTCDate()).padStart(2, '0');
  const rand = Math.random().toString(36).substring(2, 8).toUpperCase();
  return `CDR-${y}${m}${d}-${rand}`;
}

@Injectable()
export class CashDiscountService {
  constructor(
    private readonly prisma: DatabaseService,
    private readonly facilityService: FacilityService,
    @Optional() private readonly notificationService?: NotificationService,
  ) {}

  // ─── Step 1: Eligible Facilities ─────────────────────────────────────────

  async listEligibleFacilities(query: {
    q?: string;
    facilityType?: string;
    category?: string;
  }) {
    const q = query.q?.trim();
    const facilityType = query.facilityType?.trim();
    const category = query.category?.trim();

    const facilities = await this.prisma.facility.findMany({
      where: {
        verificationStatus: 'VERIFIED',
        isDeleted: false,
        ...(facilityType ? { facilityType } : {}),
        ...(q
          ? {
              OR: [
                { name: { contains: q, mode: 'insensitive' } },
                { city: { contains: q, mode: 'insensitive' } },
                { state: { contains: q, mode: 'insensitive' } },
                { facilityType: { contains: q, mode: 'insensitive' } },
              ],
            }
          : {}),
      },
      include: {
        facilityProcedurePrices: {
          where: { isActive: true },
          include: {
            procedure: {
              select: { id: true, category: true, status: true },
            },
          },
        },
        doctors: {
          where: {
            isActive: true,
            doctor: { verificationStatus: 'VERIFIED', isDeleted: false },
          },
          select: { id: true },
        },
      },
      orderBy: { name: 'asc' },
    });

    const mapped = facilities
      .map((f) => {
        const activePrices = f.facilityProcedurePrices.filter(
          (p) => p.procedure?.status === 'ACTIVE',
        );
        const categories = Array.from(
          new Set(
            activePrices
              .map((p) => p.procedure?.category)
              .filter((c): c is string => Boolean(c && c.trim())),
          ),
        );
        return {
          id: f.id,
          name: f.name,
          facilityCode: f.facilityCode,
          facilityType: f.facilityType,
          city: f.city,
          state: f.state,
          country: f.country,
          streetAddress: f.streetAddress,
          billingCurrency: f.billingCurrency,
          verificationStatus: f.verificationStatus,
          availableCategories: categories,
          configuredProcedureCount: activePrices.length,
          eligibleDoctorCount: f.doctors.length,
        };
      })
      .filter((f) =>
        category
          ? f.availableCategories.some(
              (c) => c.toLowerCase() === category.toLowerCase(),
            )
          : true,
      );

    return mapped;
  }

  // ─── Step 2: Procedures at Selected Facility ─────────────────────────────

  async listFacilityProcedures(
    facilityId: string,
    query?: { q?: string; category?: string },
  ) {
    const facility = await this.prisma.facility.findFirst({
      where: {
        id: facilityId,
        verificationStatus: 'VERIFIED',
        isDeleted: false,
      },
    });
    if (!facility) {
      throw new NotFoundException('Verified facility not found');
    }

    const q = query?.q?.trim();
    const category = query?.category?.trim();

    const rows = await this.prisma.facilityProcedurePrice.findMany({
      where: {
        facilityId,
        isActive: true,
        procedure: {
          status: 'ACTIVE',
          ...(category ? { category: { equals: category, mode: 'insensitive' } } : {}),
          ...(q
            ? {
                OR: [
                  { name: { contains: q, mode: 'insensitive' } },
                  { code: { contains: q, mode: 'insensitive' } },
                  { category: { contains: q, mode: 'insensitive' } },
                ],
              }
            : {}),
        },
      },
      include: { procedure: true },
      orderBy: [{ procedure: { sortOrder: 'asc' } }, { procedure: { name: 'asc' } }],
    });

    return rows.map((r) => ({
      procedureId: r.procedure.id,
      code: r.procedure.code,
      name: r.procedure.name,
      category: r.procedure.category,
      description: r.procedure.description,
      referencePrice: roundCents(r.price),
      currency: r.currency || facility.billingCurrency || 'USD',
      isAvailable: r.isActive && r.procedure.status === 'ACTIVE',
    }));
  }

  // ─── Step 3: Doctors Associated with Selected Facility ───────────────────

  async listFacilityDoctors(
    facilityId: string,
    query?: { specialty?: string; q?: string },
  ) {
    const facility = await this.prisma.facility.findFirst({
      where: {
        id: facilityId,
        verificationStatus: 'VERIFIED',
        isDeleted: false,
      },
    });
    if (!facility) {
      throw new NotFoundException('Verified facility not found');
    }

    const specialty = query?.specialty?.trim();
    const q = query?.q?.trim();

    const associations = await this.prisma.doctorFacility.findMany({
      where: {
        facilityId,
        isActive: true,
        doctor: {
          verificationStatus: 'VERIFIED',
          isDeleted: false,
          ...(specialty
            ? {
                OR: [
                  { primarySpecialization: { contains: specialty, mode: 'insensitive' } },
                  { secondarySpecializations: { has: specialty } },
                ],
              }
            : {}),
          ...(q
            ? {
                OR: [
                  { fullName: { contains: q, mode: 'insensitive' } },
                  { primarySpecialization: { contains: q, mode: 'insensitive' } },
                ],
              }
            : {}),
        },
      },
      include: {
        doctor: true,
        facility: { select: { id: true, name: true, city: true, state: true } },
      },
      orderBy: { doctor: { fullName: 'asc' } },
    });

    return associations.map((a) => ({
      doctorProfileId: a.doctor.id,
      fullName: a.doctor.fullName,
      primarySpecialization: a.doctor.primarySpecialization,
      secondarySpecializations: a.doctor.secondarySpecializations,
      clinicalPracticeType: a.doctor.clinicalPracticeType,
      assignmentType: a.assignmentType,
      verificationStatus: a.doctor.verificationStatus,
      facilityId: a.facility.id,
      facilityName: a.facility.name,
    }));
  }

  // ─── Step 4: Eligible Financing Plans for Selected Facility ──────────────

  async listFacilityFinancingPlans(
    facilityId: string,
    referencePrice?: number,
  ) {
    const facility = await this.prisma.facility.findFirst({
      where: {
        id: facilityId,
        verificationStatus: 'VERIFIED',
        isDeleted: false,
      },
    });
    if (!facility) {
      throw new NotFoundException('Verified facility not found');
    }

    const packages = await this.prisma.financingPackage.findMany({
      where: {
        isActive: true,
        OR: [{ facilityId: null }, { facilityId }],
      },
      orderBy: { apr: 'asc' },
    });

    return packages.map((pkg) => {
      const tenureOptions =
        pkg.tenureMonths && pkg.tenureMonths.length > 0
          ? pkg.tenureMonths
          : [12];
      const defaultTenure = tenureOptions[0];
      let estimatedMonthlyPayment: number | null = null;

      if (referencePrice && referencePrice > 0) {
        const downPayment = roundCents(
          (referencePrice * (pkg.minDownPaymentPercent ?? 0)) / 100,
        );
        const principal = Math.max(0, roundCents(referencePrice - downPayment));
        const monthlyRate = (pkg.apr ?? 0) / 100 / 12;
        if (monthlyRate === 0) {
          estimatedMonthlyPayment = roundCents(principal / defaultTenure);
        } else {
          const factor = Math.pow(1 + monthlyRate, defaultTenure);
          estimatedMonthlyPayment = roundCents(
            (principal * (monthlyRate * factor)) / (factor - 1),
          );
        }
      }

      return {
        id: pkg.id,
        code: pkg.code,
        name: pkg.name,
        provider: pkg.provider,
        description: pkg.description,
        apr: pkg.apr,
        minDownPaymentPercent: pkg.minDownPaymentPercent,
        minCreditScore: pkg.minCreditScore,
        tenureMonths: tenureOptions,
        processingFee: pkg.processingFee,
        facilityId: pkg.facilityId,
        estimatedMonthlyPayment,
        defaultTenureMonths: defaultTenure,
      };
    });
  }

  // ─── Step 5: Submit Cash Discount Request ────────────────────────────────

  async createRequest(callerUserId: string, dto: CreateCashDiscountRequestDto) {
    const patient = await this.prisma.patientProfile.findFirst({
      where: { userId: callerUserId },
    });
    if (!patient) {
      throw new NotFoundException('Authenticated patient profile not found');
    }

    if (dto.idempotencyKey?.trim()) {
      const existing = await this.prisma.cashDiscountRequest.findUnique({
        where: { idempotencyKey: dto.idempotencyKey.trim() },
        include: this.defaultIncludes(),
      });
      if (existing) {
        if (existing.requestedByUserId !== callerUserId) {
          throw new ForbiddenException('Idempotency key belongs to another account');
        }
        return this.serializeRequest(existing);
      }
    }

    if (
      dto.paymentPreference === CashDiscountPaymentPreferenceDto.FINANCING &&
      !dto.financingPackageId
    ) {
      throw new BadRequestException(
        'financingPackageId is required when paymentPreference is FINANCING',
      );
    }

    const result = await this.prisma.$transaction(async (tx: any) => {
      const facility = await tx.facility.findFirst({
        where: {
          id: dto.facilityId,
          verificationStatus: 'VERIFIED',
          isDeleted: false,
        },
      });
      if (!facility) {
        throw new BadRequestException('Selected facility is not verified or active');
      }

      const facilityPrice = await tx.facilityProcedurePrice.findFirst({
        where: {
          facilityId: dto.facilityId,
          procedureId: dto.procedureId,
          isActive: true,
          procedure: { status: 'ACTIVE' },
        },
        include: { procedure: true },
      });
      if (!facilityPrice) {
        throw new BadRequestException(
          'Selected procedure is not configured or available at this facility',
        );
      }

      const doctorAssoc = await tx.doctorFacility.findFirst({
        where: {
          facilityId: dto.facilityId,
          doctorId: dto.doctorProfileId,
          isActive: true,
          doctor: { verificationStatus: 'VERIFIED', isDeleted: false },
        },
        include: { doctor: true },
      });
      if (!doctorAssoc) {
        throw new BadRequestException(
          'Selected doctor is not actively associated with this facility',
        );
      }

      if (dto.paymentPreference === CashDiscountPaymentPreferenceDto.FINANCING) {
        const pkg = await tx.financingPackage.findFirst({
          where: {
            id: dto.financingPackageId,
            isActive: true,
            OR: [{ facilityId: null }, { facilityId: dto.facilityId }],
          },
        });
        if (!pkg) {
          throw new BadRequestException(
            'Selected financing plan is not active or eligible for this facility',
          );
        }
      }

      const duplicate = await tx.cashDiscountRequest.findFirst({
        where: {
          patientProfileId: patient.id,
          facilityId: dto.facilityId,
          procedureId: dto.procedureId,
          doctorProfileId: dto.doctorProfileId,
          status: {
            in: [
              'SUBMITTED',
              'PENDING_DOCTOR_REVIEW',
              'PENDING_SUPERVISOR_APPROVAL',
              'COUNTER_OFFERED',
            ],
          },
        },
      });
      if (duplicate) {
        throw new ConflictException(
          `An active request (${duplicate.requestNumber}) already exists for this facility, procedure, and doctor.`,
        );
      }

      const referencePrice = roundCents(facilityPrice.price);
      const currency =
        facilityPrice.currency || facility.billingCurrency || 'USD';
      const nowIso = new Date().toISOString();

      const created = await tx.cashDiscountRequest.create({
        data: {
          requestNumber: generateRequestNumber(),
          idempotencyKey: dto.idempotencyKey?.trim() || null,
          patientProfileId: patient.id,
          requestedByUserId: callerUserId,
          facilityId: dto.facilityId,
          procedureId: dto.procedureId,
          doctorProfileId: dto.doctorProfileId,
          paymentPreference: dto.paymentPreference,
          financingPackageId:
            dto.paymentPreference === CashDiscountPaymentPreferenceDto.FINANCING
              ? dto.financingPackageId
              : null,
          referencePrice,
          currency,
          requestedDiscountPercent:
            dto.requestedDiscountPercent !== undefined
              ? roundCents(dto.requestedDiscountPercent)
              : null,
          patientNotes: dto.patientNotes?.trim() || null,
          status: 'PENDING_DOCTOR_REVIEW',
          auditTrail: [
            {
              action: 'SUBMITTED',
              actorUserId: callerUserId,
              actorRole: 'PATIENT',
              timestamp: nowIso,
              details: `Request submitted for ${facilityPrice.procedure.name} at ${facility.name} with payment preference ${dto.paymentPreference}.`,
            },
          ],
        },
        include: this.defaultIncludes(),
      });

      return { created, doctorUserId: doctorAssoc.doctor.userId };
    });

    if (this.notificationService && result.doctorUserId) {
      await this.notificationService.createNotification(callerUserId, {
        recipientUserId: result.doctorUserId,
        notificationType: 'DOCTOR',
        channel: 'PUSH',
        title: 'New Cash Discount Request',
        message:
          'A patient has submitted a treatment payment request for your review.',
        metadata: {
          cashDiscountRequestId: result.created.id,
          requestNumber: result.created.requestNumber,
          eventType: 'CASH_DISCOUNT_REQUEST_CREATED',
          nonPhiPushTitle: 'New Cash Discount Request',
          nonPhiPushBody:
            'A patient has submitted a treatment payment request for your review.',
          actionUrl: `/cash-discount-requests/${result.created.id}`,
        },
      });
    }

    return this.serializeRequest(result.created);
  }

  // ─── Patient Queries & Actions ───────────────────────────────────────────

  async listPatientRequests(callerUserId: string) {
    const patient = await this.prisma.patientProfile.findFirst({
      where: { userId: callerUserId },
    });
    if (!patient) {
      return [];
    }

    const rows = await this.prisma.cashDiscountRequest.findMany({
      where: { patientProfileId: patient.id },
      include: this.defaultIncludes(),
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
    return rows.map((r) => this.serializeRequest(r));
  }

  async getRequestById(
    callerUserId: string,
    callerRoles: string[] = [],
    id: string,
  ) {
    const req = await this.prisma.cashDiscountRequest.findFirst({
      where: { OR: [{ id }, { requestNumber: id }] },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException(`Cash discount request '${id}' not found`);
    }

    const isAdmin = callerRoles.some((r) =>
      ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r.toUpperCase()),
    );

    const [pricingRules, patient, doctor] = await Promise.all([
      this.facilityService.getPricingRules(req.facilityId),
      !isAdmin
        ? this.prisma.patientProfile.findFirst({ where: { userId: callerUserId } })
        : Promise.resolve(null),
      !isAdmin
        ? this.prisma.doctorProfile.findFirst({
            where: { userId: callerUserId, isDeleted: false },
          })
        : Promise.resolve(null),
    ]);

    if (!isAdmin) {
      const isOwnerPatient = patient && patient.id === req.patientProfileId;
      const isAssignedDoctor = doctor && doctor.id === req.doctorProfileId;
      if (!isOwnerPatient && !isAssignedDoctor) {
        throw new ForbiddenException(
          'You are not authorized to access this cash discount request',
        );
      }
    }

    return {
      ...this.serializeRequest(req),
      facilityPolicy: pricingRules,
    };
  }

  async getRequestApprovalPdf(
    callerUserId: string,
    id: string,
  ): Promise<{ buffer: Buffer; filename: string; requestNumber: string }> {
    const patient = await this.prisma.patientProfile.findFirst({
      where: { userId: callerUserId },
    });
    if (!patient) {
      throw new ForbiddenException('Only the owning patient can download this approval PDF');
    }

    const req = await this.prisma.cashDiscountRequest.findFirst({
      where: { OR: [{ id }, { requestNumber: id }] },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException(`Cash discount request '${id}' not found`);
    }
    if (req.patientProfileId !== patient.id) {
      throw new ForbiddenException('You are not authorized to access this cash discount approval PDF');
    }
    if (req.status !== 'APPROVED') {
      throw new BadRequestException(
        `Approval PDF is only available for APPROVED requests (current status: ${req.status})`,
      );
    }

    const s = this.serializeRequest(req);
    const currency = s.currency || 'USD';
    const fmtMoney = (v: number | null | undefined) =>
      `${currency} ${Number(v ?? 0).toLocaleString('en-US', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2,
      })}`;
    const fmtDate = (d: Date | string | null | undefined) => {
      if (!d) return 'N/A';
      const parsed = new Date(d);
      return Number.isNaN(parsed.getTime()) ? String(d) : parsed.toISOString().split('T')[0];
    };

    const approvalDate = fmtDate(s.doctorReviewedAt || s.supervisorReviewedAt || s.updatedAt);
    const termsAcceptanceStatus = s.patientAcceptedAt
      ? `Accepted on ${fmtDate(s.patientAcceptedAt)}`
      : 'Pending Your Acceptance';
    const paymentPreferenceLabel =
      s.paymentPreference === 'FINANCING'
        ? `Financing${s.financingPackage?.name ? ` (${s.financingPackage.name})` : ''}`
        : 'Full Payment';
    const verificationId = `VER-${s.requestNumber}-${String(s.id).slice(0, 8).toUpperCase()}`;
    const generatedAt = new Date().toISOString();

    const buffer = buildStyledCashDiscountApprovalPdf({
      requestNumber: s.requestNumber,
      verificationId,
      generatedAt,
      status: s.status,
      termsAcceptanceStatus,
      patientName: s.patient?.fullName || 'Verified Patient',
      patientNumber: s.patient?.patientNumber || s.patientProfileId,
      doctorName: s.doctor?.fullName || 'Assigned Doctor',
      doctorSpecialty: s.doctor?.primarySpecialization || null,
      facilityName: s.facility?.name || 'CareID Partner Facility',
      procedureName: s.procedure?.name || 'Medical Procedure',
      procedureCode: s.procedure?.code || null,
      originalPriceFormatted: fmtMoney(s.referencePrice),
      discountPercentFormatted: `${Number(s.approvedDiscountPercent ?? 0).toFixed(0)}%`,
      discountAmountFormatted: fmtMoney(s.approvedDiscountAmount),
      finalPayableFormatted: fmtMoney(s.finalPayableAmount),
      approvalDate,
      paymentPreference: paymentPreferenceLabel,
      paymentStatus: 'Pending',
    });

    return {
      buffer,
      filename: `${s.requestNumber}-approval.pdf`,
      requestNumber: s.requestNumber,
    };
  }

  async acceptFinalTerms(callerUserId: string, id: string) {
    const patient = await this.prisma.patientProfile.findFirst({
      where: { userId: callerUserId },
    });
    if (!patient) {
      throw new NotFoundException('Authenticated patient profile not found');
    }

    const req = await this.prisma.cashDiscountRequest.findUnique({
      where: { id },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException('Cash discount request not found');
    }
    if (req.patientProfileId !== patient.id) {
      throw new ForbiddenException('You can only accept terms on your own request');
    }
    if (req.status !== 'APPROVED' && req.status !== 'COUNTER_OFFERED') {
      throw new BadRequestException(
        `Cannot accept terms when status is ${req.status}`,
      );
    }

    const now = new Date();
    const audit = Array.isArray(req.auditTrail) ? [...(req.auditTrail as any[])] : [];
    const fromCounter = req.status === 'COUNTER_OFFERED';

    const approvedPercent = fromCounter
      ? Number(req.counterOfferDiscountPercent ?? 0)
      : Number(req.approvedDiscountPercent ?? 0);
    const approvedAmount = fromCounter
      ? Number(req.counterOfferDiscountAmount ?? 0)
      : Number(req.approvedDiscountAmount ?? 0);
    const finalPayable = fromCounter
      ? Number(req.counterOfferFinalAmount ?? req.referencePrice)
      : Number(req.finalPayableAmount ?? req.referencePrice);

    audit.push({
      action: fromCounter ? 'COUNTER_OFFER_ACCEPTED' : 'TERMS_ACCEPTED',
      actorUserId: callerUserId,
      actorRole: 'PATIENT',
      timestamp: now.toISOString(),
      details: `Patient accepted final payable amount ${req.currency} ${finalPayable.toFixed(2)}.`,
    });

    const updated = await this.prisma.cashDiscountRequest.update({
      where: { id },
      data: {
        status: 'APPROVED',
        approvedDiscountPercent: roundCents(approvedPercent),
        approvedDiscountAmount: roundCents(approvedAmount),
        finalPayableAmount: roundCents(finalPayable),
        patientAcceptedAt: now,
        auditTrail: audit,
      },
      include: this.defaultIncludes(),
    });

    return this.serializeRequest(updated);
  }

  async cancelRequest(callerUserId: string, id: string) {
    const patient = await this.prisma.patientProfile.findFirst({
      where: { userId: callerUserId },
    });
    if (!patient) {
      throw new NotFoundException('Authenticated patient profile not found');
    }

    const req = await this.prisma.cashDiscountRequest.findUnique({
      where: { id },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException('Cash discount request not found');
    }
    if (req.patientProfileId !== patient.id) {
      throw new ForbiddenException('You can only cancel your own request');
    }
    if (
      ![
        'DRAFT',
        'SUBMITTED',
        'PENDING_DOCTOR_REVIEW',
        'PENDING_SUPERVISOR_APPROVAL',
        'COUNTER_OFFERED',
      ].includes(req.status)
    ) {
      throw new BadRequestException(
        `Cannot cancel request in status ${req.status}`,
      );
    }

    const now = new Date();
    const audit = Array.isArray(req.auditTrail) ? [...(req.auditTrail as any[])] : [];
    audit.push({
      action: 'CANCELLED',
      actorUserId: callerUserId,
      actorRole: 'PATIENT',
      timestamp: now.toISOString(),
      details: 'Patient cancelled cash discount request.',
    });

    const updated = await this.prisma.cashDiscountRequest.update({
      where: { id },
      data: {
        status: 'CANCELLED',
        cancelledAt: now,
        auditTrail: audit,
      },
      include: this.defaultIncludes(),
    });

    return this.serializeRequest(updated);
  }

  // ─── Doctor Queries & Actions ────────────────────────────────────────────

  async listDoctorRequests(callerUserId: string, statusFilter?: string) {
    const doctor = await this.prisma.doctorProfile.findFirst({
      where: { userId: callerUserId, isDeleted: false },
    });
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found for authenticated user');
    }

    const rows = await this.prisma.cashDiscountRequest.findMany({
      where: {
        doctorProfileId: doctor.id,
        ...(statusFilter ? { status: statusFilter as any } : {}),
      },
      include: this.defaultIncludes(),
      orderBy: { createdAt: 'desc' },
      take: 100,
    });

    return rows.map((r) => this.serializeRequest(r));
  }

  async doctorApprove(
    callerUserId: string,
    id: string,
    dto: ApproveCashDiscountRequestDto,
  ) {
    const doctor = await this.prisma.doctorProfile.findFirst({
      where: { userId: callerUserId, isDeleted: false },
    });
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }

    const req = await this.prisma.cashDiscountRequest.findUnique({
      where: { id },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException('Cash discount request not found');
    }
    if (req.doctorProfileId !== doctor.id) {
      throw new ForbiddenException(
        'Only the assigned doctor can review this request',
      );
    }
    if (req.status !== 'PENDING_DOCTOR_REVIEW' && req.status !== 'SUBMITTED') {
      throw new BadRequestException(
        `Request cannot be approved in status ${req.status}`,
      );
    }

    const referencePrice = Number(req.referencePrice);
    const { percent, amount, finalAmount } = this.computeDiscount(
      referencePrice,
      dto.approvedDiscountPercent,
      dto.approvedDiscountAmount,
    );

    const rules = await this.facilityService.getPricingRules(req.facilityId);
    const maxCeiling = rules.maxDiscountCeilingPercent ?? 30;
    const supervisorThreshold =
      rules.supervisorApprovalRequiredThresholdPercent ?? 15;

    if (percent > maxCeiling) {
      throw new BadRequestException(
        `Requested discount (${percent}%) exceeds facility ceiling (${maxCeiling}%).`,
      );
    }

    const requiresSupervisor = percent > supervisorThreshold;
    const nextStatus = requiresSupervisor
      ? 'PENDING_SUPERVISOR_APPROVAL'
      : 'APPROVED';

    const now = new Date();
    const audit = Array.isArray(req.auditTrail) ? [...(req.auditTrail as any[])] : [];
    audit.push({
      action: requiresSupervisor
        ? 'DOCTOR_APPROVED_ESCALATED'
        : 'DOCTOR_APPROVED',
      actorUserId: callerUserId,
      actorRole: 'DOCTOR',
      timestamp: now.toISOString(),
      details: requiresSupervisor
        ? `Doctor approved ${percent}% (${req.currency} ${amount.toFixed(2)}); escalated for supervisor approval (exceeds ${supervisorThreshold}% threshold).`
        : `Doctor approved ${percent}% (${req.currency} ${amount.toFixed(2)}); final payable ${req.currency} ${finalAmount.toFixed(2)}.`,
    });

    const updated = await this.prisma.cashDiscountRequest.update({
      where: { id },
      data: {
        status: nextStatus,
        approvedDiscountPercent: percent,
        approvedDiscountAmount: amount,
        finalPayableAmount: finalAmount,
        doctorNotes: dto.doctorNotes?.trim() || null,
        doctorReviewedAt: now,
        auditTrail: audit,
      },
      include: this.defaultIncludes(),
    });

    if (this.notificationService) {
      await this.notificationService.createNotification(callerUserId, {
        recipientUserId: req.requestedByUserId,
        notificationType: 'PATIENT',
        channel: 'PUSH',
        title: requiresSupervisor
          ? 'Cash Discount Pending Supervisor Review'
          : 'Your Cash Discount Request Was Approved',
        message: requiresSupervisor
          ? 'Your doctor reviewed your request and routed it for final facility approval.'
          : 'Your doctor approved your cash discount request. Open CareID to review and accept the final terms.',
        metadata: {
          cashDiscountRequestId: req.id,
          requestNumber: req.requestNumber,
          eventType: requiresSupervisor
            ? 'CASH_DISCOUNT_ESCALATED'
            : 'CASH_DISCOUNT_APPROVED',
          nonPhiPushTitle: 'Cash Discount Update',
          nonPhiPushBody:
            'Your treatment payment request has an update. Open CareID to view details.',
        },
      });
    }

    return this.serializeRequest(updated);
  }

  async doctorReject(
    callerUserId: string,
    id: string,
    dto: RejectCashDiscountRequestDto,
  ) {
    const doctor = await this.prisma.doctorProfile.findFirst({
      where: { userId: callerUserId, isDeleted: false },
    });
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }

    const req = await this.prisma.cashDiscountRequest.findUnique({
      where: { id },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException('Cash discount request not found');
    }
    if (req.doctorProfileId !== doctor.id) {
      throw new ForbiddenException(
        'Only the assigned doctor can reject this request',
      );
    }
    if (
      ![
        'PENDING_DOCTOR_REVIEW',
        'SUBMITTED',
        'COUNTER_OFFERED',
      ].includes(req.status)
    ) {
      throw new BadRequestException(
        `Request cannot be rejected in status ${req.status}`,
      );
    }

    const now = new Date();
    const audit = Array.isArray(req.auditTrail) ? [...(req.auditTrail as any[])] : [];
    audit.push({
      action: 'DOCTOR_REJECTED',
      actorUserId: callerUserId,
      actorRole: 'DOCTOR',
      timestamp: now.toISOString(),
      details: `Doctor declined request. Reason: ${dto.rejectionReason.trim()}`,
    });

    const updated = await this.prisma.cashDiscountRequest.update({
      where: { id },
      data: {
        status: 'REJECTED',
        rejectionReason: dto.rejectionReason.trim(),
        doctorNotes: dto.doctorNotes?.trim() || null,
        doctorReviewedAt: now,
        auditTrail: audit,
      },
      include: this.defaultIncludes(),
    });

    if (this.notificationService) {
      await this.notificationService.createNotification(callerUserId, {
        recipientUserId: req.requestedByUserId,
        notificationType: 'PATIENT',
        channel: 'PUSH',
        title: 'Cash Discount Request Declined',
        message:
          'Your cash discount request was declined. Open CareID to view the reason or choose another option.',
        metadata: {
          cashDiscountRequestId: req.id,
          requestNumber: req.requestNumber,
          eventType: 'CASH_DISCOUNT_REJECTED',
          nonPhiPushTitle: 'Cash Discount Update',
          nonPhiPushBody:
            'Your treatment payment request has an update. Open CareID to view details.',
        },
      });
    }

    return this.serializeRequest(updated);
  }

  async doctorCounterOffer(
    callerUserId: string,
    id: string,
    dto: CounterOfferCashDiscountRequestDto,
  ) {
    const doctor = await this.prisma.doctorProfile.findFirst({
      where: { userId: callerUserId, isDeleted: false },
    });
    if (!doctor) {
      throw new NotFoundException('Doctor profile not found');
    }

    const req = await this.prisma.cashDiscountRequest.findUnique({
      where: { id },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException('Cash discount request not found');
    }
    if (req.doctorProfileId !== doctor.id) {
      throw new ForbiddenException(
        'Only the assigned doctor can counter-offer this request',
      );
    }
    if (req.status !== 'PENDING_DOCTOR_REVIEW' && req.status !== 'SUBMITTED') {
      throw new BadRequestException(
        `Cannot send counter offer in status ${req.status}`,
      );
    }

    const referencePrice = Number(req.referencePrice);
    const { percent, amount, finalAmount } = this.computeDiscount(
      referencePrice,
      dto.counterOfferDiscountPercent,
      dto.counterOfferDiscountAmount,
    );

    const rules = await this.facilityService.getPricingRules(req.facilityId);
    const maxCeiling = rules.maxDiscountCeilingPercent ?? 30;
    if (percent > maxCeiling) {
      throw new BadRequestException(
        `Counter-offer discount (${percent}%) exceeds facility ceiling (${maxCeiling}%).`,
      );
    }

    const now = new Date();
    const audit = Array.isArray(req.auditTrail) ? [...(req.auditTrail as any[])] : [];
    audit.push({
      action: 'DOCTOR_COUNTER_OFFERED',
      actorUserId: callerUserId,
      actorRole: 'DOCTOR',
      timestamp: now.toISOString(),
      details: `Doctor proposed counter offer: ${percent}% (${req.currency} ${amount.toFixed(2)}), final payable ${req.currency} ${finalAmount.toFixed(2)}.`,
    });

    const updated = await this.prisma.cashDiscountRequest.update({
      where: { id },
      data: {
        status: 'COUNTER_OFFERED',
        counterOfferDiscountPercent: percent,
        counterOfferDiscountAmount: amount,
        counterOfferFinalAmount: finalAmount,
        counterOfferNotes: dto.counterOfferNotes.trim(),
        doctorReviewedAt: now,
        auditTrail: audit,
      },
      include: this.defaultIncludes(),
    });

    if (this.notificationService) {
      await this.notificationService.createNotification(callerUserId, {
        recipientUserId: req.requestedByUserId,
        notificationType: 'PATIENT',
        channel: 'PUSH',
        title: 'Counter Offer on Cash Discount Request',
        message:
          'Your doctor proposed revised discount terms. Open CareID to review and accept or decline.',
        metadata: {
          cashDiscountRequestId: req.id,
          requestNumber: req.requestNumber,
          eventType: 'CASH_DISCOUNT_COUNTER_OFFERED',
          nonPhiPushTitle: 'Cash Discount Update',
          nonPhiPushBody:
            'Your doctor sent a counter offer. Open CareID to review.',
        },
      });
    }

    return this.serializeRequest(updated);
  }

  // ─── Admin / Supervisor Queries & Escalation ─────────────────────────────

  async listAdminRequests(statusFilter?: string) {
    const rows = await this.prisma.cashDiscountRequest.findMany({
      where: statusFilter ? { status: statusFilter as any } : undefined,
      include: this.defaultIncludes(),
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
    return rows.map((r) => this.serializeRequest(r));
  }

  async supervisorDecision(
    callerUserId: string,
    id: string,
    dto: SupervisorCashDiscountDecisionDto,
  ) {
    const req = await this.prisma.cashDiscountRequest.findUnique({
      where: { id },
      include: this.defaultIncludes(),
    });
    if (!req) {
      throw new NotFoundException('Cash discount request not found');
    }
    if (req.status !== 'PENDING_SUPERVISOR_APPROVAL') {
      throw new BadRequestException(
        `Supervisor escalation decision only applies to PENDING_SUPERVISOR_APPROVAL (current: ${req.status}).`,
      );
    }
    if (dto.decision === 'REJECT' && !dto.rejectionReason?.trim()) {
      throw new BadRequestException(
        'rejectionReason is required when rejecting an escalated request',
      );
    }

    const now = new Date();
    const audit = Array.isArray(req.auditTrail) ? [...(req.auditTrail as any[])] : [];
    const approved = dto.decision === 'APPROVE';

    audit.push({
      action: approved ? 'SUPERVISOR_APPROVED' : 'SUPERVISOR_REJECTED',
      actorUserId: callerUserId,
      actorRole: 'SUPERVISOR',
      timestamp: now.toISOString(),
      details: approved
        ? `Supervisor approved escalated discount (${Number(req.approvedDiscountPercent ?? 0)}%).`
        : `Supervisor declined escalated discount: ${dto.rejectionReason?.trim()}`,
    });

    const updated = await this.prisma.cashDiscountRequest.update({
      where: { id },
      data: {
        status: approved ? 'APPROVED' : 'REJECTED',
        supervisorNotes: dto.supervisorNotes?.trim() || null,
        supervisorApprovedBy: callerUserId,
        supervisorReviewedAt: now,
        ...(approved ? {} : { rejectionReason: dto.rejectionReason?.trim() }),
        auditTrail: audit,
      },
      include: this.defaultIncludes(),
    });

    if (this.notificationService) {
      await this.notificationService.createNotification(callerUserId, {
        recipientUserId: req.requestedByUserId,
        notificationType: 'PATIENT',
        channel: 'PUSH',
        title: approved
          ? 'Your Cash Discount Request Was Approved'
          : 'Cash Discount Request Declined',
        message: approved
          ? 'Final facility approval is complete. Open CareID to review and accept your final terms.'
          : 'Your cash discount request could not be approved under facility policy.',
        metadata: {
          cashDiscountRequestId: req.id,
          requestNumber: req.requestNumber,
          eventType: approved
            ? 'CASH_DISCOUNT_APPROVED'
            : 'CASH_DISCOUNT_REJECTED',
          nonPhiPushTitle: 'Cash Discount Update',
          nonPhiPushBody:
            'Your treatment payment request has an update. Open CareID to view details.',
        },
      });
    }

    return this.serializeRequest(updated);
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  private computeDiscount(
    referencePrice: number,
    discountPercent?: number,
    discountAmount?: number,
  ): { percent: number; amount: number; finalAmount: number } {
    if (discountPercent === undefined && discountAmount === undefined) {
      throw new BadRequestException(
        'Either discount percent or discount amount must be provided',
      );
    }

    let percent = 0;
    let amount = 0;
    if (discountPercent !== undefined) {
      percent = roundCents(discountPercent);
      amount = roundCents((referencePrice * percent) / 100);
    } else if (discountAmount !== undefined) {
      amount = roundCents(discountAmount);
      percent =
        referencePrice > 0 ? roundCents((amount / referencePrice) * 100) : 0;
    }

    if (amount < 0 || percent < 0 || amount > referencePrice) {
      throw new BadRequestException(
        'Discount amount must be between 0 and the procedure reference price',
      );
    }

    const finalAmount = roundCents(referencePrice - amount);
    return { percent, amount, finalAmount };
  }

  private defaultIncludes() {
    return {
      patientProfile: {
        select: {
          id: true,
          firstName: true,
          lastName: true,
          patientNumber: true,
        },
      },
      facility: {
        select: {
          id: true,
          name: true,
          facilityCode: true,
          facilityType: true,
          city: true,
          state: true,
          billingCurrency: true,
        },
      },
      procedure: {
        select: {
          id: true,
          code: true,
          name: true,
          category: true,
          description: true,
        },
      },
      doctorProfile: {
        select: {
          id: true,
          userId: true,
          fullName: true,
          primarySpecialization: true,
        },
      },
      financingPackage: {
        select: {
          id: true,
          code: true,
          name: true,
          provider: true,
          apr: true,
          tenureMonths: true,
          processingFee: true,
          minDownPaymentPercent: true,
        },
      },
    };
  }

  private serializeRequest(req: any) {
    return {
      id: req.id,
      requestNumber: req.requestNumber,
      patientProfileId: req.patientProfileId,
      facilityId: req.facilityId,
      procedureId: req.procedureId,
      doctorProfileId: req.doctorProfileId,
      paymentPreference: req.paymentPreference,
      financingPackageId: req.financingPackageId,
      referencePrice: Number(req.referencePrice),
      currency: req.currency,
      requestedDiscountPercent:
        req.requestedDiscountPercent != null
          ? Number(req.requestedDiscountPercent)
          : null,
      approvedDiscountPercent:
        req.approvedDiscountPercent != null
          ? Number(req.approvedDiscountPercent)
          : null,
      approvedDiscountAmount:
        req.approvedDiscountAmount != null
          ? Number(req.approvedDiscountAmount)
          : null,
      finalPayableAmount:
        req.finalPayableAmount != null ? Number(req.finalPayableAmount) : null,
      counterOfferDiscountPercent:
        req.counterOfferDiscountPercent != null
          ? Number(req.counterOfferDiscountPercent)
          : null,
      counterOfferDiscountAmount:
        req.counterOfferDiscountAmount != null
          ? Number(req.counterOfferDiscountAmount)
          : null,
      counterOfferFinalAmount:
        req.counterOfferFinalAmount != null
          ? Number(req.counterOfferFinalAmount)
          : null,
      counterOfferNotes: req.counterOfferNotes,
      patientNotes: req.patientNotes,
      doctorNotes: req.doctorNotes,
      rejectionReason: req.rejectionReason,
      supervisorNotes: req.supervisorNotes,
      status: req.status,
      doctorReviewedAt: req.doctorReviewedAt,
      supervisorReviewedAt: req.supervisorReviewedAt,
      patientAcceptedAt: req.patientAcceptedAt,
      cancelledAt: req.cancelledAt,
      createdAt: req.createdAt,
      updatedAt: req.updatedAt,
      auditTrail: Array.isArray(req.auditTrail) ? req.auditTrail : [],
      patient: req.patientProfile
        ? {
            id: req.patientProfile.id,
            fullName:
              [req.patientProfile.firstName, req.patientProfile.lastName]
                .filter(Boolean)
                .join(' ') ||
              req.patientProfile.patientNumber ||
              'Patient',
            patientNumber: req.patientProfile.patientNumber,
          }
        : null,
      facility: req.facility ?? null,
      procedure: req.procedure ?? null,
      doctor: req.doctorProfile ?? null,
      financingPackage: req.financingPackage ?? null,
    };
  }
}
