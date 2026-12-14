import { AppointmentEntity } from '../../domain/entities/appointment.entity';
import {
  AppointmentResponseDto,
  ClinicalAlertItemDto,
} from '../../presentation/dto/appointment.dto';

function toSafeDateString(d: any): string {
  if (!d) return '';
  const date = d instanceof Date ? d : new Date(d);
  if (isNaN(date.getTime())) {
    return String(d).split('T')[0];
  }
  return date.toISOString().split('T')[0];
}

function toSafeIsoString(d: any): string {
  if (!d) return new Date().toISOString();
  const date = d instanceof Date ? d : new Date(d);
  if (isNaN(date.getTime())) {
    return new Date().toISOString();
  }
  return date.toISOString();
}

function toSafeOptionalIsoString(d: any): string | undefined {
  if (!d) return undefined;
  const date = d instanceof Date ? d : new Date(d);
  if (isNaN(date.getTime())) {
    return undefined;
  }
  return date.toISOString();
}

export function zonedDateTimeToUtcIso(
  dateStr: string,
  timeStr: string,
  timeZone: string,
): string | undefined {
  if (!dateStr || !timeStr) return undefined;
  const dateParts = dateStr.split('-').map(Number);
  const timeParts = timeStr.split(':').map(Number);
  if (dateParts.length < 3 || timeParts.length < 2) return undefined;
  const [y, m, d] = dateParts;
  const [hh, mm] = timeParts;
  if ([y, m, d, hh, mm].some((n) => Number.isNaN(n))) return undefined;

  const utcGuess = Date.UTC(y, m - 1, d, hh, mm, 0);
  try {
    const dtf = new Intl.DateTimeFormat('en-US', {
      timeZone: timeZone || 'UTC',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hour12: false,
    });
    const getOffsetMs = (ts: number) => {
      const parts = dtf.formatToParts(new Date(ts));
      const map: Record<string, number> = {};
      for (const p of parts) {
        if (p.type !== 'literal') map[p.type] = Number(p.value);
      }
      const h = map.hour === 24 ? 0 : map.hour;
      const asUtc = Date.UTC(map.year, map.month - 1, map.day, h, map.minute, map.second);
      return asUtc - ts;
    };
    const offset1 = getOffsetMs(utcGuess);
    const pass1 = utcGuess - offset1;
    const offset2 = getOffsetMs(pass1);
    return new Date(utcGuess - offset2).toISOString();
  } catch {
    return new Date(utcGuess).toISOString();
  }
}

function computeAge(dob: any): number | null {
  if (!dob) return null;
  const birth = dob instanceof Date ? dob : new Date(dob);
  if (isNaN(birth.getTime())) return null;
  const now = new Date();
  let age = now.getUTCFullYear() - birth.getUTCFullYear();
  const m = now.getUTCMonth() - birth.getUTCMonth();
  if (m < 0 || (m === 0 && now.getUTCDate() < birth.getUTCDate())) {
    age--;
  }
  return age >= 0 ? age : null;
}

function maskPolicyNumber(policyNumber?: string | null): string | null {
  if (!policyNumber) return null;
  const trimmed = String(policyNumber).trim();
  if (trimmed.length <= 4) return `••••${trimmed}`;
  return `••••${trimmed.slice(-4)}`;
}

