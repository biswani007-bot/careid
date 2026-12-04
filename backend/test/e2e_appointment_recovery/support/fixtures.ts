import * as crypto from 'crypto';
import * as zlib from 'zlib';
import { Client } from 'pg';
import { assertSafePort5433DatabaseUrl, assertSafeSyntheticPhone } from './env-guard';
import { ApptE2eTransport } from './transport';

export interface DoctorSession {
  accessToken: string;
  userId: string;
  doctorProfileId: string;
  fullName: string;
  primarySpecialization: string;
  phone: string;
  scheduleId?: string;
  inPersonServiceId?: string;
  videoServiceId?: string;
}

export interface PatientSession {
  accessToken: string;
  userId: string;
  patientProfileId: string;
  mrn: string;
  firstName: string;
  lastName: string;
  fullName: string;
  phone: string;
  photoUrl: string | null;
}

export interface FacilityFixture {
  id: string;
  name: string;
  streetAddress: string;
  city: string;
  state: string;
  postalCode: string;
  country: string;
  timezone: string;
  roomId: string;
  roomNumber: string;
}

export interface SyntheticRegistry {
  appointmentIds: string[];
  legacyAppointmentIds: string[];
  referralIds: string[];
  consentIds: string[];
  recordIds: Array<{ id: string; token: string }>;
  insuranceCardIds: Array<{ id: string; token: string }>;
  facilityIds: string[];
  doctorIds: string[];
  patientTokens: string[];
}

let phoneSeq = 200;

export function nextSyntheticPhone(): string {
  phoneSeq = (phoneSeq + 1) % 800;
  const suffix = String(9200 + phoneSeq).padStart(4, '0');
  const phone = `+1650555${suffix}`;
  assertSafeSyntheticPhone(phone);
  return phone;
}

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf: Buffer): number {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type: string, data: Buffer): Buffer {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, 'ascii');
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([len, typeBuf, data, crcBuf]);
}

export function buildTestPngBuffer(width = 8, height = 8): Buffer {
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  const stride = 1 + width * 3;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    raw[y * stride] = 0;
    for (let x = 0; x < width; x++) {
      const idx = y * stride + 1 + x * 3;
      raw[idx] = 28;
      raw[idx + 1] = 110;
      raw[idx + 2] = 210;
    }
  }
  return Buffer.concat([
    signature,
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', zlib.deflateSync(raw)),
    pngChunk('IEND', Buffer.alloc(0)),
  ]);
}

export function buildTestPdfBuffer(label = 'E2E Clinical Document'): Buffer {
  const content = `%PDF-1.4\n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] >> endobj\n% ${label}\n%%EOF\n`;
  return Buffer.from(content, 'utf8');
}

export function createRegistry(): SyntheticRegistry {
  return {
    appointmentIds: [],
    legacyAppointmentIds: [],
    referralIds: [],
    consentIds: [],
    recordIds: [],
    insuranceCardIds: [],
    facilityIds: [],
    doctorIds: [],
    patientTokens: [],
  };
}

