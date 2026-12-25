import { Injectable, NotFoundException, BadRequestException, ForbiddenException, Inject } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { IFamilyRepository } from '../../domain/repositories/family.repository.interface';
import { CreateInvitationDto, InvitationResponseDto } from '../../presentation/dto/invitation.dto';
import { CreateFamilyMemberDto, UpdateFamilyMemberDto, FamilyMemberResponseDto } from '../../presentation/dto/family-member.dto';
import { CreateGuardianDto, UpdateGuardianDto } from '../../presentation/dto/guardian.dto';
import { CreateDependentDto, UpdateDependentDto } from '../../presentation/dto/dependent.dto';
import { CreateConsentDto, UpdateConsentDto, ConsentRecordResponseDto, ConsentHistoryResponseDto } from '../../presentation/dto/consent.dto';

@Injectable()
export class FamilyService {
  constructor(
    @Inject('IFamilyRepository')
    private readonly familyRepository: IFamilyRepository,
  ) {}

  // ─── Helpers ─────────────────────────────────────────────────────────────

  private async resolveProfile(userId: string): Promise<string> {
    const profile = await this.familyRepository.findProfileByUserId(userId);
    if (!profile) {
      throw new NotFoundException('Patient profile not found. Please complete registration first.');
    }
    return profile.id;
  }

  private mapInvitation(inv: any): InvitationResponseDto {
    return {
      id: inv.id,
      inviteePhone: inv.inviteePhone,
      inviteeName: inv.inviteeName || undefined,
      relationship: inv.relationship,
      relationshipType: inv.relationshipType,
      status: inv.status,
      invitationToken: inv.invitationToken,
      resendCount: inv.resendCount,
      expiresAt: inv.expiresAt?.toISOString() || undefined,
      acceptedAt: inv.acceptedAt?.toISOString() || undefined,
      rejectedAt: inv.rejectedAt?.toISOString() || undefined,
      cancelledAt: inv.cancelledAt?.toISOString() || undefined,
      permissions: inv.permissions ?? null,
      temporaryDurationDays: inv.temporaryDurationDays ?? null,
      createdAt: inv.createdAt.toISOString(),
    };
  }

  private mapMember(m: any): FamilyMemberResponseDto {
    return {
      id: m.id,
      photoUrl: m.photoKey && m.status !== 'ARCHIVED' ? `/api/v1/family/members/${encodeURIComponent(m.id)}/photo` : null,
      fullName: m.fullName,
      dateOfBirth: m.dateOfBirth ? new Date(m.dateOfBirth).toISOString().split('T')[0] : null,
      relationship: m.relationship,
      relationshipType: m.relationshipType,
      phone: m.phone,
      status: m.status,
      isPrimary: m.isPrimary,
      isGuardian: m.isGuardian,
      isDependent: m.isDependent,
      isCaregiver: m.isCaregiver,
      verificationStatus: m.verificationStatus,
      notes: m.notes || undefined,
      createdAt: m.createdAt.toISOString(),
      updatedAt: m.updatedAt.toISOString(),
    };
  }

  private mapConsent(c: any): ConsentRecordResponseDto {
    return {
      id: c.id,
      patientProfileId: c.patientProfileId,
      familyMemberId: c.familyMemberId,
      category: c.category,
      isActive: c.isActive,
      grantedAt: c.grantedAt.toISOString(),
      revokedAt: c.revokedAt?.toISOString() || undefined,
      expiresAt: c.expiresAt?.toISOString() || undefined,
      notes: c.notes || undefined,
      createdAt: c.createdAt.toISOString(),
    };
  }

  private mapHistory(h: any): ConsentHistoryResponseDto {
    return {
      id: h.id,
      consentRecordId: h.consentRecordId,
      action: h.action,
      performedBy: h.performedBy || undefined,
      reason: h.reason || undefined,
      createdAt: h.createdAt.toISOString(),
    };
  }

  // ─── Invitations ──────────────────────────────────────────────────────────

