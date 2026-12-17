import {
  Controller, Post, Patch, Get, Put, Delete, Body, Param, UseGuards, Req, Res, HttpCode, HttpStatus, Query,
  UseInterceptors, UploadedFile,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiOperation, ApiResponse as SwaggerResponse, ApiBearerAuth, ApiConsumes } from '@nestjs/swagger';
import { UploadPatientPhotoDto } from '../dto/upload-patient-photo.dto';
import { AuthGuard } from '@nestjs/passport';
import { PatientService } from '../../application/use-cases/patient.service';
import {
  NearbyHospitalsService,
  NearbyHospitalsResponseDto,
} from '../../application/services/nearby-hospitals.service';
import { OnboardDemographicsDto, OnboardDemographicsResponseDto } from '../dto/onboard-demographics.dto';
import { OnboardEmergencyInfoDto, OnboardEmergencyInfoResponseDto } from '../dto/onboard-emergency-info.dto';
import { OnboardFamilyInviteDto, OnboardFamilyInviteResponseDto } from '../dto/onboard-family-invite.dto';
import { UpdateFamilyConsentDto, UpdateFamilyConsentResponseDto } from '../dto/update-family-consent.dto';
import { PatientProfileResponseDto } from '../dto/patient-profile.dto';
import { RegisterPatientDto, RegisterPatientResponseDto } from '../dto/register-patient.dto';
import { OnboardInsuranceDto, OnboardInsuranceResponseDto } from '../dto/onboard-insurance.dto';
import { OnboardHealthCardDto, OnboardHealthCardResponseDto } from '../dto/onboard-health-card.dto';
import { OnboardingProgressResponseDto } from '../dto/onboarding-progress.dto';
import { UpdateBasicInfoDto } from '../dto/update-basic-info.dto';
import { UpdateContactDto } from '../dto/update-contact.dto';
import { UpdateAddressDto } from '../dto/update-address.dto';
import { UpdatePreferencesDto } from '../dto/update-preferences.dto';
import { UpdateMedicalSummaryDto } from '../dto/update-medical-summary.dto';
import { FullPatientProfileResponseDto } from '../dto/full-patient-profile.dto';
import { ProfileCompletionResponseDto, ProfileTimelineResponseDto } from '../dto/profile-completion.dto';
import {
  CreateEmergencyContactDto,
  UpdateEmergencyContactDto,
  EmergencyContactResponseDto,
} from '../dto/emergency-contact.dto';

@ApiTags('Patients')
@Controller('patients')
@UseGuards(AuthGuard('jwt'))
@ApiBearerAuth('JWT-Auth')
export class PatientController {
  constructor(
    private readonly patientService: PatientService,
    private readonly nearbyHospitalsService: NearbyHospitalsService,
  ) {}

  @Post('register')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Step 1: Initialize Patient Draft Registration' })
  @SwaggerResponse({ status: 201, type: RegisterPatientResponseDto })
  async register(@Req() req: any): Promise<RegisterPatientResponseDto> {
    return this.patientService.register(req.user.userId);
  }

  @Get('register/status')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Check Draft Registration Progress Status' })
  @SwaggerResponse({ status: 200, description: 'Current registration phase status' })
  async getRegistrationStatus(@Req() req: any): Promise<any> {
    return this.patientService.getRegistrationStatus(req.user.userId);
  }

  @Patch('register/resume')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Resume and update registration progress' })
  @SwaggerResponse({ status: 200, description: 'Resumed registration details' })
  async resumeRegistration(@Req() req: any, @Query('step') step?: string): Promise<any> {
    const userId = req.user?.id || req.user?.userId;
    const parsedStep = step !== undefined ? parseInt(step, 10) : undefined;
    return this.patientService.resumeRegistration(userId, parsedStep);
  }

  @Post('onboarding/demographics')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 2: Patient Demographic Registration' })
  @SwaggerResponse({ status: 200, type: OnboardDemographicsResponseDto })
  async onboardDemographics(@Req() req: any, @Body() dto: OnboardDemographicsDto): Promise<OnboardDemographicsResponseDto> {
    return this.patientService.onboardDemographics(req.user.userId, dto);
  }

  @Put('onboarding/demographics')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 2: Update Demographics Details' })
  @SwaggerResponse({ status: 200, type: OnboardDemographicsResponseDto })
  async updateDemographics(@Req() req: any, @Body() dto: OnboardDemographicsDto): Promise<OnboardDemographicsResponseDto> {
    return this.patientService.onboardDemographics(req.user.userId, dto);
  }

