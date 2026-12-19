import { Injectable } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { IPatientRepository } from '../../domain/repositories/patient.repository.interface';
import { PatientProfileEntity, EmergencyContactEntity, FamilyConsentEntity, FamilyMemberEntity } from '../../domain/entities/patient.entity';

@Injectable()
export class PatientRepository implements IPatientRepository {
  constructor(private readonly db: DatabaseService) {}

  async findProfileByUserId(userId: string): Promise<PatientProfileEntity | null> {
    const profile = await this.db.patientProfile.findUnique({
      where: { userId },
      include: { user: true },
    });
    if (profile) return profile as unknown as PatientProfileEntity;
    return (await this.db.patientProfile.findUnique({
      where: { id: userId },
      include: { user: true },
    })) as unknown as PatientProfileEntity | null;
  }

  async findProfileById(profileId: string): Promise<PatientProfileEntity | null> {
    return (await this.db.patientProfile.findUnique({
      where: { id: profileId },
      include: { user: true },
    })) as unknown as PatientProfileEntity | null;
  }

  async createProfile(userId: string, data: Partial<PatientProfileEntity>): Promise<PatientProfileEntity> {
    return (await this.db.patientProfile.create({
      data: {
        userId,
        patientNumber: data.patientNumber || null,
        firstName: data.firstName || null,
        lastName: data.lastName || null,
        dateOfBirth: data.dateOfBirth ? new Date(data.dateOfBirth) : null,
        gender: data.gender || null,
        bloodGroup: data.bloodGroup || null,
        address: data.address || null,
        onboardingStep: data.onboardingStep || 1,
        status: data.status || 'DRAFT',
      },
    })) as PatientProfileEntity;
  }

  async updateProfile(profileId: string, data: Partial<PatientProfileEntity>): Promise<PatientProfileEntity> {
    const updateData: any = { ...data };
    if (data.dateOfBirth) {
      updateData.dateOfBirth = new Date(data.dateOfBirth);
    }
    return (await this.db.patientProfile.update({
      where: { id: profileId },
      data: updateData,
    })) as PatientProfileEntity;
  }

  async createEmergencyContact(profileId: string, data: Partial<EmergencyContactEntity>): Promise<EmergencyContactEntity> {
    return await this.db.$transaction(async (tx) => {
      const existingCount = await tx.emergencyContact.count({
        where: { patientProfileId: profileId },
      });
      const shouldBePrimary = (data as any).isPrimary === true || existingCount === 0;
      if (shouldBePrimary) {
        await tx.emergencyContact.updateMany({
          where: { patientProfileId: profileId, isPrimary: true },
          data: { isPrimary: false },
        });
      }
      return (await tx.emergencyContact.create({
        data: {
          patientProfileId: profileId,
          name: data.name!,
          relationship: data.relationship!,
          phone: data.phone!,
          isPrimary: shouldBePrimary,
        },
      })) as EmergencyContactEntity;
    });
  }

  async updateEmergencyContact(profileId: string, data: Partial<EmergencyContactEntity>): Promise<EmergencyContactEntity> {
    const existing = await this.findEmergencyContactByProfileId(profileId);
    if (!existing) {
      return this.createEmergencyContact(profileId, data);
    }
    return (await this.db.emergencyContact.update({
      where: { id: existing.id },
      data: {
        ...(data.name !== undefined ? { name: data.name } : {}),
        ...(data.relationship !== undefined ? { relationship: data.relationship } : {}),
        ...(data.phone !== undefined ? { phone: data.phone } : {}),
      },
    })) as EmergencyContactEntity;
  }

