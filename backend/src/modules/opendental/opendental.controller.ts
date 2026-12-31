import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Post,
  Put,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { OpenDentalService } from './opendental.service';
import { TriggerOpenDentalSyncDto, UpsertOpenDentalConfigDto } from './dto/opendental.dto';

@ApiTags('EHR Integration — OpenDental')
@ApiBearerAuth()
@UseGuards(AuthGuard('jwt'), RolesGuard)
@Roles('FACILITY_ADMIN', 'DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
@Controller('ehr/opendental')
export class OpenDentalController {
  constructor(private readonly service: OpenDentalService) {}

  private extractAuth(req: any): { userId: string; roles: string[] } {
    const userId = req.user?.userId || req.user?.id;
    const roles: string[] = Array.isArray(req.user?.roles)
      ? req.user.roles
      : req.user?.role
      ? [req.user.role]
      : [];
    return { userId, roles };
  }

  @Get()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get shared facility-level OpenDental integration configuration (masked keys)' })
  getConfig(@Req() req: any, @Query('facilityId') facilityId?: string) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.getConfig(userId, roles, facilityId);
  }

  @Put()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Create or update shared facility-level OpenDental API credentials' })
  upsertConfig(@Req() req: any, @Body() dto: UpsertOpenDentalConfigDto) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.upsertConfig(userId, roles, dto);
  }

  @Post('test')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Test live connection to OpenDental REST API using saved facility credentials' })
  testConnection(@Req() req: any, @Body('facilityId') facilityId?: string) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.testConnection(userId, roles, facilityId);
  }

  @Post('activate')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Activate the shared facility OpenDental integration after successful test' })
  activate(@Req() req: any, @Body('facilityId') facilityId?: string) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.activate(userId, roles, facilityId);
  }

  @Post('disconnect')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Disconnect the shared facility OpenDental integration (preserves credentials)' })
  disconnect(@Req() req: any, @Body('facilityId') facilityId?: string) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.disconnect(userId, roles, facilityId);
  }

  @Delete()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete the shared facility OpenDental integration and sync metadata only' })
  deleteConfig(@Req() req: any, @Query('facilityId') facilityId?: string) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.deleteConfig(userId, roles, facilityId);
  }

  @Post('sync')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Run idempotent read-only sync from OpenDental (Providers, Patients, Appointments)' })
  syncNow(@Req() req: any, @Body() dto: TriggerOpenDentalSyncDto) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.syncNow(userId, roles, dto);
  }

  @Get('sync-records')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List non-sensitive synced OpenDental reference records for the facility' })
  getSyncRecords(
    @Req() req: any,
    @Query('facilityId') facilityId?: string,
    @Query('resourceType') resourceType?: string,
  ) {
    const { userId, roles } = this.extractAuth(req);
    return this.service.getSyncRecords(userId, roles, facilityId, resourceType);
  }
}
