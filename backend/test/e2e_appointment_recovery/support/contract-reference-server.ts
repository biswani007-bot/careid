import * as crypto from 'crypto';
import * as http from 'http';

interface UserRecord {
  id: string;
  phone: string;
  email: string | null;
  roles: string[];
  fullName?: string;
}

interface DoctorProfileRecord {
  id: string;
  userId: string;
  fullName: string;
  primarySpecialization: string | null;
  clinicalPracticeType: string;
  medicalCouncil: string;
  registrationNumber: string;
  licenseNumber: string;
  verified: boolean;
  isDeleted: boolean;
}

interface ConsultationServiceRecord {
  id: string;
  doctorProfileId: string;
  facilityId: string | null;
  name: string;
  consultationType: string;
  durationMinutes: number;
  price: number;
  currency: string;
  isActive: boolean;
}

interface ScheduleRecord {
  id: string;
  doctorProfileId: string;
  facilityId: string | null;
  timezone: string;
  isActive: boolean;
}

interface PatientProfileRecord {
  id: string;
  userId: string;
  mrn: string;
  firstName: string | null;
  lastName: string | null;
  dateOfBirth: string | null;
  gender: string | null;
  bloodGroup: string | null;
  photoFilename: string | null;
  photoBytes: Buffer | null;
  photoContentType: string | null;
  knownAllergies: string[];
  chronicConditions: string[];
  disabilities: string[];
  emergencyContact: {
    name: string;
    relationship: string | null;
    phone: string | null;
  } | null;
  isDeleted: boolean;
}

interface InsuranceCardRecord {
  id: string;
  patientProfileId: string;
  providerName: string;
  policyNumber: string;
  status: string; // ACTIVE | ARCHIVED | EXPIRED
  verificationStatus: string;
  isPrimary: boolean;
  isDeleted: boolean;
}

interface FacilityRecord {
  id: string;
  name: string;
  streetAddress: string | null;
  city: string | null;
  state: string | null;
  postalCode: string | null;
  country: string | null;
  phone: string | null;
  timezone: string;
  verified: boolean;
  isDeleted: boolean;
}

interface FacilityRoomRecord {
  id: string;
  facilityId: string;
  roomNumber: string;
  floor: string | null;
  wing: string | null;
  roomType: string | null;
}

interface SlotRecord {
  id: string;
  scheduleId: string;
  doctorProfileId: string;
  consultationServiceId: string;
  facilityId: string | null;
  slotDate: string;
  startTime: string;
  endTime: string;
  durationMinutes: number;
  timezone: string;
  status: 'AVAILABLE' | 'BOOKED' | 'BLOCKED';
}

interface AttachmentRecord {
  id: string;
  medicalRecordId: string | null;
  patientProfileId: string;
  fileName: string;
  originalName: string;
  fileType: string;
  mimeType: string;
  bytes: Buffer;
}

interface MedicalRecordItem {
  id: string;
  patientProfileId: string;
  title: string;
  category: string;
  recordType: string;
  recordedAt: string;
  chiefComplaint: string | null;
  clinicalNotes: string | null;
  summary: string | null;
  attachmentIds: string[];
  isDeleted: boolean;
}

interface ConsentRecord {
  id: string;
  patientProfileId: string;
  consentType: string;
  purpose: string;
  authorizedDoctorId: string | null;
  accessScope: string;
  status: 'GRANTED' | 'WITHDRAWN' | 'EXPIRED';
  expiresAtMs: number | null;
  revokedAt: string | null;
}

interface ReferralRecord {
  id: string;
  referralNumber: string;
  patientProfileId: string;
  referringDoctorId: string | null;
  receivingDoctorId: string | null;
  receivingFacilityId: string | null;
  status: string;
  urgency: string | null;
  reasonForReferral: string;
  specialtyRequired: string | null;
  createdAt: string;
  returnedAt: string | null;
  returnReason: string | null;
  attachmentIds: string[];
  notes: Array<{ id: string; noteText: string; isPrivate: boolean; authorId: string; createdAt: string }>;
  history: Array<{ id: string; event: string; actorId: string; at: string }>;
}

interface AppointmentRecord {
  id: string;
  appointmentNumber: string;
  patientProfileId: string;
  doctorProfileId: string;
  facilityId: string | null;
  facilityRoomId: string | null;
  slotId: string | null;
  referralId: string | null;
  bookingSource: 'DIRECT' | 'REFERRAL' | 'LEGACY_UNKNOWN';
  status: 'SCHEDULED' | 'CONFIRMED' | 'IN_PROGRESS' | 'COMPLETED' | 'CANCELLED' | 'NO_SHOW' | 'RESCHEDULED';
  appointmentType: 'IN_PERSON' | 'VIDEO' | 'TELECONSULTATION' | 'HOME_VISIT';
  appointmentDate: string;
  startTime: string;
  endTime: string | null;
  timezone: string;
  durationMinutes: number | null;
  reasonForVisit: string | null;
  notes: string | null;
  bookedServiceName: string | null;
  cancellationReason: string | null;
  cancelledAt: string | null;
  rescheduleCount: number;
  rescheduledFromId: string | null;
  createdSeq: number;
}

interface NotificationRecord {
  id: string;
  userId: string;
  type: string;
  title: string;
  message: string;
  createdAt: string;
}

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const TIME_REGEX = /^([01]\d|2[0-3]):([0-5]\d)$/;

function isValidUuid(v: string): boolean {
  return UUID_REGEX.test(v);
}

function timeToMinutes(hhmm: string): number {
  const [h, m] = hhmm.split(':').map(Number);
  return h * 60 + m;
}