  async findEmergencyContactByProfileId(profileId: string): Promise<EmergencyContactEntity | null> {
    return (await this.db.emergencyContact.findFirst({
      where: { patientProfileId: profileId },
      orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }],
    })) as EmergencyContactEntity | null;
  }

  async listEmergencyContacts(profileId: string): Promise<any[]> {
    return await this.db.emergencyContact.findMany({
      where: { patientProfileId: profileId },
      orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }],
    });
  }

  async findEmergencyContactById(id: string, profileId: string): Promise<any | null> {
    return await this.db.emergencyContact.findFirst({
      where: { id, patientProfileId: profileId },
    });
  }

  async updateEmergencyContactById(
    id: string,
    profileId: string,
    data: { name?: string; relationship?: string; phone?: string; isPrimary?: boolean },
  ): Promise<any> {
    return await this.db.$transaction(async (tx) => {
      if (data.isPrimary === true) {
        await tx.emergencyContact.updateMany({
          where: { patientProfileId: profileId, isPrimary: true, NOT: { id } },
          data: { isPrimary: false },
        });
      }
      return await tx.emergencyContact.update({
        where: { id },
        data: {
          ...(data.name !== undefined ? { name: data.name } : {}),
          ...(data.relationship !== undefined ? { relationship: data.relationship } : {}),
          ...(data.phone !== undefined ? { phone: data.phone } : {}),
          ...(data.isPrimary !== undefined ? { isPrimary: data.isPrimary } : {}),
        },
      });
    });
  }

  async deleteEmergencyContactById(id: string, profileId: string): Promise<void> {
    await this.db.$transaction(async (tx) => {
      const target = await tx.emergencyContact.findFirst({
        where: { id, patientProfileId: profileId },
      });
      if (!target) return;
      await tx.emergencyContact.delete({ where: { id } });
      if (target.isPrimary) {
        const nextPrimary = await tx.emergencyContact.findFirst({
          where: { patientProfileId: profileId },
          orderBy: { createdAt: 'asc' },
        });
        if (nextPrimary) {
          await tx.emergencyContact.update({
            where: { id: nextPrimary.id },
            data: { isPrimary: true },
          });
        }
      }
    });
  }

  async createInsurancePolicy(profileId: string, data: any): Promise<any> {
    return await this.db.insurancePolicy.create({
      data: {
        patientProfileId: profileId,
        providerName: data.providerName,
        policyNumber: data.policyNumber,
        coverageDetails: data.coverageDetails || null,
        expiryDate: data.expiryDate ? new Date(data.expiryDate) : null,
        secondaryProvider: data.secondaryProvider || null,
        secondaryPolicyNumber: data.secondaryPolicyNumber || null,
        secondaryCoverage: data.secondaryCoverage || null,
        verificationStatus: data.verificationStatus || 'PENDING',
      },
    });
  }

  async updateInsurancePolicy(profileId: string, data: any): Promise<any> {
    const updateData: any = { ...data };
    if (data.expiryDate) {
      updateData.expiryDate = new Date(data.expiryDate);
    }
    const existing = await this.findInsurancePolicyByProfileId(profileId);
    if (!existing) {
      return await this.createInsurancePolicy(profileId, data);
    }
    return await this.db.insurancePolicy.update({
      where: { id: existing.id },
      data: updateData,
    });
  }

  async findInsurancePolicyByProfileId(profileId: string): Promise<any | null> {
    return await this.db.insurancePolicy.findFirst({
      where: {
        patientProfileId: profileId,
        isDeleted: false,
        status: { not: 'ARCHIVED' },
      },
      orderBy: [
        { isPrimary: { sort: 'desc', nulls: 'last' } },
        { createdAt: 'desc' },
      ],
    });
  }

  async createHealthCard(profileId: string, data: any): Promise<any> {
    return await this.db.healthCard.create({
      data: {
        patientProfileId: profileId,
        cardNumber: data.cardNumber,
        status: data.status || 'ACTIVE',
        issuedAt: data.issuedAt ? new Date(data.issuedAt) : new Date(),
        expiresAt: new Date(data.expiresAt),
      },
    });
  }

  async findHealthCardByProfileId(profileId: string): Promise<any | null> {
    return await this.db.healthCard.findUnique({
      where: { patientProfileId: profileId },
    });
  }

  async createFamilyConsent(profileId: string, inviteePhone: string, relationship: string): Promise<FamilyConsentEntity> {
    const { randomUUID } = await import('crypto');
    return (await this.db.familyConsent.create({
      data: {
        patientProfileId: profileId,
        inviteePhone,
        relationship,
        invitationToken: randomUUID(),
        status: 'PENDING',
      },
    })) as FamilyConsentEntity;
  }

  async findConsentById(consentId: string): Promise<FamilyConsentEntity | null> {
    return (await this.db.familyConsent.findUnique({
      where: { id: consentId },
    })) as FamilyConsentEntity | null;
  }

  async updateConsentStatus(consentId: string, status: 'ACCEPTED' | 'REJECTED'): Promise<FamilyConsentEntity> {
    return (await this.db.familyConsent.update({
      where: { id: consentId },
      data: { status },
    })) as FamilyConsentEntity;
  }

  async createFamilyMember(profileId: string, fullName: string, relationship: string, phone: string): Promise<FamilyMemberEntity> {
    return (await this.db.familyMember.create({
      data: {
        patientProfileId: profileId,
        fullName,
        relationship,
        phone,
      },
    })) as FamilyMemberEntity;
  }

  async createProfileAuditLog(
    profileId: string,
    action: string,
    fieldChanged?: string,
    previousValue?: string,
    newValue?: string,
    performedByUserId?: string,
  ): Promise<void> {
    await this.db.profileAuditLog.create({
      data: {
        patientProfileId: profileId,
        action,
        fieldChanged: fieldChanged || null,
        previousValue: previousValue || null,
        newValue: newValue || null,
        performedByUserId: performedByUserId || null,
      },
    });
  }

  async findProfileAuditLogs(profileId: string): Promise<any[]> {
    return await this.db.profileAuditLog.findMany({
      where: { patientProfileId: profileId },
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
  }

  async getDashboardAggregates(
    profileId: string,
    userId: string,
    familyMemberId: string | null = null,
  ): Promise<any> {
    const [
      healthCard,
      insurancePolicy,
      emergencyContact,
      records,
      upcomingAppointments,
      unreadNotificationsCount,
    ] = await Promise.all([
      this.db.healthCard.findUnique({
        where: { patientProfileId: profileId },
      }),
      familyMemberId
        ? Promise.resolve(null)
        : this.db.insurancePolicy.findFirst({
            where: {
              patientProfileId: profileId,
              isDeleted: false,
              status: { not: 'ARCHIVED' },
            },
            orderBy: [
              { isPrimary: { sort: 'desc', nulls: 'last' } },
              { createdAt: 'desc' },
            ],
          }),
      this.db.emergencyContact.findFirst({
        where: { patientProfileId: profileId },
        orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }],
      }),
      this.db.medicalRecord.findMany({
        where: {
          patientProfileId: profileId,
          isDeleted: false,
          familyMemberId,
          petId: null,
        },
        include: { encounters: true },
      }),
      this.db.appointment.findMany({
        where: {
          patientProfileId: profileId,
          familyMemberId,
          appointmentDate: { gte: new Date() },
          status: { notIn: ['CANCELLED', 'NO_SHOW'] },
        },
        orderBy: { appointmentDate: 'asc' },
        take: 3,
        include: {
          doctorProfile: {
            select: {
              id: true,
              fullName: true,
              primarySpecialization: true,
              profilePhotoUrl: true,
            },
          },
          facility: {
            select: {
              id: true,
              name: true,
              city: true,
            },
          },
        },
      }),
      this.db.notification.count({
        where: {
          recipientUserId: userId,
          readAt: null,
          isDeleted: false,
        },
      }),
    ]);

    let qrCode: any = null;
    if (healthCard) {
      qrCode = await this.db.qrCode.findFirst({
        where: { entityId: healthCard.id, status: 'ACTIVE' },
        orderBy: { createdAt: 'desc' },
      });
    }

    let medicalCount = 0;
    let dentalCount = 0;
    let visionCount = 0;

    for (const r of records) {
      const encTypes = (r.encounters || []).map((e: any) => (e.encounterType || '').toUpperCase()).join(' ');
      const text = `${r.title || ''} ${r.chiefComplaint || ''} ${r.clinicalNotes || ''} ${encTypes}`.toUpperCase();
      if (encTypes.includes('DENTAL') || text.includes('DENTAL') || text.includes('TOOTH') || text.includes('TEETH')) {
        dentalCount++;
      } else if (
        encTypes.includes('VISION') ||
        encTypes.includes('OPTOMETRY') ||
        encTypes.includes('OPHTHALMOLOGY') ||
        text.includes('VISION') ||
        text.includes('EYE') ||
        text.includes('RETINA')
      ) {
        visionCount++;
      } else {
        medicalCount++;
      }
    }

    return {
      healthCard: healthCard
        ? {
            id: healthCard.id,
            cardNumber: healthCard.cardNumber,
            status: healthCard.status,
            issuedAt: healthCard.issuedAt,
            expiresAt: healthCard.expiresAt,
            qrPayload: qrCode ? qrCode.token : undefined,
          }
        : null,
      insurancePolicy: insurancePolicy
        ? {
            id: insurancePolicy.id,
            providerName: insurancePolicy.providerName,
            policyNumber: insurancePolicy.policyNumber,
            verificationStatus: insurancePolicy.verificationStatus,
            expiryDate: insurancePolicy.expiryDate,
          }
        : null,
      emergencyContact,
      recordCounts: {
        total: records.length,
        medical: medicalCount,
        dental: dentalCount,
        vision: visionCount,
      },
      upcomingAppointments: upcomingAppointments.map((apt: any) => ({
        id: apt.id,
        appointmentNumber: apt.appointmentNumber,
        appointmentDate: apt.appointmentDate,
        startTime: apt.startTime,
        endTime: apt.endTime,
        status: apt.status,
        type: apt.type,
        reason: apt.reason,
        doctor: apt.doctorProfile
          ? {
              id: apt.doctorProfile.id,
              name: apt.doctorProfile.fullName,
              specialty: apt.doctorProfile.primarySpecialization,
              photoUrl: apt.doctorProfile.profilePhotoUrl,
            }
          : null,
        facility: apt.facility
          ? {
              id: apt.facility.id,
              name: apt.facility.name,
              city: apt.facility.city,
            }
          : null,
      })),
      unreadNotificationsCount,
    };
  }

  async deletePatientAccount(userId: string): Promise<{ success: boolean; message: string }> {
    const profile = await this.findProfileByUserId(userId);
    const profileId = profile?.id;

    await this.db.$transaction(async (tx) => {
      // 1. Invalidate all user sessions
      await tx.userSession.deleteMany({
        where: { userId },
      });

      // 2. Invalidate refresh tokens
      await tx.refreshToken.deleteMany({
        where: { userId },
      });

      // 3. Withdraw active consents
      if (profileId) {
        await tx.securityConsentRecord.updateMany({
          where: { patientId: profileId, isDeleted: false },
          data: {
            status: 'WITHDRAWN',
            withdrawnAt: new Date(),
          },
        });

        // 4. Soft-delete / mark inactive profile
        await tx.patientProfile.update({
          where: { id: profileId },
          data: {
            status: 'INACTIVE',
          },
        });
      }

      // 5. Block the user
      await tx.user.update({
        where: { id: userId },
        data: {
          status: 'BLOCKED',
        },
      });

      // 6. Record audit log
      await tx.auditLog.create({
        data: {
          userId,
          action: 'ACCOUNT_SELF_DELETION',
          details: 'Patient requested account deletion and data deactivation',
        },
      });
    });

    return {
      success: true,
      message: 'Account successfully deactivated and sessions revoked',
    };
  }
}