export async function provisionSyntheticDoctor(
  transport: ApptE2eTransport,
  adminToken: string,
  registry: SyntheticRegistry,
  opts: {
    fullName: string;
    primarySpecialization: string;
    clinicalPracticeType?: 'HUMAN_HEALTHCARE' | 'VETERINARY_MEDICINE';
  },
): Promise<DoctorSession> {
  const phone = nextSyntheticPhone();
  const suffix = phone.slice(-4);
  const tag = `${Date.now()}_${suffix}_${Math.floor(Math.random() * 1000)}`;
  const primarySpecialization = opts.primarySpecialization.trim() || 'General Medicine';

  const createUserRes = await transport.request<any>('POST', '/admin/users', {
    token: adminToken,
    body: {
      phone,
      email: `e2e.doc.${tag}@careid.invalid`,
      role: 'DOCTOR',
      clinicalPracticeType: opts.clinicalPracticeType ?? 'HUMAN_HEALTHCARE',
      status: 'ACTIVE',
      fullName: opts.fullName,
      primarySpecialization,
      medicalCouncil: 'E2E Medical Board',
      registrationNumber: `E2E-REG-${tag}`,
      licenseNumber: `E2E-LIC-${tag}`,
    },
  });
  if (createUserRes.status >= 400 || !createUserRes.data?.id) {
    throw new Error(
      `Admin create doctor user failed (${createUserRes.status}): ${createUserRes.rawText}`,
    );
  }
  const userId = String(createUserRes.data.id);

  let doctorProfileId =
    createUserRes.data.doctorProfileId || createUserRes.data.doctorProfile?.id
      ? String(createUserRes.data.doctorProfileId ?? createUserRes.data.doctorProfile?.id)
      : '';

  if (!doctorProfileId) {
    const regDocRes = await transport.request<any>('POST', '/admin/doctors', {
      token: adminToken,
      body: {
        userId,
        fullName: opts.fullName,
        primarySpecialization,
        clinicalPracticeType: opts.clinicalPracticeType ?? 'HUMAN_HEALTHCARE',
        medicalCouncil: 'E2E Medical Board',
        registrationNumber: `E2E-REG-${tag}`,
        licenseNumber: `E2E-LIC-${tag}`,
      },
    });
    if (regDocRes.status >= 400 || !regDocRes.data?.id) {
      throw new Error(
        `Admin register doctor failed (${regDocRes.status}): ${regDocRes.rawText}`,
      );
    }
    doctorProfileId = String(regDocRes.data.id);
  }

  const verifyDocRes = await transport.request('POST', `/doctors/${doctorProfileId}/verify`, {
    token: adminToken,
    body: { reason: 'E2E automated synthetic fixture verification' },
  });
  if (verifyDocRes.status >= 400) {
    throw new Error(
      `Doctor verify failed (${verifyDocRes.status}): ${verifyDocRes.rawText}`,
    );
  }

  const auth = await transport.requestAndVerifyOtp(phone, 'DOCTOR');
  const resolvedDoctorId = auth.doctorProfile?.id
    ? String(auth.doctorProfile.id)
    : doctorProfileId;
  registry.doctorIds.push(resolvedDoctorId);

  return {
    accessToken: auth.accessToken,
    userId,
    doctorProfileId: resolvedDoctorId,
    fullName: opts.fullName,
    primarySpecialization,
    phone,
  };
}

export async function assignDoctorToFacility(
  transport: ApptE2eTransport,
  adminToken: string,
  facilityId: string,
  doctorProfileId: string,
  assignmentType: 'PRIMARY' | 'SECONDARY' | 'VISITING' | 'RESIDENT' = 'PRIMARY',
): Promise<void> {
  const res = await transport.request<any>('POST', `/facilities/${facilityId}/assign-doctor`, {
    token: adminToken,
    body: {
      doctorId: doctorProfileId,
      assignmentType,
    },
  });
  if (res.status >= 400) {
    throw new Error(
      `Assign doctor ${doctorProfileId} to facility ${facilityId} failed (${res.status}): ${res.rawText}`,
    );
  }
}

export async function provisionDoctorScheduleAndServices(
  transport: ApptE2eTransport,
  doc: DoctorSession,
  facilityId?: string,
  timezone = 'America/New_York',
): Promise<DoctorSession> {
  const schedRes = await transport.request<any>('POST', '/schedules', {
    token: doc.accessToken,
    body: {
      ownerType: 'DOCTOR',
      doctorProfileId: doc.doctorProfileId,
      ...(facilityId ? { facilityId } : {}),
      title: `E2E Schedule ${doc.doctorProfileId.slice(0, 8)}`,
      timezone,
      slotDurationMinutes: 30,
      effectiveFrom: '2026-01-01',
      effectiveTo: '2028-12-31',
      isActive: true,
    },
  });
  if (schedRes.status >= 400 || !schedRes.data?.id) {
    throw new Error(
      `Create doctor schedule failed (${schedRes.status}): ${schedRes.rawText}`,
    );
  }
  doc.scheduleId = String(schedRes.data.id);

  const inPersonRes = await transport.request<any>('POST', '/doctors/me/consultation-services', {
    token: doc.accessToken,
    body: {
      name: 'E2E Cardiac Stress Consult',
      consultationType: 'IN_PERSON',
      durationMinutes: 30,
      price: 120,
      currency: 'USD',
      ...(facilityId ? { facilityId } : {}),
      isActive: true,
    },
  });
  if (inPersonRes.status >= 400 || !inPersonRes.data?.id) {
    throw new Error(
      `Create in-person consultation service failed (${inPersonRes.status}): ${inPersonRes.rawText}`,
    );
  }
  doc.inPersonServiceId = String(inPersonRes.data.id);

  const videoRes = await transport.request<any>('POST', '/doctors/me/consultation-services', {
    token: doc.accessToken,
    body: {
      name: 'E2E Teleconsult Video',
      consultationType: 'VIDEO',
      durationMinutes: 25,
      price: 90,
      currency: 'USD',
      isActive: true,
    },
  });
  if (videoRes.status >= 400 || !videoRes.data?.id) {
    throw new Error(
      `Create video consultation service failed (${videoRes.status}): ${videoRes.rawText}`,
    );
  }
  doc.videoServiceId = String(videoRes.data.id);

  return doc;
}

