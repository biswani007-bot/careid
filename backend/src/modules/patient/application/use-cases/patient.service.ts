import { Injectable, NotFoundException, BadRequestException, ConflictException, ForbiddenException, InternalServerErrorException, Logger, Inject, Optional } from '@nestjs/common';
import * as fs from 'fs';
import * as path from 'path';
import * as crypto from 'crypto';
import { validateImageBuffer, validateSafeUrl } from '@common/utils/file-security.util';
import { IPatientRepository } from '../../domain/repositories/patient.repository.interface';
import { OnboardDemographicsDto, OnboardDemographicsResponseDto } from '../../presentation/dto/onboard-demographics.dto';
import { OnboardEmergencyInfoDto, OnboardEmergencyInfoResponseDto } from '../../presentation/dto/onboard-emergency-info.dto';
import { OnboardFamilyInviteDto, OnboardFamilyInviteResponseDto } from '../../presentation/dto/onboard-family-invite.dto';
import { UpdateFamilyConsentDto, UpdateFamilyConsentResponseDto } from '../../presentation/dto/update-family-consent.dto';
import { PatientProfileResponseDto } from '../../presentation/dto/patient-profile.dto';
import { RegisterPatientDto, RegisterPatientResponseDto } from '../../presentation/dto/register-patient.dto';
import { OnboardInsuranceDto, OnboardInsuranceResponseDto } from '../../presentation/dto/onboard-insurance.dto';
import { OnboardHealthCardDto, OnboardHealthCardResponseDto } from '../../presentation/dto/onboard-health-card.dto';
import { OnboardingProgressResponseDto } from '../../presentation/dto/onboarding-progress.dto';
import { UpdateBasicInfoDto } from '../../presentation/dto/update-basic-info.dto';
import { UpdateContactDto } from '../../presentation/dto/update-contact.dto';
import { UpdateAddressDto } from '../../presentation/dto/update-address.dto';
import { UpdatePreferencesDto } from '../../presentation/dto/update-preferences.dto';
import { UpdateMedicalSummaryDto } from '../../presentation/dto/update-medical-summary.dto';
import { FullPatientProfileResponseDto } from '../../presentation/dto/full-patient-profile.dto';
import { ProfileCompletionResponseDto, ProfileTimelineResponseDto } from '../../presentation/dto/profile-completion.dto';
import {
  CreateEmergencyContactDto,
  UpdateEmergencyContactDto,
  EmergencyContactResponseDto,
} from '../../presentation/dto/emergency-contact.dto';
import { B2StorageService } from '@modules/storage/infrastructure/b2-storage.service';
import { ClinicalPdfBuilder, PdfTextLine } from '@common/utils/clinical-pdf.builder';
import {
  classifyClinicalRecordForExport,
  formatExportDateHuman,
  formatStructuredClinicalDetails,
} from '@common/utils/patient-export-formatter';
import { DoctorPatientAccessService } from '@modules/doctor/application/services/doctor-patient-access.service';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';

@Injectable()
export class PatientService {
  private readonly logger = new Logger(PatientService.name);

  constructor(
    @Inject('IPatientRepository')
    private readonly patientRepository: IPatientRepository,
    @Optional()
    private readonly b2StorageService?: B2StorageService,
    @Optional()
    private readonly doctorAccessService?: DoctorPatientAccessService,
    @Optional()
    private readonly scopeService?: ClinicalSubjectScopeService,
  ) {}

  async register(userId: string): Promise<RegisterPatientResponseDto> {
    const existing = await this.patientRepository.findProfileByUserId(userId);
    if (existing) {
      throw new BadRequestException('Patient profile already registered for this user');
    }

    const patientNumber = `PT-${Date.now()}`;
    const profile = await this.patientRepository.createProfile(userId, {
      patientNumber,
      onboardingStep: 1,
      status: 'DRAFT',
    });

    return {
      profileId: profile.id,
      patientNumber: profile.patientNumber!,
      status: profile.status,
      onboardingStep: profile.onboardingStep,
    };
  }