  @Post('onboarding/emergency-contact')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 3: Save Emergency Contact' })
  @SwaggerResponse({ status: 200, type: OnboardEmergencyInfoResponseDto })
  async onboardEmergencyContact(@Req() req: any, @Body() dto: OnboardEmergencyInfoDto): Promise<OnboardEmergencyInfoResponseDto> {
    return this.patientService.onboardEmergencyInfo(req.user.userId, dto);
  }

  @Put('onboarding/emergency-contact')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 3: Update Emergency Contact' })
  @SwaggerResponse({ status: 200, type: OnboardEmergencyInfoResponseDto })
  async updateEmergencyContact(@Req() req: any, @Body() dto: OnboardEmergencyInfoDto): Promise<OnboardEmergencyInfoResponseDto> {
    return this.patientService.onboardEmergencyInfo(req.user.userId, dto);
  }

  @Post('onboarding/insurance')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 4: Save Primary/Secondary Insurance Link' })
  @SwaggerResponse({ status: 200, type: OnboardInsuranceResponseDto })
  async onboardInsurance(@Req() req: any, @Body() dto: OnboardInsuranceDto): Promise<OnboardInsuranceResponseDto> {
    return this.patientService.onboardInsurance(req.user.userId, dto);
  }

  @Put('onboarding/insurance')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 4: Update Insurance Details' })
  @SwaggerResponse({ status: 200, type: OnboardInsuranceResponseDto })
  async updateInsurance(@Req() req: any, @Body() dto: OnboardInsuranceDto): Promise<OnboardInsuranceResponseDto> {
    return this.patientService.onboardInsurance(req.user.userId, dto);
  }

  @Post('onboarding/health-card')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 5: Initialize Secure Digital Health Card' })
  @SwaggerResponse({ status: 200, type: OnboardHealthCardResponseDto })
  async onboardHealthCard(@Req() req: any): Promise<OnboardHealthCardResponseDto> {
    return this.patientService.onboardHealthCard(req.user.userId);
  }

  @Post('onboarding/family-invite')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Step 6: Family Account Linkage Request' })
  @SwaggerResponse({ status: 200, type: OnboardFamilyInviteResponseDto })
  async onboardFamilyInvite(@Req() req: any, @Body() dto: OnboardFamilyInviteDto): Promise<OnboardFamilyInviteResponseDto> {
    return this.patientService.onboardFamilyInvite(req.user.userId, dto);
  }

  @Get('onboarding/progress')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Step-by-Step Onboarding Progress Checklist' })
  @SwaggerResponse({ status: 200, type: OnboardingProgressResponseDto })
  async getOnboardingProgress(@Req() req: any): Promise<OnboardingProgressResponseDto> {
    return this.patientService.getOnboardingProgress(req.user.userId);
  }

  @Post('onboarding/complete')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Finalize and Complete Onboarding Registration' })
  @SwaggerResponse({ status: 200, description: 'Final onboarding status transition completed successfully' })
  async completeOnboarding(@Req() req: any, @Body() body?: any): Promise<any> {
    return this.patientService.completeOnboarding(req.user.userId, body);
  }

  @Get('onboarding/completion')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get overall Patient Onboarding Completion percentage' })
  @SwaggerResponse({ status: 200, description: 'Onboarding completion percentage value' })
  async getCompletionPercentage(@Req() req: any): Promise<{ completionPercentage: number }> {
    const progress = await this.patientService.getOnboardingProgress(req.user.userId);
    return { completionPercentage: progress.completionPercentage };
  }

  @Get('me')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Patient Profile Details' })
  @SwaggerResponse({ status: 200, type: PatientProfileResponseDto })
  async getProfile(@Req() req: any): Promise<PatientProfileResponseDto> {
    return this.patientService.getProfile(req.user.userId);
  }

  @Put('me')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update Patient Profile' })
  @SwaggerResponse({ status: 200, type: PatientProfileResponseDto })
  async updateProfile(@Req() req: any, @Body() dto: OnboardDemographicsDto): Promise<PatientProfileResponseDto> {
    return this.patientService.updateProfile(req.user.userId, dto);
  }

