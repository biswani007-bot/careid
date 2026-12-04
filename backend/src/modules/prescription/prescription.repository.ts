import { Injectable } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';

const prescriptionInclude = {
  items: true,
  refills: { orderBy: { refillNumber: 'asc' as const } },
  reminderSchedule: true,
  familyMember: true,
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

  async getPatientAllergies(patientProfileId: string): Promise<string[]> {
    const list: string[] = [];
    try {
      const profile = await this.db.patientProfile.findUnique({
        where: { id: patientProfileId },
        select: { knownAllergies: true },
      });
      if (profile?.knownAllergies && Array.isArray(profile.knownAllergies)) {
        list.push(...profile.knownAllergies);
      }
      const diagnoses = await this.db.clinicalDiagnosis.findMany({
        where: {
          medicalRecord: { patientProfileId },
          description: { contains: 'allergy', mode: 'insensitive' },
        },
        select: { description: true },
      });
      list.push(...diagnoses.map((d) => d.description));
      return list;
    } catch {
      return list;
    }
  }
}