  async createInvitation(userId: string, dto: CreateInvitationDto): Promise<InvitationResponseDto> {
    const profileId = await this.resolveProfile(userId);

    // Check for duplicate active invitation to same phone
    const existing = await this.familyRepository.findInvitationsByProfile(profileId);
    const duplicate = existing.find(
      (inv) => inv.inviteePhone === dto.inviteePhone && (inv.status === 'PENDING'),
    );
    if (duplicate) {
      throw new BadRequestException('A pending invitation already exists for this phone number. Cancel or resend it.');
    }

    const invitationToken = randomUUID();
    const expiresAt = dto.expiresAt ? new Date(dto.expiresAt) : new Date(Date.now() + 7 * 24 * 60 * 60 * 1000); // 7 days default
    const temporaryDurationDays =
      dto.permissions?.temporaryAccess
        ? Math.max(1, (dto.permissions.durationMonths || 12) * 30)
        : null;

    const invitation = await this.familyRepository.createInvitation(profileId, {
      inviteePhone: dto.inviteePhone,
      inviteeName: dto.inviteeName,
      relationship: dto.relationship,
      relationshipType: dto.relationshipType || 'OTHER',
      invitationToken,
      expiresAt,
      permissions: dto.permissions ? { ...dto.permissions } : undefined,
      temporaryDurationDays,
    } as any);

    return this.mapInvitation(invitation);
  }

  async resendInvitation(userId: string, invitationId: string): Promise<InvitationResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const invitation = await this.familyRepository.findInvitationById(invitationId);

    if (!invitation) throw new NotFoundException('Invitation not found');
    if (invitation.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (invitation.status !== 'PENDING') {
      throw new BadRequestException(`Cannot resend invitation with status: ${invitation.status}`);
    }
    if (invitation.resendCount >= 5) {
      throw new BadRequestException('Maximum resend limit (5) reached for this invitation');
    }

    const updated = await this.familyRepository.updateInvitation(invitationId, {
      resendCount: invitation.resendCount + 1,
    });
    return this.mapInvitation(updated);
  }

  async acceptInvitation(userId: string, invitationId: string): Promise<{ message: string; memberId?: string }> {
    const invitation = await this.familyRepository.findInvitationById(invitationId);
    if (!invitation) throw new NotFoundException('Invitation not found');

    const callerProfile = await this.familyRepository.findProfileByUserId(userId);
    const prisma = (this.familyRepository as any).db;
    const callerUser = prisma?.user?.findUnique
      ? await prisma.user.findUnique({ where: { id: userId }, select: { phone: true } })
      : null;

    const isOwner = callerProfile?.id === invitation.patientProfileId;
    const isInvitee =
      Boolean(callerUser?.phone) &&
      String(callerUser.phone).trim() === String(invitation.inviteePhone).trim();

    if (!isOwner && !isInvitee) throw new ForbiddenException('Access denied');
    if (invitation.status !== 'PENDING') {
      throw new BadRequestException(`Invitation is already ${invitation.status}`);
    }
    const acceptedAt = new Date();
    if (invitation.expiresAt && acceptedAt > invitation.expiresAt) {
      await this.familyRepository.updateInvitation(invitationId, { status: 'EXPIRED' as any });
      throw new BadRequestException('Invitation has expired');
    }

    await this.familyRepository.updateInvitation(invitationId, {
      status: 'ACCEPTED' as any,
      acceptedAt,
    });

    // Auto-create family member from accepted invitation under the inviting patient's profile
    const member = await this.familyRepository.createFamilyMember(invitation.patientProfileId, {
      fullName: invitation.inviteeName || 'Family Member',
      relationship: invitation.relationship,
      relationshipType: invitation.relationshipType,
      phone: invitation.inviteePhone,
      isGuardian: invitation.relationshipType === 'GUARDIAN' || invitation.relationshipType === 'PARENT',
      isDependent: invitation.relationshipType === 'DEPENDENT' || invitation.relationshipType === 'CHILD',
      isCaregiver: invitation.relationshipType === 'CAREGIVER',
    });

    const perms = (invitation as any).permissions;
    if (perms && typeof perms === 'object') {
      const durationDays = Number((invitation as any).temporaryDurationDays || 0);
      const consentExpiresAt =
        perms.temporaryAccess && durationDays > 0
          ? new Date(acceptedAt.getTime() + durationDays * 24 * 60 * 60 * 1000)
          : undefined;
      const categoryMap: Array<[boolean, string]> = [
        [Boolean(perms.medicalRecords), 'MEDICAL_RECORDS'],
        [Boolean(perms.dentalRecords), 'DENTAL_RECORDS'],
        [Boolean(perms.visionRecords), 'VISION_RECORDS'],
        [Boolean(perms.emergencyContact), 'EMERGENCY_ACCESS'],
      ];
      for (const [enabled, category] of categoryMap) {
        if (!enabled) continue;
        const consent = await this.familyRepository.createConsentRecord(
          invitation.patientProfileId,
          member.id,
          {
            category: category as any,
            expiresAt: consentExpiresAt,
            notes: 'Granted on family invitation acceptance',
          },
        );
        await this.familyRepository.createConsentHistory(consent.id, 'GRANTED', userId);
      }
    }

    return { message: 'Invitation accepted and family member added', memberId: member.id };
  }

