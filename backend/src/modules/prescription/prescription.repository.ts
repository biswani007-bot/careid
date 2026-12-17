import { Injectable } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';

const prescriptionInclude = {
  items: true,
  refills: { orderBy: { refillNumber: 'asc' as const } },
  reminderSchedule: true,
  familyMember: true,
  encounter: {
    select: {
      medicalRecord: {
        select: {
          patientProfileId: true,
          familyMemberId: true,
          isDeleted: true,
          chiefComplaint: true,
          clinicalNotes: true,
          treatmentPlan: true,
          followUpInstructions: true,
          diagnoses: {
            select: { description: true, type: true },
          },
        },
      },
    },
  },
  patientProfile: {
    select: {
      id: true,
      userId: true,
      firstName: true,
      lastName: true,
      user: {
        select: { id: true, email: true, phone: true },
      },
    },
  },
  doctorProfile: {
    include: {
      user: true,
      facilities: {
        where: { isActive: true },
        take: 1,
        include: { facility: { select: { name: true } } },
      },
    },
  },
};

@Injectable()
export class PrescriptionRepository {
  constructor(private readonly db: DatabaseService) {}

  async create(data: {
    patientProfileId: string;
    familyMemberId?: string | null;
    appointmentId?: string | null;
    encounterId?: string | null;
    idempotencyKey?: string | null;
    doctorId: string;
    title?: string;
    diagnosis?: string;
    diagnosisCode?: string;
    facilityName?: string;
    notes?: string;
    status?: string;
    sourceType?: string;
    isVerified?: boolean;
    items: Array<{
      drugName: string;
      dosage: string;
      form: string;
      route?: string;
      frequency: string;
      durationDays: number;
      instructions?: string;
    }>;
  }) {
    return this.db.prescription.create({
      data: {
        patientProfileId: data.patientProfileId,
        familyMemberId: data.familyMemberId || null,
        appointmentId: data.appointmentId || null,
        encounterId: data.encounterId || null,
        idempotencyKey: data.idempotencyKey ?? null,
        doctorId: data.doctorId,
        title: data.title || null,
        diagnosis: data.diagnosis || null,
        diagnosisCode: data.diagnosisCode || null,
        facilityName: data.facilityName || null,
        sourceType: data.sourceType || 'Prescribed by Doctor',
        isVerified: data.isVerified !== undefined ? data.isVerified : true,
        notes: data.notes || null,
        status: data.status || 'ACTIVE',
        items: {
          create: data.items.map((item) => ({
            drugName: item.drugName,
            dosage: item.dosage,
            form: item.form || 'Tablet',
            route: item.route || 'ORAL',
            frequency: item.frequency,
            durationDays: item.durationDays,
            instructions: item.instructions || null,
          })),
        },
      },
      include: prescriptionInclude,
    });
  }

  async findById(id: string) {
    return this.db.prescription.findUnique({
      where: { id },
      include: prescriptionInclude,
    });
  }

  async findByDoctorAndIdempotencyKey(doctorId: string, idempotencyKey: string) {
    return this.db.prescription.findUnique({
      where: { doctorId_idempotencyKey: { doctorId, idempotencyKey } },
      include: prescriptionInclude,
    });
  }

  async findByPatient(patientProfileId: string, familyMemberId?: string | null) {
    return this.db.prescription.findMany({
      where: {
        patientProfileId,
        familyMemberId: familyMemberId || null,
      },
      orderBy: { prescribedAt: 'desc' },
      include: prescriptionInclude,
    });
  }

  async findLegacyMedicalReportPrescriptions(patientProfileId: string) {
    return this.db.medicalReport.findMany({
      where: {
        patientProfileId,
        category: 'PRESCRIPTION',
        isDeleted: false,
        familyMemberId: null,
      },
      orderBy: [{ reportDate: 'desc' }, { createdAt: 'desc' }],
      include: {
        attachments: true,
        patientProfile: {
          select: {
            id: true,
            userId: true,
            firstName: true,
            lastName: true,
          },
        },
      },
    });
  }

