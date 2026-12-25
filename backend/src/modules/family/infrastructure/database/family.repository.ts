import { Injectable } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { IFamilyRepository } from '../../domain/repositories/family.repository.interface';
import { FamilyMemberEntity, FamilyConsentEntity, ConsentRecordEntity, ConsentHistoryEntity } from '../../domain/entities/family.entity';

@Injectable()
export class FamilyRepository implements IFamilyRepository {
  constructor(private readonly db: DatabaseService) {}

  // ─── Profile Lookup ───────────────────────────────────────────────────────
  async findProfileByUserId(userId: string): Promise<{ id: string } | null> {
    return this.db.patientProfile.findUnique({ where: { userId }, select: { id: true } });
  }

  // ─── Invitations ──────────────────────────────────────────────────────────
  async createInvitation(patientProfileId: string, data: Partial<FamilyConsentEntity>): Promise<FamilyConsentEntity> {
    return (await this.db.familyConsent.create({
      data: {
        patientProfileId,
        inviteePhone: data.inviteePhone!,
        inviteeName: data.inviteeName || null,
        relationship: data.relationship!,
        relationshipType: data.relationshipType as any || 'OTHER',
        invitationToken: data.invitationToken!,
        expiresAt: data.expiresAt || null,
        permissions: (data as any).permissions ?? undefined,
        temporaryDurationDays: (data as any).temporaryDurationDays ?? null,
        status: 'PENDING',
        resendCount: 0,
      },
    })) as FamilyConsentEntity;
  }

  async findInvitationById(id: string): Promise<FamilyConsentEntity | null> {
    return (await this.db.familyConsent.findUnique({ where: { id } })) as FamilyConsentEntity | null;
  }

  async findInvitationByToken(token: string): Promise<FamilyConsentEntity | null> {
    return (await this.db.familyConsent.findUnique({ where: { invitationToken: token } })) as FamilyConsentEntity | null;
  }

  async findInvitationsByProfile(patientProfileId: string): Promise<FamilyConsentEntity[]> {
    return (await this.db.familyConsent.findMany({
      where: { patientProfileId },
      orderBy: { createdAt: 'desc' },
    })) as FamilyConsentEntity[];
  }

  async updateInvitation(id: string, data: Partial<FamilyConsentEntity>): Promise<FamilyConsentEntity> {
    return (await this.db.familyConsent.update({
      where: { id },
      data: {
        status: data.status as any,
        resendCount: data.resendCount,
        acceptedAt: data.acceptedAt || undefined,
        rejectedAt: data.rejectedAt || undefined,
        cancelledAt: data.cancelledAt || undefined,
        inviteeName: data.inviteeName || undefined,
      },
    })) as FamilyConsentEntity;
  }

  async deleteInvitation(id: string): Promise<void> {
    await this.db.familyConsent.delete({ where: { id } });
  }

  // ─── Family Members ───────────────────────────────────────────────────────
  async createFamilyMember(patientProfileId: string, data: Partial<FamilyMemberEntity>): Promise<FamilyMemberEntity> {
    return (await this.db.familyMember.create({
      data: {
        patientProfileId,
        fullName: data.fullName!,
        dateOfBirth: data.dateOfBirth ?? null,
        relationship: data.relationship!,
        relationshipType: data.relationshipType as any || 'OTHER',
        phone: data.phone!,
        isPrimary: data.isPrimary ?? false,
        isGuardian: data.isGuardian ?? false,
        isDependent: data.isDependent ?? false,
        isCaregiver: data.isCaregiver ?? false,
        notes: data.notes || null,
      },
    })) as FamilyMemberEntity;
  }

  async findFamilyMemberById(id: string): Promise<FamilyMemberEntity | null> {
    return (await this.db.familyMember.findUnique({ where: { id } })) as FamilyMemberEntity | null;
  }

  async findFamilyMembersByProfile(patientProfileId: string): Promise<FamilyMemberEntity[]> {
    return (await this.db.familyMember.findMany({
      where: { patientProfileId, status: { not: 'ARCHIVED' } },
      orderBy: { createdAt: 'asc' },
    })) as FamilyMemberEntity[];
  }

  async findGuardiansByProfile(patientProfileId: string): Promise<FamilyMemberEntity[]> {
    return (await this.db.familyMember.findMany({
      where: { patientProfileId, isGuardian: true, status: 'ACTIVE' },
    })) as FamilyMemberEntity[];
  }

  async findDependentsByProfile(patientProfileId: string): Promise<FamilyMemberEntity[]> {
    return (await this.db.familyMember.findMany({
      where: { patientProfileId, isDependent: true, status: 'ACTIVE' },
    })) as FamilyMemberEntity[];
  }