  async getRegistrationStatus(userId: string): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Registration status not found. Please register first');
    }
    return {
      status: profile.status,
      onboardingStep: profile.onboardingStep,
      patientNumber: profile.patientNumber,
    };
  }

  async resumeRegistration(userId: string, step?: number): Promise<any> {
    let profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      profile = await this.patientRepository.createProfile(userId, {
        patientNumber: `PT-${Date.now()}`,
        onboardingStep: 1,
        status: 'DRAFT',
      });
    }

    let targetStep = profile.onboardingStep || 1;
    if (step !== undefined && !Number.isNaN(step)) {
      if (step >= 1 && step <= 6) {
        targetStep = step;
      }
    }

    const updated = await this.patientRepository.updateProfile(profile.id, { onboardingStep: targetStep });
    return {
      status: updated.status,
      onboardingStep: updated.onboardingStep,
      patientNumber: updated.patientNumber,
    };
  }

  async onboardDemographics(userId: string, dto: OnboardDemographicsDto): Promise<OnboardDemographicsResponseDto> {
    let profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      // Auto register draft if not exists for easy onboarding integration
      profile = await this.patientRepository.createProfile(userId, {
        patientNumber: `PT-${Date.now()}`,
        onboardingStep: 1,
        status: 'DRAFT',
      });
    }

    profile = await this.patientRepository.updateProfile(profile.id, {
      firstName: dto.firstName,
      lastName: dto.lastName,
      dateOfBirth: new Date(dto.dateOfBirth),
      gender: dto.gender,
      bloodGroup: dto.bloodGroup,
      address: dto.address,
      onboardingStep: Math.max(profile.onboardingStep, 2),
    });

    return {
      profileId: profile.id,
      message: 'Demographics onboarding completed successfully',
      nextStep: 3,
    };
  }

  async onboardEmergencyInfo(userId: string, dto: OnboardEmergencyInfoDto): Promise<OnboardEmergencyInfoResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile || profile.onboardingStep < 2) {
      throw new BadRequestException('Cannot skip mandatory onboarding steps. Complete demographics step first.');
    }

    const dbUser = await this.dbUserFetch(userId);
    if (dbUser && dbUser.phone === dto.phone) {
      throw new BadRequestException('Emergency contact phone number cannot be the same as the patient\'s phone number');
    }

    let contact = await this.patientRepository.findEmergencyContactByProfileId(profile.id);
    if (!contact) {
      contact = await this.patientRepository.createEmergencyContact(profile.id, {
        name: dto.name,
        relationship: dto.relationship,
        phone: dto.phone,
      });
    } else {
      contact = await this.patientRepository.updateEmergencyContact(profile.id, {
        name: dto.name,
        relationship: dto.relationship,
        phone: dto.phone,
      });
    }

    await this.patientRepository.updateProfile(profile.id, {
      onboardingStep: Math.max(profile.onboardingStep, 3),
    });

    return {
      contactId: contact.id,
      message: 'Emergency information onboarding completed successfully',
      nextStep: 4,
    };
  }

  async onboardInsurance(userId: string, dto: OnboardInsuranceDto): Promise<OnboardInsuranceResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile || profile.onboardingStep < 3) {
      throw new BadRequestException('Cannot skip mandatory onboarding steps. Complete emergency contact step first.');
    }

    let policy = await this.patientRepository.findInsurancePolicyByProfileId(profile.id);
    if (!policy) {
      policy = await this.patientRepository.createInsurancePolicy(profile.id, {
        providerName: dto.providerName,
        policyNumber: dto.policyNumber,
        coverageDetails: dto.coverageDetails,
        expiryDate: dto.expiryDate,
        secondaryProvider: dto.secondaryProvider,
        secondaryPolicyNumber: dto.secondaryPolicyNumber,
        secondaryCoverage: dto.secondaryCoverage,
        verificationStatus: 'PENDING',
      });
    } else {
      policy = await this.patientRepository.updateInsurancePolicy(profile.id, {
        providerName: dto.providerName,
        policyNumber: dto.policyNumber,
        coverageDetails: dto.coverageDetails,
        expiryDate: dto.expiryDate,
        secondaryProvider: dto.secondaryProvider,
        secondaryPolicyNumber: dto.secondaryPolicyNumber,
        secondaryCoverage: dto.secondaryCoverage,
      });
    }

    await this.patientRepository.updateProfile(profile.id, {
      onboardingStep: Math.max(profile.onboardingStep, 4),
    });

    return {
      policyId: policy.id,
      message: 'Primary and optional secondary insurance linked successfully',
      nextStep: 5,
    };
  }

  async onboardHealthCard(userId: string): Promise<OnboardHealthCardResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile || profile.onboardingStep < 4) {
      throw new BadRequestException('Cannot skip mandatory onboarding steps. Complete insurance link step first.');
    }

    let card = await this.patientRepository.findHealthCardByProfileId(profile.id);
    if (!card) {
      const cardNumber = `HC-${Date.now()}`;
      const expiresAt = new Date();
      expiresAt.setFullYear(expiresAt.getFullYear() + 5);

      card = await this.patientRepository.createHealthCard(profile.id, {
        cardNumber,
        status: 'ACTIVE',
        issuedAt: new Date(),
        expiresAt,
      });
    }

    await this.patientRepository.updateProfile(profile.id, {
      onboardingStep: Math.max(profile.onboardingStep, 5),
    });

    return {
      cardId: card.id,
      cardNumber: card.cardNumber,
      message: 'Digital Health Card initialized successfully',
      nextStep: 6,
    };
  }

  async onboardFamilyInvite(userId: string, dto: OnboardFamilyInviteDto): Promise<OnboardFamilyInviteResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile || profile.onboardingStep < 5) {
      throw new BadRequestException('Cannot skip mandatory onboarding steps. Complete health card step first.');
    }

    const consent = await this.patientRepository.createFamilyConsent(profile.id, dto.inviteePhone, dto.relationship);
    await this.patientRepository.updateProfile(profile.id, {
      onboardingStep: Math.max(profile.onboardingStep, 6),
    });

    return {
      consentId: consent.id,
      message: 'Family invitation sent successfully',
      nextStep: 6,
    };
  }

  async getOnboardingProgress(userId: string): Promise<OnboardingProgressResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const contact = await this.patientRepository.findEmergencyContactByProfileId(profile.id);
    const insurance = await this.patientRepository.findInsurancePolicyByProfileId(profile.id);
    const card = await this.patientRepository.findHealthCardByProfileId(profile.id);

    const steps = [
      { step: 1, name: 'Identity Verification', completed: true },
      { step: 2, name: 'Patient Demographics', completed: !!profile.firstName },
      { step: 3, name: 'Emergency Contact', completed: !!contact },
      { step: 4, name: 'Insurance Mapping', completed: !!insurance },
      { step: 5, name: 'Health Card Initialization', completed: !!card },
      { step: 6, name: 'Family Invitation', completed: profile.onboardingStep >= 6 },
    ];

    const completedCount = steps.filter(s => s.completed).length;
    const completionPercentage = Math.round((completedCount / 6) * 100);

    return {
      completionPercentage,
      status: profile.status,
      steps,
    };
  }

  async completeOnboarding(userId: string, body?: any): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const contact = await this.patientRepository.findEmergencyContactByProfileId(profile.id);
    const insurance = await this.patientRepository.findInsurancePolicyByProfileId(profile.id);
    const card = await this.patientRepository.findHealthCardByProfileId(profile.id);

    if (!profile.firstName || !contact || !insurance || !card) {
      throw new BadRequestException('Cannot complete onboarding. Mandatory steps details are missing');
    }

    const prisma = (this.patientRepository as any).db;
    if (prisma?.securityConsentRecord?.create && body && typeof body === 'object') {
      const acceptedAt = body.consentTimestamp ? new Date(body.consentTimestamp) : new Date();
      const validAcceptedAt = Number.isNaN(acceptedAt.getTime()) ? new Date() : acceptedAt;
      const grants: Array<{ enabled: boolean; consentType: string; purpose: string; version?: string }> = [
        {
          enabled: body.termsAccepted === true,
          consentType: 'OTHER',
          purpose: 'TERMS_OF_SERVICE_ACCEPTANCE',
          version: body.termsVersion ? String(body.termsVersion) : undefined,
        },
        {
          enabled: body.privacyAccepted === true,
          consentType: 'OTHER',
          purpose: 'PRIVACY_POLICY_ACCEPTANCE',
          version: body.privacyVersion ? String(body.privacyVersion) : undefined,
        },
        {
          enabled: body.allowHealthStorage === true,
          consentType: 'DATA_COLLECTION',
          purpose: 'ONBOARDING_HEALTH_DATA_STORAGE',
        },
        {
          enabled: body.allowSharing === true,
          consentType: 'DATA_SHARING',
          purpose: 'ONBOARDING_PROVIDER_DATA_SHARING',
        },
      ];
      for (const g of grants) {
        if (!g.enabled) continue;
        await prisma.securityConsentRecord.create({
          data: {
            patientId: profile.id,
            consentType: g.consentType,
            purpose: g.purpose,
            status: 'GRANTED',
            grantedAt: validAcceptedAt,
            evidenceReference: g.version ? `version:${g.version}` : null,
          },
        });
      }
    }

    await this.patientRepository.updateProfile(profile.id, {
      status: 'COMPLETED',
      onboardingStep: 7,
    });

    return {
      success: true,
      message: 'Onboarding completed and profile finalized successfully',
    };
  }

  async updateFamilyConsent(
    consentId: string,
    dto: UpdateFamilyConsentDto,
    callerUserId?: string,
    roles: string[] = [],
  ): Promise<UpdateFamilyConsentResponseDto> {
    const consent = await this.patientRepository.findConsentById(consentId);
    if (!consent) {
      throw new NotFoundException('Consent invitation not found');
    }

    if (callerUserId) {
      const upperRoles = (roles || []).map((r) => String(r).toUpperCase());
      const isAdmin = upperRoles.some((r) => ['ADMIN', 'SUPER_ADMIN'].includes(r));
      if (!isAdmin) {
        const callerProfile = await this.patientRepository.findProfileByUserId(callerUserId);
        const isOwner = callerProfile && callerProfile.id === consent.patientProfileId;
        let isInvitee = false;
        if (!isOwner && (this.patientRepository as any).db?.user?.findUnique) {
          const callerUser = await (this.patientRepository as any).db.user.findUnique({
            where: { id: callerUserId },
            select: { phone: true },
          });
          if (callerUser?.phone && callerUser.phone === consent.inviteePhone) {
            isInvitee = true;
          }
        }
        if (!isOwner && !isInvitee) {
          throw new ForbiddenException('You do not have permission to update this family consent');
        }
      }
    }

    if (consent.status !== 'PENDING') {
      throw new BadRequestException('Consent status has already been decided');
    }

    await this.patientRepository.updateConsentStatus(consentId, dto.status);

    if (dto.status === 'ACCEPTED') {
      await this.patientRepository.createFamilyMember(
        consent.patientProfileId,
        'Family Member',
        consent.relationship,
        consent.inviteePhone,
      );
    }

    return {
      success: true,
      message: `Consent invitation updated to ${dto.status} successfully`,
    };
  }

  async getProfile(userId: string): Promise<PatientProfileResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    return {
      id: profile.id,
      firstName: profile.firstName || undefined,
      lastName: profile.lastName || undefined,
      phone: (profile as any).user?.phone || undefined,
      email: (profile as any).user?.email || undefined,
      dateOfBirth: profile.dateOfBirth ? profile.dateOfBirth.toISOString().split('T')[0] : undefined,
      gender: profile.gender || undefined,
      bloodGroup: profile.bloodGroup || undefined,
      address: profile.address || (profile as any).currentAddressLine1 || undefined,
      onboardingStep: profile.onboardingStep,
    };
  }

  async updateProfile(userId: string, dto: Partial<OnboardDemographicsDto>): Promise<PatientProfileResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const updated = await this.patientRepository.updateProfile(profile.id, {
      firstName: dto.firstName,
      lastName: dto.lastName,
      dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : undefined,
      gender: dto.gender,
      bloodGroup: dto.bloodGroup,
      address: dto.address,
    });

    await this.patientRepository.createProfileAuditLog(
      profile.id,
      'PROFILE_UPDATED',
      `Updated profile fields: ${Object.keys(dto).filter((k) => (dto as any)[k] !== undefined).join(', ') || 'none'}`,
      userId,
    );

    return {
      id: updated.id,
      firstName: updated.firstName || undefined,
      lastName: updated.lastName || undefined,
      dateOfBirth: updated.dateOfBirth ? updated.dateOfBirth.toISOString().split('T')[0] : undefined,
      gender: updated.gender || undefined,
      bloodGroup: updated.bloodGroup || undefined,
      address: updated.address || undefined,
      onboardingStep: updated.onboardingStep,
    };
  }

  async getFullProfile(userId: string): Promise<FullPatientProfileResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }
    return this.mapToFullProfile(profile);
  }

  async updateBasicInfo(userId: string, dto: UpdateBasicInfoDto): Promise<FullPatientProfileResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const updatePayload: any = {
      firstName: dto.firstName,
      dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : undefined,
      gender: dto.gender,
      bloodGroup: dto.bloodGroup,
      nationality: dto.nationality,
      occupation: dto.occupation,
      maritalStatus: dto.maritalStatus,
      languages: dto.languages,
    };
    if (dto.lastName !== undefined) {
      updatePayload.lastName = dto.lastName;
    }

    const updated = await this.patientRepository.updateProfile(profile.id, updatePayload);

    await this.patientRepository.createProfileAuditLog(profile.id, 'BASIC_INFO_UPDATED', undefined, undefined, undefined, userId);
    const refreshed = await this.patientRepository.findProfileByUserId(userId);
    return this.mapToFullProfile(refreshed || updated);
  }

  async updateContact(userId: string, dto: UpdateContactDto): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const updated = await this.patientRepository.updateProfile(profile.id, {
      prefContactMethod: dto.prefContactMethod,
    } as any);

    if (dto.email && typeof dto.email === 'string' && dto.email.trim().length > 0) {
      const cleanEmail = dto.email.trim().toLowerCase();
      const prisma = (this.patientRepository as any).db;
      if (prisma?.user) {
        const conflict = await prisma.user.findFirst({
          where: { email: cleanEmail, id: { not: userId } },
        });
        if (!conflict) {
          await prisma.user.update({
            where: { id: userId },
            data: { email: cleanEmail },
          });
        }
      }
    }

    await this.patientRepository.createProfileAuditLog(profile.id, 'CONTACT_UPDATED', undefined, undefined, undefined, userId);
    return {
      prefContactMethod: (updated as any).prefContactMethod,
      message: 'Contact preferences updated successfully',
    };
  }

  async updateAddress(userId: string, dto: UpdateAddressDto): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const updateData: any = {};
    if (dto.currentAddress) {
      updateData.currentAddressLine1 = dto.currentAddress.line1;
      updateData.currentAddressLine2 = dto.currentAddress.line2;
      updateData.currentCity = dto.currentAddress.city;
      updateData.currentState = dto.currentAddress.state;
      updateData.currentDistrict = dto.currentAddress.district;
      updateData.currentPostalCode = dto.currentAddress.postalCode;
      updateData.currentCountry = dto.currentAddress.country;
      const addressParts = [
        dto.currentAddress.line1,
        dto.currentAddress.city,
        dto.currentAddress.state,
      ].filter((s) => Boolean(s && s.trim()));
      if (addressParts.length > 0) {
        updateData.address = addressParts.join(', ');
      }
    }
    if (dto.permanentAddress) {
      updateData.permanentAddressLine1 = dto.permanentAddress.line1;
      updateData.permanentAddressLine2 = dto.permanentAddress.line2;
      updateData.permanentCity = dto.permanentAddress.city;
      updateData.permanentState = dto.permanentAddress.state;
      updateData.permanentPostalCode = dto.permanentAddress.postalCode;
      updateData.permanentCountry = dto.permanentAddress.country;
    }

    await this.patientRepository.updateProfile(profile.id, updateData);
    await this.patientRepository.createProfileAuditLog(profile.id, 'ADDRESS_UPDATED', undefined, undefined, undefined, userId);

    return { message: 'Address updated successfully' };
  }

  async updatePreferences(userId: string, dto: UpdatePreferencesDto): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    await this.patientRepository.updateProfile(profile.id, {
      emailNotifications: dto.emailNotifications,
      smsNotifications: dto.smsNotifications,
      pushNotifications: dto.pushNotifications,
      prefContactMethod: dto.prefContactMethod,
      profileVisibility: dto.profileVisibility,
    } as any);

    await this.patientRepository.createProfileAuditLog(profile.id, 'PREFERENCES_UPDATED', undefined, undefined, undefined, userId);
    return { message: 'Communication preferences updated successfully' };
  }

  async updateMedicalSummary(userId: string, dto: UpdateMedicalSummaryDto): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const updateData: Record<string, any> = {};
    if (dto.bloodGroup !== undefined) updateData.bloodGroup = dto.bloodGroup;
    if (dto.knownAllergies !== undefined) updateData.knownAllergies = dto.knownAllergies;
    if (dto.chronicConditions !== undefined) updateData.chronicConditions = dto.chronicConditions;
    if (dto.disabilities !== undefined) updateData.disabilities = dto.disabilities;
    if (dto.heightCm !== undefined) updateData.heightCm = dto.heightCm;
    if (dto.weightKg !== undefined) updateData.weightKg = dto.weightKg;
    if (dto.currentMedications !== undefined) {
      updateData.currentMedications = dto.currentMedications.map((m) => ({
        name: m.name,
        ...(m.strength !== undefined ? { strength: m.strength } : {}),
        ...(m.dosage !== undefined ? { dosage: m.dosage } : {}),
        ...(m.frequency !== undefined ? { frequency: m.frequency } : {}),
        ...(m.timing !== undefined ? { timing: m.timing } : {}),
        ...(m.schedule !== undefined ? { schedule: m.schedule } : {}),
      }));
    }
    if (dto.previousSurgeries !== undefined) {
      updateData.previousSurgeries = dto.previousSurgeries.map((s) => ({
        name: s.name,
        ...(s.month !== undefined ? { month: s.month } : {}),
        ...(s.year !== undefined ? { year: s.year } : {}),
        ...(s.notes !== undefined ? { notes: s.notes } : {}),
      }));
    }
    if (dto.familyHealthHistory !== undefined) updateData.familyHealthHistory = dto.familyHealthHistory;

    await this.patientRepository.updateProfile(profile.id, updateData as any);

    await this.patientRepository.createProfileAuditLog(profile.id, 'MEDICAL_SUMMARY_UPDATED', undefined, undefined, undefined, userId);
    return { message: 'Medical summary updated successfully' };
  }

  async uploadPhoto(
    userId: string,
    photoUrl?: string,
    photoKey?: string,
    file?: any,
  ): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found. Complete demographics registration first.');
    }

    let finalPhotoUrl = photoUrl;
    let finalPhotoKey = photoKey;
    let targetPath: string | undefined;
    let safeFilename: string | undefined;
    let uploadDir: string | undefined;

    if (file) {
      if (file.size > 5 * 1024 * 1024) {
        throw new BadRequestException('Profile photo size exceeds maximum limit of 5MB');
      }

      // Validate actual magic bytes of image buffer (rejects disguised executables, HTML, PHP, etc.)
      const detectedExt = validateImageBuffer(file.buffer);

      const uniqueSuffix = `${Date.now()}-${crypto.randomBytes(4).toString('hex')}`;
      safeFilename = `patient-${profile.id}-${uniqueSuffix}.${detectedExt}`;

      uploadDir = path.join(process.cwd(), 'data', 'uploads', 'photos');
      if (!fs.existsSync(uploadDir)) {
        fs.mkdirSync(uploadDir, { recursive: true });
      }

      targetPath = path.join(uploadDir, safeFilename);
      fs.writeFileSync(targetPath, file.buffer);

      if (this.b2StorageService?.isConfigured()) {
        try {
          await this.b2StorageService.uploadFile({
            key: `photos/${safeFilename}`,
            buffer: file.buffer,
            contentType: file.mimetype || 'image/jpeg',
            metadata: { patientProfileId: profile.id },
          });
        } catch (b2Err: any) {
          if (targetPath && fs.existsSync(targetPath)) {
            try { fs.unlinkSync(targetPath); } catch {}
          }
          throw new InternalServerErrorException(`Failed to upload patient photo to object storage: ${b2Err.message}`);
        }
      }

      finalPhotoKey = `uploads/photos/${safeFilename}`;
      finalPhotoUrl = `/api/v1/patients/me/photo/file/${safeFilename}`;
    } else if (photoUrl && typeof photoUrl === 'string') {
      // Enterprise SSRF validation against loopback, private networks, cloud metadata, and ports
      validateSafeUrl(photoUrl, 'photoUrl');

      if (photoKey && (photoKey.includes('..') || photoKey.includes('\\') || photoKey.includes('\0'))) {
        throw new BadRequestException('photoKey must not contain path traversal sequences');
      }
    } else {
      throw new BadRequestException('Either an image file (multipart/form-data) or a valid photoUrl must be provided');
    }

    // Capture old photo key BEFORE updating database
    const oldPhotoKey = (profile as any).photoKey;

    try {
      await this.patientRepository.updateProfile(profile.id, {
        photoUrl: finalPhotoUrl,
        photoKey: finalPhotoKey || null,
      } as any);
    } catch (dbErr: any) {
      // Task 1: If database update fails, delete the newly written file immediately
      if (targetPath && fs.existsSync(targetPath)) {
        try {
          fs.unlinkSync(targetPath);
        } catch (cleanupErr: any) {
          this.logger.warn(`Failed to cleanup new photo file ${safeFilename} after database failure: ${cleanupErr.message}`);
        }
      }
      if (this.b2StorageService?.isConfigured() && safeFilename) {
        await this.b2StorageService.deleteFile(`photos/${safeFilename}`).catch(() => {});
      }
      // Re-throw original database error without masking it
      throw dbErr;
    }

    // Task 1: Clean up previous locally stored photo file ONLY AFTER the new database reference is successfully saved
    if (
      oldPhotoKey &&
      typeof oldPhotoKey === 'string' &&
      oldPhotoKey.startsWith('uploads/photos/') &&
      oldPhotoKey !== finalPhotoKey
    ) {
      const oldFilename = path.basename(oldPhotoKey);
      if (/^patient-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$/i.test(oldFilename)) {
        const oldPath = path.join(process.cwd(), 'data', 'uploads', 'photos', oldFilename);
        if (fs.existsSync(oldPath)) {
          try {
            fs.unlinkSync(oldPath);
          } catch (err: any) {
            this.logger.warn(`Could not delete previous photo file ${oldFilename}: ${err.message}`);
          }
        }
        if (this.b2StorageService?.isConfigured()) {
          await this.b2StorageService.deleteFile(`photos/${oldFilename}`).catch(() => {});
        }
      }
    }

    await this.patientRepository.createProfileAuditLog(
      profile.id,
      'PHOTO_UPLOADED',
      'photoUrl',
      (profile as any).photoUrl || 'none',
      finalPhotoUrl,
      userId,
    );
    return { photoUrl: finalPhotoUrl, message: 'Profile photo updated successfully' };
  }

  async servePhotoFile(
    filename: string,
    callerUserId?: string,
    roles: string[] = [],
    res?: any,
  ): Promise<void> {
    if (!filename || !/^patient-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$/i.test(filename)) {
      throw new BadRequestException('Invalid filename format or disallowed extension');
    }

    // Authorization: only owner patient, authorized doctor, or clinical/administrative staff can view
    const upperRoles = (roles || []).map((r) => String(r).toUpperCase());
    const isAdminOrStaff = upperRoles.some((r) =>
      ['ADMIN', 'SUPER_ADMIN', 'STAFF', 'FACILITY_ADMIN'].includes(r),
    );
    const isDoctor = upperRoles.some((r) =>
      ['DOCTOR', 'PRACTITIONER', 'VETERINARIAN', 'DOCTOR_VET'].includes(r),
    );
    if (!isAdminOrStaff) {
      if (!callerUserId) {
        throw new ForbiddenException('You do not have access to view this profile photo');
      }
      if (isDoctor) {
        const uuidMatch = filename.match(
          /^patient-([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})-/i,
        );
        const genericMatch = filename.match(/^patient-(.+?)-\d{10,}-[0-9a-f]+\./i);
        const targetProfileId = uuidMatch?.[1] || genericMatch?.[1];
        if (!targetProfileId || !this.doctorAccessService) {
          throw new ForbiddenException('You do not have access to view this profile photo');
        }
        await this.doctorAccessService.verifyClinicalRelationship(
          callerUserId,
          targetProfileId,
          roles,
        );
      } else {
        const profile = await this.patientRepository.findProfileByUserId(callerUserId);
        if (!profile || !filename.startsWith(`patient-${profile.id}-`)) {
          throw new ForbiddenException('You do not have access to view this profile photo');
        }
      }
    }

    const filePath = path.join(process.cwd(), 'data', 'uploads', 'photos', filename);

    const ext = path.extname(filename).toLowerCase();
    const mimeTypes: Record<string, string> = {
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.webp': 'image/webp',
    };
    const contentType = mimeTypes[ext] || 'application/octet-stream';

    if (!fs.existsSync(filePath)) {
      if (this.b2StorageService?.isConfigured()) {
        try {
          const { stream, contentType: b2ContentType } = await this.b2StorageService.getObjectStream(`photos/${filename}`);
          if (res) {
            res.setHeader('Cache-Control', 'private, no-store, max-age=0, must-revalidate');
            res.setHeader('Pragma', 'no-cache');
            res.setHeader('Expires', '0');
            res.setHeader('Content-Type', b2ContentType || contentType);
            res.setHeader('X-Content-Type-Options', 'nosniff');
            res.setHeader('Content-Disposition', `inline; filename="${filename}"`);
            return stream.pipe(res);
          }
        } catch {
          throw new NotFoundException('Profile photo not found');
        }
      }
      throw new NotFoundException('Profile photo not found');
    }

    if (res) {
      // Task 4: Private file response headers
      res.setHeader('Cache-Control', 'private, no-store, max-age=0, must-revalidate');
      res.setHeader('Pragma', 'no-cache');
      res.setHeader('Expires', '0');
      res.setHeader('Content-Type', contentType);
      res.setHeader('X-Content-Type-Options', 'nosniff');
      res.setHeader('Content-Disposition', `inline; filename="${filename}"`);
      fs.createReadStream(filePath).pipe(res);
    }
  }

  async deletePhoto(userId: string): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }
    if (!(profile as any).photoUrl) {
      throw new BadRequestException('No profile photo exists to delete');
    }

    const oldPhotoKey = (profile as any).photoKey;
    const oldPhotoUrl = (profile as any).photoUrl;

    // Task 2: Database reference is safely cleared BEFORE deleting the old file from disk
    await this.patientRepository.updateProfile(profile.id, { photoUrl: null, photoKey: null } as any);

    // If database update succeeded, attempt to delete the old file from disk and B2
    if (oldPhotoKey && typeof oldPhotoKey === 'string' && oldPhotoKey.startsWith('uploads/photos/')) {
      const oldFilename = path.basename(oldPhotoKey);
      if (/^patient-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$/i.test(oldFilename)) {
        const oldPath = path.join(process.cwd(), 'data', 'uploads', 'photos', oldFilename);
        if (fs.existsSync(oldPath)) {
          try {
            fs.unlinkSync(oldPath);
          } catch (err: any) {
            // Task 2: Cleanup failure is logged, but profile does not retain a broken reference
            this.logger.warn(`Could not delete photo file ${oldFilename} after database update: ${err.message}`);
          }
        }
        if (this.b2StorageService?.isConfigured()) {
          await this.b2StorageService.deleteFile(`photos/${oldFilename}`).catch(() => {});
        }
      }
    }

    await this.patientRepository.createProfileAuditLog(profile.id, 'PHOTO_DELETED', 'photoUrl', oldPhotoUrl, undefined, userId);
    return { message: 'Profile photo deleted successfully' };
  }

  async getProfileCompletion(userId: string): Promise<ProfileCompletionResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId) as any;
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const contact = await this.patientRepository.findEmergencyContactByProfileId(profile.id);
    const insurance = await this.patientRepository.findInsurancePolicyByProfileId(profile.id);
    const card = await this.patientRepository.findHealthCardByProfileId(profile.id);

    const sections = [
      {
        section: 'Basic Information',
        completed: !!(profile.firstName && profile.lastName && profile.dateOfBirth && profile.gender),
        missingFields: [
          ...(!profile.firstName ? ['firstName'] : []),
          ...(!profile.lastName ? ['lastName'] : []),
          ...(!profile.dateOfBirth ? ['dateOfBirth'] : []),
          ...(!profile.gender ? ['gender'] : []),
        ],
      },
      {
        section: 'Demographics',
        completed: !!(profile.nationality && profile.maritalStatus),
        missingFields: [
          ...(!profile.nationality ? ['nationality'] : []),
          ...(!profile.maritalStatus ? ['maritalStatus'] : []),
        ],
      },
      {
        section: 'Address',
        completed: !!(profile.currentCity && profile.currentCountry),
        missingFields: [
          ...(!profile.currentCity ? ['currentCity'] : []),
          ...(!profile.currentCountry ? ['currentCountry'] : []),
        ],
      },
      {
        section: 'Emergency Contact',
        completed: !!contact,
        missingFields: !contact ? ['emergencyContact'] : [],
      },
      {
        section: 'Insurance',
        completed: !!insurance,
        missingFields: !insurance ? ['insurancePolicy'] : [],
      },
      {
        section: 'Health Card',
        completed: !!card,
        missingFields: !card ? ['healthCard'] : [],
      },
      {
        section: 'Photo',
        completed: !!profile.photoUrl,
        missingFields: !profile.photoUrl ? ['photoUrl'] : [],
      },
      {
        section: 'Medical Summary',
        completed: !!(profile.bloodGroup),
        missingFields: !profile.bloodGroup ? ['bloodGroup'] : [],
      },
    ];

    const completedCount = sections.filter(s => s.completed).length;
    const completionPercentage = Math.round((completedCount / sections.length) * 100);

    return {
      completionPercentage,
      status: profile.status,
      sections,
    };
  }

  async getProfileTimeline(userId: string): Promise<ProfileTimelineResponseDto> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const logs = await this.patientRepository.findProfileAuditLogs(profile.id);
    const events = logs.map((log: any) => ({
      action: log.action,
      fieldChanged: log.fieldChanged || undefined,
      timestamp: log.createdAt.toISOString(),
    }));

    return { events };
  }

  async getProfileActivity(userId: string): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const logs = await this.patientRepository.findProfileAuditLogs(profile.id);
    return {
      totalChanges: logs.length,
      lastActivity: logs.length > 0 ? logs[0].createdAt : null,
      recentActions: logs.slice(0, 5).map((l: any) => ({ action: l.action, timestamp: l.createdAt })),
    };
  }

  private mapToFullProfile(profile: any): FullPatientProfileResponseDto {
    return {
      id: profile.id,
      patientNumber: profile.patientNumber || undefined,
      firstName: profile.firstName || undefined,
      lastName: profile.lastName || undefined,
      phone: profile.user?.phone || (profile as any).phone || undefined,
      email: profile.user?.email || (profile as any).email || undefined,
      dateOfBirth: profile.dateOfBirth ? profile.dateOfBirth.toISOString().split('T')[0] : undefined,
      gender: profile.gender || undefined,
      bloodGroup: profile.bloodGroup || undefined,
      nationality: profile.nationality || undefined,
      occupation: profile.occupation || undefined,
      maritalStatus: profile.maritalStatus || undefined,
      languages: profile.languages || [],
      currentAddress: (profile.currentCity || profile.currentCountry || profile.currentAddressLine1) ? {
        line1: profile.currentAddressLine1 || undefined,
        line2: profile.currentAddressLine2 || undefined,
        city: profile.currentCity || undefined,
        state: profile.currentState || undefined,
        district: profile.currentDistrict || undefined,
        postalCode: profile.currentPostalCode || undefined,
        country: profile.currentCountry || undefined,
      } : undefined,
      permanentAddress: (profile.permanentCity || profile.permanentCountry) ? {
        line1: profile.permanentAddressLine1 || undefined,
        line2: profile.permanentAddressLine2 || undefined,
        city: profile.permanentCity || undefined,
        state: profile.permanentState || undefined,
        postalCode: profile.permanentPostalCode || undefined,
        country: profile.permanentCountry || undefined,
      } : undefined,
      photoUrl: profile.photoUrl || undefined,
      knownAllergies: profile.knownAllergies || [],
      chronicConditions: profile.chronicConditions || [],
      disabilities: profile.disabilities || [],
      heightCm: profile.heightCm ?? undefined,
      weightKg: profile.weightKg ?? undefined,
      currentMedications: Array.isArray(profile.currentMedications) ? profile.currentMedications : [],
      previousSurgeries: Array.isArray(profile.previousSurgeries) ? profile.previousSurgeries : [],
      familyHealthHistory: profile.familyHealthHistory || [],
      prefContactMethod: profile.prefContactMethod || undefined,
      emailNotifications: profile.emailNotifications ?? true,
      smsNotifications: profile.smsNotifications ?? true,
      pushNotifications: profile.pushNotifications ?? true,
      profileVisibility: profile.profileVisibility === 'CARE_TEAM' ? 'CARE_TEAM' : 'PRIVATE',
      onboardingStep: profile.onboardingStep,
      status: profile.status,
      createdAt: profile.createdAt.toISOString(),
      updatedAt: profile.updatedAt.toISOString(),
    };
  }

  private async dbUserFetch(userId: string) {
    const prisma = (this.patientRepository as any).db;
    if (!prisma) {
      return null;
    }
    return await prisma.user.findUnique({ where: { id: userId } });
  }

  async getPatientDashboard(
    userId: string,
    subject?: { familyMemberId?: string; recipientType?: string },
  ): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found. Please complete registration first.');
    }

    let resolvedSubject: {
      recipientType: 'SELF' | 'FAMILY_MEMBER';
      familyMemberId: string | null;
      clinicalSubjectName: string;
      clinicalSubjectRelationship: string | null;
    } = {
      recipientType: 'SELF',
      familyMemberId: null,
      clinicalSubjectName:
        `${profile.firstName || ''} ${profile.lastName || ''}`.trim() || 'Self (Account Holder)',
      clinicalSubjectRelationship: null,
    };

    if (this.scopeService) {
      const scoped = await this.scopeService.resolveSubjectScope(
        profile.id,
        { recipientType: subject?.recipientType, familyMemberId: subject?.familyMemberId },
        { requireActiveMember: true, patient: profile },
      );
      resolvedSubject = {
        recipientType: scoped.recipientType,
        familyMemberId: scoped.familyMemberId,
        clinicalSubjectName: scoped.clinicalSubjectName,
        clinicalSubjectRelationship: scoped.clinicalSubjectRelationship,
      };
    }

    const aggregates = await this.patientRepository.getDashboardAggregates(
      profile.id,
      userId,
      resolvedSubject.familyMemberId,
    );

    return {
      subject: resolvedSubject,
      patientProfile: {
        id: profile.id,
        patientNumber: profile.patientNumber,
        firstName: profile.firstName,
        lastName: profile.lastName,
        dateOfBirth: profile.dateOfBirth ? new Date(profile.dateOfBirth).toISOString() : undefined,
        gender: profile.gender,
        bloodGroup: profile.bloodGroup,
        photoUrl: profile.photoUrl,
        status: profile.status,
        onboardingStep: profile.onboardingStep,
      },
      healthCard: aggregates.healthCard,
      activeInsurance: aggregates.insurancePolicy,
      emergencyContact: aggregates.emergencyContact,
      recordCounts: aggregates.recordCounts,
      upcomingAppointments: aggregates.upcomingAppointments,
      unreadNotificationsCount: aggregates.unreadNotificationsCount,
    };
  }

  async getLegacyUnscopedSummary(userId: string): Promise<any> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found. Please complete registration first.');
    }
    if (this.scopeService) {
      return this.scopeService.getLegacyUnscopedSummary(profile.id);
    }
    return {
      patientProfileId: profile.id,
      totalLegacyUnscoped: 0,
      hasLegacyUnscopedRecords: false,
      tables: {},
      note: 'Legacy unscoped clinical records have familyMemberId=null and remain read-only/preserved.',
    };
  }

  async getInsuranceCards(patientIdOrProfileId: string): Promise<any[]> {
    let profile = await this.patientRepository.findProfileById(patientIdOrProfileId);
    if (!profile) {
      profile = await this.patientRepository.findProfileByUserId(patientIdOrProfileId);
    }
    const profileId = profile ? profile.id : patientIdOrProfileId;
    const policy = await this.patientRepository.findInsurancePolicyByProfileId(profileId);
    if (!policy) return [];
    return [{
      id: policy.id,
      policyNumber: policy.policyNumber || '',
      providerName: policy.providerName || '',
      coverageType: policy.coverageDetails || null,
      validUntil: policy.expiryDate ? new Date(policy.expiryDate).toISOString() : '',
      status: policy.status || 'ACTIVE',
    }];
  }

  private normalizeEmergencyPhone(raw: string): string {
    const trimmed = (raw ?? '').trim();
    const hasPlus = trimmed.startsWith('+');
    const digitsOnly = trimmed.replace(/\D/g, '');
    if (digitsOnly.length < 7 || digitsOnly.length > 15) {
      throw new BadRequestException('Please enter a valid mobile number (7 to 15 digits).');
    }
    return hasPlus ? `+${digitsOnly}` : digitsOnly;
  }

  private mapEmergencyContactResponse(contact: any): EmergencyContactResponseDto {
    return {
      id: contact.id,
      name: contact.name,
      phone: contact.phone,
      relationship: contact.relationship,
      isPrimary: Boolean(contact.isPrimary),
      createdAt: contact.createdAt instanceof Date ? contact.createdAt.toISOString() : String(contact.createdAt),
      updatedAt: contact.updatedAt instanceof Date ? contact.updatedAt.toISOString() : String(contact.updatedAt),
    };
  }

  private async resolvePatientProfileOrFail(userId: string) {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found.');
    }
    return profile;
  }

  async listEmergencyContacts(userId: string): Promise<EmergencyContactResponseDto[]> {
    const profile = await this.resolvePatientProfileOrFail(userId);
    const contacts = await this.patientRepository.listEmergencyContacts(profile.id);
    return contacts.map((c) => this.mapEmergencyContactResponse(c));
  }

  async createEmergencyContact(
    userId: string,
    dto: CreateEmergencyContactDto,
  ): Promise<EmergencyContactResponseDto> {
    const profile = await this.resolvePatientProfileOrFail(userId);
    const name = (dto.name ?? '').trim();
    const relationship = (dto.relationship ?? '').trim();
    if (!name) {
      throw new BadRequestException('Contact name is required.');
    }
    if (!relationship) {
      throw new BadRequestException('Relationship is required.');
    }
    const phone = this.normalizeEmergencyPhone(dto.phone);

    const existing = await this.patientRepository.listEmergencyContacts(profile.id);
    if (existing.some((c) => c.phone === phone)) {
      throw new ConflictException('An emergency contact with this phone number already exists.');
    }

    try {
      const created = await this.patientRepository.createEmergencyContact(profile.id, {
        name,
        relationship,
        phone,
        isPrimary: dto.isPrimary === true,
      });
      await this.patientRepository.createProfileAuditLog(
        profile.id,
        'EMERGENCY_CONTACT_CREATED',
        'emergencyContacts',
        undefined,
        `${name} (${relationship})`,
        userId,
      );
      return this.mapEmergencyContactResponse(created);
    } catch (err: any) {
      if (err?.code === 'P2002') {
        throw new ConflictException('An emergency contact with this phone number already exists.');
      }
      throw err;
    }
  }

  async updateEmergencyContact(
    userId: string,
    contactId: string,
    dto: UpdateEmergencyContactDto,
  ): Promise<EmergencyContactResponseDto> {
    const profile = await this.resolvePatientProfileOrFail(userId);
    const existing = await this.patientRepository.findEmergencyContactById(contactId, profile.id);
    if (!existing) {
      throw new NotFoundException('Emergency contact not found.');
    }

    const updateData: { name?: string; relationship?: string; phone?: string; isPrimary?: boolean } = {};
    if (dto.name !== undefined) {
      const name = dto.name.trim();
      if (!name) throw new BadRequestException('Contact name cannot be empty.');
      updateData.name = name;
    }
    if (dto.relationship !== undefined) {
      const relationship = dto.relationship.trim();
      if (!relationship) throw new BadRequestException('Relationship cannot be empty.');
      updateData.relationship = relationship;
    }
    if (dto.phone !== undefined) {
      const phone = this.normalizeEmergencyPhone(dto.phone);
      const all = await this.patientRepository.listEmergencyContacts(profile.id);
      if (all.some((c) => c.id !== contactId && c.phone === phone)) {
        throw new ConflictException('An emergency contact with this phone number already exists.');
      }
      updateData.phone = phone;
    }
    if (dto.isPrimary !== undefined) {
      updateData.isPrimary = dto.isPrimary;
    }

    try {
      const updated = await this.patientRepository.updateEmergencyContactById(
        contactId,
        profile.id,
        updateData,
      );
      await this.patientRepository.createProfileAuditLog(
        profile.id,
        'EMERGENCY_CONTACT_UPDATED',
        'emergencyContacts',
        `${existing.name} (${existing.relationship})`,
        `${updated.name} (${updated.relationship})`,
        userId,
      );
      return this.mapEmergencyContactResponse(updated);
    } catch (err: any) {
      if (err?.code === 'P2002') {
        throw new ConflictException('An emergency contact with this phone number already exists.');
      }
      throw err;
    }
  }

  async deleteEmergencyContact(
    userId: string,
    contactId: string,
  ): Promise<{ success: boolean; deletedId: string }> {
    const profile = await this.resolvePatientProfileOrFail(userId);
    const existing = await this.patientRepository.findEmergencyContactById(contactId, profile.id);
    if (!existing) {
      throw new NotFoundException('Emergency contact not found.');
    }

    await this.patientRepository.deleteEmergencyContactById(contactId, profile.id);
    await this.patientRepository.createProfileAuditLog(
      profile.id,
      'EMERGENCY_CONTACT_DELETED',
      'emergencyContacts',
      `${existing.name} (${existing.relationship})`,
      undefined,
      userId,
    );
    return { success: true, deletedId: contactId };
  }

  async deleteAccount(userId: string): Promise<{ success: boolean; message: string }> {
    return this.patientRepository.deletePatientAccount(userId);
  }

  private formatHumanCategory(raw?: string | null): string {
    const upper = String(raw || '').trim().toUpperCase();
    switch (upper) {
      case 'GENERAL_MEDICAL':
      case 'MEDICAL':
      case 'MEDICAL_REPORT':
        return 'General Medical';
      case 'LAB_REPORT':
      case 'LAB_RESULT':
      case 'LABORATORY':
        return 'Lab Report';
      case 'PRESCRIPTION':
        return 'Prescription';
      case 'IMMUNIZATION':
      case 'VACCINATION_RECORD':
        return 'Immunization';
      case 'CLINICAL_REPORT':
        return 'Clinical Report';
      case 'CLINICAL_NOTE':
      case 'PROGRESS_NOTE':
        return 'Clinical Note';
      case 'DENTAL':
        return 'Dental';
      case 'VISION':
        return 'Vision';
      case 'PET':
        return 'Pet Health Record';
      default:
        if (!upper) return 'Not recorded';
        return upper
          .split('_')
          .filter(Boolean)
          .map((w) => w[0] + w.slice(1).toLowerCase())
          .join(' ');
    }
  }

  private sanitizeOcrTextForExport(raw?: string | null): string | null {
    if (!raw || typeof raw !== 'string') return null;
    const trimmed = raw.trim();
    if (!trimmed) return null;
    if ((trimmed.startsWith('{') && trimmed.endsWith('}')) || (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
      return null;
    }
    const cleanLines = trimmed
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter((l) => {
        if (!l) return false;
        if ((l.startsWith('{') && l.endsWith('}')) || (l.startsWith('[') && l.endsWith(']'))) return false;
        if (/^"[a-zA-Z0-9_]+"\s*:/.test(l)) return false;
        if (l.startsWith('[OCR-VERIFIED:')) return false;
        return true;
      });
    return cleanLines.length > 0 ? cleanLines.join(' | ') : null;
  }

  private formatListItems(items: any, formatter?: (item: any) => string): string[] {
    if (!Array.isArray(items) || items.length === 0) return [];
    const out: string[] = [];
    for (const item of items) {
      if (typeof item === 'string' && item.trim()) {
        out.push(item.trim());
      } else if (item && typeof item === 'object') {
        if (formatter) {
          const formatted = formatter(item).trim();
          if (formatted) out.push(formatted);
        } else {
          const label = item.name || item.title || item.condition || item.procedure || item.medication || item.label;
          if (label) out.push(String(label).trim());
        }
      }
    }
    return out;
  }

  async exportPatientPersonalData(
    userId: string,
    format: 'pdf' | 'json' = 'pdf',
  ): Promise<{ buffer?: Buffer; jsonPayload?: Record<string, any>; fileName: string }> {
    const profile = await this.patientRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found');
    }

    const full = this.mapToFullProfile(profile);
    const prisma = (this.patientRepository as any).db;
    const todayStr = new Date().toISOString().split('T')[0];

    const [
      humanRecords,
      petRecords,
      prescriptions,
      insurancePolicies,
      familyConsents,
      consentRecords,
    ] = await Promise.all([
      prisma?.medicalRecord?.findMany
        ? prisma.medicalRecord.findMany({
            where: { patientProfileId: profile.id, isDeleted: false, familyMemberId: null, petId: null },
            include: {
              encounters: { orderBy: { encounterDate: 'desc' } },
              attachments: { where: { isDeleted: false } },
            },
            orderBy: { createdAt: 'desc' },
            take: 100,
          })
        : [],
      prisma?.medicalRecord?.findMany
        ? prisma.medicalRecord.findMany({
            where: { patientProfileId: profile.id, isDeleted: false, petId: { not: null } },
            include: {
              pet: true,
              encounters: { orderBy: { encounterDate: 'desc' } },
            },
            orderBy: { createdAt: 'desc' },
            take: 50,
          })
        : [],
      prisma?.prescription?.findMany
        ? prisma.prescription.findMany({
            where: { patientProfileId: profile.id },
            include: {
              items: true,
              doctorProfile: { include: { user: true } },
            },
            orderBy: { createdAt: 'desc' },
            take: 50,
          })
        : [],
      prisma?.insurancePolicy?.findMany
        ? prisma.insurancePolicy.findMany({
            where: { patientProfileId: profile.id },
            orderBy: { createdAt: 'desc' },
          })
        : [],
      prisma?.familyConsent?.findMany
        ? prisma.familyConsent.findMany({
            where: { patientProfileId: profile.id },
            orderBy: { createdAt: 'desc' },
          })
        : [],
      prisma?.consentRecord?.findMany
        ? prisma.consentRecord.findMany({
            where: { patientProfileId: profile.id },
            include: { familyMember: true },
            orderBy: { createdAt: 'desc' },
          })
        : [],
    ]);

    const attIds: string[] = (humanRecords || [])
      .flatMap((r: any) => (Array.isArray(r.attachments) ? r.attachments : []))
      .map((a: any) => a?.id)
      .filter((id: any): id is string => typeof id === 'string' && id.length > 0);

    const ocrTextByAttachment = new Map<string, string>();
    if (attIds.length > 0 && prisma?.oCRJob?.findMany) {
      const jobs = await prisma.oCRJob.findMany({
        where: { medicalAttachmentId: { in: attIds }, isDeleted: false },
        include: { pages: { orderBy: { pageNumber: 'asc' } } },
        orderBy: { createdAt: 'desc' },
      });
      for (const j of jobs) {
        if (!j.medicalAttachmentId || ocrTextByAttachment.has(j.medicalAttachmentId)) continue;
        const combined = Array.isArray(j.pages)
          ? j.pages.map((p: any) => p.rawText || '').filter(Boolean).join('\n')
          : '';
        const sanitized = this.sanitizeOcrTextForExport(combined);
        if (sanitized) {
          ocrTextByAttachment.set(j.medicalAttachmentId, sanitized);
        }
      }
    }

    const fullName = [full.firstName, full.lastName].filter(Boolean).join(' ').trim() || 'Not recorded';
    const careId = full.patientNumber || 'Not recorded';
    const addr = full.currentAddress
      ? [
          full.currentAddress.line1,
          full.currentAddress.line2,
          full.currentAddress.city,
          full.currentAddress.state,
          full.currentAddress.postalCode,
          full.currentAddress.country,
        ]
          .filter(Boolean)
          .join(', ')
      : (profile.address || '');

    const conditionsList = this.formatListItems(full.chronicConditions);
    const allergiesList = this.formatListItems(full.knownAllergies);
    const medicationsList = this.formatListItems(full.currentMedications, (m) =>
      [m.name || m.medication, m.dosage || m.strength, m.frequency].filter(Boolean).join(' - '),
    );
    const surgeriesList = this.formatListItems(full.previousSurgeries, (s) =>
      [s.procedure || s.name || s.title, s.year || s.date].filter(Boolean).join(' (') + (s.year || s.date ? ')' : ''),
    );
    const familyHistoryList = this.formatListItems(full.familyHealthHistory, (fh) =>
      [fh.relationship, fh.condition || fh.notes].filter(Boolean).join(': '),
    );

    const seenRecordKeys = new Set<string>();
    const mappedRecords: any[] = [];
    for (const r of humanRecords || []) {
      const cls = classifyClinicalRecordForExport(r);
      if (cls.isVeterinary || cls.isInsurance) continue;

      const enc = Array.isArray(r.encounters) && r.encounters.length > 0 ? r.encounters[0] : null;
      const serviceDateRaw = enc?.encounterDate
        ? new Date(enc.encounterDate).toISOString().split('T')[0]
        : (r.createdAt ? new Date(r.createdAt).toISOString().split('T')[0] : null);
      const serviceDate = formatExportDateHuman(serviceDateRaw);
      const provider = [enc?.providerName, enc?.facilityName].filter(Boolean).join(' - ') || 'Not recorded';

      const attIdsForRec = (r.attachments || []).map((a: any) => a?.id).filter(Boolean);
      const dedupKey = attIdsForRec.length > 0
        ? `att:${attIdsForRec[0]}`
        : `rec:${String(r.title || '').trim().toLowerCase()}|${serviceDateRaw || ''}|${provider.toLowerCase()}|${String(r.sourceType || '').toLowerCase()}`;
      if (seenRecordKeys.has(dedupKey)) continue;
      seenRecordKeys.add(dedupKey);

      const structured = formatStructuredClinicalDetails(r.clinicalNotes, r.chiefComplaint);
      let ocrText: string | null = null;
      for (const a of r.attachments || []) {
        if (a?.id && ocrTextByAttachment.has(a.id)) {
          ocrText = ocrTextByAttachment.get(a.id)!;
          break;
        }
      }
      mappedRecords.push({
        title: r.title || 'Medical Record',
        category: this.formatHumanCategory(enc?.encounterType || r.sourceType),
        serviceDate,
        provider,
        diagnosis: structured.diagnosis || null,
        clinicalLines: structured.clinicalLines,
        medications: structured.medications,
        labs: structured.labs,
        ocrText: ocrText || null,
      });
    }

    const mappedPrescriptions = (prescriptions || []).map((rx: any) => {
      const itemsText = Array.isArray(rx.items) && rx.items.length > 0
        ? rx.items
            .map((it: any) =>
              [it.drugName, it.dosage, it.frequency, it.duration].filter(Boolean).join(' '),
            )
            .join('; ')
        : (rx.title || 'Not recorded');
      const docName =
        rx.doctorProfile?.user
          ? `Dr. ${[rx.doctorProfile.user.firstName, rx.doctorProfile.user.lastName].filter(Boolean).join(' ').trim()}`
          : 'Not recorded';
      const rxDate = formatExportDateHuman(
        rx.prescribedAt || rx.createdAt || null,
      );
      return {
        medications: itemsText,
        provider: docName === 'Dr. ' ? 'Not recorded' : docName,
        date: rxDate,
        status: rx.status || 'Not recorded',
      };
    });

    const activeOrNonArchived = (insurancePolicies || []).filter(
      (p: any) => !['ARCHIVED', 'CANCELLED'].includes(String(p.status || '').toUpperCase()),
    );
    const policyPool = activeOrNonArchived.length > 0 ? activeOrNonArchived : (insurancePolicies || []);
    const seenPolicies = new Set<string>();
    const mappedInsurance: any[] = [];
    for (const p of policyPool) {
      const pKey = `${String(p.providerName || '').trim().toLowerCase()}|${String(p.policyNumber || '').trim().toLowerCase()}`;
      if (seenPolicies.has(pKey)) continue;
      seenPolicies.add(pKey);
      mappedInsurance.push({
        providerName: p.providerName || 'Not recorded',
        policyNumber: p.policyNumber || 'Not recorded',
        groupNumber: p.groupNumber || 'Not recorded',
        insuranceType: p.insuranceType || 'Not recorded',
        verificationStatus: p.verificationStatus || p.status || 'Not recorded',
        expiryDate: formatExportDateHuman(p.validUntil),
      });
    }

    const mappedConsents = [
      ...(consentRecords || []).map((c: any) => ({
        subject: c.familyMember?.fullName || 'Authorized Family Member',
        scope: this.formatHumanCategory(c.category),
        status: c.isActive ? 'Active' : 'Revoked',
        date: c.grantedAt ? new Date(c.grantedAt).toISOString().split('T')[0] : 'Not recorded',
      })),
      ...(familyConsents || []).map((fc: any) => ({
        subject: fc.inviteeName || fc.relationship || 'Family Contact',
        scope: fc.relationship || 'Family Sharing',
        status: fc.status || 'PENDING',
        date: fc.createdAt ? new Date(fc.createdAt).toISOString().split('T')[0] : 'Not recorded',
      })),
    ];

    if (format === 'json') {
      await this.patientRepository.createProfileAuditLog(
        profile.id,
        'DATA_EXPORTED_JSON',
        undefined,
        undefined,
        undefined,
        userId,
      );
      return {
        fileName: `CareID_Health_Data_Export_${todayStr}.json`,
        jsonPayload: {
          exportedAt: new Date().toISOString(),
          patientInformation: {
            fullName,
            careId,
            dateOfBirth: full.dateOfBirth || 'Not recorded',
            phone: full.phone || 'Not recorded',
            email: full.email || 'Not recorded',
            address: addr || 'Not recorded',
          },
          medicalInformation: {
            conditions: conditionsList,
            allergies: allergiesList,
            currentMedications: medicationsList,
            previousSurgeries: surgeriesList,
            familyHealthHistory: familyHistoryList,
          },
          medicalRecords: mappedRecords,
          prescriptions: mappedPrescriptions,
          insuranceInformation: mappedInsurance,
          consentAndPrivacy: {
            profileVisibility: full.profileVisibility,
            sharingPermissions: mappedConsents,
          },
        },
      };
    }

    const sections: { heading?: string; lines: PdfTextLine[] }[] = [
      {
        heading: '1. Patient Information',
        lines: [
          { text: `Full Name: ${fullName}`, bold: true, size: 10 },
          { text: `Care ID: ${careId}`, bold: true, size: 10 },
          { text: `Date of Birth: ${full.dateOfBirth || 'Not recorded'}` },
          { text: `Gender: ${full.gender || 'Not recorded'}   |   Blood Group: ${full.bloodGroup || 'Not recorded'}` },
          { text: `Phone: ${full.phone || 'Not recorded'}   |   Email: ${full.email || 'Not recorded'}` },
          { text: `Address: ${addr || 'Not recorded'}` },
        ],
      },
      {
        heading: '2. Medical Information',
        lines: [
          { text: `Medical Conditions: ${conditionsList.length > 0 ? conditionsList.join(', ') : 'Not recorded'}` },
          { text: `Allergies: ${allergiesList.length > 0 ? allergiesList.join(', ') : 'Not recorded'}` },
          { text: `Current Medications: ${medicationsList.length > 0 ? medicationsList.join('; ') : 'Not recorded'}` },
          { text: `Previous Surgeries: ${surgeriesList.length > 0 ? surgeriesList.join('; ') : 'Not recorded'}` },
          { text: `Family Health History: ${familyHistoryList.length > 0 ? familyHistoryList.join('; ') : 'Not recorded'}` },
          {
            text: `Height: ${full.heightCm != null ? `${full.heightCm} cm` : 'Not recorded'}   |   Weight: ${full.weightKg != null ? `${full.weightKg} kg` : 'Not recorded'}`,
          },
        ],
      },
      {
        heading: `3. Medical Records (${mappedRecords.length})`,
        lines:
          mappedRecords.length === 0
            ? [{ text: 'Not recorded' }]
            : mappedRecords.flatMap((rec: any, idx: number): PdfTextLine[] => [
                { text: `${idx + 1}. ${rec.title}`, bold: true, size: 10 },
                { text: `Category: ${rec.category}   |   Document Date: ${rec.serviceDate}`, indent: 12 },
                { text: `Healthcare Provider: ${rec.provider}`, indent: 12 },
                ...(rec.diagnosis ? [{ text: `Diagnosis: ${rec.diagnosis}`, indent: 12 }] : []),
                ...rec.clinicalLines.map((cl: string) => ({ text: cl, indent: 12 })),
                ...rec.medications.flatMap((medLines: string[], mIdx: number): PdfTextLine[] => [
                  { text: `Medication Details${rec.medications.length > 1 ? ` (${mIdx + 1})` : ''}:`, bold: true, size: 9, indent: 12 },
                  ...medLines.map((ml) => ({ text: ml, indent: 20 })),
                ]),
                ...rec.labs.flatMap((labLines: string[], lIdx: number): PdfTextLine[] => [
                  { text: `Laboratory Result${rec.labs.length > 1 ? ` (${lIdx + 1})` : ''}:`, bold: true, size: 9, indent: 12 },
                  ...labLines.map((ll) => ({ text: ll, indent: 20 })),
                ]),
                ...(rec.ocrText
                  ? [
                      { text: 'Extracted Document Text:', bold: true, size: 9, indent: 12 },
                      { text: rec.ocrText, indent: 20 },
                    ]
                  : []),
                { text: ' ', size: 5 },
              ]),
      },
      {
        heading: `4. Prescriptions (${mappedPrescriptions.length})`,
        lines:
          mappedPrescriptions.length === 0
            ? [{ text: 'Not recorded' }]
            : mappedPrescriptions.flatMap((rx: any, idx: number): PdfTextLine[] => [
                { text: `${idx + 1}. ${rx.medications}`, bold: true, size: 10 },
                { text: `Prescribing Provider: ${rx.provider}   |   Date: ${rx.date}   |   Status: ${rx.status}`, indent: 12 },
              ]),
      },
      {
        heading: `5. Insurance Information (${mappedInsurance.length})`,
        lines:
          mappedInsurance.length === 0
            ? [{ text: 'Not recorded' }]
            : mappedInsurance.flatMap((ins: any, idx: number): PdfTextLine[] => [
                { text: `${idx + 1}. ${ins.providerName} (${ins.insuranceType})`, bold: true, size: 10 },
                {
                  text: `Policy Number: ${ins.policyNumber}   |   Group: ${ins.groupNumber}   |   Status: ${ins.verificationStatus}   |   Valid Until: ${ins.expiryDate}`,
                  indent: 12,
                },
              ]),
      },
      {
        heading: '6. Consent and Privacy',
        lines: [
          { text: `Profile Visibility: ${full.profileVisibility === 'CARE_TEAM' ? 'Care Team' : 'Private'}` },
          {
            text: `Notifications: Email (${full.emailNotifications ? 'Enabled' : 'Disabled'}), SMS (${full.smsNotifications ? 'Enabled' : 'Disabled'}), Push (${full.pushNotifications ? 'Enabled' : 'Disabled'})`,
          },
          ...(mappedConsents.length === 0
            ? [{ text: 'Authorized Sharing Permissions: Not recorded' }]
            : mappedConsents.map((c: any) => ({
                text: `Sharing Permission: ${c.subject} - Scope: ${c.scope} - Status: ${c.status} (Date: ${c.date})`,
                indent: 10,
              }))),
        ],
      },
    ];

    if (Array.isArray(petRecords) && petRecords.length > 0) {
      sections.push({
        heading: `7. Pet Health Records - Separately Identified (${petRecords.length})`,
        lines: petRecords.map((pr: any, idx: number) => {
          const enc = Array.isArray(pr.encounters) && pr.encounters.length > 0 ? pr.encounters[0] : null;
          const pDate = enc?.encounterDate ? new Date(enc.encounterDate).toISOString().split('T')[0] : 'Not recorded';
          return {
            text: `${idx + 1}. Pet: ${pr.pet?.name || 'Pet'} - ${pr.title || 'Veterinary Record'} (${pDate})`,
          };
        }),
      });
    }

    const pdfBuffer = ClinicalPdfBuilder.buildPdf('CareID - Personal Health Data Export', sections, {
      footerPrefix: 'CareID Personal Health Data Export - Confidential Medical Record',
    });

    await this.patientRepository.createProfileAuditLog(
      profile.id,
      'DATA_EXPORTED_PDF',
      undefined,
      undefined,
      undefined,
      userId,
    );

    return {
      buffer: pdfBuffer,
      fileName: `CareID_Health_Data_Export_${todayStr}.pdf`,
    };
  }
}
