import { PaginationQueryDto } from '@common/dto/pagination.dto';
import {
  Controller,
  Get,
  Post,
  Body,
  Param,
  Query,
  UseGuards,
  Req,
  Res,
  HttpCode,
  HttpStatus,
} from '@nestjs/common';
import {
  ApiTags,
  ApiOperation,
  ApiResponse as SwaggerResponse,
  ApiBearerAuth,
  ApiParam,
  ApiQuery,
} from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import { PetService } from '../../application/use-cases/pet.service';
import {
  PetResponseDto,
  VeterinaryAppointmentQueryDto,
  CreatePetClinicalRecordDto,
  PetClinicalRecordResponseDto,
  PetTimelineItemDto,
  AddPetVaccinationDto,
  PetVaccinationResponseDto,
} from '../dto/pet.dto';

@ApiTags('Doctor - Pet Clinical Records')
@Controller('doctors')
@UseGuards(AuthGuard('jwt'), RolesGuard)
@ApiBearerAuth('JWT-Auth')
export class DoctorPetController {
  constructor(private readonly petService: PetService) {}

  @Get(['pets', 'pets/directory'])
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Directory listing of companion animals for authorized veterinarians' })
  @ApiQuery({ name: 'species', required: false })
  @ApiQuery({ name: 'search', required: false })
  @ApiQuery({ name: 'page', required: false })
  @ApiQuery({ name: 'limit', required: false })
  @SwaggerResponse({ status: 200, description: 'Paginated pet list for veterinarian' })
  async getPets(
    @Req() req: any,
    @Query('species') species?: string,
    @Query('search') search?: string,
    @Query('page') page?: number,
    @Query('limit') limit?: number,
  ) {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.getPetsForVeterinarian(userId, roles, {
      species,
      search,
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
    });
  }

  @Get('patients/:patientProfileId/pets')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List pets belonging to a patient profile' })
  @ApiParam({ name: 'patientProfileId', description: 'Patient Profile ID' })
  @SwaggerResponse({ status: 200, type: [PetResponseDto] })
  async getPatientPets(
    @Req() req: any,
    @Param('patientProfileId') patientProfileId: string,
  ): Promise<PetResponseDto[]> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.getPetsByPatientProfile(patientProfileId, userId, roles);
  }

  @Get('pets/appointments')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @ApiOperation({ summary: 'List the authenticated veterinarian’s own exact-pet appointments' })
  getAssignedAppointments(
    @Req() req: { user: { id?: string; userId?: string } },
    @Query() query: VeterinaryAppointmentQueryDto,
  ) {
    return this.petService.getAssignedAppointments(req.user.userId || req.user.id, query);
  }

  @Get('pets/owners')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET')
  @ApiOperation({ summary: 'List guardians and the exact animals the veterinarian can access' })
  getVeterinaryPetOwners(
    @Req() req: { user: { id?: string; userId?: string } },
    @Query() query: PaginationQueryDto,
  ) {
    return this.petService.getVeterinaryPetOwners(req.user.userId || req.user.id, query);
  }

  @Get('pets/:petId')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get pet clinical profile by ID' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @SwaggerResponse({ status: 200, type: PetResponseDto })
  async getPet(
    @Req() req: any,
    @Param('petId') petId: string,
  ): Promise<PetResponseDto> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.getPetById(petId, userId, roles);
  }

  @Get('pets/:petId/timeline')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get veterinary clinical and vaccination timeline for a pet' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @SwaggerResponse({ status: 200, type: [PetTimelineItemDto] })
  async getPetTimeline(
    @Req() req: any,
    @Param('petId') petId: string,
  ): Promise<PetTimelineItemDto[]> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.getPetTimeline(petId, userId, roles);
  }

  @Post('pets/:petId/records')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Add a veterinary clinical record to a pet' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @SwaggerResponse({ status: 201, type: PetClinicalRecordResponseDto })
  async addClinicalRecord(
    @Req() req: any,
    @Param('petId') petId: string,
    @Body() dto: CreatePetClinicalRecordDto,
  ): Promise<PetClinicalRecordResponseDto> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.addClinicalRecord(petId, userId, roles, dto);
  }

  @Get('pets/:petId/documents')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get authorized uploaded Medical, Dental, and Vision documents for a specific pet' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @ApiQuery({ name: 'category', required: false, enum: ['ALL', 'CLINICAL_RECORD', 'MEDICAL_RECORD', 'VACCINATION'] })
  async getPetDocuments(
    @Req() req: any,
    @Param('petId') petId: string,
    @Query('category') category?: string,
  ) {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.getPetDocuments(petId, userId, roles, category);
  }

  @Get('pets/:petId/documents/:documentId/attachments/:attachmentId/content')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Securely stream an authorized pet document attachment' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @ApiParam({ name: 'documentId', description: 'Medical Record Document ID' })
  @ApiParam({ name: 'attachmentId', description: 'Attachment ID' })
  async streamPetDocumentAttachment(
    @Req() req: any,
    @Param('petId') petId: string,
    @Param('documentId') documentId: string,
    @Param('attachmentId') attachmentId: string,
    @Res() res: any,
  ): Promise<void> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.servePetDocumentAttachment(
      petId,
      documentId,
      attachmentId,
      userId,
      roles,
      res,
    );
  }

  @Get('pets/:petId/records')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get all veterinary clinical records for a pet' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @SwaggerResponse({ status: 200, type: [PetClinicalRecordResponseDto] })
  async getClinicalRecords(
    @Req() req: any,
    @Param('petId') petId: string,
  ): Promise<PetClinicalRecordResponseDto[]> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.getClinicalRecords(petId, userId, roles);
  }

  @Post('pets/:petId/vaccinations')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Add a vaccination record to a pet' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @SwaggerResponse({ status: 201, type: PetVaccinationResponseDto })
  async addVaccination(
    @Req() req: any,
    @Param('petId') petId: string,
    @Body() dto: AddPetVaccinationDto,
  ): Promise<PetVaccinationResponseDto> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.addVaccination(petId, userId, roles, dto, true);
  }

  @Get('pets/:petId/vaccinations')
  @Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get all vaccination records for a pet' })
  @ApiParam({ name: 'petId', description: 'Pet ID' })
  @SwaggerResponse({ status: 200, type: [PetVaccinationResponseDto] })
  async getVaccinations(
    @Req() req: any,
    @Param('petId') petId: string,
  ): Promise<PetVaccinationResponseDto[]> {
    const userId = req.user?.id || req.user?.userId;
    const roles: string[] = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.petService.getVaccinations(petId, userId, roles);
  }
}
