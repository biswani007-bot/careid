import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Query,
  Req,
  Res,
  UseGuards,
} from '@nestjs/common';
import type { Response } from 'express';
import { AuthGuard } from '@nestjs/passport';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { CashDiscountService } from '../../application/use-cases/cash-discount.service';
import {
  ApproveCashDiscountRequestDto,
  CounterOfferCashDiscountRequestDto,
  CreateCashDiscountRequestDto,
  RejectCashDiscountRequestDto,
  SupervisorCashDiscountDecisionDto,
} from '../dto/cash-discount.dto';

@ApiTags('Cash Discount Requests')
@Controller()
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class CashDiscountController {
  constructor(private readonly service: CashDiscountService) {}

  // ─── Patient Discovery & Submission ──────────────────────────────────────

  @Get('cash-discounts/facilities')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List verified facilities eligible for cash discount requests' })
  async listEligibleFacilities(
    @Query('q') q?: string,
    @Query('facilityType') facilityType?: string,
    @Query('category') category?: string,
  ) {
    return this.service.listEligibleFacilities({ q, facilityType, category });
  }

  @Get('cash-discounts/facilities/:facilityId/procedures')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List active procedures configured for a verified facility' })
  async listFacilityProcedures(
    @Param('facilityId') facilityId: string,
    @Query('q') q?: string,
    @Query('category') category?: string,
  ) {
    return this.service.listFacilityProcedures(facilityId, { q, category });
  }

  @Get('cash-discounts/facilities/:facilityId/doctors')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List verified doctors actively associated with a facility' })
  async listFacilityDoctors(
    @Param('facilityId') facilityId: string,
    @Query('specialty') specialty?: string,
    @Query('q') q?: string,
  ) {
    return this.service.listFacilityDoctors(facilityId, { specialty, q });
  }

  @Get('cash-discounts/facilities/:facilityId/financing-plans')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List active admin-managed financing plans eligible for a facility' })
  async listFacilityFinancingPlans(
    @Param('facilityId') facilityId: string,
    @Query('referencePrice') referencePrice?: string,
  ) {
    const parsedPrice = referencePrice ? Number(referencePrice) : undefined;
    return this.service.listFacilityFinancingPlans(
      facilityId,
      parsedPrice && !Number.isNaN(parsedPrice) ? parsedPrice : undefined,
    );
  }

  @Post('cash-discounts/requests')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Submit a new patient cash discount / payment preference request' })
  async createRequest(
    @Req() req: any,
    @Body() dto: CreateCashDiscountRequestDto,
  ) {
    return this.service.createRequest(req.user?.userId, dto);
  }

  @Get('cash-discounts/requests')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List cash discount requests for the authenticated patient' })
  async listMyRequests(@Req() req: any) {
    return this.service.listPatientRequests(req.user?.userId);
  }

  @Get('cash-discounts/requests/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get cash discount request details (owner patient, assigned doctor, or admin)' })
  async getRequestById(@Req() req: any, @Param('id') id: string) {
    return this.service.getRequestById(
      req.user?.userId,
      req.user?.roles || [],
      id,
    );
  }

  @Get('cash-discounts/requests/:id/pdf')
  @ApiOperation({ summary: 'Download authoritative approval PDF for an approved cash discount request (owner patient only)' })
  async getRequestApprovalPdf(
    @Req() req: any,
    @Param('id') id: string,
    @Res() res: Response,
  ) {
    const { buffer, filename } = await this.service.getRequestApprovalPdf(
      req.user?.userId,
      id,
    );
    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `inline; filename="${filename}"`);
    res.setHeader('Cache-Control', 'no-store');
    res.status(HttpStatus.OK).send(buffer);
  }

  @Post('cash-discounts/requests/:id/accept-terms')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Patient explicitly accepts doctor-approved or counter-offered final terms' })
  async acceptTerms(@Req() req: any, @Param('id') id: string) {
    return this.service.acceptFinalTerms(req.user?.userId, id);
  }

  @Post('cash-discounts/requests/:id/cancel')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Patient cancels a pending cash discount request' })
  async cancelRequest(@Req() req: any, @Param('id') id: string) {
    return this.service.cancelRequest(req.user?.userId, id);
  }

  // ─── Doctor Review Endpoints ─────────────────────────────────────────────

  @Get('doctors/cash-discount-requests')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List cash discount requests assigned to the authenticated doctor' })
  async listDoctorRequests(
    @Req() req: any,
    @Query('status') status?: string,
  ) {
    return this.service.listDoctorRequests(req.user?.userId, status);
  }

  @Get('doctors/cash-discount-requests/:id')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get cash discount request details for the assigned doctor' })
  async getDoctorRequestById(@Req() req: any, @Param('id') id: string) {
    return this.service.getRequestById(
      req.user?.userId,
      req.user?.roles || [],
      id,
    );
  }

  @Post('doctors/cash-discount-requests/:id/approve')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Doctor approves a cash discount request within facility policy limits' })
  async doctorApprove(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: ApproveCashDiscountRequestDto,
  ) {
    return this.service.doctorApprove(req.user?.userId, id, dto);
  }

  @Post('doctors/cash-discount-requests/:id/reject')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Doctor rejects a cash discount request with a required reason' })
  async doctorReject(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: RejectCashDiscountRequestDto,
  ) {
    return this.service.doctorReject(req.user?.userId, id, dto);
  }

  @Post('doctors/cash-discount-requests/:id/counter-offer')
  @Roles('DOCTOR')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Doctor proposes revised discount terms for patient review' })
  async doctorCounterOffer(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: CounterOfferCashDiscountRequestDto,
  ) {
    return this.service.doctorCounterOffer(req.user?.userId, id, dto);
  }

  // ─── Admin / Supervisor Escalation Endpoints ─────────────────────────────

  @Get('admin/cash-discount-requests')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List all cash discount requests and audit trails for authorized admins' })
  async listAdminRequests(@Query('status') status?: string) {
    return this.service.listAdminRequests(status);
  }

  @Post('admin/cash-discount-requests/:id/supervisor-decision')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Supervisor approves or declines an escalated cash discount request' })
  async supervisorDecision(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: SupervisorCashDiscountDecisionDto,
  ) {
    return this.service.supervisorDecision(req.user?.userId, id, dto);
  }
}
