import {
  Controller, Post, Get, Put, Delete, Body, Param, UseGuards, Req, HttpCode, HttpStatus,
} from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse as SwaggerResponse, ApiBearerAuth, ApiParam } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { InsuranceService } from '../../application/use-cases/insurance.service';
import { CreateFullPolicyDto, UpdateInsurancePolicyDto } from '../dto/create-provider.dto';
import { InsurancePolicyResponseDto } from '../dto/insurance-response.dto';

@ApiTags('Patient Insurance Cards')
@Controller()
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class InsuranceCardController {
  constructor(private readonly insuranceService: InsuranceService) {}

  @Get('patients/:patientId/insurance-cards')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get all insurance cards for a specific patient' })
  @ApiParam({ name: 'patientId', description: 'Patient Profile ID or User ID' })
  @SwaggerResponse({ status: 200, type: [InsurancePolicyResponseDto] })
  async getPatientInsuranceCards(
    @Req() req: any,
    @Param('patientId') patientId: string,
  ): Promise<InsurancePolicyResponseDto[]> {
    const callerId = req.user?.userId || req.user?.id;
    const roles = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.insuranceService.getPatientInsuranceCards(callerId, roles, patientId);
  }

  @Post('patients/:patientId/insurance-cards')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Create / add an insurance card for a specific patient' })
  @ApiParam({ name: 'patientId', description: 'Patient Profile ID or User ID' })
  @SwaggerResponse({ status: 201, type: InsurancePolicyResponseDto })
  async createPatientInsuranceCard(
    @Req() req: any,
    @Param('patientId') patientId: string,
    @Body() dto: CreateFullPolicyDto,
  ): Promise<InsurancePolicyResponseDto> {
    const callerId = req.user?.userId || req.user?.id;
    const roles = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.insuranceService.createPatientInsuranceCard(callerId, roles, patientId, dto);
  }

  @Get('insurance-cards/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get insurance card details by ID' })
  @ApiParam({ name: 'id', description: 'Insurance Card ID' })
  @SwaggerResponse({ status: 200, type: InsurancePolicyResponseDto })
  async getInsuranceCardById(
    @Req() req: any,
    @Param('id') id: string,
  ): Promise<InsurancePolicyResponseDto> {
    const callerId = req.user?.userId || req.user?.id;
    const roles = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.insuranceService.getInsuranceCardById(callerId, roles, id);
  }

  @Put('insurance-cards/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update insurance card details' })
  @ApiParam({ name: 'id', description: 'Insurance Card ID' })
  @SwaggerResponse({ status: 200, type: InsurancePolicyResponseDto })
  async updateInsuranceCard(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: UpdateInsurancePolicyDto,
  ): Promise<InsurancePolicyResponseDto> {
    const callerId = req.user?.userId || req.user?.id;
    const roles = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.insuranceService.updateInsuranceCard(callerId, roles, id, dto);
  }

  @Delete('insurance-cards/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Remove / soft-delete an insurance card' })
  @ApiParam({ name: 'id', description: 'Insurance Card ID' })
  @SwaggerResponse({ status: 200, description: 'Insurance card removed' })
  async deleteInsuranceCard(
    @Req() req: any,
    @Param('id') id: string,
  ): Promise<{ message: string }> {
    const callerId = req.user?.userId || req.user?.id;
    const roles = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.insuranceService.deleteInsuranceCard(callerId, roles, id);
  }
}