export async function clearDoctorPrimarySpecialization(
  transport: ApptE2eTransport,
  doctorProfileId: string,
): Promise<void> {
  if (transport.isContractMode) {
    const res = await transport.request('POST', '/__contract/clear-doctor-specialization', {
      body: { doctorProfileId },
    });
    if (res.status >= 400) {
      throw new Error(`Contract clear doctor specialization failed (${res.status}): ${res.rawText}`);
    }
    return;
  }

  const dbUrl = assertSafePort5433DatabaseUrl(process.env.DATABASE_URL);
  const client = new Client({ connectionString: dbUrl });
  await client.connect();
  try {
    await client.query(
      `UPDATE doctor_profiles SET primary_specialization = '' WHERE id = $1`,
      [doctorProfileId],
    );
  } finally {
    await client.end();
  }
}

export async function provisionSyntheticLegacyAppointment(
  transport: ApptE2eTransport,
  registry: SyntheticRegistry,
  opts: {
    patientProfileId: string;
    doctorProfileId: string;
    appointmentDate: string;
    startTime: string;
    endTime?: string;
    durationMinutes?: number;
  },
): Promise<{ id: string; appointmentNumber: string }> {
  if (transport.isContractMode) {
    return transport.contractSeedLegacyAppointment({
      patientProfileId: opts.patientProfileId,
      doctorProfileId: opts.doctorProfileId,
      appointmentDate: opts.appointmentDate,
      startTime: opts.startTime,
    });
  }

  const dbUrl = assertSafePort5433DatabaseUrl(process.env.DATABASE_URL);
  const id = crypto.randomUUID();
  const appointmentNumber = `APT-E2E-LEG-${Date.now()}-${Math.floor(Math.random() * 10000)}`;
  const endTime = opts.endTime ?? opts.startTime;
  const durationMinutes = opts.durationMinutes ?? 15;

  const client = new Client({ connectionString: dbUrl });
  await client.connect();
  try {
    await client.query(
      `INSERT INTO appointments (
         id, appointment_number, patient_profile_id, doctor_profile_id,
         appointment_date, start_time, end_time, duration_minutes,
         type, timezone, status, booking_source, is_deleted, created_at, updated_at
       ) VALUES (
         $1, $2, $3, $4,
         $5::timestamp, $6, $7, $8,
         'IN_PERSON', 'UTC', 'SCHEDULED'::"AppointmentStatus", 'LEGACY_UNKNOWN'::"AppointmentBookingSource",
         false, NOW(), NOW()
       )`,
      [
        id,
        appointmentNumber,
        opts.patientProfileId,
        opts.doctorProfileId,
        `${opts.appointmentDate}T00:00:00.000Z`,
        opts.startTime,
        endTime,
        durationMinutes,
      ],
    );
  } finally {
    await client.end();
  }

  registry.legacyAppointmentIds.push(id);
  return { id, appointmentNumber };
}