  async findLegacyMedicalReportById(id: string) {
    return this.db.medicalReport.findFirst({
      where: {
        id,
        category: 'PRESCRIPTION',
        isDeleted: false,
      },
      include: {
        attachments: true,
        patientProfile: {
          select: {
            id: true,
            userId: true,
            firstName: true,
            lastName: true,
          },
        },
      },
    });
  }

  async updateLegacyMedicalReportNotes(id: string, notes: string) {
    return this.db.medicalReport.update({
      where: { id },
      data: { notes },
      include: {
        attachments: true,
        patientProfile: {
          select: {
            id: true,
            userId: true,
            firstName: true,
            lastName: true,
          },
        },
      },
    });
  }

  async discontinue(id: string, reason: string) {
    return this.db.prescription.update({
      where: { id },
      data: {
        status: 'DISCONTINUED',
        discontinueReason: reason,
      },
      include: prescriptionInclude,
    });
  }

  async addRefill(prescriptionId: string, notes?: string) {
    const existingRefills = await this.db.prescriptionRefill.count({
      where: { prescriptionId },
    });
    const refillNumber = existingRefills + 1;

    await this.db.prescriptionRefill.create({
      data: {
        prescriptionId,
        refillNumber,
        notes: notes || null,
      },
    });

    return this.findById(prescriptionId);
  }

  async findAll(filters?: { status?: string; limit?: number; page?: number; familyMemberId?: string }) {
    const limit = filters?.limit && filters.limit > 0 ? filters.limit : 50;
    const page = filters?.page && filters.page > 0 ? filters.page : 1;
    const skip = (page - 1) * limit;
    const where: any = {};
    if (filters?.status && filters.status !== 'ALL') {
      where.status = filters.status;
    }
    if (filters?.familyMemberId !== undefined) {
      const fm = String(filters.familyMemberId || '').trim();
      where.familyMemberId = !fm || fm.toUpperCase() === 'SELF' ? null : fm;
    }
    return this.db.prescription.findMany({
      where,
      skip,
      take: limit,
      orderBy: { prescribedAt: 'desc' },
      include: prescriptionInclude,
    });
  }

  async markCollected(id: string, notes: string) {
    return this.db.prescription.update({
      where: { id },
      data: {
        notes,
      },
      include: prescriptionInclude,
    });
  }

  async findDoctorProfileByUserId(userId: string) {
    return this.db.doctorProfile.findUnique({
      where: { userId },
    });
  }

  async findPatientProfile(idOrUserId: string) {
    return this.db.patientProfile.findFirst({
      where: {
        OR: [{ id: idOrUserId }, { userId: idOrUserId }],
      },
      include: {
        user: { select: { id: true, email: true, phone: true } },
      },
    });
  }

  private async getSubjectAllergies(patientProfileId: string, familyMemberId: string | null) {
    // FamilyMember has no structured allergy array. Never read the guardian profile for a dependent.
    const [profileResult, diagnosesResult] = await Promise.allSettled([
      familyMemberId === null
        ? this.db.patientProfile.findUnique({ where: { id: patientProfileId }, select: { knownAllergies: true } })
        : Promise.resolve(null),
      this.db.clinicalDiagnosis.findMany({
      where: {
        status: 'ACTIVE',
        medicalRecord: { patientProfileId, familyMemberId, isDeleted: false, status: 'FINAL' },
        OR: [
          { type: 'ALLERGY' },
          { description: { contains: 'allergy', mode: 'insensitive' } },
          { description: { contains: 'allergic', mode: 'insensitive' } },
        ],
      },
      select: { description: true },
      }),
    ]);
    const profile = profileResult.status === 'fulfilled' ? profileResult.value : null;
    const diagnoses = diagnosesResult.status === 'fulfilled' ? diagnosesResult.value : [];
    const unavailable = profileResult.status === 'rejected' || diagnosesResult.status === 'rejected' || (familyMemberId === null && !profile);
    const values = [...(profile?.knownAllergies ?? []), ...diagnoses.map(d => d.description)]
      .map(value => value.trim()).filter(value => value && !/^(unknown|not documented|not available|n\/a)$/i.test(value));
    const allergies = values.filter(value => !/^(none|nkda|nka|no known (drug )?allerg(?:y|ies))\.?$/i.test(value));
    const hasNegativeConfirmation = values.some(value => /^(none|nkda|nka|no known (drug )?allerg(?:y|ies))\.?$/i.test(value));
    return { allergies: [...new Set(allergies)], documented: values.length > 0, hasNegativeConfirmation, unavailable };
  }

