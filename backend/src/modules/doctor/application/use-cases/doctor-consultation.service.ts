import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import {
  ConsultationServiceResponseDto,
  CreateConsultationServiceDto,
  UpdateConsultationServiceDto,
} from '../../presentation/dto/consultation-service.dto';

@Injectable()
export class DoctorConsultationService {
  constructor(private readonly db: DatabaseService) {}

  private mapService(row: any): ConsultationServiceResponseDto {
    return {
      id: row.id,
      doctorProfileId: row.doctorProfileId,
      facilityId: row.facilityId || undefined,
      facilityName: row.facility?.name || undefined,
      name: row.name,
      consultationType: row.consultationType,
      durationMinutes: Number(row.durationMinutes),
      price: Number(row.price),
      currency: (row.currency || 'USD').toUpperCase(),
      practiceType: row.practiceType || 'HUMAN_HEALTHCARE',
      description: row.description || undefined,
      preparationInstructions: row.preparationInstructions || undefined,
      isActive: Boolean(row.isActive),
      createdAt:
        row.createdAt instanceof Date
          ? row.createdAt.toISOString()
          : String(row.createdAt),
      updatedAt:
        row.updatedAt instanceof Date
          ? row.updatedAt.toISOString()
          : String(row.updatedAt),
    };
  }

  private async resolveDoctorByUserId(userId: string) {
    const doctor = await this.db.doctorProfile.findUnique({
      where: { userId },
      include: { user: { select: { status: true } } },
    });
    if (!doctor || doctor.isDeleted) {
      throw new NotFoundException('Doctor profile not found for authenticated user');
    }
    return doctor;
  }

  private async resolveFacilityIfProvided(facilityId?: string | null) {
    if (!facilityId) return null;
    const facility = await this.db.facility.findFirst({
      where: { id: facilityId, isDeleted: false },
    });
    if (!facility) {
      throw new NotFoundException(`Facility '${facilityId}' not found`);
    }
    return facility;
  }

  async getMyServices(userId: string): Promise<ConsultationServiceResponseDto[]> {
    const doctor = await this.resolveDoctorByUserId(userId);
    const rows = await (this.db as any).doctorConsultationService.findMany({
      where: { doctorProfileId: doctor.id, isDeleted: false },
      include: { facility: { select: { id: true, name: true } } },
      orderBy: [{ isActive: 'desc' }, { createdAt: 'asc' }],
    });
    return rows.map((r: any) => this.mapService(r));
  }