  async updateFamilyMember(id: string, data: Partial<FamilyMemberEntity>): Promise<FamilyMemberEntity> {
    return (await this.db.familyMember.update({
      where: { id },
      data: {
        fullName: data.fullName || undefined,
        ...(data.dateOfBirth !== undefined ? { dateOfBirth: data.dateOfBirth } : {}),
        relationship: data.relationship || undefined,
        relationshipType: data.relationshipType as any || undefined,
        phone: data.phone || undefined,
        status: data.status as any || undefined,
        isPrimary: data.isPrimary ?? undefined,
        isGuardian: data.isGuardian ?? undefined,
        isDependent: data.isDependent ?? undefined,
        isCaregiver: data.isCaregiver ?? undefined,
        verificationStatus: data.verificationStatus || undefined,
        notes: data.notes || undefined,
        archivedAt: data.archivedAt || undefined,
      },
    })) as FamilyMemberEntity;
  }

  async deleteFamilyMember(id: string): Promise<void> {
    await this.db.familyMember.update({ where: { id }, data: { status: 'ARCHIVED', archivedAt: new Date() } });
  }

  // ─── Consent Records ─────────────────────────────────────────────────────
  async createConsentRecord(patientProfileId: string, familyMemberId: string, data: Partial<ConsentRecordEntity>): Promise<ConsentRecordEntity> {
    return (await this.db.consentRecord.create({
      data: {
        patientProfileId,
        familyMemberId,
        category: data.category as any,
        expiresAt: data.expiresAt || null,
        notes: data.notes || null,
      },
    })) as ConsentRecordEntity;
  }

  async findConsentRecordById(id: string): Promise<ConsentRecordEntity | null> {
    return (await this.db.consentRecord.findUnique({ where: { id } })) as ConsentRecordEntity | null;
  }

  async findConsentsByProfile(patientProfileId: string, activeOnly = false): Promise<ConsentRecordEntity[]> {
    return (await this.db.consentRecord.findMany({
      where: { patientProfileId, ...(activeOnly ? { isActive: true } : {}) },
      orderBy: { createdAt: 'desc' },
    })) as ConsentRecordEntity[];
  }

  async findConsentsByMember(familyMemberId: string, activeOnly = false): Promise<ConsentRecordEntity[]> {
    return (await this.db.consentRecord.findMany({
      where: { familyMemberId, ...(activeOnly ? { isActive: true } : {}) },
      orderBy: { createdAt: 'desc' },
    })) as ConsentRecordEntity[];
  }

  async updateConsentRecord(id: string, data: Partial<ConsentRecordEntity>): Promise<ConsentRecordEntity> {
    return (await this.db.consentRecord.update({
      where: { id },
      data: {
        isActive: data.isActive ?? undefined,
        revokedAt: data.revokedAt || undefined,
        expiresAt: data.expiresAt || undefined,
        notes: data.notes || undefined,
      },
    })) as ConsentRecordEntity;
  }

  // ─── Consent History ──────────────────────────────────────────────────────
  async createConsentHistory(consentRecordId: string, action: string, performedBy?: string, reason?: string): Promise<ConsentHistoryEntity> {
    return (await this.db.consentHistory.create({
      data: { consentRecordId, action, performedBy: performedBy || null, reason: reason || null },
    })) as ConsentHistoryEntity;
  }

  async findConsentHistory(consentRecordId: string): Promise<ConsentHistoryEntity[]> {
    return (await this.db.consentHistory.findMany({
      where: { consentRecordId },
      orderBy: { createdAt: 'desc' },
    })) as ConsentHistoryEntity[];
  }

  async findAllConsentHistoryByProfile(patientProfileId: string): Promise<ConsentHistoryEntity[]> {
    return (await this.db.consentHistory.findMany({
      where: { consentRecord: { patientProfileId } },
      orderBy: { createdAt: 'desc' },
      take: 100,
    })) as ConsentHistoryEntity[];
  }

  // ─── Scoped Doctor Sharing (F3) ───────────────────────────────────────────

  async findDoctorProfileById(doctorProfileId: string): Promise<{ id: string; fullName: string; verificationStatus: string } | null> {
    return this.db.doctorProfile.findUnique({
      where: { id: doctorProfileId },
      select: { id: true, fullName: true, verificationStatus: true },
    });
  }