  async rejectInvitation(userId: string, invitationId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const invitation = await this.familyRepository.findInvitationById(invitationId);

    if (!invitation) throw new NotFoundException('Invitation not found');
    if (invitation.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (invitation.status !== 'PENDING') {
      throw new BadRequestException(`Invitation is already ${invitation.status}`);
    }

    await this.familyRepository.updateInvitation(invitationId, {
      status: 'REJECTED' as any,
      rejectedAt: new Date(),
    });
    return { message: 'Invitation rejected' };
  }

  async cancelInvitation(userId: string, invitationId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const invitation = await this.familyRepository.findInvitationById(invitationId);

    if (!invitation) throw new NotFoundException('Invitation not found');
    if (invitation.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!['PENDING'].includes(invitation.status)) {
      throw new BadRequestException('Only pending invitations can be cancelled');
    }

    await this.familyRepository.updateInvitation(invitationId, {
      status: 'CANCELLED' as any,
      cancelledAt: new Date(),
    });
    return { message: 'Invitation cancelled' };
  }

  async getInvitations(userId: string): Promise<InvitationResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const invitations = await this.familyRepository.findInvitationsByProfile(profileId);
    return invitations.map((inv) => this.mapInvitation(inv));
  }

  // ─── Family Members ───────────────────────────────────────────────────────

  private parseOptionalDateOfBirth(raw?: string | null): Date | null | undefined {
    if (raw === undefined) return undefined;
    if (raw === null || raw.trim() === '') return null;
    const parsed = new Date(raw.trim());
    if (Number.isNaN(parsed.getTime())) {
      throw new BadRequestException('Invalid dateOfBirth format. Expected YYYY-MM-DD.');
    }
    const todayEnd = new Date();
    todayEnd.setUTCHours(23, 59, 59, 999);
    if (parsed.getTime() > todayEnd.getTime()) {
      throw new BadRequestException('dateOfBirth cannot be in the future.');
    }
    return parsed;
  }

  async createFamilyMember(userId: string, dto: CreateFamilyMemberDto): Promise<FamilyMemberResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const parsedDob = this.parseOptionalDateOfBirth(dto.dateOfBirth);

    // Prevent duplicate active family members with the same phone number for this patient
    const existing = await this.familyRepository.findFamilyMembersByProfile(profileId);
    const duplicate = existing.find(
      (m) => m.phone === dto.phone && m.status === 'ACTIVE',
    );
    if (duplicate) {
      throw new BadRequestException('A family member with this phone number already exists in your family ecosystem.');
    }

    const member = await this.familyRepository.createFamilyMember(profileId, {
      fullName: dto.fullName,
      ...(parsedDob !== undefined ? { dateOfBirth: parsedDob } : {}),
      relationship: dto.relationship,
      relationshipType: dto.relationshipType || 'OTHER',
      phone: dto.phone,
      isPrimary: dto.isPrimary ?? false,
      isGuardian: dto.isGuardian ?? false,
      isDependent: dto.isDependent ?? false,
      isCaregiver: dto.isCaregiver ?? false,
      notes: dto.notes,
    });