  private async getSubjectCurrentMedications(patientProfileId: string, familyMemberId: string | null) {
    const rows = await this.db.prescription.findMany({
      where: { patientProfileId, familyMemberId, status: { in: ['ACTIVE', 'VERIFIED'] } },
      select: { appointmentId: true, encounterId: true, items: { select: { drugName: true } },
        encounter: { select: { medicalRecord: { select: { patientProfileId: true, familyMemberId: true, isDeleted: true } } } } },
    });
    const appointmentIds = [...new Set(rows.flatMap(r => r.appointmentId ? [r.appointmentId] : []))];
    const appointments = appointmentIds.length ? await this.db.appointment.findMany({
      where: { id: { in: appointmentIds }, patientProfileId, familyMemberId, petId: null, isDeleted: false,
        recipientType: familyMemberId ? 'FAMILY_MEMBER' : 'SELF' }, select: { id: true },
    }) : [];
    const validAppointments = new Set(appointments.map(a => a.id));
    const names: string[] = [];
    let ambiguous = false;
    for (const row of rows) {
      const record = row.encounter?.medicalRecord;
      const verifiedEncounter = Boolean(record && !record.isDeleted && record.patientProfileId === patientProfileId && record.familyMemberId === familyMemberId);
      const verifiedAppointment = Boolean(row.appointmentId && validAppointments.has(row.appointmentId));
      if ((row.encounterId && !verifiedEncounter) || (row.appointmentId && !verifiedAppointment) ||
          (!familyMemberId && !verifiedEncounter && !verifiedAppointment)) {
        ambiguous = true;
        continue;
      }
      if (!row.items.length || row.items.some(item => !item.drugName.trim())) ambiguous = true;
      names.push(...row.items.map(item => item.drugName.trim()).filter(Boolean));
    }
    return { names: [...new Set(names)], ambiguous, documented: names.length > 0, hasHistoricalRecords: rows.length > 0 };
  }

  async getSubjectScreeningData(patientProfileId: string, familyMemberId: string | null) {
    const [allergy, medication] = await Promise.allSettled([
      this.getSubjectAllergies(patientProfileId, familyMemberId),
      this.getSubjectCurrentMedications(patientProfileId, familyMemberId),
    ]);
    const missingData: string[] = [];
    if (allergy.status === 'rejected' || allergy.value.unavailable) missingData.push('ALLERGY_DATA_UNAVAILABLE');
    if (allergy.status === 'fulfilled' && !allergy.value.documented) missingData.push('ALLERGY_HISTORY_NOT_DOCUMENTED');
    if (medication.status === 'rejected') missingData.push('MEDICATION_DATA_UNAVAILABLE');
    else {
      // Absence of prior CareID prescriptions for a first-time patient is NO_HISTORICAL_RECORDS,
      // not an incomplete/blocking clinical error.
      if (medication.value.ambiguous) missingData.push('MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED');
    }
    return {
      allergies: allergy.status === 'fulfilled' ? allergy.value.allergies : [],
      currentMedicationNames: medication.status === 'fulfilled' ? medication.value.names : [],
      allergyDocumented: allergy.status === 'fulfilled' ? allergy.value.documented : false,
      allergyNegativeConfirmed: allergy.status === 'fulfilled' ? allergy.value.hasNegativeConfirmation : false,
      hasHistoricalMedications: medication.status === 'fulfilled' ? medication.value.hasHistoricalRecords : false,
      missingData,
    };
  }