  @Patch('family-consents/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Accept / Reject Family Linkage Consent' })
  @SwaggerResponse({ status: 200, type: UpdateFamilyConsentResponseDto })
  async updateFamilyConsent(@Req() req: any, @Param('id') consentId: string, @Body() dto: UpdateFamilyConsentDto): Promise<UpdateFamilyConsentResponseDto> {
    const roles = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.patientService.updateFamilyConsent(consentId, dto, req.user?.userId, roles);
  }

  // ─── Phase 5: Profile Management ───────────────────────────────────────────

  @Get('me/dashboard')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Unified Patient Dashboard Aggregates (profile, card, appointments, notifications, records)' })
  @SwaggerResponse({ status: 200, description: 'Unified real-time patient dashboard data' })
  async getDashboard(
    @Req() req: any,
    @Query('familyMemberId') familyMemberId?: string,
    @Query('recipientType') recipientType?: string,
  ): Promise<any> {
    const userId = req.user?.id || req.user?.userId;
    return this.patientService.getPatientDashboard(userId, { familyMemberId, recipientType });
  }

  @Get('me/records/legacy-unscoped-summary')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Summarize legacy unscoped (familyMemberId=null) clinical records for the authenticated patient' })
  @SwaggerResponse({ status: 200, description: 'Read-only legacy unscoped record summary counts and ambiguity flags' })
  async getLegacyUnscopedSummary(@Req() req: any): Promise<any> {
    const userId = req.user?.id || req.user?.userId;
    return this.patientService.getLegacyUnscopedSummary(userId);
  }

  @Get('me/full')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Full Patient Profile with all extended fields' })
  @SwaggerResponse({ status: 200, type: FullPatientProfileResponseDto })
  async getFullProfile(@Req() req: any): Promise<FullPatientProfileResponseDto> {
    return this.patientService.getFullProfile(req.user.userId);
  }

  @Patch('me/basic')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update Basic Patient Information (name, DOB, gender, nationality, etc.)' })
  @SwaggerResponse({ status: 200, type: FullPatientProfileResponseDto })
  async updateBasicInfo(@Req() req: any, @Body() dto: UpdateBasicInfoDto): Promise<FullPatientProfileResponseDto> {
    return this.patientService.updateBasicInfo(req.user.userId, dto);
  }

  @Patch('me/contact')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update Contact Preferences' })
  @SwaggerResponse({ status: 200, description: 'Contact preferences updated' })
  async updateContact(@Req() req: any, @Body() dto: UpdateContactDto): Promise<any> {
    return this.patientService.updateContact(req.user.userId, dto);
  }

  @Patch('me/address')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update Current and Permanent Address' })
  @SwaggerResponse({ status: 200, description: 'Address updated' })
  async updateAddress(@Req() req: any, @Body() dto: UpdateAddressDto): Promise<any> {
    return this.patientService.updateAddress(req.user.userId, dto);
  }

  @Patch('me/preferences')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update Communication Preferences and Privacy Settings' })
  @SwaggerResponse({ status: 200, description: 'Communication preferences updated' })
  async updatePreferences(@Req() req: any, @Body() dto: UpdatePreferencesDto): Promise<any> {
    return this.patientService.updatePreferences(req.user.userId, dto);
  }

  @Patch('me/medical-summary')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update Medical Summary (blood group, allergies, conditions, disabilities)' })
  @SwaggerResponse({ status: 200, description: 'Medical summary updated' })
  async updateMedicalSummary(@Req() req: any, @Body() dto: UpdateMedicalSummaryDto): Promise<any> {
    return this.patientService.updateMedicalSummary(req.user.userId, dto);
  }

  @Post('me/photo')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('file', {
    limits: { fileSize: 5 * 1024 * 1024 },
  }))
  @ApiOperation({ summary: 'Upload or Replace Profile Photo (supports multipart/form-data image or JSON photoUrl)' })
  @ApiConsumes('multipart/form-data', 'application/json')
  @SwaggerResponse({ status: 200, description: 'Profile photo uploaded' })
  async uploadPhoto(
    @Req() req: any,
    @Body() dto: UploadPatientPhotoDto,
    @UploadedFile() file?: any,
  ): Promise<any> {
    return this.patientService.uploadPhoto(req.user.userId, dto?.photoUrl, dto?.photoKey, file);
  }

  @Get(['me/photo/file/:filename', 'photo/file/:filename'])
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Serve locally uploaded profile photo' })
  async getPhotoFile(@Req() req: any, @Param('filename') filename: string, @Res() res: any): Promise<void> {
    const roles = req.user?.roles || (req.user?.role ? [req.user.role] : []);
    return this.patientService.servePhotoFile(filename, req.user?.userId, roles, res);
  }

  @Delete('me/photo')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete Profile Photo' })
  @SwaggerResponse({ status: 200, description: 'Profile photo deleted' })
  async deletePhoto(@Req() req: any): Promise<any> {
    return this.patientService.deletePhoto(req.user.userId);
  }

  @Get('profile/completion')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Patient Profile Completion Status with section breakdown' })
  @SwaggerResponse({ status: 200, type: ProfileCompletionResponseDto })
  async getProfileCompletion(@Req() req: any): Promise<ProfileCompletionResponseDto> {
    return this.patientService.getProfileCompletion(req.user.userId);
  }

  @Get('profile/timeline')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Patient Profile Change Timeline' })
  @SwaggerResponse({ status: 200, type: ProfileTimelineResponseDto })
  async getProfileTimeline(@Req() req: any): Promise<ProfileTimelineResponseDto> {
    return this.patientService.getProfileTimeline(req.user.userId);
  }

  @Get('profile/activity')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Get Patient Profile Activity Summary' })
  @SwaggerResponse({ status: 200, description: 'Profile activity summary' })
  async getProfileActivity(@Req() req: any): Promise<any> {
    return this.patientService.getProfileActivity(req.user.userId);
  }

  @Get('me/emergency-contacts')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'List authenticated patient emergency contacts' })
  @SwaggerResponse({ status: 200, type: [EmergencyContactResponseDto] })
  async listEmergencyContacts(@Req() req: any): Promise<EmergencyContactResponseDto[]> {
    return this.patientService.listEmergencyContacts(req.user.userId);
  }

  @Post('me/emergency-contacts')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Add a new emergency contact for the authenticated patient' })
  @SwaggerResponse({ status: 201, type: EmergencyContactResponseDto })
  async createEmergencyContact(
    @Req() req: any,
    @Body() dto: CreateEmergencyContactDto,
  ): Promise<EmergencyContactResponseDto> {
    return this.patientService.createEmergencyContact(req.user.userId, dto);
  }

  @Patch('me/emergency-contacts/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Update an emergency contact belonging to the authenticated patient' })
  @SwaggerResponse({ status: 200, type: EmergencyContactResponseDto })
  async updateEmergencyContactById(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: UpdateEmergencyContactDto,
  ): Promise<EmergencyContactResponseDto> {
    return this.patientService.updateEmergencyContact(req.user.userId, id, dto);
  }

  @Delete('me/emergency-contacts/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Delete an emergency contact belonging to the authenticated patient' })
  @SwaggerResponse({ status: 200, description: 'Emergency contact deleted' })
  async deleteEmergencyContact(
    @Req() req: any,
    @Param('id') id: string,
  ): Promise<{ success: boolean; deletedId: string }> {
    return this.patientService.deleteEmergencyContact(req.user.userId, id);
  }

  @Get('me/export')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Export authenticated patient personal health data as a formatted PDF (default) or JSON' })
  @SwaggerResponse({ status: 200, description: 'PDF or JSON personal health data export' })
  async exportMyData(
    @Req() req: any,
    @Res() res: any,
    @Query('format') format?: string,
  ): Promise<void> {
    const requestedFormat = String(format || 'pdf').trim().toLowerCase() === 'json' ? 'json' : 'pdf';
    const result = await this.patientService.exportPatientPersonalData(req.user.userId, requestedFormat);

    if (requestedFormat === 'json') {
      res.setHeader('Content-Type', 'application/json');
      res.setHeader('Content-Disposition', `attachment; filename="${result.fileName}"`);
      res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
      res.status(200).json(result.jsonPayload);
      return;
    }

    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `attachment; filename="${result.fileName}"`);
    res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
    res.status(200).send(result.buffer);
  }

  @Get('me/nearby-hospitals')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Find nearby hospitals via Google Places API (server-side key)' })
  @SwaggerResponse({ status: 200, description: 'Normalized nearby hospitals sorted by straight-line distance' })
  async getNearbyHospitals(
    @Query('lat') lat: string,
    @Query('lng') lng: string,
    @Query('radius') radius?: string,
  ): Promise<NearbyHospitalsResponseDto> {
    return this.nearbyHospitalsService.findNearbyHospitals(lat, lng, radius);
  }

  @Delete('me')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Self-service account deletion and session revocation for authenticated patient' })
  @SwaggerResponse({ status: 200, description: 'Account deactivated, sessions revoked' })
  async deleteAccount(@Req() req: any): Promise<{ success: boolean; message: string }> {
    return this.patientService.deleteAccount(req.user.userId);
  }
}