    return this.mapMember(member);
  }

  async getFamilyMembers(userId: string): Promise<FamilyMemberResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const members = await this.familyRepository.findFamilyMembersByProfile(profileId);
    return members.map((m) => this.mapMember(m));
  }

  async getFamilyMemberById(userId: string, memberId: string): Promise<FamilyMemberResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);

    if (!member) throw new NotFoundException('Family member not found');
    if (member.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    return this.mapMember(member);
  }

  async updateFamilyMember(userId: string, memberId: string, dto: UpdateFamilyMemberDto): Promise<FamilyMemberResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);

    if (!member) throw new NotFoundException('Family member not found');
    if (member.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    const parsedDob = this.parseOptionalDateOfBirth(dto.dateOfBirth);

    const updated = await this.familyRepository.updateFamilyMember(memberId, {
      fullName: dto.fullName,
      ...(parsedDob !== undefined ? { dateOfBirth: parsedDob } : {}),
      relationship: dto.relationship,
      relationshipType: dto.relationshipType,
      phone: dto.phone,
      status: dto.status,
      isPrimary: dto.isPrimary,
      notes: dto.notes,
    });
    return this.mapMember(updated);
  }

  async removeFamilyMember(userId: string, memberId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);

    if (!member) throw new NotFoundException('Family member not found');
    if (member.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    await this.familyRepository.deleteFamilyMember(memberId);
    return { message: 'Family member removed (archived)' };
  }

  // ─── Guardians ────────────────────────────────────────────────────────────

  async getGuardians(userId: string): Promise<FamilyMemberResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const guardians = await this.familyRepository.findGuardiansByProfile(profileId);
    return guardians.map((g) => this.mapMember(g));
  }

  async createGuardian(userId: string, dto: CreateGuardianDto): Promise<FamilyMemberResponseDto> {
    const profileId = await this.resolveProfile(userId);

    const member = await this.familyRepository.createFamilyMember(profileId, {
      fullName: dto.fullName,
      relationship: dto.relationship,
      relationshipType: dto.relationshipType,
      phone: dto.phone,
      isGuardian: true,
      isPrimary: dto.isPrimary ?? false,
      notes: dto.notes,
    });
    return this.mapMember(member);
  }

  async updateGuardian(userId: string, memberId: string, dto: UpdateGuardianDto): Promise<FamilyMemberResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);

    if (!member) throw new NotFoundException('Guardian not found');
    if (member.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!member.isGuardian) throw new BadRequestException('This family member is not a guardian');

    const updated = await this.familyRepository.updateFamilyMember(memberId, {
      verificationStatus: dto.verificationStatus,
      isPrimary: dto.isPrimary,
      notes: dto.notes,
    });
    return this.mapMember(updated);
  }

  // ─── Dependents ───────────────────────────────────────────────────────────

  async getDependents(userId: string): Promise<FamilyMemberResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const dependents = await this.familyRepository.findDependentsByProfile(profileId);
    return dependents.map((d) => this.mapMember(d));
  }

  async createDependent(userId: string, dto: CreateDependentDto): Promise<FamilyMemberResponseDto> {
    const profileId = await this.resolveProfile(userId);

    const member = await this.familyRepository.createFamilyMember(profileId, {
      fullName: dto.fullName,
      relationship: dto.relationship,
      relationshipType: dto.relationshipType,
      phone: dto.phone,
      isDependent: true,
      isCaregiver: dto.isCaregiver ?? false,
      notes: dto.notes,
    });
    return this.mapMember(member);
  }

  async updateDependent(userId: string, memberId: string, dto: UpdateDependentDto): Promise<FamilyMemberResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);

    if (!member) throw new NotFoundException('Dependent not found');
    if (member.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!member.isDependent) throw new BadRequestException('This family member is not a dependent');

    const updated = await this.familyRepository.updateFamilyMember(memberId, {
      fullName: dto.fullName,
      phone: dto.phone,
      notes: dto.notes,
    });
    return this.mapMember(updated);
  }

  async removeDependent(userId: string, memberId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);

    if (!member) throw new NotFoundException('Dependent not found');
    if (member.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!member.isDependent) throw new BadRequestException('This family member is not a dependent');

    await this.familyRepository.deleteFamilyMember(memberId);
    return { message: 'Dependent removed' };
  }

  // ─── Consents ─────────────────────────────────────────────────────────────

  async grantConsent(userId: string, dto: CreateConsentDto): Promise<ConsentRecordResponseDto> {
    const profileId = await this.resolveProfile(userId);

    // Verify the family member belongs to this patient
    const member = await this.familyRepository.findFamilyMemberById(dto.familyMemberId);
    if (!member) throw new NotFoundException('Family member not found');
    if (member.patientProfileId !== profileId) throw new ForbiddenException('Access denied');

    const now = new Date();
    let parsedExpiresAt: Date | undefined;
    if (dto.expiresAt) {
      parsedExpiresAt = new Date(dto.expiresAt);
      if (Number.isNaN(parsedExpiresAt.getTime()) || parsedExpiresAt <= now) {
        throw new BadRequestException('Consent expiry date must be in the future');
      }
    }

    // Check for duplicate active consent in same category for same member; auto-expire stale ones
    const existingConsents = await this.familyRepository.findConsentsByMember(dto.familyMemberId, true);
    for (const c of existingConsents) {
      if (c.category === dto.category && c.isActive) {
        if (c.expiresAt && new Date(c.expiresAt) <= now) {
          await this.familyRepository.updateConsentRecord(c.id, {
            isActive: false,
            revokedAt: now,
          });
          await this.familyRepository.createConsentHistory(c.id, 'REVOKED', userId, 'Automatically expired');
        } else {
          throw new BadRequestException(`Active consent for category ${dto.category} already exists for this member`);
        }
      }
    }

    const record = await this.familyRepository.createConsentRecord(profileId, dto.familyMemberId, {
      category: dto.category,
      expiresAt: parsedExpiresAt,
      notes: dto.notes,
    });

    await this.familyRepository.createConsentHistory(record.id, 'GRANTED', userId);
    return this.mapConsent(record);
  }

  async updateConsent(userId: string, consentId: string, dto: UpdateConsentDto): Promise<ConsentRecordResponseDto> {
    const profileId = await this.resolveProfile(userId);
    const record = await this.familyRepository.findConsentRecordById(consentId);

    if (!record) throw new NotFoundException('Consent record not found');
    if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!record.isActive) throw new BadRequestException('Cannot update a revoked consent');

    const now = new Date();
    let parsedExpiresAt: Date | undefined;
    if (dto.expiresAt) {
      parsedExpiresAt = new Date(dto.expiresAt);
      if (Number.isNaN(parsedExpiresAt.getTime()) || parsedExpiresAt <= now) {
        throw new BadRequestException('Consent expiry date must be in the future');
      }
    }

    const updated = await this.familyRepository.updateConsentRecord(consentId, {
      expiresAt: parsedExpiresAt,
      notes: dto.notes,
    });

    await this.familyRepository.createConsentHistory(consentId, 'UPDATED', userId);
    return this.mapConsent(updated);
  }

  async revokeConsent(userId: string, consentId: string): Promise<{ message: string }> {
    const profileId = await this.resolveProfile(userId);
    const record = await this.familyRepository.findConsentRecordById(consentId);

    if (!record) throw new NotFoundException('Consent record not found');
    if (record.patientProfileId !== profileId) throw new ForbiddenException('Access denied');
    if (!record.isActive) throw new BadRequestException('Consent is already revoked');

    await this.familyRepository.updateConsentRecord(consentId, {
      isActive: false,
      revokedAt: new Date(),
    });

    await this.familyRepository.createConsentHistory(consentId, 'REVOKED', userId, 'Consent withdrawn by patient');
    return { message: 'Consent revoked successfully' };
  }

  async getConsents(userId: string): Promise<ConsentRecordResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const consents = await this.familyRepository.findConsentsByProfile(profileId, true);
    const now = new Date();
    const active: any[] = [];
    for (const c of consents) {
      if (c.expiresAt && new Date(c.expiresAt) <= now) {
        await this.familyRepository.updateConsentRecord(c.id, {
          isActive: false,
          revokedAt: now,
        });
        await this.familyRepository.createConsentHistory(c.id, 'REVOKED', userId, 'Automatically expired');
      } else {
        active.push(c);
      }
    }
    return active.map((c) => this.mapConsent(c));
  }

  async getConsentHistory(userId: string): Promise<ConsentHistoryResponseDto[]> {
    const profileId = await this.resolveProfile(userId);
    const history = await this.familyRepository.findAllConsentHistoryByProfile(profileId);
    return history.map((h) => this.mapHistory(h));
  }

  // ─── Admin Overview ───────────────────────────────────────────────────────

  async getAdminPatientFamily(patientId: string): Promise<any> {
    let profileId = patientId;
    const byUser = await this.familyRepository.findProfileByUserId(patientId);
    if (byUser) {
      profileId = byUser.id;
    }

    const [members, invitations] = await Promise.all([
      this.familyRepository.findFamilyMembersByProfile(profileId),
      this.familyRepository.findInvitationsByProfile(profileId),
    ]);

    const activeMembers = (members || []).filter((m: any) => m.status === 'ACTIVE');
    const pendingInvites = (invitations || []).filter((i: any) => i.status === 'PENDING');
    const rejectedOrExpired = (invitations || []).filter((i: any) =>
      ['REJECTED', 'CANCELLED', 'EXPIRED'].includes(i.status)
    );

    return {
      total: (members || []).length + (invitations || []).length,
      active: activeMembers.length,
      pending: pendingInvites.length,
      rejectedOrExpired: rejectedOrExpired.length,
      members: (members || []).map((m: any) => this.mapMember(m)),
      invitations: (invitations || []).map((i: any) => this.mapInvitation(i)),
    };
  }

  // ─── Scoped Doctor Record Sharing ────────────────────────────────────────

  async shareWithDoctor(userId: string, memberId: string, body: any): Promise<any> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);
    if (!member) throw new NotFoundException('Family member not found');
    if (member.patientProfileId !== profileId) {
      throw new ForbiddenException('You are not authorized to share records for this family member');
    }
    if (member.status === 'ARCHIVED' || member.archivedAt) {
      throw new NotFoundException('Archived family member cannot be shared');
    }

    const doctorProfileId = body?.doctorProfileId || body?.doctorId;
    if (!doctorProfileId) {
      throw new BadRequestException('doctorProfileId is required');
    }

    const repo = this.familyRepository as any;
    if (typeof repo.findDoctorProfileById !== 'function' || typeof repo.createMemberDoctorGrant !== 'function') {
      throw new BadRequestException('Doctor share repository method unavailable');
    }

    const doctor = await repo.findDoctorProfileById(doctorProfileId);
    if (!doctor) throw new NotFoundException('Doctor not found');
    if (doctor.verificationStatus !== 'VERIFIED') {
      throw new BadRequestException('Records can only be shared with a verified doctor');
    }

    const categories: string[] = Array.isArray(body?.categories) && body.categories.length > 0
      ? body.categories
      : ['MEDICAL_RECORDS'];

    const expiresAt = body?.expiresAt
      ? new Date(body.expiresAt)
      : new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);

    const grant = await repo.createMemberDoctorGrant({
      patientProfileId: profileId,
      familyMemberId: memberId,
      grantedByUserId: userId,
      doctorProfileId,
      categories,
      expiresAt,
    });

    return {
      ...grant,
      familyMemberId: memberId,
      familyMemberName: member.fullName,
      doctorName: doctor.fullName,
      categories,
    };
  }

  async getMemberGrants(userId: string, memberId: string): Promise<any[]> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);
    if (!member) throw new NotFoundException('Family member not found');
    if (member.patientProfileId !== profileId) {
      throw new ForbiddenException('You are not authorized to view grants for this family member');
    }
    if (member.status === 'ARCHIVED' || member.archivedAt) {
      throw new NotFoundException('Family member not found or archived');
    }

    const repo = this.familyRepository as any;
    if (typeof repo.findMemberDoctorGrants !== 'function') return [];
    return repo.findMemberDoctorGrants(profileId, memberId);
  }

  async revokeMemberGrant(userId: string, memberId: string, grantId: string): Promise<any> {
    const profileId = await this.resolveProfile(userId);
    const member = await this.familyRepository.findFamilyMemberById(memberId);
    if (!member) throw new NotFoundException('Family member not found');
    if (member.patientProfileId !== profileId) {
      throw new ForbiddenException('You are not authorized to revoke grants for this family member');
    }

    const repo = this.familyRepository as any;
    if (typeof repo.revokeMemberDoctorGrant !== 'function') {
      throw new BadRequestException('Doctor share repository method unavailable');
    }

    const updated = await repo.revokeMemberDoctorGrant(profileId, memberId, grantId);
    if (!updated) {
      throw new NotFoundException('Share grant not found');
    }

    return { success: true, grant: updated };
  }
}
