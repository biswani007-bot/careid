import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Put,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOperation,
  ApiParam,
  ApiQuery,
  ApiResponse as SwaggerResponse,
  ApiTags,
} from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { DoctorConsultationService } from '../../application/use-cases/doctor-consultation.service';
import {
  ConsultationServiceResponseDto,
  CreateConsultationServiceDto,
  ToggleConsultationServiceStatusDto,
  UpdateConsultationServiceDto,
} from '../dto/consultation-service.dto';

@ApiTags('Doctor Consultation Services')
@Controller()
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class DoctorConsultationController {
  constructor(
    private readonly consultationService: DoctorConsultationService,
  ) {}

  @Get('doctors/me/consultation-services')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List consultation services configured by the authenticated doctor' })
  @SwaggerResponse({ status: 200, type: [ConsultationServiceResponseDto] })
  async getMyServices(@Req() req: any): Promise<ConsultationServiceResponseDto[]> {
    return this.consultationService.getMyServices(req.user.userId);
  }

  @Post('doctors/me/consultation-services')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create a consultation service for the authenticated doctor' })
  @SwaggerResponse({ status: 201, type: ConsultationServiceResponseDto })
  async createMyService(
    @Req() req: any,
    @Body() dto: CreateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    return this.consultationService.createForDoctorUser(req.user.userId, dto);
  }

  @Put('doctors/me/consultation-services/:serviceId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update a consultation service owned by the authenticated doctor' })
  @ApiParam({ name: 'serviceId', description: 'Consultation Service UUID' })
  @SwaggerResponse({ status: 200, type: ConsultationServiceResponseDto })
  async updateMyService(
    @Req() req: any,
    @Param('serviceId') serviceId: string,
    @Body() dto: UpdateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    return this.consultationService.updateService(serviceId, dto, {
      userId: req.user.userId,
      roles: req.user.roles || [],
    });
  }

  @Patch('doctors/me/consultation-services/:serviceId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Partially update a consultation service owned by the authenticated doctor' })
  @ApiParam({ name: 'serviceId', description: 'Consultation Service UUID' })
  @SwaggerResponse({ status: 200, type: ConsultationServiceResponseDto })
  async patchMyService(
    @Req() req: any,
    @Param('serviceId') serviceId: string,
    @Body() dto: UpdateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    return this.consultationService.updateService(serviceId, dto, {
      userId: req.user.userId,
      roles: req.user.roles || [],
    });
  }

  @Delete('doctors/me/consultation-services/:serviceId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Soft-delete / deactivate a consultation service owned by the authenticated doctor' })
  @ApiParam({ name: 'serviceId', description: 'Consultation Service UUID' })
  async deleteMyService(
    @Req() req: any,
    @Param('serviceId') serviceId: string,
  ): Promise<{ success: boolean; message: string }> {
    return this.consultationService.deleteService(serviceId, {
      userId: req.user.userId,
      roles: req.user.roles || [],
    });
  }

  @Patch('doctors/me/consultation-services/:serviceId/status')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Activate or deactivate a consultation service owned by the authenticated doctor' })
  @ApiParam({ name: 'serviceId', description: 'Consultation Service UUID' })
  @SwaggerResponse({ status: 200, type: ConsultationServiceResponseDto })
  async toggleMyServiceStatus(
    @Req() req: any,
    @Param('serviceId') serviceId: string,
    @Body() dto: ToggleConsultationServiceStatusDto,
  ): Promise<ConsultationServiceResponseDto> {
    return this.consultationService.setServiceStatus(serviceId, dto.isActive, {
      userId: req.user.userId,
      roles: req.user.roles || [],
    });
  }

  @Get('doctors/:doctorId/consultation-services')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List consultation services for a doctor (patients see active services of verified doctors)' })
  @ApiParam({ name: 'doctorId', description: 'Doctor Profile UUID' })
  @ApiQuery({ name: 'includeInactive', required: false, type: Boolean })
  @SwaggerResponse({ status: 200, type: [ConsultationServiceResponseDto] })
  async getDoctorServices(
    @Req() req: any,
    @Param('doctorId') doctorId: string,
    @Query('includeInactive') includeInactive?: string,
  ): Promise<ConsultationServiceResponseDto[]> {
    return this.consultationService.getServicesForDoctor(
      doctorId,
      { userId: req.user?.userId, roles: req.user?.roles || [] },
      includeInactive === 'true',
    );
  }

  @Post('doctors/:doctorId/consultation-services')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create a consultation service for a doctor (Admin)' })
  @ApiParam({ name: 'doctorId', description: 'Doctor Profile UUID' })
  @SwaggerResponse({ status: 201, type: ConsultationServiceResponseDto })
  async createForDoctorByAdmin(
    @Param('doctorId') doctorId: string,
    @Body() dto: CreateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    return this.consultationService.createForDoctorIdByAdmin(doctorId, dto);
  }

  @Get('consultation-services/:serviceId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get consultation service details by ID' })
  @ApiParam({ name: 'serviceId', description: 'Consultation Service UUID' })
  @SwaggerResponse({ status: 200, type: ConsultationServiceResponseDto })
  async getServiceById(
    @Req() req: any,
    @Param('serviceId') serviceId: string,
  ): Promise<ConsultationServiceResponseDto> {
    return this.consultationService.getServiceById(serviceId, {
      userId: req.user?.userId,
      roles: req.user?.roles || [],
    });
  }

  @Put('consultation-services/:serviceId')
  @Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update a consultation service (Owner Doctor or Admin)' })
  @ApiParam({ name: 'serviceId', description: 'Consultation Service UUID' })
  @SwaggerResponse({ status: 200, type: ConsultationServiceResponseDto })
  async updateService(
    @Req() req: any,
    @Param('serviceId') serviceId: string,
    @Body() dto: UpdateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    return this.consultationService.updateService(serviceId, dto, {
      userId: req.user.userId,
      roles: req.user.roles || [],
    });
  }
}