  async createMemberDoctorGrant(params: {
    patientProfileId: string;
    familyMemberId: string;
    grantedByUserId: string;
    doctorProfileId: string;
    categories: string[];
    expiresAt: Date;
  }): Promise<any> {
    const scope = params.categories.join(',');
    const grant = await this.db.securityConsentRecord.create({
      data: {
        patientId: params.patientProfileId,
        consentType: 'DATA_SHARING',
        status: 'GRANTED',
        purpose: `FAMILY_MEMBER_SHARE:${params.familyMemberId}`,
        grantedAt: new Date(),
        expiresAt: params.expiresAt,
        capturedBy: params.grantedByUserId,
        authorizedDoctorId: params.doctorProfileId,
        accessScope: scope,
        evidenceReference: params.familyMemberId,
      },
    });

    // Ensure active ConsentRecord for DOCTOR_ACCESS on this family member
    const existingConsent = await this.db.consentRecord.findFirst({
      where: {
        patientProfileId: params.patientProfileId,
        familyMemberId: params.familyMemberId,
        category: 'DOCTOR_ACCESS',
        isActive: true,
        revokedAt: null,
      },
    });
    if (!existingConsent) {
      await this.db.consentRecord.create({
        data: {
          patientProfileId: params.patientProfileId,
          familyMemberId: params.familyMemberId,
          category: 'DOCTOR_ACCESS',
          isActive: true,
          expiresAt: params.expiresAt,
          notes: `Scoped doctor access (${params.doctorProfileId})`,
        },
      });
    }

    // Create RecordShareGrant entries for existing family member medical records (valid schema fields)
    const memberRecords = await this.db.medicalRecord.findMany({
      where: {
        patientProfileId: params.patientProfileId,
        familyMemberId: params.familyMemberId,
        isDeleted: false,
      },
      select: { id: true },
      take: 50,
    });
    for (const rec of memberRecords) {
      await this.db.recordShareGrant.create({
        data: {
          medicalRecordId: rec.id,
          grantedByDoctorId: params.doctorProfileId,
          recipientType: 'DOCTOR',
          recipientTarget: params.doctorProfileId,
          purpose: `FAMILY_MEMBER_SHARE:${params.familyMemberId}`,
          shareToken: `${grant.id}-${rec.id.slice(0, 8)}-${Math.random().toString(36).slice(2, 8)}`,
          expiresAt: params.expiresAt,
        },
      });
    }

    return {
      id: grant.id,
      patientProfileId: params.patientProfileId,
      familyMemberId: params.familyMemberId,
      recipientType: 'DOCTOR',
      recipientTarget: params.doctorProfileId,
      doctorProfileId: params.doctorProfileId,
      scope,
      categories: params.categories,
      status: grant.status,
      expiresAt: grant.expiresAt,
      createdAt: grant.createdAt,
    };
  }

  async findMemberDoctorGrants(patientProfileId: string, familyMemberId: string): Promise<any[]> {
    const grants = await this.db.securityConsentRecord.findMany({
      where: {
        patientId: patientProfileId,
        isDeleted: false,
        evidenceReference: familyMemberId,
        authorizedDoctorId: { not: null },
      },
      orderBy: { createdAt: 'desc' },
    });
    return grants.map((g: any) => ({
      id: g.id,
      patientProfileId: g.patientId,
      familyMemberId,
      recipientType: 'DOCTOR',
      recipientTarget: g.authorizedDoctorId,
      doctorProfileId: g.authorizedDoctorId,
      scope: g.accessScope,
      categories: g.accessScope ? String(g.accessScope).split(',').filter(Boolean) : [],
      status: g.status,
      expiresAt: g.expiresAt,
      withdrawnAt: g.withdrawnAt,
      createdAt: g.createdAt,
    }));
  }

  async revokeMemberDoctorGrant(patientProfileId: string, familyMemberId: string, grantId: string): Promise<any | null> {
    const existing = await this.db.securityConsentRecord.findFirst({
      where: {
        id: grantId,
        patientId: patientProfileId,
        evidenceReference: familyMemberId,
        isDeleted: false,
      },
    });
    if (!existing) return null;

    const now = new Date();
    const updated = await this.db.securityConsentRecord.update({
      where: { id: grantId },
      data: {
        status: 'WITHDRAWN',
        withdrawnAt: now,
      },
    });

    if (existing.authorizedDoctorId) {
      await this.db.recordShareGrant.updateMany({
        where: {
          recipientType: 'DOCTOR',
          recipientTarget: existing.authorizedDoctorId,
          isRevoked: false,
          medicalRecord: {
            patientProfileId,
            familyMemberId,
          },
        },
        data: {
          isRevoked: true,
          revokedAt: now,
        },
      });
    }

    // If no other active doctor share grants remain for this family member,
    // deactivate DOCTOR_ACCESS ConsentRecord so revocation takes effect immediately.
    const remainingGrants = await this.db.securityConsentRecord.count({
      where: {
        patientId: patientProfileId,
        evidenceReference: familyMemberId,
        purpose: `FAMILY_MEMBER_SHARE:${familyMemberId}`,
        status: 'GRANTED',
        isDeleted: false,
        withdrawnAt: null,
        OR: [{ expiresAt: null }, { expiresAt: { gt: now } }],
      },
    });
    if (remainingGrants === 0 && this.db.consentRecord?.updateMany) {
      await this.db.consentRecord.updateMany({
        where: {
          patientProfileId,
          familyMemberId,
          category: 'DOCTOR_ACCESS' as any,
          isActive: true,
        },
        data: {
          isActive: false,
          revokedAt: now,
        },
      });
    }

    return {
      id: updated.id,
      patientProfileId,
      familyMemberId,
      doctorProfileId: updated.authorizedDoctorId,
      status: 'REVOKED',
      withdrawnAt: now,
    };
  }
}