export async function provisionSyntheticPatient(
  transport: ApptE2eTransport,
  registry: SyntheticRegistry,
  opts: {
    firstName: string;
    lastName: string;
    dateOfBirth?: string;
    gender?: 'MALE' | 'FEMALE' | 'OTHER';
    bloodGroup?: string;
    knownAllergies?: string[];
    chronicConditions?: string[];
    disabilities?: string[];
    emergencyContact?: { name: string; relationship: string; phone: string } | null;
    withPhoto?: boolean;
    photoFilename?: string;
  },
): Promise<PatientSession> {
  const phone = nextSyntheticPhone();
  const suffix = phone.slice(-4);
  const auth = await transport.requestAndVerifyOtp(phone, 'PATIENT');
  const accessToken = auth.accessToken;
  const userId = String(auth.user?.id ?? '');

  // RegisterPatientDto is strictly empty `{}` under forbidNonWhitelisted: true
  const reg = await transport.request<{
    profileId?: string;
    id?: string;
    patientNumber?: string;
    mrn?: string;
  }>('POST', '/patients/register', {
    token: accessToken,
    body: {},
  });
  const patientProfileId = String(reg.data?.profileId ?? reg.data?.id ?? '');
  if (reg.status >= 400 || !patientProfileId) {
    throw new Error(`Patient register failed (${reg.status}): ${reg.rawText}`);
  }
  const mrn = String(reg.data.patientNumber ?? reg.data.mrn ?? `CARE-E2E-${suffix}`);

  const basicRes = await transport.request('PATCH', '/patients/me/basic', {
    token: accessToken,
    body: {
      firstName: opts.firstName,
      lastName: opts.lastName,
      dateOfBirth: opts.dateOfBirth ?? '1988-06-15',
      gender: opts.gender ?? 'FEMALE',
      bloodGroup: opts.bloodGroup ?? 'A_POSITIVE',
    },
  });
  if (basicRes.status >= 400) {
    throw new Error(`Patient basic update failed (${basicRes.status}): ${basicRes.rawText}`);
  }

  const medRes = await transport.request('PATCH', '/patients/me/medical-summary', {
    token: accessToken,
    body: {
      knownAllergies: opts.knownAllergies ?? [],
      chronicConditions: opts.chronicConditions ?? [],
      disabilities: opts.disabilities ?? [],
      bloodGroup: opts.bloodGroup ?? 'A_POSITIVE',
    },
  });
  if (medRes.status >= 400) {
    throw new Error(`Patient medical summary failed (${medRes.status}): ${medRes.rawText}`);
  }

  if (opts.emergencyContact) {
    const ecRes = await transport.request('PUT', '/patients/onboarding/emergency-contact', {
      token: accessToken,
      body: opts.emergencyContact,
    });
    if (ecRes.status >= 400) {
      throw new Error(`Emergency contact failed (${ecRes.status}): ${ecRes.rawText}`);
    }
  }

  let photoUrl: string | null = null;
  if (opts.withPhoto) {
    const photoRes = await transport.uploadPatientPhoto(
      accessToken,
      buildTestPngBuffer(),
      opts.photoFilename ?? `p_${suffix}_e2e.png`,
    );
    if (photoRes.status >= 400) {
      throw new Error(`Patient photo upload failed (${photoRes.status}): ${photoRes.rawText}`);
    }
    photoUrl = photoRes.data?.photoUrl ? String(photoRes.data.photoUrl) : null;
  }

  registry.patientTokens.push(accessToken);

  return {
    accessToken,
    userId,
    patientProfileId,
    mrn,
    firstName: opts.firstName,
    lastName: opts.lastName,
    fullName: `${opts.firstName} ${opts.lastName}`.trim(),
    phone,
    photoUrl,
  };
}