  async persistConsultationAllergyAssessment(
    patientProfileId: string,
    familyMemberId: string | null,
    allergyStatus?: 'ASSESSED_NONE' | 'ASSESSED_PRESENT' | 'UNKNOWN',
    assessedAllergies: string[] = [],
  ): Promise<void> {
    if (!allergyStatus || allergyStatus === 'UNKNOWN') return; // Never fabricate NKDA for unknown history
    if (familyMemberId !== null) return; // Never mutate guardian profile for dependent

    const cleanAllergies = assessedAllergies.map((a) => a.trim()).filter(Boolean);
    const existing = await this.db.patientProfile.findUnique({
      where: { id: patientProfileId },
      select: { knownAllergies: true },
    });
    if (!existing) return;

    if (allergyStatus === 'ASSESSED_NONE') {
      if (!existing.knownAllergies || existing.knownAllergies.length === 0) {
        await this.db.patientProfile.update({
          where: { id: patientProfileId },
          data: { knownAllergies: ['No Known Allergies'] },
        });
      }
      return;
    }

    if (allergyStatus === 'ASSESSED_PRESENT' && cleanAllergies.length > 0) {
      const merged = [
        ...new Set([
          ...(existing.knownAllergies || []).filter(
            (v) => !/^(none|nkda|nka|no known (drug )?allerg(?:y|ies))\.?$/i.test(v.trim()),
          ),
          ...cleanAllergies,
        ]),
      ];
      await this.db.patientProfile.update({
        where: { id: patientProfileId },
        data: { knownAllergies: merged },
      });
    }
  }

  async findSyntheticRetirementCandidate(id: string) {
    return this.db.prescription.findUnique({
      where: { id },
      select: {
        id: true,
        status: true,
        isVerified: true,
        patientProfileId: true,
        familyMemberId: true,
        appointmentId: true,
        encounterId: true,
        title: true,
        diagnosis: true,
        discontinueReason: true,
        _count: { select: { refills: true } },
        patientProfile: {
          select: {
            firstName: true,
            lastName: true,
            user: { select: { phone: true } },
          },
        },
      },
    });
  }

  async retireSyntheticTestPrescription(
    id: string,
    actorUserId: string,
    reason: string,
    ipAddress?: string,
  ) {
    return this.db.$transaction(async (tx) => {
      const existing = await tx.prescription.findUnique({
        where: { id },
        select: {
          id: true,
          status: true,
          isVerified: true,
          patientProfileId: true,
          familyMemberId: true,
          appointmentId: true,
          encounterId: true,
          discontinueReason: true,
          updatedAt: true,
        },
      });
      if (!existing) return null;

      const beforeState = {
        id: existing.id,
        status: existing.status,
        isVerified: existing.isVerified,
        patientProfileId: existing.patientProfileId,
        familyMemberId: existing.familyMemberId,
        appointmentId: existing.appointmentId,
        encounterId: existing.encounterId,
        discontinueReason: existing.discontinueReason,
      };

      const updated = await tx.prescription.update({
        where: { id },
        data: {
          status: 'RETIRED_SYNTHETIC_TEST_DATA',
          discontinueReason: reason,
        },
        select: {
          id: true,
          status: true,
          isVerified: true,
          patientProfileId: true,
          familyMemberId: true,
          appointmentId: true,
          encounterId: true,
          discontinueReason: true,
          updatedAt: true,
        },
      });

      const afterState = {
        id: updated.id,
        status: updated.status,
        isVerified: updated.isVerified,
        patientProfileId: updated.patientProfileId,
        familyMemberId: updated.familyMemberId,
        appointmentId: updated.appointmentId,
        encounterId: updated.encounterId,
        discontinueReason: updated.discontinueReason,
      };

      const audit = await tx.auditLog.create({
        data: {
          userId: actorUserId,
          action: 'SYNTHETIC_TEST_DATA_RETIREMENT',
          details: JSON.stringify({
            targetId: id,
            reason,
            beforeState,
            afterState,
            retiredAt: updated.updatedAt.toISOString(),
          }),
          ipAddress: ipAddress || null,
        },
      });

      return {
        id: updated.id,
        status: updated.status,
        discontinueReason: updated.discontinueReason,
        updatedAt: updated.updatedAt,
        auditLogId: audit.id,
        beforeState,
        afterState,
      };
    });
  }