function minutesToTime(total: number): string {
  const norm = ((total % 1440) + 1440) % 1440;
  const h = Math.floor(norm / 60);
  const m = norm % 60;
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

/**
 * Converts a local YYYY-MM-DD + HH:mm in an IANA timezone to a UTC ISO string.
 * Uses Node's built-in Intl.DateTimeFormat for genuine timezone offset calculation.
 */
function zonedDateTimeToUtcIso(dateStr: string, timeStr: string, timeZone: string): string {
  const [year, month, day] = dateStr.slice(0, 10).split('-').map(Number);
  const [hour, minute] = timeStr.split(':').map(Number);
  const utcGuess = Date.UTC(year, month - 1, day, hour, minute, 0, 0);

  try {
    const fmt = new Intl.DateTimeFormat('en-US', {
      timeZone,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hour12: false,
    });
    const parts = fmt.formatToParts(new Date(utcGuess));
    const map: Record<string, string> = {};
    for (const p of parts) {
      if (p.type !== 'literal') map[p.type] = p.value;
    }
    const zHour = Number(map.hour === '24' ? '00' : map.hour);
    const zonedAsUtc = Date.UTC(
      Number(map.year),
      Number(map.month) - 1,
      Number(map.day),
      zHour,
      Number(map.minute),
      Number(map.second),
    );
    const offsetMs = zonedAsUtc - utcGuess;
    return new Date(utcGuess - offsetMs).toISOString();
  } catch {
    return new Date(utcGuess).toISOString();
  }
}

export class ContractReferenceServer {
  private server: http.Server | null = null;
  private port = 0;
  private readonly jwtSecret = crypto.randomBytes(32).toString('hex');

  private usersById = new Map<string, UserRecord>();
  private usersByPhone = new Map<string, UserRecord>();
  private doctorsById = new Map<string, DoctorProfileRecord>();
  private doctorsByUserId = new Map<string, DoctorProfileRecord>();
  private patientsById = new Map<string, PatientProfileRecord>();
  private patientsByUserId = new Map<string, PatientProfileRecord>();
  private insuranceCardsById = new Map<string, InsuranceCardRecord>();
  private facilitiesById = new Map<string, FacilityRecord>();
  private doctorFacilities = new Map<string, Set<string>>();
  private roomsById = new Map<string, FacilityRoomRecord>();
  private schedulesById = new Map<string, ScheduleRecord>();
  private consultationServicesById = new Map<string, ConsultationServiceRecord>();
  private slotsById = new Map<string, SlotRecord>();
  private attachmentsById = new Map<string, AttachmentRecord>();
  private attachmentsByFilename = new Map<string, AttachmentRecord>();
  private medicalRecordsById = new Map<string, MedicalRecordItem>();
  private consentsById = new Map<string, ConsentRecord>();
  private referralsById = new Map<string, ReferralRecord>();
  private appointmentsById = new Map<string, AppointmentRecord>();
  private notificationsByUserId = new Map<string, NotificationRecord[]>();
  private holdsById = new Map<string, { id: string; doctorProfileId: string; patientProfileId: string }>();

  private otpChallenges = new Map<string, { phone: string; otpCode: string; role?: string }>();
  private smsInboxByPhone = new Map<string, { to: string; otpCode: string; receivedAt: string }>();

  private seq = 1;
  private minNoticeHoursCancel = 0;
  private maxReschedulesAllowed = 3;

  constructor() {
    const adminId = crypto.randomUUID();
    this.usersById.set(adminId, {
      id: adminId,
      phone: '+16505559001',
      email: 'admin@careid.test',
      roles: ['ADMIN', 'SUPER_ADMIN'],
      fullName: 'E2E Contract Admin',
    });
  }

  private signJwt(payload: Record<string, unknown>): string {
    const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
    const nowSec = Math.floor(Date.now() / 1000);
    const body = Buffer.from(
      JSON.stringify({ ...payload, iat: nowSec, exp: nowSec + 7200 }),
    ).toString('base64url');
    const sig = crypto
      .createHmac('sha256', this.jwtSecret)
      .update(`${header}.${body}`)
      .digest('base64url');
    return `${header}.${body}.${sig}`;
  }

  private verifyJwt(token: string): Record<string, unknown> | null {
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    const [header, body, sig] = parts;
    const expectedSig = crypto
      .createHmac('sha256', this.jwtSecret)
      .update(`${header}.${body}`)
      .digest('base64url');
    const sigBuf = Buffer.from(sig);
    const expBuf = Buffer.from(expectedSig);
    if (sigBuf.length !== expBuf.length || !crypto.timingSafeEqual(sigBuf, expBuf)) {
      return null;
    }
    try {
      return JSON.parse(Buffer.from(body, 'base64url').toString('utf8')) as Record<string, unknown>;
    } catch {
      return null;
    }
  }

  private authenticate(req: http.IncomingMessage): UserRecord | null {
    const auth = req.headers.authorization;
    if (!auth || !auth.startsWith('Bearer ')) return null;
    const claims = this.verifyJwt(auth.slice(7).trim());
    if (!claims || typeof claims.sub !== 'string') return null;
    return this.usersById.get(claims.sub) || null;
  }

  async start(): Promise<{ apiBaseUrl: string; rootUrl: string }> {
    if (this.server) {
      return {
        apiBaseUrl: `http://127.0.0.1:${this.port}/api/v1`,
        rootUrl: `http://127.0.0.1:${this.port}`,
      };
    }

    this.server = http.createServer((req, res) => {
      void this.handleRequest(req, res).catch((err: Error) => {
        this.sendError(res, 500, 'Internal Server Error', err.message, req.url || '/');
      });
    });

    await new Promise<void>((resolve) => {
      this.server!.listen(0, '127.0.0.1', () => {
        const addr = this.server!.address();
        if (addr && typeof addr === 'object') {
          this.port = addr.port;
        }
        resolve();
      });
    });

    return {
      apiBaseUrl: `http://127.0.0.1:${this.port}/api/v1`,
      rootUrl: `http://127.0.0.1:${this.port}`,
    };
  }

  async stop(): Promise<void> {
    if (!this.server) return;
    await new Promise<void>((resolve, reject) => {
      this.server!.close((err) => (err ? reject(err) : resolve()));
    });
    this.server = null;
  }

  private async readBody(req: http.IncomingMessage): Promise<Buffer> {
    const chunks: Buffer[] = [];
    for await (const chunk of req) {
      chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
    }
    return Buffer.concat(chunks);
  }

  private sendJson(res: http.ServerResponse, statusCode: number, data: unknown): void {
    res.writeHead(statusCode, {
      'Content-Type': 'application/json; charset=utf-8',
      'X-CareID-Contract-Harness': 'appt-recovery-contract',
    });
    res.end(
      JSON.stringify({
        success: true,
        statusCode,
        message: 'OK',
        data,
        meta: { timestamp: new Date().toISOString() },
      }),
    );
  }

  private sendError(
    res: http.ServerResponse,
    statusCode: number,
    error: string,
    message: string,
    path: string,
  ): void {
    res.writeHead(statusCode, {
      'Content-Type': 'application/json; charset=utf-8',
      'X-CareID-Contract-Harness': 'appt-recovery-contract',
    });
    res.end(
      JSON.stringify({
        success: false,
        statusCode,
        error,
        message,
        meta: { timestamp: new Date().toISOString(), path },
      }),
    );
  }

  private parseMultipart(rawBody: Buffer, contentType: string): {
    fields: Record<string, string>;
    file?: { filename: string; contentType: string; bytes: Buffer };
  } {
    const match = /boundary=([^;\s]+)/i.exec(contentType);
    if (!match) return { fields: {} };
    const boundary = `--${match[1]}`;
    const rawStr = rawBody.toString('latin1');
    const parts = rawStr.split(boundary).slice(1, -1);
    const fields: Record<string, string> = {};
    let file: { filename: string; contentType: string; bytes: Buffer } | undefined;

    for (const part of parts) {
      const cleaned = part.startsWith('\r\n') ? part.slice(2) : part;
      const headerEndIdx = cleaned.indexOf('\r\n\r\n');
      if (headerEndIdx === -1) continue;
      const headerStr = cleaned.slice(0, headerEndIdx);
      let bodyLatin = cleaned.slice(headerEndIdx + 4);
      if (bodyLatin.endsWith('\r\n')) {
        bodyLatin = bodyLatin.slice(0, -2);
      }
      const nameMatch = /name="([^"]+)"/i.exec(headerStr);
      const fileMatch = /filename="([^"]+)"/i.exec(headerStr);
      const ctMatch = /Content-Type:\s*([^\r\n]+)/i.exec(headerStr);
      const fieldName = nameMatch?.[1] ?? '';

      if (fileMatch) {
        file = {
          filename: fileMatch[1],
          contentType: ctMatch?.[1]?.trim() ?? 'application/octet-stream',
          bytes: Buffer.from(bodyLatin, 'latin1'),
        };
      } else if (fieldName) {
        fields[fieldName] = Buffer.from(bodyLatin, 'latin1').toString('utf8');
      }
    }
    return { fields, file };
  }

  private rejectUnknownKeys(
    res: http.ServerResponse,
    body: Record<string, unknown>,
    allowedKeys: Set<string>,
    pathname: string,
  ): boolean {
    for (const k of Object.keys(body)) {
      if (!allowedKeys.has(k)) {
        this.sendError(res, 400, 'Bad Request', `property ${k} should not exist`, pathname);
        return true;
      }
    }
    return false;
  }

  private getDoctorActiveFacilityIds(doctorProfileId: string): string[] {
    const out: string[] = [];
    for (const [facId, docs] of this.doctorFacilities.entries()) {
      const fac = this.facilitiesById.get(facId);
      if (fac && !fac.isDeleted && docs.has(doctorProfileId)) {
        out.push(facId);
      }
    }
    return out;
  }

  private isDoctorAffiliatedWithFacility(doctorProfileId: string, facilityId: string): boolean {
    const docs = this.doctorFacilities.get(facilityId);
    const fac = this.facilitiesById.get(facilityId);
    return Boolean(fac && !fac.isDeleted && docs && docs.has(doctorProfileId));
  }

  private hasDoctorPatientAccess(doctorProfileId: string, patientProfileId: string): boolean {
    for (const appt of this.appointmentsById.values()) {
      if (
        appt.doctorProfileId === doctorProfileId &&
        appt.patientProfileId === patientProfileId &&
        appt.status !== 'CANCELLED'
      ) {
        return true;
      }
    }
    for (const ref of this.referralsById.values()) {
      if (
        ref.patientProfileId === patientProfileId &&
        (ref.receivingDoctorId === doctorProfileId || ref.referringDoctorId === doctorProfileId)
      ) {
        return true;
      }
    }
    if (this.hasActiveVaultConsent(doctorProfileId, patientProfileId)) {
      return true;
    }
    return false;
  }

  private hasActiveVaultConsent(doctorProfileId: string, patientProfileId: string): boolean {
    const nowMs = Date.now();
    for (const c of this.consentsById.values()) {
      if (
        c.patientProfileId === patientProfileId &&
        c.authorizedDoctorId === doctorProfileId &&
        c.status === 'GRANTED' &&
        (c.expiresAtMs === null || c.expiresAtMs > nowMs)
      ) {
        return true;
      }
    }
    return false;
  }

  private pushNotification(userId: string, type: string, title: string, message: string): void {
    const list = this.notificationsByUserId.get(userId) ?? [];
    list.unshift({
      id: crypto.randomUUID(),
      userId,
      type,
      title,
      message,
      createdAt: new Date().toISOString(),
    });
    this.notificationsByUserId.set(userId, list);
  }

  private isSlotOverlapping(
    doctorProfileId: string,
    date: string,
    startTime: string,
    durationMinutes: number,
    excludeAppointmentId?: string,
  ): boolean {
    const startMin = timeToMinutes(startTime);
    const endMin = startMin + durationMinutes;
    const activeStatuses = new Set([
      'SCHEDULED',
      'CONFIRMED',
      'IN_PROGRESS',
      'RESCHEDULED',
    ]);

    for (const appt of this.appointmentsById.values()) {
      if (appt.id === excludeAppointmentId) continue;
      if (appt.doctorProfileId !== doctorProfileId) continue;
      if (appt.appointmentDate !== date) continue;
      if (!activeStatuses.has(appt.status)) continue;

      const existingStart = timeToMinutes(appt.startTime);
      const existingEnd = existingStart + (appt.durationMinutes ?? 15);
      if (startMin < existingEnd && existingStart < endMin) {
        return true;
      }
    }
    return false;
  }

  private buildClinicalAlerts(patient: PatientProfileRecord): Array<{
    category: string;
    severity: string;
    label: string;
    source: string;
  }> {
    const alerts: Array<{ category: string; severity: string; label: string; source: string }> = [];
    for (const allergy of patient.knownAllergies) {
      alerts.push({
        category: 'ALLERGY',
        severity: 'HIGH',
        label: allergy,
        source: 'Patient Profile',
      });
    }
    for (const cond of patient.chronicConditions) {
      alerts.push({
        category: 'CONDITION',
        severity: 'MODERATE',
        label: cond,
        source: 'Patient Profile',
      });
    }
    for (const dis of patient.disabilities) {
      alerts.push({
        category: 'DISABILITY',
        severity: 'INFO',
        label: dis,
        source: 'Patient Profile',
      });
    }
    return alerts;
  }

  private serializeAppointment(appt: AppointmentRecord, caller: UserRecord): Record<string, unknown> {
    const patient = this.patientsById.get(appt.patientProfileId) ?? null;
    const facility = appt.facilityId ? this.facilitiesById.get(appt.facilityId) ?? null : null;
    const room = appt.facilityRoomId ? this.roomsById.get(appt.facilityRoomId) ?? null : null;
    const referral =
      appt.bookingSource === 'REFERRAL' && appt.referralId
        ? this.referralsById.get(appt.referralId) ?? null
        : null;
    const refDoctor =
      referral && referral.referringDoctorId
        ? this.doctorsById.get(referral.referringDoctorId) ?? null
        : null;

    const isVirtual =
      appt.appointmentType === 'VIDEO' || appt.appointmentType === 'TELECONSULTATION';

    const startAtUtc = zonedDateTimeToUtcIso(appt.appointmentDate, appt.startTime, appt.timezone);
    const endAtUtc =
      appt.durationMinutes !== null && appt.endTime
        ? zonedDateTimeToUtcIso(appt.appointmentDate, appt.endTime, appt.timezone)
        : null;

    // Active insurance summary
    let insuranceSummary: Record<string, unknown> | null = null;
    if (patient) {
      const activePolicies = Array.from(this.insuranceCardsById.values()).filter(
        (c) =>
          c.patientProfileId === patient.id &&
          !c.isDeleted &&
          c.status === 'ACTIVE',
      );
      if (activePolicies.length > 0) {
        const primary = activePolicies.find((p) => p.isPrimary) ?? activePolicies[0];
        const tail = primary.policyNumber.slice(-4);
        insuranceSummary = {
          hasActiveInsurance: true,
          providerName: primary.providerName,
          policyNumberMasked: `••••${tail}`,
          verificationStatus: primary.verificationStatus,
        };
      }
    }

    // Vault records filtered by active non-withdrawn non-expired consent for viewing doctor
    const callerDoctor = this.doctorsByUserId.get(caller.id);
    const targetDoctorId = callerDoctor?.id ?? appt.doctorProfileId;
    const hasVaultConsent = this.hasActiveVaultConsent(targetDoctorId, appt.patientProfileId);
    const vaultRecords = hasVaultConsent
      ? Array.from(this.medicalRecordsById.values())
          .filter((r) => r.patientProfileId === appt.patientProfileId && !r.isDeleted)
          .map((r) => ({
            id: r.id,
            title: r.title,
            category: r.category,
            recordType: r.recordType,
            recordedAt: r.recordedAt,
            chiefComplaint: r.chiefComplaint,
            clinicalNotes: r.clinicalNotes,
            summary: r.summary,
            attachmentCount: r.attachmentIds.length,
          }))
      : [];

    const fullName = patient
      ? [patient.firstName, patient.lastName].filter(Boolean).join(' ').trim() || null
      : null;

    const referralPayload = referral
      ? {
          id: referral.id,
          referralNumber: referral.referralNumber,
          status: referral.status,
          urgency: referral.urgency,
          reasonForReferral: referral.reasonForReferral,
          specialtyRequired: referral.specialtyRequired,
          createdAt: referral.createdAt,
          returnedAt: referral.returnedAt,
          returnReason: referral.returnReason,
          referringDoctor: refDoctor
            ? {
                id: refDoctor.id,
                fullName: refDoctor.fullName,
                primarySpecialization: refDoctor.primarySpecialization,
              }
            : null,
          attachments: referral.attachmentIds
            .map((id) => this.attachmentsById.get(id))
            .filter((a): a is AttachmentRecord => Boolean(a))
            .map((a) => ({
              id: a.id,
              fileName: a.fileName,
              originalName: a.originalName,
              fileType: a.fileType,
              mimeType: a.mimeType,
            })),
        }
      : null;

    return {
      id: appt.id,
      appointmentNumber: appt.appointmentNumber,
      status: appt.status,
      appointmentType: appt.appointmentType,
      appointmentDate: appt.appointmentDate,
      startTime: appt.startTime,
      endTime: appt.endTime,
      startAtUtc,
      endAtUtc,
      timezone: appt.timezone,
      durationMinutes: appt.durationMinutes,
      reasonForVisit: appt.reasonForVisit,
      notes: appt.notes,
      bookedServiceName: appt.bookedServiceName,
      cancellationReason: appt.cancellationReason,
      cancelledAt: appt.cancelledAt,
      rescheduledFromId: appt.rescheduledFromId,
      bookingSource: appt.bookingSource,
      referral: referralPayload,
      facility: facility
        ? {
            id: facility.id,
            name: facility.name,
            streetAddress: facility.streetAddress,
            city: facility.city,
            state: facility.state,
            postalCode: facility.postalCode,
            country: facility.country,
            phone: facility.phone,
            timezone: facility.timezone,
          }
        : null,
      facilityRoom: room
        ? {
            id: room.id,
            roomNumber: room.roomNumber,
            floor: room.floor,
            wing: room.wing,
            roomType: room.roomType,
          }
        : null,
      isVirtual,
      patient: patient
        ? {
            id: patient.id,
            userId: patient.userId,
            mrn: patient.mrn,
            firstName: patient.firstName,
            lastName: patient.lastName,
            fullName,
            dateOfBirth: patient.dateOfBirth,
            age: patient.dateOfBirth
              ? Math.max(0, new Date().getUTCFullYear() - Number(patient.dateOfBirth.slice(0, 4)))
              : null,
            gender: patient.gender,
            bloodGroup: patient.bloodGroup,
            photoUrl: patient.photoFilename
              ? `/api/v1/patients/photo/file/${patient.photoFilename}`
              : null,
            emergencyContact: patient.emergencyContact,
            insuranceSummary,
          }
        : null,
      clinicalAlerts: patient ? this.buildClinicalAlerts(patient) : [],
      preAuthorizedVaultRecords: {
        authorized: hasVaultConsent,
        sharedCount: vaultRecords.length,
        records: vaultRecords,
      },
    };
  }

  private async handleRequest(req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
    const urlObj = new URL(req.url || '/', `http://127.0.0.1:${this.port}`);
    const pathname = urlObj.pathname;
    const method = (req.method || 'GET').toUpperCase();
    const rawBody =
      method === 'GET' || method === 'HEAD' || method === 'DELETE'
        ? Buffer.alloc(0)
        : await this.readBody(req);

    const parseJsonBody = (): Record<string, unknown> => {
      if (!rawBody.length) return {};
      return JSON.parse(rawBody.toString('utf8')) as Record<string, unknown>;
    };

    // --- Contract-only fixture seeding hooks ---
    if (pathname === '/__contract/seed-legacy-appointment' && method === 'POST') {
      const body = parseJsonBody();
      const id = crypto.randomUUID();
      const apptNumber = `APT-LEG-${String(++this.seq).padStart(4, '0')}`;
      const record: AppointmentRecord = {
        id,
        appointmentNumber: apptNumber,
        patientProfileId: String(body.patientProfileId),
        doctorProfileId: String(body.doctorProfileId),
        facilityId: null,
        facilityRoomId: null,
        slotId: null,
        referralId: null,
        bookingSource: 'LEGACY_UNKNOWN',
        status: 'SCHEDULED',
        appointmentType: 'IN_PERSON',
        appointmentDate: String(body.appointmentDate),
        startTime: String(body.startTime),
        endTime: null,
        timezone: 'UTC',
        durationMinutes: null,
        reasonForVisit: null,
        notes: null,
        bookedServiceName: null,
        cancellationReason: null,
        cancelledAt: null,
        rescheduleCount: 0,
        rescheduledFromId: null,
        createdSeq: this.seq,
      };
      this.appointmentsById.set(id, record);
      return this.sendJson(res, 201, { id, appointmentNumber: apptNumber });
    }

    if (pathname === '/__contract/seed-referral-no-doctor' && method === 'POST') {
      const body = parseJsonBody();
      const id = crypto.randomUUID();
      const referralNumber = `REF-NODOC-${String(++this.seq).padStart(4, '0')}`;
      this.referralsById.set(id, {
        id,
        referralNumber,
        patientProfileId: String(body.patientId),
        referringDoctorId: null,
        receivingDoctorId: String(body.receivingDoctorId),
        receivingFacilityId: String(body.receivingFacilityId),
        status: 'PENDING',
        urgency: 'ROUTINE',
        reasonForReferral: String(body.reasonForReferral),
        specialtyRequired: 'Cardiology',
        createdAt: new Date().toISOString(),
        returnedAt: null,
        returnReason: null,
        attachmentIds: [],
        notes: [],
        history: [{ id: crypto.randomUUID(), event: 'CREATED', actorId: 'system', at: new Date().toISOString() }],
      });
      return this.sendJson(res, 201, { id, referralNumber });
    }

    if (pathname === '/__contract/expire-consent' && method === 'POST') {
      const body = parseJsonBody();
      const consent = this.consentsById.get(String(body.consentId));
      if (!consent) return this.sendError(res, 404, 'Not Found', 'Consent not found', pathname);
      consent.expiresAtMs = Date.now() - 60_000;
      consent.status = 'EXPIRED';
      return this.sendJson(res, 200, { id: consent.id, status: consent.status });
    }

    if (pathname === '/__contract/policy' && method === 'POST') {
      const body = parseJsonBody();
      if (typeof body.minNoticeHoursCancel === 'number') {
        this.minNoticeHoursCancel = body.minNoticeHoursCancel;
      }
      if (typeof body.maxReschedulesAllowed === 'number') {
        this.maxReschedulesAllowed = body.maxReschedulesAllowed;
      }
      return this.sendJson(res, 200, {
        minNoticeHoursCancel: this.minNoticeHoursCancel,
        maxReschedulesAllowed: this.maxReschedulesAllowed,
      });
    }

    if (pathname === '/__contract/clear-doctor-specialization' && method === 'POST') {
      const body = parseJsonBody();
      const doc = this.doctorsById.get(String(body.doctorProfileId || ''));
      if (!doc) return this.sendError(res, 404, 'Not Found', 'Doctor not found', pathname);
      doc.primarySpecialization = null;
      return this.sendJson(res, 200, doc);
    }

    // --- Health & Test Support ---
    if (pathname === '/api/v1/health' && method === 'GET') {
      return this.sendJson(res, 200, { status: 'ok', service: 'HVAPI Contract Reference' });
    }

    if (pathname === '/api/v1/test-support/rate-limit/reset' && method === 'POST') {
      return this.sendJson(res, 200, { reset: true });
    }

    if (pathname === '/api/v1/test-support/sms-inbox/latest' && method === 'GET') {
      const phone = urlObj.searchParams.get('phone') || '';
      const entry = this.smsInboxByPhone.get(phone);
      if (!entry) return this.sendError(res, 404, 'Not Found', 'No OTP found', pathname);
      return this.sendJson(res, 200, entry);
    }

    // --- Auth ---
    if (pathname === '/api/v1/auth/password/login' && method === 'POST') {
      const admin = Array.from(this.usersById.values()).find((u) => u.roles.includes('ADMIN'));
      if (!admin) return this.sendError(res, 401, 'Unauthorized', 'No admin', pathname);
      const accessToken = this.signJwt({ sub: admin.id, roles: admin.roles });
      return this.sendJson(res, 200, { accessToken, user: admin });
    }

    if (pathname === '/api/v1/auth/otp/request' && method === 'POST') {
      const body = parseJsonBody();
      const phone = String(body.phone || '').trim();
      const role = typeof body.role === 'string' ? body.role : undefined;
      let user = this.usersByPhone.get(phone);
      if (role === 'DOCTOR') {
        const doc = user ? this.doctorsByUserId.get(user.id) : undefined;
        if (!doc || doc.isDeleted) {
          return this.sendError(res, 404, 'Not Found', 'Doctor profile not found', pathname);
        }
      }
      if (!user) {
        user = { id: crypto.randomUUID(), phone, email: null, roles: ['PATIENT'] };
        this.usersById.set(user.id, user);
        this.usersByPhone.set(phone, user);
      }
      const challengeId = crypto.randomUUID();
      const otpCode = '123456';
      this.otpChallenges.set(challengeId, { phone, otpCode, role });
      this.smsInboxByPhone.set(phone, { to: phone, otpCode, receivedAt: new Date().toISOString() });
      return this.sendJson(res, 200, { challengeId, message: 'OTP sent' });
    }

    if (pathname === '/api/v1/auth/otp/verify' && method === 'POST') {
      const body = parseJsonBody();
      const ch = this.otpChallenges.get(String(body.challengeId || ''));
      if (!ch || ch.otpCode !== String(body.otpCode || '')) {
        return this.sendError(res, 401, 'Unauthorized', 'Invalid OTP', pathname);
      }
      const user = this.usersByPhone.get(ch.phone);
      if (!user) return this.sendError(res, 404, 'Not Found', 'User not found', pathname);
      const doctorProfile = this.doctorsByUserId.get(user.id) ?? null;
      const accessToken = this.signJwt({ sub: user.id, roles: user.roles });
      return this.sendJson(res, 200, {
        accessToken,
        refreshToken: `ref_${crypto.randomUUID()}`,
        user,
        doctorProfile,
      });
    }

    // --- All routes below require JWT ---
    const caller = this.authenticate(req);
    if (!caller) {
      return this.sendError(res, 401, 'Unauthorized', 'Authentication required', pathname);
    }
    const isAdmin = caller.roles.includes('ADMIN') || caller.roles.includes('SUPER_ADMIN');
    const callerDoctor = this.doctorsByUserId.get(caller.id) ?? null;
    const callerPatient = this.patientsByUserId.get(caller.id) ?? null;

    // --- Admin ---
    if (pathname === '/api/v1/admin/users' && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const body = parseJsonBody();
      const allowedAdminUserKeys = new Set([
        'phone',
        'email',
        'password',
        'role',
        'clinicalPracticeType',
        'status',
        'fullName',
        'firstName',
        'lastName',
        'dateOfBirth',
        'gender',
        'facilityId',
        'primarySpecialization',
        'medicalCouncil',
        'registrationNumber',
        'licenseNumber',
        'secondarySpecializations',
        'yearsOfExperience',
        'department',
        'profilePhotoUrl',
        'providerIdentifier',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedAdminUserKeys, pathname)) return;

      const roleUpper = String(body.role || 'PATIENT').toUpperCase();
      if (['DOCTOR', 'VETERINARIAN', 'DOCTOR_VET'].includes(roleUpper)) {
        const docFullName = String(
          body.fullName || [body.firstName, body.lastName].filter(Boolean).join(' '),
        ).trim();
        if (!docFullName) {
          return this.sendError(res, 400, 'Bad Request', 'Doctor full name is required', pathname);
        }
        if (!String(body.primarySpecialization || '').trim()) {
          return this.sendError(
            res,
            400,
            'Bad Request',
            'Primary specialization is required when creating a DOCTOR user',
            pathname,
          );
        }
        if (!String(body.medicalCouncil || '').trim()) {
          return this.sendError(
            res,
            400,
            'Bad Request',
            'Medical council is required when creating a DOCTOR user',
            pathname,
          );
        }
        if (!String(body.registrationNumber || '').trim()) {
          return this.sendError(
            res,
            400,
            'Bad Request',
            'Medical registration number is required when creating a DOCTOR user',
            pathname,
          );
        }
        if (!String(body.licenseNumber || '').trim()) {
          return this.sendError(
            res,
            400,
            'Bad Request',
            'Medical license number is required when creating a DOCTOR user',
            pathname,
          );
        }
        for (const d of this.doctorsById.values()) {
          if (d.registrationNumber === String(body.registrationNumber).trim()) {
            return this.sendError(res, 409, 'Conflict', 'Registration number already registered', pathname);
          }
          if (d.licenseNumber === String(body.licenseNumber).trim()) {
            return this.sendError(res, 409, 'Conflict', 'License number already registered', pathname);
          }
        }
      }

      const user: UserRecord = {
        id: crypto.randomUUID(),
        phone: String(body.phone),
        email: body.email ? String(body.email) : null,
        roles: [roleUpper],
        fullName: body.fullName ? String(body.fullName) : undefined,
      };
      this.usersById.set(user.id, user);
      this.usersByPhone.set(user.phone, user);

      let doctorProfile: DoctorProfileRecord | undefined;
      if (['DOCTOR', 'VETERINARIAN', 'DOCTOR_VET'].includes(roleUpper)) {
        doctorProfile = {
          id: crypto.randomUUID(),
          userId: user.id,
          fullName: String(body.fullName).trim(),
          primarySpecialization: String(body.primarySpecialization).trim(),
          clinicalPracticeType: String(body.clinicalPracticeType ?? 'HUMAN_HEALTHCARE'),
          medicalCouncil: String(body.medicalCouncil).trim(),
          registrationNumber: String(body.registrationNumber).trim(),
          licenseNumber: String(body.licenseNumber).trim(),
          verified: false,
          isDeleted: false,
        };
        this.doctorsById.set(doctorProfile.id, doctorProfile);
        this.doctorsByUserId.set(user.id, doctorProfile);
      }

      return this.sendJson(res, 201, {
        ...user,
        ...(doctorProfile ? { doctorProfileId: doctorProfile.id, doctorProfile } : {}),
      });
    }

    if (pathname === '/api/v1/admin/doctors' && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const body = parseJsonBody();
      if (
        !String(body.primarySpecialization || '').trim() ||
        !String(body.medicalCouncil || '').trim() ||
        !String(body.registrationNumber || '').trim() ||
        !String(body.licenseNumber || '').trim()
      ) {
        return this.sendError(res, 400, 'Bad Request', 'Doctor credentials are required', pathname);
      }
      const doc: DoctorProfileRecord = {
        id: crypto.randomUUID(),
        userId: String(body.userId),
        fullName: String(body.fullName),
        primarySpecialization: String(body.primarySpecialization).trim(),
        clinicalPracticeType: String(body.clinicalPracticeType ?? 'HUMAN_HEALTHCARE'),
        medicalCouncil: String(body.medicalCouncil).trim(),
        registrationNumber: String(body.registrationNumber).trim(),
        licenseNumber: String(body.licenseNumber).trim(),
        verified: false,
        isDeleted: false,
      };
      this.doctorsById.set(doc.id, doc);
      this.doctorsByUserId.set(doc.userId, doc);
      return this.sendJson(res, 201, doc);
    }

    let match: RegExpExecArray | null;

    if ((match = /^\/api\/v1\/doctors\/([^/]+)\/verify$/.exec(pathname)) && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const doc = this.doctorsById.get(match[1]);
      if (!doc) return this.sendError(res, 404, 'Not Found', 'Doctor not found', pathname);
      doc.verified = true;
      return this.sendJson(res, 200, doc);
    }

    if (pathname === '/api/v1/doctors/me' && method === 'GET') {
      if (!callerDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      return this.sendJson(res, 200, callerDoctor);
    }

    if (pathname === '/api/v1/doctors/me/consultation-services') {
      if (!callerDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      if (method === 'GET') {
        const list = Array.from(this.consultationServicesById.values()).filter(
          (s) => s.doctorProfileId === callerDoctor.id,
        );
        return this.sendJson(res, 200, list);
      }
      if (method === 'POST') {
        const body = parseJsonBody();
        const allowedKeys = new Set([
          'name',
          'consultationType',
          'durationMinutes',
          'price',
          'currency',
          'facilityId',
          'description',
          'preparationInstructions',
          'isActive',
        ]);
        if (this.rejectUnknownKeys(res, body, allowedKeys, pathname)) return;
        const allowedTypes = new Set([
          'IN_PERSON',
          'VIDEO',
          'AUDIO',
          'FOLLOW_UP',
          'HOME_VISIT',
          'PROCEDURE_CONSULT',
        ]);
        const cType = String(body.consultationType || '');
        if (!String(body.name || '').trim() || !allowedTypes.has(cType) || typeof body.durationMinutes !== 'number') {
          return this.sendError(res, 400, 'Bad Request', 'Invalid consultation service payload', pathname);
        }
        const svc: ConsultationServiceRecord = {
          id: crypto.randomUUID(),
          doctorProfileId: callerDoctor.id,
          facilityId: body.facilityId ? String(body.facilityId) : null,
          name: String(body.name).trim(),
          consultationType: cType,
          durationMinutes: Number(body.durationMinutes),
          price: Number(body.price ?? 0),
          currency: String(body.currency ?? 'USD'),
          isActive: body.isActive !== false,
        };
        this.consultationServicesById.set(svc.id, svc);
        return this.sendJson(res, 201, svc);
      }
    }

    if ((match = /^\/api\/v1\/doctors\/([^/]+)$/.exec(pathname)) && method === 'DELETE') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const doc = this.doctorsById.get(match[1]);
      if (doc) doc.isDeleted = true;
      return this.sendJson(res, 200, { deleted: true });
    }

    // --- Facilities & Rooms ---
    if (pathname === '/api/v1/facilities' && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const body = parseJsonBody();
      const allowedFacilityKeys = new Set([
        'name',
        'legalName',
        'registrationNumber',
        'facilityType',
        'ownershipType',
        'buildingName',
        'streetAddress',
        'city',
        'district',
        'state',
        'country',
        'pinCode',
        'latitude',
        'longitude',
        'timezone',
        'billingCurrency',
        'unconfiguredPricingPolicy',
        'phone',
        'emergencyPhone',
        'email',
        'website',
        'profilePhotoUrl',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedFacilityKeys, pathname)) return;
      if (
        !String(body.name || '').trim() ||
        !String(body.registrationNumber || '').trim() ||
        !String(body.streetAddress || '').trim() ||
        !String(body.city || '').trim() ||
        !String(body.state || '').trim() ||
        !String(body.phone || '').trim()
      ) {
        return this.sendError(res, 400, 'Bad Request', 'Missing required RegisterFacilityDto fields', pathname);
      }
      const fac: FacilityRecord = {
        id: crypto.randomUUID(),
        name: String(body.name),
        streetAddress: String(body.streetAddress),
        city: String(body.city),
        state: String(body.state),
        postalCode: body.pinCode ? String(body.pinCode) : null,
        country: body.country ? String(body.country) : null,
        phone: String(body.phone),
        timezone: String(body.timezone ?? 'UTC'),
        verified: false,
        isDeleted: false,
      };
      this.facilitiesById.set(fac.id, fac);
      return this.sendJson(res, 201, fac);
    }

    if ((match = /^\/api\/v1\/facilities\/([^/]+)\/verify$/.exec(pathname)) && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const fac = this.facilitiesById.get(match[1]);
      if (!fac) return this.sendError(res, 404, 'Not Found', 'Facility not found', pathname);
      fac.verified = true;
      return this.sendJson(res, 200, fac);
    }

    if ((match = /^\/api\/v1\/facilities\/([^/]+)\/assign-doctor$/.exec(pathname)) && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const fac = this.facilitiesById.get(match[1]);
      if (!fac || fac.isDeleted) return this.sendError(res, 404, 'Not Found', 'Facility not found', pathname);
      const body = parseJsonBody();
      const allowedAssignKeys = new Set(['doctorId', 'departmentId', 'assignmentType', 'privileges']);
      if (this.rejectUnknownKeys(res, body, allowedAssignKeys, pathname)) return;
      const docId = String(body.doctorId || '').trim();
      if (!docId || !this.doctorsById.has(docId)) {
        return this.sendError(res, 404, 'Not Found', 'Doctor not found', pathname);
      }
      const set = this.doctorFacilities.get(fac.id) ?? new Set<string>();
      set.add(docId);
      this.doctorFacilities.set(fac.id, set);
      return this.sendJson(res, 200, { facilityId: fac.id, doctorId: docId, isActive: true });
    }

    if ((match = /^\/api\/v1\/facilities\/([^/]+)\/rooms$/.exec(pathname)) && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const body = parseJsonBody();
      const allowedRoomKeys = new Set([
        'roomNumber',
        'departmentId',
        'roomName',
        'building',
        'block',
        'floor',
        'wing',
        'roomCategory',
        'capacity',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedRoomKeys, pathname)) return;
      if (!String(body.roomNumber || '').trim()) {
        return this.sendError(res, 400, 'Bad Request', 'roomNumber is required', pathname);
      }
      const room: FacilityRoomRecord = {
        id: crypto.randomUUID(),
        facilityId: match[1],
        roomNumber: String(body.roomNumber),
        floor: body.floor ? String(body.floor) : null,
        wing: body.wing ? String(body.wing) : null,
        roomType: body.roomCategory ? String(body.roomCategory) : null,
      };
      this.roomsById.set(room.id, room);
      return this.sendJson(res, 201, room);
    }

    if ((match = /^\/api\/v1\/facilities\/([^/]+)$/.exec(pathname)) && method === 'DELETE') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin required', pathname);
      const fac = this.facilitiesById.get(match[1]);
      if (fac) fac.isDeleted = true;
      return this.sendJson(res, 200, { deleted: true });
    }

    // --- Schedules & Slots ---
    if (pathname === '/api/v1/schedules' && method === 'POST') {
      const body = parseJsonBody();
      const allowedSchedKeys = new Set([
        'ownerType',
        'doctorProfileId',
        'staffId',
        'facilityId',
        'departmentId',
        'title',
        'timezone',
        'slotDurationMinutes',
        'bufferMinutes',
        'maxPatientsPerSlot',
        'effectiveFrom',
        'effectiveTo',
        'isActive',
        'notes',
        'workingHours',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedSchedKeys, pathname)) return;
      const docId = callerDoctor?.id ?? String(body.doctorProfileId || '');
      const sched: ScheduleRecord = {
        id: crypto.randomUUID(),
        doctorProfileId: docId,
        facilityId: body.facilityId ? String(body.facilityId) : null,
        timezone: String(body.timezone ?? 'UTC'),
        isActive: body.isActive !== false,
      };
      this.schedulesById.set(sched.id, sched);
      return this.sendJson(res, 201, sched);
    }

    if (pathname === '/api/v1/schedules/me/slots' && method === 'POST') {
      if (!callerDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      if (!callerDoctor.verified) {
        return this.sendError(res, 403, 'Forbidden', 'Only VERIFIED doctors can manage schedule slots', pathname);
      }
      const body = parseJsonBody();
      const allowedSlotKeys = new Set([
        'scheduleId',
        'slotDate',
        'startTime',
        'endTime',
        'durationMinutes',
        'consultationServiceId',
        'status',
        'notes',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedSlotKeys, pathname)) return;
      const slotDate = String(body.slotDate || '');
      const startTime = String(body.startTime || '');
      const svcId = String(body.consultationServiceId || '');
      if (!/^\d{4}-\d{2}-\d{2}$/.test(slotDate) || !TIME_REGEX.test(startTime) || !isValidUuid(svcId)) {
        return this.sendError(res, 400, 'Bad Request', 'slotDate, startTime, and consultationServiceId are required', pathname);
      }
      const svc = this.consultationServicesById.get(svcId);
      if (!svc) return this.sendError(res, 404, 'Not Found', 'Consultation service not found', pathname);
      if (svc.doctorProfileId !== callerDoctor.id) {
        return this.sendError(res, 403, 'Forbidden', 'Consultation service belongs to another doctor', pathname);
      }
      const doctorSchedules = Array.from(this.schedulesById.values()).filter(
        (s) => s.doctorProfileId === callerDoctor.id && s.isActive,
      );
      const sched = body.scheduleId
        ? doctorSchedules.find((s) => s.id === String(body.scheduleId))
        : doctorSchedules[0];
      if (!sched) {
        return this.sendError(res, 400, 'Bad Request', 'No active schedule configured for this doctor', pathname);
      }

      const durationMinutes = Number(body.durationMinutes ?? svc.durationMinutes);
      const endTime = body.endTime
        ? String(body.endTime)
        : minutesToTime(timeToMinutes(startTime) + durationMinutes);

      const slot: SlotRecord = {
        id: crypto.randomUUID(),
        scheduleId: sched.id,
        doctorProfileId: callerDoctor.id,
        consultationServiceId: svc.id,
        facilityId: sched.facilityId,
        slotDate,
        startTime,
        endTime,
        durationMinutes,
        timezone: sched.timezone,
        status: 'AVAILABLE',
      };
      this.slotsById.set(slot.id, slot);
      return this.sendJson(res, 201, slot);
    }

    if ((match = /^\/api\/v1\/schedules\/doctor\/([^/]+)\/availability$/.exec(pathname)) && method === 'GET') {
      const docId = match[1];
      const slots = Array.from(this.slotsById.values()).filter(
        (s) =>
          s.doctorProfileId === docId &&
          s.status === 'AVAILABLE' &&
          !this.isSlotOverlapping(docId, s.slotDate, s.startTime, s.durationMinutes),
      );
      return this.sendJson(res, 200, { slots });
    }

    // --- Patients ---
    if (pathname === '/api/v1/patients/register' && method === 'POST') {
      const body = parseJsonBody();
      if (this.rejectUnknownKeys(res, body, new Set<string>(), pathname)) return;
      const existing = this.patientsByUserId.get(caller.id);
      if (existing) {
        return this.sendError(res, 400, 'Bad Request', 'Patient profile already registered for this user', pathname);
      }
      const id = crypto.randomUUID();
      const mrn = `PT-${Date.now()}-${String(++this.seq).padStart(4, '0')}`;
      const p: PatientProfileRecord = {
        id,
        userId: caller.id,
        mrn,
        firstName: null,
        lastName: null,
        dateOfBirth: null,
        gender: null,
        bloodGroup: null,
        photoFilename: null,
        photoBytes: null,
        photoContentType: null,
        knownAllergies: [],
        chronicConditions: [],
        disabilities: [],
        emergencyContact: null,
        isDeleted: false,
      };
      this.patientsById.set(id, p);
      this.patientsByUserId.set(caller.id, p);
      return this.sendJson(res, 201, {
        profileId: p.id,
        patientNumber: mrn,
        status: 'DRAFT',
        onboardingStep: 1,
      });
    }

    if (pathname === '/api/v1/patients/me/basic' && method === 'PATCH') {
      if (!callerPatient) return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);
      const body = parseJsonBody();
      const allowedBasicKeys = new Set([
        'firstName',
        'lastName',
        'dateOfBirth',
        'gender',
        'bloodGroup',
        'nationality',
        'occupation',
        'maritalStatus',
        'languages',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedBasicKeys, pathname)) return;
      if (body.firstName !== undefined) callerPatient.firstName = String(body.firstName);
      if (body.lastName !== undefined) callerPatient.lastName = String(body.lastName);
      if (body.dateOfBirth !== undefined) callerPatient.dateOfBirth = String(body.dateOfBirth);
      if (body.gender !== undefined) callerPatient.gender = String(body.gender);
      if (body.bloodGroup !== undefined) callerPatient.bloodGroup = String(body.bloodGroup);
      return this.sendJson(res, 200, callerPatient);
    }

    if (pathname === '/api/v1/patients/me/medical-summary' && method === 'PATCH') {
      if (!callerPatient) return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);
      const body = parseJsonBody();
      const allowedMedKeys = new Set([
        'bloodGroup',
        'knownAllergies',
        'chronicConditions',
        'disabilities',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedMedKeys, pathname)) return;
      if (Array.isArray(body.knownAllergies)) {
        callerPatient.knownAllergies = body.knownAllergies.map(String);
      }
      if (Array.isArray(body.chronicConditions)) {
        callerPatient.chronicConditions = body.chronicConditions.map(String);
      }
      if (Array.isArray(body.disabilities)) {
        callerPatient.disabilities = body.disabilities.map(String);
      }
      return this.sendJson(res, 200, callerPatient);
    }

    if (pathname === '/api/v1/patients/onboarding/emergency-contact' && method === 'PUT') {
      if (!callerPatient) return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);
      const body = parseJsonBody();
      const allowedEcKeys = new Set(['name', 'relationship', 'phone']);
      if (this.rejectUnknownKeys(res, body, allowedEcKeys, pathname)) return;
      callerPatient.emergencyContact = {
        name: String(body.name),
        relationship: body.relationship ? String(body.relationship) : null,
        phone: body.phone ? String(body.phone) : null,
      };
      return this.sendJson(res, 200, callerPatient.emergencyContact);
    }

    if (pathname === '/api/v1/patients/me/photo' && method === 'POST') {
      if (!callerPatient) return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);
      const parsed = this.parseMultipart(rawBody, req.headers['content-type'] || '');
      if (!parsed.file) return this.sendError(res, 400, 'Bad Request', 'Missing photo file', pathname);
      const extMatch = /\.(png|jpe?g|webp)$/i.exec(parsed.file.filename);
      const ext = extMatch ? extMatch[1].toLowerCase() : 'png';
      const safeName = `patient-${callerPatient.id}-${Date.now()}-${crypto.randomBytes(4).toString('hex')}.${ext}`;
      callerPatient.photoFilename = safeName;
      callerPatient.photoBytes = parsed.file.bytes;
      callerPatient.photoContentType = parsed.file.contentType;
      return this.sendJson(res, 200, {
        photoUrl: `/api/v1/patients/photo/file/${safeName}`,
      });
    }

    if (
      (match = /^\/api\/v1\/patients\/(?:me\/)?photo\/file\/([^/]+)$/.exec(pathname)) &&
      method === 'GET'
    ) {
      const filename = decodeURIComponent(match[1]);
      const target = Array.from(this.patientsById.values()).find(
        (p) => p.photoFilename === filename,
      );
      if (!target || !target.photoBytes) {
        return this.sendError(res, 404, 'Not Found', 'Photo not found', pathname);
      }
      const allowed =
        isAdmin ||
        (callerPatient && callerPatient.id === target.id) ||
        (callerDoctor && this.hasDoctorPatientAccess(callerDoctor.id, target.id));
      if (!allowed) {
        return this.sendError(res, 403, 'Forbidden', 'Unauthorized patient photo access', pathname);
      }
      res.writeHead(200, { 'Content-Type': target.photoContentType || 'image/png' });
      res.end(target.photoBytes);
      return;
    }

    if (pathname === '/api/v1/patients/me' && method === 'DELETE') {
      if (callerPatient) callerPatient.isDeleted = true;
      return this.sendJson(res, 200, { deleted: true });
    }

    // --- Insurance Cards ---
    if ((match = /^\/api\/v1\/patients\/([^/]+)\/insurance-cards$/.exec(pathname))) {
      const patientId = match[1];
      const patient = this.patientsById.get(patientId);
      if (!patient) return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);

      if (method === 'POST') {
        if (!isAdmin && callerPatient?.id !== patientId) {
          return this.sendError(res, 403, 'Forbidden', 'Forbidden', pathname);
        }
        const body = parseJsonBody();
        const allowedPolicyKeys = new Set([
          'providerName',
          'providerId',
          'planId',
          'policyNumber',
          'groupNumber',
          'memberName',
          'insuranceType',
          'isPrimary',
          'attachmentId',
          'documentUrl',
          'documentName',
          'documentMimeType',
          'backAttachmentId',
          'backDocumentUrl',
          'backDocumentName',
          'backDocumentMimeType',
          'status',
          'coverageDetails',
          'startDate',
          'expiryDate',
          'copayAmount',
          'deductibleAmount',
          'maxLimit',
          'preAuthRequired',
          'secondaryProvider',
          'secondaryPolicyNumber',
          'secondaryCoverage',
          'beneficiaries',
        ]);
        if (this.rejectUnknownKeys(res, body, allowedPolicyKeys, pathname)) return;
        if (!String(body.providerName || '').trim() || !String(body.policyNumber || '').trim()) {
          return this.sendError(res, 400, 'Bad Request', 'providerName and policyNumber are required', pathname);
        }
        const card: InsuranceCardRecord = {
          id: crypto.randomUUID(),
          patientProfileId: patientId,
          providerName: String(body.providerName),
          policyNumber: String(body.policyNumber),
          status: String(body.status ?? 'ACTIVE'),
          verificationStatus: 'PENDING',
          isPrimary: body.isPrimary !== false,
          isDeleted: false,
        };
        this.insuranceCardsById.set(card.id, card);
        return this.sendJson(res, 201, card);
      }

      if (method === 'GET') {
        const allowed =
          isAdmin ||
          callerPatient?.id === patientId ||
          (callerDoctor && this.hasDoctorPatientAccess(callerDoctor.id, patientId));
        if (!allowed) {
          return this.sendError(res, 403, 'Forbidden', 'Unauthorized insurance access', pathname);
        }
        const cards = Array.from(this.insuranceCardsById.values()).filter(
          (c) => c.patientProfileId === patientId && !c.isDeleted && c.status !== 'ARCHIVED',
        );
        return this.sendJson(res, 200, cards);
      }
    }

    if ((match = /^\/api\/v1\/insurance-cards\/([^/]+)$/.exec(pathname))) {
      const card = this.insuranceCardsById.get(match[1]);
      if (!card || card.isDeleted) {
        return this.sendError(res, 404, 'Not Found', 'Insurance card not found', pathname);
      }
      const allowed =
        isAdmin ||
        callerPatient?.id === card.patientProfileId ||
        (callerDoctor && this.hasDoctorPatientAccess(callerDoctor.id, card.patientProfileId));
      if (!allowed) {
        return this.sendError(res, 403, 'Forbidden', 'Unauthorized insurance card access', pathname);
      }
      if (method === 'GET') return this.sendJson(res, 200, card);
      if (method === 'PUT') {
        const body = parseJsonBody();
        if (body.status) card.status = String(body.status);
        return this.sendJson(res, 200, card);
      }
      if (method === 'DELETE') {
        card.isDeleted = true;
        return this.sendJson(res, 200, { deleted: true });
      }
    }

    // --- Doctor Patient Profile, Clinical Alerts, Vault ---
    if ((match = /^\/api\/v1\/doctors\/patients\/([^/]+)\/clinical-alerts$/.exec(pathname)) && method === 'PATCH') {
      const patientId = match[1];
      if (!callerDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      if (this.getDoctorActiveFacilityIds(callerDoctor.id).length === 0) {
        return this.sendError(res, 403, 'Forbidden', 'Active healthcare facility affiliation required', pathname);
      }
      if (!this.hasDoctorPatientAccess(callerDoctor.id, patientId)) {
        return this.sendError(res, 403, 'Forbidden', 'No active care relationship with patient', pathname);
      }
      const patient = this.patientsById.get(patientId);
      if (!patient) return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);
      const body = parseJsonBody();
      if (Array.isArray(body.knownAllergies)) patient.knownAllergies = body.knownAllergies.map(String);
      if (Array.isArray(body.chronicConditions)) patient.chronicConditions = body.chronicConditions.map(String);
      if (Array.isArray(body.disabilities)) patient.disabilities = body.disabilities.map(String);
      return this.sendJson(res, 200, {
        clinicalAlerts: this.buildClinicalAlerts(patient),
      });
    }

    if ((match = /^\/api\/v1\/doctors\/patients\/([^/]+)\/medical-records$/.exec(pathname)) && method === 'GET') {
      const patientId = match[1];
      if (!callerDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      if (!this.hasActiveVaultConsent(callerDoctor.id, patientId)) {
        return this.sendError(res, 403, 'Forbidden', 'No active patient vault consent for doctor', pathname);
      }
      const recs = Array.from(this.medicalRecordsById.values()).filter(
        (r) => r.patientProfileId === patientId && !r.isDeleted,
      );
      return this.sendJson(res, 200, recs);
    }

    if ((match = /^\/api\/v1\/doctors\/patients\/([^/]+)$/.exec(pathname)) && method === 'GET') {
      const patientId = match[1];
      if (!callerDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      if (this.getDoctorActiveFacilityIds(callerDoctor.id).length === 0) {
        return this.sendError(res, 403, 'Forbidden', 'Active healthcare facility affiliation required', pathname);
      }
      if (!this.hasDoctorPatientAccess(callerDoctor.id, patientId)) {
        return this.sendError(res, 403, 'Forbidden', 'No active care relationship with patient', pathname);
      }
      const p = this.patientsById.get(patientId);
      if (!p) return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);
      return this.sendJson(res, 200, {
        id: p.id,
        userId: p.userId,
        mrn: p.mrn,
        firstName: p.firstName,
        lastName: p.lastName,
        fullName: [p.firstName, p.lastName].filter(Boolean).join(' ').trim(),
        dateOfBirth: p.dateOfBirth,
        gender: p.gender,
        bloodGroup: p.bloodGroup,
        photoUrl: p.photoFilename ? `/api/v1/patients/photo/file/${p.photoFilename}` : null,
        emergencyContact: p.emergencyContact,
        clinicalAlerts: this.buildClinicalAlerts(p),
      });
    }

    // --- Medical Records, Attachments & Consents ---
    if (pathname === '/api/v1/medical-records' && method === 'POST') {
      if (!callerPatient) return this.sendError(res, 403, 'Forbidden', 'Patient required', pathname);
      const body = parseJsonBody();
      const allowedRecordKeys = new Set([
        'title',
        'patientProfileId',
        'patientId',
        'chiefComplaint',
        'clinicalNotes',
        'treatmentPlan',
        'followUpInstructions',
        'category',
        'subCategory',
        'status',
        'encounter',
        'diagnoses',
        'vitalSigns',
        'procedures',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedRecordKeys, pathname)) return;
      if (!String(body.title || '').trim()) {
        return this.sendError(res, 400, 'Bad Request', 'title is required', pathname);
      }
      const category = String(body.category ?? 'GENERAL_MEDICAL');
      const rec: MedicalRecordItem = {
        id: crypto.randomUUID(),
        patientProfileId: callerPatient.id,
        title: String(body.title),
        category,
        recordType: category,
        recordedAt: new Date().toISOString(),
        chiefComplaint: body.chiefComplaint ? String(body.chiefComplaint) : null,
        clinicalNotes: body.clinicalNotes ? String(body.clinicalNotes) : null,
        summary: body.clinicalNotes ? String(body.clinicalNotes) : (body.chiefComplaint ? String(body.chiefComplaint) : null),
        attachmentIds: [],
        isDeleted: false,
      };
      this.medicalRecordsById.set(rec.id, rec);
      return this.sendJson(res, 201, rec);
    }

    if ((match = /^\/api\/v1\/medical-records\/([^/]+)\/attachments$/.exec(pathname)) && method === 'POST') {
      const rec = this.medicalRecordsById.get(match[1]);
      if (!rec || rec.isDeleted) return this.sendError(res, 404, 'Not Found', 'Record not found', pathname);
      const contentType = req.headers['content-type'] || '';
      if (!contentType.toLowerCase().includes('multipart/form-data')) {
        return this.sendError(
          res,
          400,
          'Bad Request',
          'Multipart file or full CreateAttachmentDto metadata required',
          pathname,
        );
      }
      const parsed = this.parseMultipart(rawBody, contentType);
      if (!parsed.file) return this.sendError(res, 400, 'Bad Request', 'Missing file', pathname);
      if (!isAdmin && callerPatient?.id !== rec.patientProfileId) {
        if (!callerDoctor || !this.hasDoctorPatientAccess(callerDoctor.id, rec.patientProfileId)) {
          return this.sendError(res, 403, 'Forbidden', 'Forbidden', pathname);
        }
      }
      const safeOriginal = parsed.file.filename.replace(/[^a-zA-Z0-9_.-]/g, '_');
      const fileName = `att-${rec.patientProfileId}-${Date.now()}-${safeOriginal}`;
      const att: AttachmentRecord = {
        id: crypto.randomUUID(),
        medicalRecordId: rec.id,
        patientProfileId: rec.patientProfileId,
        fileName,
        originalName: safeOriginal,
        fileType: parsed.fields.category || 'OTHER',
        mimeType: parsed.file.contentType,
        bytes: parsed.file.bytes,
      };
      this.attachmentsById.set(att.id, att);
      this.attachmentsByFilename.set(att.fileName, att);
      rec.attachmentIds.push(att.id);
      return this.sendJson(res, 201, {
        id: att.id,
        medicalRecordId: rec.id,
        patientProfileId: rec.patientProfileId,
        fileName: att.fileName,
        originalName: att.originalName,
        mimeType: att.mimeType,
        storageUrl: `/api/v1/attachments/file/${att.fileName}`,
      });
    }

    if ((match = /^\/api\/v1\/medical-records\/([^/]+)$/.exec(pathname))) {
      const rec = this.medicalRecordsById.get(match[1]);
      if (!rec || rec.isDeleted) {
        return this.sendError(res, 404, 'Not Found', 'Medical record not found', pathname);
      }
      if (method === 'GET') {
        const allowed =
          isAdmin ||
          callerPatient?.id === rec.patientProfileId ||
          (callerDoctor && this.hasActiveVaultConsent(callerDoctor.id, rec.patientProfileId));
        if (!allowed) {
          return this.sendError(res, 403, 'Forbidden', 'No active vault consent for this record', pathname);
        }
        return this.sendJson(res, 200, rec);
      }
      if (method === 'DELETE') {
        // Real MedicalRecordService.softDeleteRecord requires owning patient (resolveProfile(userId))
        if (!callerPatient || callerPatient.id !== rec.patientProfileId) {
          return this.sendError(res, 403, 'Forbidden', 'Only owning patient may delete medical record', pathname);
        }
        rec.isDeleted = true;
        return this.sendJson(res, 200, { message: 'Medical record soft-deleted successfully' });
      }
    }

    if (pathname === '/api/v1/attachments' && method === 'POST') {
      const parsed = this.parseMultipart(rawBody, req.headers['content-type'] || '');
      if (!parsed.file) return this.sendError(res, 400, 'Bad Request', 'Missing file', pathname);
      const targetPatientId = parsed.fields.patientProfileId || callerPatient?.id || '';
      if (!targetPatientId) {
        return this.sendError(res, 400, 'Bad Request', 'patientProfileId is required', pathname);
      }
      if (callerPatient && callerPatient.id !== targetPatientId && !isAdmin) {
        return this.sendError(res, 403, 'Forbidden', 'Patients may only upload attachments for their own profile', pathname);
      }
      if (callerDoctor && !isAdmin && !this.hasDoctorPatientAccess(callerDoctor.id, targetPatientId)) {
        return this.sendError(res, 403, 'Forbidden', 'Access denied: Doctor not authorized for patient', pathname);
      }
      const safeOriginal = parsed.file.filename.replace(/[^a-zA-Z0-9_.-]/g, '_');
      const fileName = `att-${targetPatientId}-${Date.now()}-${safeOriginal}`;
      const att: AttachmentRecord = {
        id: crypto.randomUUID(),
        medicalRecordId: null,
        patientProfileId: targetPatientId,
        fileName,
        originalName: safeOriginal,
        fileType: parsed.fields.category || 'DOCUMENT',
        mimeType: parsed.file.contentType,
        bytes: parsed.file.bytes,
      };
      this.attachmentsById.set(att.id, att);
      this.attachmentsByFilename.set(att.fileName, att);
      return this.sendJson(res, 201, {
        id: att.id,
        fileName: att.fileName,
        originalName: att.originalName,
        mimeType: att.mimeType,
        storageUrl: `/api/v1/attachments/file/${att.fileName}`,
        url: `/api/v1/attachments/file/${att.fileName}`,
      });
    }

    if ((match = /^\/api\/v1\/attachments\/([^/]+)\/download-url$/.exec(pathname)) && method === 'GET') {
      const att = this.attachmentsById.get(match[1]);
      if (!att) return this.sendError(res, 404, 'Not Found', 'Attachment not found', pathname);
      const allowed =
        isAdmin ||
        callerPatient?.id === att.patientProfileId ||
        (callerDoctor && this.hasActiveVaultConsent(callerDoctor.id, att.patientProfileId));
      if (!allowed) {
        return this.sendError(res, 403, 'Forbidden', 'Unauthorized attachment access', pathname);
      }
      return this.sendJson(res, 200, {
        url: `/api/v1/attachments/file/${att.fileName}`,
      });
    }

    if ((match = /^\/api\/v1\/attachments\/file\/([^/]+)$/.exec(pathname)) && method === 'GET') {
      const decodedName = decodeURIComponent(match[1]);
      if (!/^att-[a-zA-Z0-9_.-]+$/i.test(decodedName)) {
        return this.sendError(res, 400, 'Bad Request', 'Invalid filename format or path traversal attempt detected', pathname);
      }
      const att = this.attachmentsByFilename.get(decodedName);
      if (!att) return this.sendError(res, 404, 'Not Found', 'Attachment not found', pathname);
      const allowed =
        isAdmin ||
        callerPatient?.id === att.patientProfileId ||
        (callerDoctor && this.hasActiveVaultConsent(callerDoctor.id, att.patientProfileId));
      if (!allowed) {
        return this.sendError(res, 403, 'Forbidden', 'Unauthorized attachment file access', pathname);
      }
      res.writeHead(200, { 'Content-Type': att.mimeType });
      res.end(att.bytes);
      return;
    }

    if (pathname === '/api/v1/security/consents' && method === 'POST') {
      const body = parseJsonBody();
      const allowedConsentKeys = new Set([
        'patientId',
        'consentType',
        'purpose',
        'authorizedDoctorId',
        'authorizedFacilityId',
        'accessScope',
        'expiresAt',
        'evidenceReference',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedConsentKeys, pathname)) return;
      const targetPatientId = String(body.patientId || callerPatient?.id || '');
      if (!isAdmin && callerPatient?.id !== targetPatientId) {
        return this.sendError(res, 403, 'Forbidden', 'Forbidden', pathname);
      }
      const expMs = typeof body.expiresAt === 'string' ? Date.parse(body.expiresAt) : null;
      const isExpired = expMs !== null && Number.isFinite(expMs) && expMs <= Date.now();
      const consent: ConsentRecord = {
        id: crypto.randomUUID(),
        patientProfileId: targetPatientId,
        consentType: String(body.consentType ?? 'DATA_SHARING'),
        purpose: String(body.purpose ?? 'Visit data sharing'),
        authorizedDoctorId: body.authorizedDoctorId ? String(body.authorizedDoctorId) : null,
        accessScope: String(body.accessScope ?? 'ALL'),
        status: isExpired ? 'EXPIRED' : 'GRANTED',
        expiresAtMs: expMs && Number.isFinite(expMs) ? expMs : null,
        revokedAt: null,
      };
      this.consentsById.set(consent.id, consent);
      return this.sendJson(res, 201, consent);
    }

    if ((match = /^\/api\/v1\/security\/consents\/([^/]+)\/withdraw$/.exec(pathname)) && method === 'POST') {
      const consent = this.consentsById.get(match[1]);
      if (!consent) return this.sendError(res, 404, 'Not Found', 'Consent not found', pathname);
      if (!isAdmin && callerPatient?.id !== consent.patientProfileId) {
        return this.sendError(res, 403, 'Forbidden', 'Forbidden', pathname);
      }
      consent.status = 'WITHDRAWN';
      consent.revokedAt = new Date().toISOString();
      return this.sendJson(res, 200, consent);
    }

    // --- Referrals ---
    if (pathname === '/api/v1/referrals' && method === 'POST') {
      if (!callerDoctor && !isAdmin) {
        return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      }
      const body = parseJsonBody();
      const allowedReferralKeys = new Set([
        'patientId',
        'receivingFacilityId',
        'referringFacilityId',
        'referringDoctorId',
        'receivingDoctorId',
        'medicalRecordId',
        'accessScope',
        'referralType',
        'priority',
        'reasonForReferral',
        'clinicalSummary',
        'specialtyRequired',
        'expiresAt',
        'attachmentIds',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedReferralKeys, pathname)) return;

      const receivingFacilityId = String(body.receivingFacilityId || '').trim();
      if (!receivingFacilityId || !this.facilitiesById.has(receivingFacilityId)) {
        return this.sendError(res, 404, 'Not Found', 'Receiving facility not found', pathname);
      }
      const receivingDoctorId = body.receivingDoctorId ? String(body.receivingDoctorId) : null;
      if (receivingDoctorId && !this.isDoctorAffiliatedWithFacility(receivingDoctorId, receivingFacilityId)) {
        return this.sendError(
          res,
          400,
          'Bad Request',
          'Receiving doctor is not actively affiliated with the receiving facility',
          pathname,
        );
      }
      if (callerDoctor && !isAdmin) {
        const activeFacs = this.getDoctorActiveFacilityIds(callerDoctor.id);
        if (activeFacs.length === 0) {
          return this.sendError(
            res,
            403,
            'Forbidden',
            'Active healthcare facility affiliation is required to create referrals',
            pathname,
          );
        }
      }

      const id = crypto.randomUUID();
      const referralNumber = `REF-E2E-${String(++this.seq).padStart(4, '0')}`;
      const ref: ReferralRecord = {
        id,
        referralNumber,
        patientProfileId: String(body.patientId),
        referringDoctorId: body.referringDoctorId
          ? String(body.referringDoctorId)
          : (isAdmin ? null : callerDoctor?.id ?? null),
        receivingDoctorId,
        receivingFacilityId,
        status: 'SUBMITTED',
        urgency: body.priority ? String(body.priority) : 'URGENT',
        reasonForReferral: String(body.reasonForReferral),
        specialtyRequired: body.specialtyRequired ? String(body.specialtyRequired) : null,
        createdAt: new Date().toISOString(),
        returnedAt: null,
        returnReason: null,
        attachmentIds: Array.isArray(body.attachmentIds) ? body.attachmentIds.map(String) : [],
        notes: [],
        history: [{ id: crypto.randomUUID(), event: 'CREATED', actorId: caller.id, at: new Date().toISOString() }],
      };
      this.referralsById.set(id, ref);
      return this.sendJson(res, 201, ref);
    }

    if (pathname === '/api/v1/referrals/dashboard/stats' && method === 'GET') {
      if (!callerDoctor && !isAdmin) {
        return this.sendError(res, 403, 'Forbidden', 'Doctor or Admin role required', pathname);
      }
      const relevant = Array.from(this.referralsById.values()).filter(
        (r) =>
          isAdmin ||
          (callerDoctor &&
            (r.referringDoctorId === callerDoctor.id || r.receivingDoctorId === callerDoctor.id)),
      );
      return this.sendJson(res, 200, {
        total: relevant.length,
        pending: relevant.filter((r) => r.status === 'PENDING' || r.status === 'SUBMITTED').length,
      });
    }

    if ((match = /^\/api\/v1\/referrals\/([^/]+)(?:\/(status|notes|attachments|history))?$/.exec(pathname))) {
      const refId = match[1];
      const sub = match[2];
      if (!isValidUuid(refId)) {
        return this.sendError(res, 400, 'Bad Request', 'Invalid referral UUID', pathname);
      }
      const ref = this.referralsById.get(refId);
      if (!ref) return this.sendError(res, 404, 'Not Found', 'Referral not found', pathname);

      const allowed =
        isAdmin ||
        callerPatient?.id === ref.patientProfileId ||
        (callerDoctor &&
          (ref.referringDoctorId === callerDoctor.id || ref.receivingDoctorId === callerDoctor.id));
      if (!allowed) {
        return this.sendError(res, 403, 'Forbidden', 'Unauthorized referral access', pathname);
      }

      if (!sub && method === 'GET') {
        const refDoc = ref.referringDoctorId ? this.doctorsById.get(ref.referringDoctorId) ?? null : null;
        return this.sendJson(res, 200, {
          ...ref,
          referringDoctor: refDoc
            ? {
                id: refDoc.id,
                fullName: refDoc.fullName,
                primarySpecialization: refDoc.primarySpecialization,
              }
            : null,
          attachments: ref.attachmentIds
            .map((aid) => this.attachmentsById.get(aid))
            .filter((a): a is AttachmentRecord => Boolean(a))
            .map((a) => ({
              id: a.id,
              fileName: a.fileName,
              originalName: a.originalName,
              fileType: a.fileType,
              mimeType: a.mimeType,
            })),
        });
      }
      if (sub === 'status' && (method === 'PUT' || method === 'PATCH')) {
        if (!callerDoctor && !isAdmin) {
          return this.sendError(res, 403, 'Forbidden', 'Doctor required', pathname);
        }
        ref.status = String(parseJsonBody().status);
        ref.history.push({ id: crypto.randomUUID(), event: `STATUS_${ref.status}`, actorId: caller.id, at: new Date().toISOString() });
        return this.sendJson(res, 200, ref);
      }
      if (sub === 'notes') {
        if (method === 'GET') return this.sendJson(res, 200, ref.notes);
        if (method === 'POST') {
          const body = parseJsonBody();
          const note = {
            id: crypto.randomUUID(),
            noteText: String(body.noteText),
            isPrivate: Boolean(body.isPrivate),
            authorId: caller.id,
            createdAt: new Date().toISOString(),
          };
          ref.notes.push(note);
          return this.sendJson(res, 201, note);
        }
      }
      if (sub === 'attachments' && method === 'GET') {
        const atts = ref.attachmentIds
          .map((aid) => this.attachmentsById.get(aid))
          .filter((a): a is AttachmentRecord => Boolean(a))
          .map((a) => ({
            id: a.id,
            referralId: ref.id,
            attachmentId: a.id,
            fileName: a.fileName,
            originalName: a.originalName,
            fileType: a.fileType,
            mimeType: a.mimeType,
          }));
        return this.sendJson(res, 200, atts);
      }
      if (sub === 'history' && method === 'GET') {
        return this.sendJson(res, 200, ref.history);
      }
    }

    // --- Appointments ---
    if (pathname === '/api/v1/appointments' && method === 'POST') {
      const body = parseJsonBody();
      const allowedCreateApptKeys = new Set([
        'patientProfileId',
        'doctorProfileId',
        'facilityId',
        'scheduleId',
        'slotId',
        'consultationServiceId',
        'petId',
        'appointmentDate',
        'startTime',
        'endTime',
        'durationMinutes',
        'type',
        'reason',
        'notes',
        'treatmentOfferId',
        'holdId',
        'referralId',
        'facilityRoomId',
      ]);
      if (this.rejectUnknownKeys(res, body, allowedCreateApptKeys, pathname)) return;

      const patientProfileId = body.patientProfileId
        ? String(body.patientProfileId)
        : callerPatient?.id ?? '';
      const doctorProfileId = String(body.doctorProfileId || '');
      const appointmentDate = String(body.appointmentDate || '').slice(0, 10);
      const startTime = String(body.startTime || '');
      if (!patientProfileId || !doctorProfileId || !appointmentDate || !TIME_REGEX.test(startTime)) {
        return this.sendError(res, 400, 'Bad Request', 'Invalid appointment booking payload', pathname);
      }

      let bookedServiceName: string | null = null;
      let durationMinutes = typeof body.durationMinutes === 'number' ? body.durationMinutes : 15;
      let resolvedType = (body.type as AppointmentRecord['appointmentType']) ?? 'IN_PERSON';
      let resolvedFacilityId: string | null = body.facilityId ? String(body.facilityId) : null;

      if (body.consultationServiceId) {
        const svc = this.consultationServicesById.get(String(body.consultationServiceId));
        if (!svc) {
          return this.sendError(res, 404, 'Not Found', 'Consultation service not found', pathname);
        }
        if (svc.doctorProfileId !== doctorProfileId) {
          return this.sendError(res, 400, 'Bad Request', 'Consultation service does not belong to doctor', pathname);
        }
        bookedServiceName = svc.name;
        durationMinutes = svc.durationMinutes;
        resolvedType = svc.consultationType as AppointmentRecord['appointmentType'];
        if (!resolvedFacilityId && svc.facilityId) {
          resolvedFacilityId = svc.facilityId;
        }
      }

      const endTime = body.endTime
        ? String(body.endTime)
        : minutesToTime(timeToMinutes(startTime) + durationMinutes);

      // Referral linkage check
      let bookingSource: 'DIRECT' | 'REFERRAL' = 'DIRECT';
      let referralId: string | null = null;
      if (body.referralId !== undefined && body.referralId !== null && String(body.referralId).trim() !== '') {
        const refIdStr = String(body.referralId);
        if (!isValidUuid(refIdStr)) {
          return this.sendError(res, 400, 'Bad Request', 'Invalid referralId UUID', pathname);
        }
        const ref = this.referralsById.get(refIdStr);
        if (!ref) {
          return this.sendError(res, 404, 'Not Found', 'Referenced referral not found', pathname);
        }
        if (ref.patientProfileId !== patientProfileId) {
          return this.sendError(res, 403, 'Forbidden', 'Referral belongs to a different patient', pathname);
        }
        bookingSource = 'REFERRAL';
        referralId = ref.id;
      }

      // Overlap check (includes RESCHEDULED active appointments)
      if (this.isSlotOverlapping(doctorProfileId, appointmentDate, startTime, durationMinutes)) {
        return this.sendError(res, 409, 'Conflict', 'Doctor time slot is already booked', pathname);
      }

      const facility = resolvedFacilityId ? this.facilitiesById.get(resolvedFacilityId) ?? null : null;
      const docSchedule = Array.from(this.schedulesById.values()).find(
        (s) => s.doctorProfileId === doctorProfileId && s.isActive,
      );
      const timezone = String(facility?.timezone ?? docSchedule?.timezone ?? 'UTC');

      if (body.slotId) {
        const slot = this.slotsById.get(String(body.slotId));
        if (slot) slot.status = 'BOOKED';
      }

      const appt: AppointmentRecord = {
        id: crypto.randomUUID(),
        appointmentNumber: `APT-E2E-${String(++this.seq).padStart(4, '0')}`,
        patientProfileId,
        doctorProfileId,
        facilityId: resolvedFacilityId,
        facilityRoomId: body.facilityRoomId ? String(body.facilityRoomId) : null,
        slotId: body.slotId ? String(body.slotId) : null,
        referralId,
        bookingSource,
        status: 'SCHEDULED',
        appointmentType: resolvedType,
        appointmentDate,
        startTime,
        endTime,
        timezone,
        durationMinutes,
        reasonForVisit: body.reason !== undefined ? (body.reason === null ? null : String(body.reason)) : null,
        notes: body.notes !== undefined ? (body.notes === null ? null : String(body.notes)) : null,
        bookedServiceName,
        cancellationReason: null,
        cancelledAt: null,
        rescheduleCount: 0,
        rescheduledFromId: null,
        createdSeq: this.seq,
      };
      this.appointmentsById.set(appt.id, appt);
      return this.sendJson(res, 201, this.serializeAppointment(appt, caller));
    }

    if (
      (pathname === '/api/v1/appointments/my/doctor' ||
        pathname === '/api/v1/appointments/doctor/my-appointments' ||
        pathname === '/api/v1/appointments/doctor/me') &&
      method === 'GET'
    ) {
      if (!callerDoctor) {
        return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      }
      const page = Math.max(1, Number(urlObj.searchParams.get('page') || 1));
      const limit = Math.max(1, Math.min(100, Number(urlObj.searchParams.get('limit') || 20)));
      const statusFilter = urlObj.searchParams.get('status');

      const all = Array.from(this.appointmentsById.values())
        .filter((a) => a.doctorProfileId === callerDoctor.id && (!statusFilter || a.status === statusFilter))
        .sort((a, b) => a.createdSeq - b.createdSeq);
      const startIdx = (page - 1) * limit;
      const items = all.slice(startIdx, startIdx + limit).map((a) => this.serializeAppointment(a, caller));
      return this.sendJson(res, 200, {
        items,
        total: all.length,
        page,
        limit,
      });
    }

    if ((match = /^\/api\/v1\/appointments\/holds\/([^/]+)$/.exec(pathname))) {
      const hold = this.holdsById.get(match[1]);
      if (!callerDoctor && !isAdmin) {
        return this.sendError(res, 403, 'Forbidden', 'Unauthorized hold access', pathname);
      }
      if (!hold) return this.sendError(res, 404, 'Not Found', 'Hold not found', pathname);
      if (callerDoctor && hold.doctorProfileId !== callerDoctor.id && !isAdmin) {
        return this.sendError(res, 403, 'Forbidden', 'Hold belongs to another doctor', pathname);
      }
      return this.sendJson(res, 200, hold);
    }

    if (
      (match = /^\/api\/v1\/appointments\/([^/]+)(?:\/(cancel|reschedule|status|readiness|check-in|cath-lab-checklist))?$/.exec(
        pathname,
      ))
    ) {
      const apptId = match[1];
      const action = match[2];
      if (!isValidUuid(apptId)) {
        return this.sendError(res, 400, 'Bad Request', 'Invalid appointment UUID', pathname);
      }
      const appt = this.appointmentsById.get(apptId);
      if (!appt) {
        return this.sendError(res, 404, 'Not Found', 'Appointment not found', pathname);
      }

      const isOwningDoctor = callerDoctor?.id === appt.doctorProfileId;
      const isOwningPatient = callerPatient?.id === appt.patientProfileId;

      if (!isAdmin && !isOwningDoctor && !isOwningPatient) {
        return this.sendError(res, 403, 'Forbidden', 'Unauthorized appointment access', pathname);
      }

      if (!action && method === 'GET') {
        return this.sendJson(res, 200, this.serializeAppointment(appt, caller));
      }

      if (action === 'cancel' && (method === 'PUT' || method === 'PATCH')) {
        const body = parseJsonBody();
        const allowedKeys = new Set(['cancellationReason', 'remarks', 'returnReferral']);
        for (const k of Object.keys(body)) {
          if (!allowedKeys.has(k)) {
            return this.sendError(
              res,
              400,
              'Bad Request',
              `property ${k} should not exist`,
              pathname,
            );
          }
        }
        const cancellationReason =
          typeof body.cancellationReason === 'string' ? body.cancellationReason.trim() : '';
        if (!cancellationReason) {
          return this.sendError(res, 400, 'Bad Request', 'cancellationReason is required', pathname);
        }
        if (
          appt.status === 'CANCELLED' ||
          appt.status === 'COMPLETED' ||
          appt.status === 'NO_SHOW'
        ) {
          return this.sendError(
            res,
            409,
            'Conflict',
            `Cannot cancel appointment in status ${appt.status}`,
            pathname,
          );
        }

        if (this.minNoticeHoursCancel > 0 && !isAdmin) {
          const startIso = zonedDateTimeToUtcIso(appt.appointmentDate, appt.startTime, appt.timezone);
          const hoursUntil = (Date.parse(startIso) - Date.now()) / 3_600_000;
          if (hoursUntil < this.minNoticeHoursCancel) {
            return this.sendError(
              res,
              400,
              'Bad Request',
              `Minimum cancellation notice of ${this.minNoticeHoursCancel}h in ${appt.timezone} not met`,
              pathname,
            );
          }
        }

        appt.status = 'CANCELLED';
        appt.cancellationReason = cancellationReason;
        appt.cancelledAt = new Date().toISOString();
        if (typeof body.remarks === 'string' && body.remarks.trim()) {
          appt.notes = body.remarks.trim();
        }

        let slotReleased = false;
        if (appt.slotId) {
          const slot = this.slotsById.get(appt.slotId);
          if (slot) {
            slot.status = 'AVAILABLE';
            slotReleased = true;
          }
        }

        const notificationsSent: string[] = [];
        const patient = this.patientsById.get(appt.patientProfileId);
        if (patient) {
          this.pushNotification(
            patient.userId,
            'APPOINTMENT_CANCELLED',
            'Appointment Cancelled',
            `Appointment ${appt.appointmentNumber} was cancelled: ${cancellationReason}`,
          );
          notificationsSent.push(patient.userId);
        }

        let referralReturned = false;
        let returnedReferralId: string | undefined;
        if (body.returnReferral === true) {
          if (appt.bookingSource === 'REFERRAL' && appt.referralId) {
            const ref = this.referralsById.get(appt.referralId);
            const refDoc = ref?.referringDoctorId
              ? this.doctorsById.get(ref.referringDoctorId) ?? null
              : null;
            if (ref && refDoc) {
              ref.status = 'RETURNED';
              ref.returnedAt = new Date().toISOString();
              ref.returnReason = cancellationReason;
              ref.history.push({
                id: crypto.randomUUID(),
                event: 'RETURNED_ON_CANCEL',
                actorId: caller.id,
                at: ref.returnedAt,
              });
              this.pushNotification(
                refDoc.userId,
                'REFERRAL_RETURNED',
                'Referral Returned',
                `Referral ${ref.referralNumber} returned upon appointment cancellation`,
              );
              notificationsSent.push(refDoc.userId);
              referralReturned = true;
              returnedReferralId = ref.id;
            }
          }
        }

        return this.sendJson(res, 200, {
          appointment: this.serializeAppointment(appt, caller),
          dispatchStatus: {
            appointmentCancelled: true,
            slotReleased,
            patientNotified: Boolean(patient),
            referralReturned,
            ...(returnedReferralId ? { returnedReferralId } : {}),
            notificationsSent,
          },
        });
      }

      if (action === 'reschedule' && (method === 'PUT' || method === 'PATCH')) {
        const body = parseJsonBody();
        const allowedKeys = new Set([
          'appointmentDate',
          'newDate',
          'startTime',
          'newStartTime',
          'endTime',
          'newEndTime',
          'slotId',
          'durationMinutes',
          'reason',
        ]);
        for (const k of Object.keys(body)) {
          if (!allowedKeys.has(k)) {
            return this.sendError(res, 400, 'Bad Request', `property ${k} should not exist`, pathname);
          }
        }

        if (
          appt.status === 'CANCELLED' ||
          appt.status === 'COMPLETED' ||
          appt.status === 'NO_SHOW'
        ) {
          return this.sendError(
            res,
            409,
            'Conflict',
            `Cannot reschedule appointment in status ${appt.status}`,
            pathname,
          );
        }

        if (appt.rescheduleCount >= this.maxReschedulesAllowed) {
          return this.sendError(
            res,
            409,
            'Conflict',
            `Maximum reschedule limit (${this.maxReschedulesAllowed}) reached`,
            pathname,
          );
        }

        const newDate = String(body.appointmentDate ?? body.newDate ?? '').slice(0, 10);
        const newStart = String(body.startTime ?? body.newStartTime ?? '');
        if (!/^\d{4}-\d{2}-\d{2}$/.test(newDate) || !TIME_REGEX.test(newStart)) {
          return this.sendError(res, 400, 'Bad Request', 'Invalid date or startTime format', pathname);
        }

        const dur =
          typeof body.durationMinutes === 'number'
            ? body.durationMinutes
            : (appt.durationMinutes ?? 30);
        const newEnd =
          typeof (body.endTime ?? body.newEndTime) === 'string'
            ? String(body.endTime ?? body.newEndTime)
            : minutesToTime(timeToMinutes(newStart) + dur);

        if (this.isSlotOverlapping(appt.doctorProfileId, newDate, newStart, dur, appt.id)) {
          return this.sendError(res, 409, 'Conflict', 'Target time slot is already occupied', pathname);
        }

        if (appt.slotId) {
          const oldSlot = this.slotsById.get(appt.slotId);
          if (oldSlot) oldSlot.status = 'AVAILABLE';
        }
        if (typeof body.slotId === 'string') {
          const nextSlot = this.slotsById.get(body.slotId);
          if (nextSlot) nextSlot.status = 'BOOKED';
          appt.slotId = body.slotId;
        }

        appt.appointmentDate = newDate;
        appt.startTime = newStart;
        appt.endTime = newEnd;
        appt.durationMinutes = dur;
        appt.status = 'RESCHEDULED';
        appt.rescheduleCount += 1;
        appt.rescheduledFromId = appt.rescheduledFromId ?? appt.id;
        if (typeof body.reason === 'string') appt.notes = body.reason;

        const patient = this.patientsById.get(appt.patientProfileId);
        if (patient) {
          this.pushNotification(
            patient.userId,
            'APPOINTMENT_RESCHEDULED',
            'Appointment Rescheduled',
            `Appointment ${appt.appointmentNumber} rescheduled to ${newDate} ${newStart}`,
          );
        }

        return this.sendJson(res, 200, this.serializeAppointment(appt, caller));
      }

      if (action === 'status' && (method === 'PUT' || method === 'PATCH')) {
        if (!isOwningDoctor && !isAdmin) {
          return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
        }
        const body = parseJsonBody();
        appt.status = String(body.status) as AppointmentRecord['status'];
        return this.sendJson(res, 200, this.serializeAppointment(appt, caller));
      }

      if (action === 'readiness' || action === 'check-in' || action === 'cath-lab-checklist') {
        if (!isOwningDoctor && !isAdmin) {
          return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
        }
        return this.sendJson(res, 200, { appointmentId: appt.id, action, verified: true });
      }
    }

    // --- Notifications ---
    if (pathname === '/api/v1/notifications' && method === 'GET') {
      return this.sendJson(res, 200, this.notificationsByUserId.get(caller.id) ?? []);
    }

    return this.sendError(res, 404, 'Not Found', `Route not found: ${method} ${pathname}`, pathname);
  }
}