export async function provisionSyntheticFacilityAndRoom(
  transport: ApptE2eTransport,
  adminToken: string,
  registry: SyntheticRegistry,
  opts?: {
    name?: string;
    streetAddress?: string;
    city?: string;
    state?: string;
    postalCode?: string;
    country?: string;
    timezone?: string;
    roomNumber?: string;
    floor?: string;
    wing?: string;
  },
): Promise<FacilityFixture> {
  const name = opts?.name ?? 'E2E Metro Clinic';
  const streetAddress = opts?.streetAddress ?? '742 Evergreen St';
  const city = opts?.city ?? 'Austin';
  const state = opts?.state ?? 'TX';
  const postalCode = opts?.postalCode ?? '78701';
  const country = opts?.country ?? 'US';
  const timezone = opts?.timezone ?? 'America/New_York';
  const roomNumber = opts?.roomNumber ?? 'Room E2E-204';
  const tag = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;

  // RegisterFacilityDto strictly whitelists registrationNumber, pinCode, facilityType (no address/postalCode/type)
  const facRes = await transport.request<any>('POST', '/facilities', {
    token: adminToken,
    body: {
      name,
      registrationNumber: `E2E-FAC-${tag}`,
      facilityType: 'CLINIC',
      streetAddress,
      city,
      state,
      country,
      pinCode: postalCode,
      phone: '+16505559990',
      timezone,
    },
  });
  if (facRes.status >= 400 || !facRes.data?.id) {
    throw new Error(`Facility creation failed (${facRes.status}): ${facRes.rawText}`);
  }
  const facilityId = String(facRes.data.id);
  registry.facilityIds.push(facilityId);

  const verifyFacRes = await transport.request('POST', `/facilities/${facilityId}/verify`, {
    token: adminToken,
    body: { reason: 'E2E synthetic verification' },
  });
  if (verifyFacRes.status >= 400) {
    throw new Error(`Facility verify failed (${verifyFacRes.status}): ${verifyFacRes.rawText}`);
  }

  // CreateRoomDto uses roomCategory (not roomType)
  const roomRes = await transport.request<any>('POST', `/facilities/${facilityId}/rooms`, {
    token: adminToken,
    body: {
      roomNumber,
      floor: opts?.floor ?? '2',
      wing: opts?.wing ?? 'East',
      roomCategory: 'CONSULTATION_ROOM',
    },
  });
  if (roomRes.status >= 400 || !roomRes.data?.id) {
    throw new Error(`Facility room creation failed (${roomRes.status}): ${roomRes.rawText}`);
  }

  return {
    id: facilityId,
    name,
    streetAddress,
    city,
    state,
    postalCode,
    country,
    timezone,
    roomId: String(roomRes.data.id),
    roomNumber,
  };
}

export async function cleanupSyntheticRegistry(
  transport: ApptE2eTransport,
  adminToken: string,
  registry: SyntheticRegistry,
): Promise<void> {
  for (const apptId of registry.appointmentIds) {
    try {
      await transport.request('PUT', `/appointments/${apptId}/cancel`, {
        token: adminToken,
        body: { cancellationReason: 'E2E suite cleanup' },
      });
    } catch {
      // Ignore already cancelled/deleted synthetic appointments
    }
  }
  if (!transport.isContractMode && registry.legacyAppointmentIds.length > 0) {
    try {
      const dbUrl = assertSafePort5433DatabaseUrl(process.env.DATABASE_URL);
      const client = new Client({ connectionString: dbUrl });
      await client.connect();
      try {
        await client.query(`DELETE FROM appointments WHERE id = ANY($1::text[])`, [
          registry.legacyAppointmentIds,
        ]);
      } finally {
        await client.end();
      }
    } catch {
      // Ignore cleanup errors if DB unavailable
    }
  }
  for (const consentId of registry.consentIds) {
    try {
      await transport.request('POST', `/security/consents/${consentId}/withdraw`, {
        token: adminToken,
        body: {},
      });
    } catch {
      // Ignore already withdrawn consents
    }
  }
  for (const rec of registry.recordIds) {
    try {
      await transport.request('DELETE', `/medical-records/${rec.id}`, {
        token: rec.token,
      });
    } catch {
      // Ignore already deleted records
    }
  }
  for (const card of registry.insuranceCardIds) {
    try {
      await transport.request('DELETE', `/insurance-cards/${card.id}`, {
        token: card.token,
      });
    } catch {
      // Ignore
    }
  }
  for (const facId of registry.facilityIds) {
    try {
      await transport.request('DELETE', `/facilities/${facId}`, {
        token: adminToken,
      });
    } catch {
      // Ignore
    }
  }
  for (const docId of registry.doctorIds) {
    try {
      await transport.request('DELETE', `/doctors/${docId}`, {
        token: adminToken,
      });
    } catch {
      // Ignore
    }
  }
  for (const patientToken of registry.patientTokens) {
    try {
      await transport.request('DELETE', '/patients/me', {
        token: patientToken,
      });
    } catch {
      // Ignore
    }
  }
}