export class AppointmentMapper {
  static toResponseDto(entity: AppointmentEntity): AppointmentResponseDto {
    const dto = new AppointmentResponseDto();
    const raw = entity as any;
    const resolvedTimezone =
      raw.timezone || raw.schedule?.timezone || raw.facility?.timezone || 'UTC';
    const appointmentDateStr = toSafeDateString(entity.appointmentDate);

    dto.id = entity.id;
    dto.appointmentNumber = entity.appointmentNumber;
    dto.patientProfileId = entity.patientProfileId;
    dto.doctorProfileId = entity.doctorProfileId;
    dto.facilityId = entity.facilityId || undefined;
    dto.scheduleId = entity.scheduleId || undefined;
    dto.slotId = entity.slotId || undefined;
    dto.consultationServiceId = raw.consultationServiceId || undefined;
    dto.bookedPrice =
      raw.bookedPrice !== undefined && raw.bookedPrice !== null
        ? Number(raw.bookedPrice)
        : undefined;
    dto.bookedCurrency = raw.bookedCurrency || undefined;
    dto.bookedServiceName = raw.bookedServiceName || undefined;
    dto.bookedServiceDescription = raw.bookedServiceDescription || undefined;
    dto.timezone = resolvedTimezone;
    dto.appointmentDate = appointmentDateStr;
    dto.startTime = entity.startTime;
    dto.endTime = entity.endTime;
    dto.startAtUtc = zonedDateTimeToUtcIso(appointmentDateStr, entity.startTime, resolvedTimezone);
    dto.endAtUtc = zonedDateTimeToUtcIso(appointmentDateStr, entity.endTime, resolvedTimezone);
    dto.durationMinutes = entity.durationMinutes;
    dto.type = entity.type;
    dto.appointmentType = entity.type;
    dto.isVirtual = ['VIDEO', 'TELECONSULTATION'].includes(String(entity.type || '').toUpperCase());
    dto.status = entity.status;
    dto.reason = entity.reason || undefined;
    dto.reasonForVisit = entity.reason ?? null;
    dto.notes = entity.notes || undefined;
    dto.bookedBy = entity.bookedBy || undefined;
    (dto as any).recipientType = raw.recipientType || (raw.familyMemberId ? 'FAMILY_MEMBER' : 'SELF');
    (dto as any).familyMemberId = raw.familyMemberId || null;
    (dto as any).familyMember = raw.familyMember
      ? {
          id: raw.familyMember.id,
          fullName: raw.familyMember.fullName,
          relationship: raw.familyMember.relationship,
          gender: raw.familyMember.gender ?? null,
          dateOfBirth: raw.familyMember.dateOfBirth ?? null,
          photoUrl: raw.familyMember.photoUrl ?? null,
        }
      : null;
    const bookingUserName =
      `${raw.patientProfile?.firstName || ''} ${raw.patientProfile?.lastName || ''}`.trim() ||
      raw.patientProfile?.fullName ||
      raw.patientProfile?.user?.email ||
      undefined;
    (dto as any).patientDisplayName =
      (dto as any).recipientType === 'FAMILY_MEMBER' && raw.familyMember?.fullName
        ? (bookingUserName ? `${raw.familyMember.fullName} (${bookingUserName})` : raw.familyMember.fullName)
        : bookingUserName;
    dto.cancelledAt = toSafeOptionalIsoString(entity.cancelledAt);
    dto.cancellationReason = entity.cancellationReason || undefined;
    dto.cancelledBy = entity.cancelledBy || undefined;
    dto.rescheduledFromId = entity.rescheduledFromId || undefined;
    dto.bookingSource = raw.bookingSource || (raw.referralId ? 'REFERRAL' : 'LEGACY_UNKNOWN');
    dto.referralId = dto.bookingSource === 'REFERRAL' ? (raw.referralId || null) : null;
    dto.facilityRoomId = raw.facilityRoomId || null;

    if (dto.bookingSource === 'REFERRAL' && raw.referral && !raw.referral.isDeleted) {
      const ref = raw.referral;
      dto.referral = {
        id: ref.id,
        referralNumber: ref.referralNumber,
        status: ref.status,
        urgency: ref.priority,
        priority: ref.priority,
        reasonForReferral: ref.reasonForReferral ?? null,
        specialtyRequired: ref.specialtyRequired ?? null,
        createdAt: toSafeIsoString(ref.createdAt),
        returnedAt: toSafeOptionalIsoString(ref.returnedAt) ?? null,
        returnReason: ref.returnReason ?? null,
        referringDoctor: null,
        attachments: [],
      };
    } else {
      dto.referral = null;
    }

    if (raw.facilityRoom) {
      const r = raw.facilityRoom;
      dto.facilityRoom = {
        id: r.id,
        roomNumber: r.roomNumber,
        roomName: r.roomName ?? null,
        floor: r.floor ?? null,
        wing: r.wing ?? null,
        roomType: r.roomCategory ?? null,
      };
    } else {
      dto.facilityRoom = null;
    }

    dto.petId = raw.petId || undefined;
    if (raw.pet) {
      const p = raw.pet;
      dto.pet = {
        id: p.id,
        name: p.name,
        species: p.species,
        breed: p.breed || undefined,
        gender: p.gender || undefined,
        age: p.age !== undefined && p.age !== null ? Number(p.age) : undefined,
        dateOfBirth: p.dob || undefined,
        weight: p.weight !== undefined && p.weight !== null ? Number(p.weight) : undefined,
        microchipId: p.microchipId || undefined,
        ownerUserId: p.ownerUserId || undefined,
      };
    }
    dto.createdAt = toSafeIsoString(entity.createdAt);
    dto.updatedAt = toSafeIsoString(entity.updatedAt);

    if (entity.patientProfile) {
      const pat = entity.patientProfile as any;
      const fullName = `${pat.firstName || ''} ${pat.lastName || ''}`.trim();
      const topPolicy = Array.isArray(pat.insurancePolicies) && pat.insurancePolicies.length > 0
        ? pat.insurancePolicies[0]
        : null;

      dto.patient = {
        id: pat.id,
        userId: pat.userId || undefined,
        firstName: pat.firstName || '',
        lastName: pat.lastName || '',
        fullName: fullName || undefined,
        mrn: pat.patientNumber || pat.mrn || undefined,
        patientNumber: pat.patientNumber || pat.mrn || undefined,
        gender: pat.gender || undefined,
        bloodGroup: pat.bloodGroup ?? null,
        phone: pat.user?.phone || undefined,
        email: pat.user?.email || undefined,
        dateOfBirth: toSafeOptionalIsoString(pat.dateOfBirth),
        age: computeAge(pat.dateOfBirth),
        photoUrl: pat.photoUrl || undefined,
        emergencyContact: (() => {
          const primaryEc = pat.emergencyContact || (Array.isArray(pat.emergencyContacts) ? pat.emergencyContacts[0] : null);
          return primaryEc
            ? {
                name: primaryEc.name,
                relationship: primaryEc.relationship,
                phone: primaryEc.phone,
              }
            : null;
        })(),
        insuranceSummary: topPolicy
          ? {
              hasActiveInsurance: true,
              providerName: topPolicy.providerName || null,
              policyNumberMasked: maskPolicyNumber(topPolicy.policyNumber),
              verificationStatus: topPolicy.verificationStatus || null,
            }
          : null,
      };

      const alerts: ClinicalAlertItemDto[] = [];
      for (const allergy of pat.knownAllergies || []) {
        if (allergy && String(allergy).trim()) {
          alerts.push({
            category: 'ALLERGY',
            severity: 'HIGH',
            label: String(allergy).trim(),
            source: 'Patient Profile',
          });
        }
      }
      for (const cond of pat.chronicConditions || []) {
        if (cond && String(cond).trim()) {
          alerts.push({
            category: 'CONDITION',
            severity: 'MODERATE',
            label: String(cond).trim(),
            source: 'Patient Profile',
          });
        }
      }
      for (const dis of pat.disabilities || []) {
        if (dis && String(dis).trim()) {
          alerts.push({
            category: 'DISABILITY',
            severity: 'INFO',
            label: String(dis).trim(),
            source: 'Patient Profile',
          });
        }
      }
      dto.clinicalAlerts = alerts;
    } else {
      dto.clinicalAlerts = [];
    }

    dto.preAuthorizedVaultRecords = {
      authorized: false,
      sharedCount: 0,
      records: [],
    };

    if (entity.doctorProfile) {
      const doc = entity.doctorProfile as any;
      let firstName = doc.firstName || '';
      let lastName = doc.lastName || '';
      if (!firstName && doc.fullName) {
        const parts = doc.fullName.trim().split(/\s+/);
        firstName = parts[0] || '';
        lastName = parts.slice(1).join(' ') || '';
      }
      dto.doctor = {
        id: doc.id,
        firstName,
        lastName,
        fullName: doc.fullName || `${firstName} ${lastName}`.trim() || undefined,
        specialization: doc.specialization || doc.primarySpecialization || undefined,
        registrationNumber: doc.registrationNumber || undefined,
        clinicalPracticeType: doc.clinicalPracticeType || undefined,
        profilePhotoUrl: doc.profilePhotoUrl || undefined,
        phone: doc.user?.phone || undefined,
        email: doc.user?.email || undefined,
      };
    }

    if (entity.facility) {
      const fac = entity.facility as any;
      dto.facility = {
        id: fac.id,
        name: fac.name,
        address: fac.streetAddress || fac.address || undefined,
        streetAddress: fac.streetAddress || fac.address || undefined,
        city: fac.city || undefined,
        state: fac.state || undefined,
        postalCode: fac.pinCode || fac.postalCode || undefined,
        country: fac.country || undefined,
        phone: fac.phone || undefined,
        emergencyPhone: fac.emergencyPhone || undefined,
        timezone: fac.timezone || undefined,
        latitude: fac.latitude !== undefined && fac.latitude !== null ? Number(fac.latitude) : undefined,
        longitude: fac.longitude !== undefined && fac.longitude !== null ? Number(fac.longitude) : undefined,
      };
    } else {
      dto.facility = null;
    }

    return dto;
  }
}