  async getServicesForDoctor(
    doctorProfileId: string,
    caller: { userId?: string; roles?: string[] },
    includeInactive = false,
  ): Promise<ConsultationServiceResponseDto[]> {
    const doctor = await this.db.doctorProfile.findFirst({
      where: { id: doctorProfileId, isDeleted: false },
      include: { user: { select: { status: true } } },
    });
    if (!doctor) {
      throw new NotFoundException(`Doctor profile '${doctorProfileId}' not found`);
    }

    const roles = caller?.roles || [];
    const isAdmin = roles.some((r) =>
      ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isOwner = Boolean(caller?.userId && doctor.userId === caller.userId);

    if (!isAdmin && !isOwner) {
      if (
        doctor.verificationStatus !== 'VERIFIED' ||
        (doctor.user?.status && doctor.user.status !== 'ACTIVE')
      ) {
        throw new NotFoundException(`Doctor profile '${doctorProfileId}' not found`);
      }
    }

    const onlyActive = !(includeInactive && (isAdmin || isOwner));

    const rows = await (this.db as any).doctorConsultationService.findMany({
      where: {
        doctorProfileId: doctor.id,
        isDeleted: false,
        ...(onlyActive ? { isActive: true } : {}),
      },
      include: { facility: { select: { id: true, name: true } } },
      orderBy: [{ isActive: 'desc' }, { createdAt: 'asc' }],
    });

    return rows.map((r: any) => this.mapService(r));
  }

  async getServiceById(
    serviceId: string,
    caller: { userId?: string; roles?: string[] },
  ): Promise<ConsultationServiceResponseDto> {
    const row = await (this.db as any).doctorConsultationService.findFirst({
      where: { id: serviceId, isDeleted: false },
      include: {
        facility: { select: { id: true, name: true } },
        doctor: { include: { user: { select: { status: true } } } },
      },
    });
    if (!row) {
      throw new NotFoundException(`Consultation service '${serviceId}' not found`);
    }

    const roles = caller?.roles || [];
    const isAdmin = roles.some((r) =>
      ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isOwner = Boolean(caller?.userId && row.doctor?.userId === caller.userId);

    if (!isAdmin && !isOwner) {
      if (
        !row.isActive ||
        row.doctor?.isDeleted ||
        row.doctor?.verificationStatus !== 'VERIFIED' ||
        (row.doctor?.user?.status && row.doctor.user.status !== 'ACTIVE')
      ) {
        throw new NotFoundException(`Consultation service '${serviceId}' not found`);
      }
    }

    return this.mapService(row);
  }

  async createForDoctorUser(
    userId: string,
    dto: CreateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    const doctor = await this.resolveDoctorByUserId(userId);
    return this.createForDoctorProfile(doctor, dto);
  }

  async createForDoctorIdByAdmin(
    doctorProfileId: string,
    dto: CreateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    const doctor = await this.db.doctorProfile.findFirst({
      where: { id: doctorProfileId, isDeleted: false },
    });
    if (!doctor) {
      throw new NotFoundException(`Doctor profile '${doctorProfileId}' not found`);
    }
    return this.createForDoctorProfile(doctor, dto);
  }

  private async createForDoctorProfile(
    doctor: any,
    dto: CreateConsultationServiceDto,
  ): Promise<ConsultationServiceResponseDto> {
    if (dto.durationMinutes < 5 || dto.durationMinutes > 240) {
      throw new BadRequestException('durationMinutes must be between 5 and 240');
    }
    if (dto.price < 0) {
      throw new BadRequestException('price cannot be negative');
    }
    await this.resolveFacilityIfProvided(dto.facilityId);

    const practiceType = doctor.clinicalPracticeType || 'HUMAN_HEALTHCARE';
    const currency = (dto.currency || 'USD').trim().toUpperCase();
    const requestedActive = dto.isActive ?? true;

    if (requestedActive && doctor.verificationStatus !== 'VERIFIED') {
      throw new ForbiddenException(
        'Only verified doctors can publish active consultation services',
      );
    }

    const created = await (this.db as any).doctorConsultationService.create({
      data: {
        doctorProfileId: doctor.id,
        facilityId: dto.facilityId || null,
        name: dto.name.trim(),
        consultationType: dto.consultationType,
        durationMinutes: dto.durationMinutes,
        price: Number(dto.price.toFixed(2)),
        currency,
        practiceType,
        description: dto.description?.trim() || null,
        preparationInstructions: dto.preparationInstructions?.trim() || null,
        isActive: requestedActive,
      },
      include: { facility: { select: { id: true, name: true } } },
    });

    return this.mapService(created);
  }

  async updateService(
    serviceId: string,
    dto: UpdateConsultationServiceDto,
    caller: { userId: string; roles: string[] },
  ): Promise<ConsultationServiceResponseDto> {
    const existing = await (this.db as any).doctorConsultationService.findFirst({
      where: { id: serviceId, isDeleted: false },
      include: { doctor: true },
    });
    if (!existing) {
      throw new NotFoundException(`Consultation service '${serviceId}' not found`);
    }

    const roles = caller.roles || [];
    const isAdmin = roles.some((r) =>
      ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isOwner = existing.doctor?.userId === caller.userId;

    if (!isAdmin && !isOwner) {
      throw new ForbiddenException(
        'You are not authorized to modify another doctor consultation service',
      );
    }

    if (dto.durationMinutes !== undefined && (dto.durationMinutes < 5 || dto.durationMinutes > 240)) {
      throw new BadRequestException('durationMinutes must be between 5 and 240');
    }
    if (dto.price !== undefined && dto.price < 0) {
      throw new BadRequestException('price cannot be negative');
    }
    if (dto.facilityId !== undefined && dto.facilityId !== null) {
      await this.resolveFacilityIfProvided(dto.facilityId);
    }

    if (dto.isActive === true && existing.doctor?.verificationStatus !== 'VERIFIED') {
      throw new ForbiddenException(
        'Only verified doctors can activate consultation services',
      );
    }

    const updated = await (this.db as any).doctorConsultationService.update({
      where: { id: serviceId },
      data: {
        name: dto.name !== undefined ? dto.name.trim() : undefined,
        consultationType: dto.consultationType ?? undefined,
        durationMinutes: dto.durationMinutes ?? undefined,
        price: dto.price !== undefined ? Number(dto.price.toFixed(2)) : undefined,
        currency: dto.currency !== undefined ? dto.currency.trim().toUpperCase() : undefined,
        facilityId: dto.facilityId !== undefined ? dto.facilityId : undefined,
        description: dto.description !== undefined ? dto.description?.trim() || null : undefined,
        preparationInstructions:
          dto.preparationInstructions !== undefined
            ? dto.preparationInstructions?.trim() || null
            : undefined,
        isActive: dto.isActive ?? undefined,
      },
      include: { facility: { select: { id: true, name: true } } },
    });

    return this.mapService(updated);
  }

  async setServiceStatus(
    serviceId: string,
    isActive: boolean,
    caller: { userId: string; roles: string[] },
  ): Promise<ConsultationServiceResponseDto> {
    return this.updateService(serviceId, { isActive }, caller);
  }

  async deleteService(
    serviceId: string,
    caller: { userId: string; roles: string[] },
  ): Promise<{ success: boolean; message: string }> {
    const existing = await (this.db as any).doctorConsultationService.findFirst({
      where: { id: serviceId, isDeleted: false },
      include: { doctor: true },
    });
    if (!existing) {
      throw new NotFoundException(`Consultation service '${serviceId}' not found`);
    }

    const roles = caller.roles || [];
    const isAdmin = roles.some((r) =>
      ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r),
    );
    const isOwner = existing.doctor?.userId === caller.userId;

    if (!isAdmin && !isOwner) {
      throw new ForbiddenException(
        'You are not authorized to delete another doctor consultation service',
      );
    }

    await (this.db as any).doctorConsultationService.update({
      where: { id: serviceId },
      data: { isDeleted: true, isActive: false },
    });

    return {
      success: true,
      message: 'Consultation service deactivated and removed from active directory',
    };
  }
}