  /**
   * Completes the linked consultation appointment, persists the clinical assessment
   * onto the encounter's MedicalRecord & ClinicalDiagnosis, and finalizes any DRAFT record
   * when an active prescription is issued directly during a clinical visit.
   */
  async completeConsultationForIssuedPrescription(
    appointmentId: string,
    doctorId: string,
    diagnosis?: string,
    notes?: string,
    assessment?: {
      chiefComplaint?: string;
      symptoms?: string;
      additionalDiagnosis?: string;
      clinicalFindings?: string;
      medicalAdvice?: string;
      followUpInstructions?: string;
      clinicalRemarks?: string;
    },
  ): Promise<void> {
    if (!appointmentId || !doctorId) return;
    await this.db.$transaction(async (tx) => {
      const apt = await tx.appointment.findFirst({
        where: {
          id: appointmentId,
          doctorProfileId: doctorId,
          isDeleted: false,
        },
        select: { id: true, status: true },
      });
      if (!apt) return;

      if (
        apt.status === 'IN_PROGRESS' ||
        apt.status === 'CONFIRMED' ||
        apt.status === 'SCHEDULED' ||
        apt.status === 'RESCHEDULED'
      ) {
        await tx.appointment.update({
          where: { id: appointmentId },
          data: { status: 'COMPLETED' },
        });
      }

      const encounter = await tx.medicalEncounter.findUnique({
        where: { appointmentId },
        include: { medicalRecord: { include: { diagnoses: true } } },
      });
      if (encounter?.medicalRecord && !encounter.medicalRecord.isDeleted) {
        const mr = encounter.medicalRecord;
        const notesParts = [
          assessment?.symptoms?.trim() ? `Symptoms: ${assessment.symptoms.trim()}` : null,
          assessment?.clinicalFindings?.trim() ? `Clinical Findings: ${assessment.clinicalFindings.trim()}` : null,
          assessment?.clinicalRemarks?.trim() ? `Remarks: ${assessment.clinicalRemarks.trim()}` : null,
        ].filter(Boolean);
        const combinedClinicalNotes = notesParts.length > 0
          ? notesParts.join('\n')
          : (mr.clinicalNotes?.trim() || [diagnosis?.trim(), notes?.trim()].filter(Boolean).join(' — ') || 'Clinical prescription issued.');

        await tx.medicalRecord.update({
          where: { id: mr.id },
          data: {
            status: 'FINAL',
            ...(assessment?.chiefComplaint?.trim() ? { chiefComplaint: assessment.chiefComplaint.trim() } : {}),
            clinicalNotes: combinedClinicalNotes,
            ...(assessment?.medicalAdvice?.trim() ? { treatmentPlan: assessment.medicalAdvice.trim() } : {}),
            ...(assessment?.followUpInstructions?.trim() ? { followUpInstructions: assessment.followUpInstructions.trim() } : {}),
          },
        });

        if (diagnosis?.trim()) {
          const existingPrimary = (mr.diagnoses || []).find((d: any) => d.type === 'PRIMARY');
          if (existingPrimary) {
            await tx.clinicalDiagnosis.update({
              where: { id: existingPrimary.id },
              data: { description: diagnosis.trim() },
            });
          } else {
            await tx.clinicalDiagnosis.create({
              data: {
                medicalRecordId: mr.id,
                description: diagnosis.trim(),
                type: 'PRIMARY',
                status: 'ACTIVE',
              },
            });
          }
        }
        if (assessment?.additionalDiagnosis?.trim()) {
          const existingSecondary = (mr.diagnoses || []).find((d: any) => d.type === 'SECONDARY');
          if (existingSecondary) {
            await tx.clinicalDiagnosis.update({
              where: { id: existingSecondary.id },
              data: { description: assessment.additionalDiagnosis.trim() },
            });
          } else {
            await tx.clinicalDiagnosis.create({
              data: {
                medicalRecordId: mr.id,
                description: assessment.additionalDiagnosis.trim(),
                type: 'SECONDARY',
                status: 'ACTIVE',
              },
            });
          }
        }
      }
    });
  }
}
