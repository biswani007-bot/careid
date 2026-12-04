import { assertSafeSyntheticPhone } from './qr-scan-env-guard';
import { QrScanTransport } from './qr-scan-transport';

export interface PatientSession {
  accessToken: string;
  refreshToken: string;
  userId: string;
  patientProfileId: string;
  careIdNumber: string;
  firstName: string;
  lastName: string;
  fullName: string;
  phone: string;
}

export interface DoctorSession {
  accessToken: string;
  refreshToken: string;
  userId: string;
  doctorProfileId: string;
  fullName: string;
  primarySpecialization: string;
  clinicalPracticeType: 'HUMAN_HEALTHCARE' | 'VETERINARY_MEDICINE';
  verified: boolean;
  phone: string;
}

export interface FacilityFixture {
  id: string;
  name: string;
  roomId: string;
  roomNumber: string;
}

export interface CleanupRegistry {
  consentIds: string[];
  recordIds: Array<{ id: string; token: string }>;
  facilityIds: string[];
  doctorIds: string[];
  patientTokens: string[];
}

let phoneSeq = 300;

export function nextSyntheticPhone(): string {
  phoneSeq = (phoneSeq + 1) % 700;
  const suffix = String(9300 + phoneSeq).padStart(4, '0');
  const phone = `+1650555${suffix}`;
  assertSafeSyntheticPhone(phone);
  return phone;
}

export function createCleanupRegistry(): CleanupRegistry {
  return {
    consentIds: [],
    recordIds: [],
    facilityIds: [],
    doctorIds: [],
    patientTokens: [],
  };
}

export interface SyntheticPatientSpec {
  phone: string;
  firstName: string;
  lastName: string;
  fullName: string;
  dateOfBirth: string;
  gender: 'MALE' | 'FEMALE' | 'OTHER';
  bloodGroup: string;
  email: string;
}

export function buildSyntheticPatientA(tag = 'alpha'): SyntheticPatientSpec {
  const phone = nextSyntheticPhone();
  const suffix = phone.slice(-4);
  const firstName = `Asha${suffix}`;
  const lastName = 'SynthPatientA';
  return {
    phone,
    firstName,
    lastName,
    fullName: `${firstName} ${lastName}`,
    dateOfBirth: '1991-04-18',
    gender: 'FEMALE',
    bloodGroup: 'O+',
    email: `patient.a.${tag}.${suffix}@careid.invalid`,
  };
}

export function buildSyntheticPatientB(tag = 'beta'): SyntheticPatientSpec {
  const phone = nextSyntheticPhone();
  const suffix = phone.slice(-4);
  const firstName = `Vikram${suffix}`;
  const lastName = 'SynthPatientB';
  return {
    phone,
    firstName,
    lastName,
    fullName: `${firstName} ${lastName}`,
    dateOfBirth: '1987-11-09',
    gender: 'MALE',
    bloodGroup: 'B-',
    email: `patient.b.${tag}.${suffix}@careid.invalid`,
  };
}

export async function provisionSyntheticPatient(
  transport: QrScanTransport,
  registry: CleanupRegistry,
  opts?: {
    spec?: SyntheticPatientSpec;
    enableSharing?: boolean;
  },
): Promise<PatientSession> {
  const spec = opts?.spec ?? buildSyntheticPatientA();
  assertSafeSyntheticPhone(spec.phone);

  const auth = await transport.requestAndVerifyOtp(spec.phone, 'PATIENT');
  const accessToken = auth.accessToken;
  const refreshToken = auth.refreshToken;
  const userId = String(auth.user?.id ?? '');

  const reg = await transport.request<{ id?: string; profileId?: string; patientNumber?: string }>(
    'POST',
    '/patients/register',
    { token: accessToken, body: {} },
  );
  const patientProfileId = String(reg.data?.profileId ?? reg.data?.id ?? '');
  if (reg.status >= 400 || !patientProfileId) {
    throw new Error(`Patient register failed (${reg.status}): ${reg.rawText}`);
  }
  const careIdNumber = String(reg.data?.patientNumber ?? `PT-CAREID-${spec.phone.slice(-4)}`);

  const basicRes = await transport.request('PATCH', '/patients/me/basic', {
    token: accessToken,
    body: {
      firstName: spec.firstName,
      lastName: spec.lastName,
      dateOfBirth: spec.dateOfBirth,
      gender: spec.gender,
      bloodGroup: spec.bloodGroup,
    },
  });
  if (basicRes.status >= 400) {
    throw new Error(`Patient basic update failed (${basicRes.status}): ${basicRes.rawText}`);
  }

  const contactRes = await transport.request('PATCH', '/patients/me/contact', {
    token: accessToken,
    body: { email: spec.email },
  });
  if (contactRes.status >= 400) {
    throw new Error(`Patient contact update failed (${contactRes.status}): ${contactRes.rawText}`);
  }

  if (opts?.enableSharing !== false) {
    const prefRes = await transport.updateQrPreferences(accessToken, { qrSharingEnabled: true });
    if (prefRes.status >= 400) {
      throw new Error(`Enable QR sharing failed (${prefRes.status}): ${prefRes.rawText}`);
    }
  }

  registry.patientTokens.push(accessToken);

  return {
    accessToken,
    refreshToken,
    userId,
    patientProfileId,
    careIdNumber,
    firstName: spec.firstName,
    lastName: spec.lastName,
    fullName: spec.fullName,
    phone: spec.phone,
  };
}

export async function provisionSyntheticFacilityAndRoom(
  transport: QrScanTransport,
  adminToken: string,
  registry: CleanupRegistry,
  opts?: { name?: string; roomNumber?: string },
): Promise<FacilityFixture> {
  const tag = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;
  const name = opts?.name ?? `E2E QR Clinic ${tag}`;
  const roomNumber = opts?.roomNumber ?? 'Room QR-101';

  const facRes = await transport.request<any>('POST', '/facilities', {
    token: adminToken,
    body: {
      name,
      registrationNumber: `E2E-QRFAC-${tag}`,
      facilityType: 'CLINIC',
      streetAddress: '100 Health Way',
      city: 'Austin',
      state: 'TX',
      country: 'US',
      pinCode: '78701',
      phone: '+16505559991',
      timezone: 'America/New_York',
    },
  });
  if (facRes.status >= 400 || !facRes.data?.id) {
    throw new Error(`Facility creation failed (${facRes.status}): ${facRes.rawText}`);
  }
  const facilityId = String(facRes.data.id);
  registry.facilityIds.push(facilityId);

  const verifyFacRes = await transport.request('POST', `/facilities/${facilityId}/verify`, {
    token: adminToken,
    body: { reason: 'E2E QR scan fixture verification' },
  });
  if (verifyFacRes.status >= 400) {
    throw new Error(`Facility verify failed (${verifyFacRes.status}): ${verifyFacRes.rawText}`);
  }

  const roomRes = await transport.request<any>('POST', `/facilities/${facilityId}/rooms`, {
    token: adminToken,
    body: {
      roomNumber,
      floor: '1',
      wing: 'Main',
      roomCategory: 'CONSULTATION_ROOM',
    },
  });
  if (roomRes.status >= 400 || !roomRes.data?.id) {
    throw new Error(`Facility room creation failed (${roomRes.status}): ${roomRes.rawText}`);
  }

  return {
    id: facilityId,
    name,
    roomId: String(roomRes.data.id),
    roomNumber,
  };
}

export async function provisionSyntheticDoctor(
  transport: QrScanTransport,
  adminToken: string,
  registry: CleanupRegistry,
  opts: {
    fullName: string;
    primarySpecialization?: string;
    clinicalPracticeType?: 'HUMAN_HEALTHCARE' | 'VETERINARY_MEDICINE';
    verified?: boolean;
    facilityId?: string;
  },
): Promise<DoctorSession> {
  const phone = nextSyntheticPhone();
  const suffix = phone.slice(-4);
  const tag = `${Date.now()}_${suffix}_${Math.floor(Math.random() * 1000)}`;
  const primarySpecialization = opts.primarySpecialization?.trim() || 'Internal Medicine';
  const clinicalPracticeType = opts.clinicalPracticeType ?? 'HUMAN_HEALTHCARE';
  const shouldVerify = opts.verified !== false;

  const createUserRes = await transport.request<any>('POST', '/admin/users', {
    token: adminToken,
    body: {
      phone,
      email: `e2e.qrdoc.${tag}@careid.invalid`,
      role: 'DOCTOR',
      clinicalPracticeType,
      status: 'ACTIVE',
      fullName: opts.fullName,
      primarySpecialization,
      medicalCouncil: 'E2E Medical Board',
      registrationNumber: `E2E-QRREG-${tag}`,
      licenseNumber: `E2E-QRLIC-${tag}`,
    },
  });
  if (createUserRes.status >= 400 || !createUserRes.data?.id) {
    throw new Error(`Admin create doctor failed (${createUserRes.status}): ${createUserRes.rawText}`);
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
        clinicalPracticeType,
        medicalCouncil: 'E2E Medical Board',
        registrationNumber: `E2E-QRREG-${tag}`,
        licenseNumber: `E2E-QRLIC-${tag}`,
      },
    });
    if (regDocRes.status >= 400 || !regDocRes.data?.id) {
      throw new Error(`Admin register doctor failed (${regDocRes.status}): ${regDocRes.rawText}`);
    }
    doctorProfileId = String(regDocRes.data.id);
  }

  if (shouldVerify) {
    const verifyRes = await transport.request('POST', `/doctors/${doctorProfileId}/verify`, {
      token: adminToken,
      body: { reason: 'E2E QR scan fixture verification' },
    });
    if (verifyRes.status >= 400) {
      throw new Error(`Doctor verify failed (${verifyRes.status}): ${verifyRes.rawText}`);
    }
  }

  if (opts.facilityId) {
    const assignRes = await transport.request('POST', `/facilities/${opts.facilityId}/assign-doctor`, {
      token: adminToken,
      body: { doctorId: doctorProfileId, assignmentType: 'PRIMARY' },
    });
    if (assignRes.status >= 400) {
      throw new Error(`Assign doctor to facility failed (${assignRes.status}): ${assignRes.rawText}`);
    }
  }

  const auth = await transport.requestAndVerifyOtp(phone, 'DOCTOR');
  const resolvedId = auth.doctorProfile?.id ? String(auth.doctorProfile.id) : doctorProfileId;
  registry.doctorIds.push(resolvedId);

  return {
    accessToken: auth.accessToken,
    refreshToken: auth.refreshToken,
    userId,
    doctorProfileId: resolvedId,
    fullName: opts.fullName,
    primarySpecialization,
    clinicalPracticeType,
    verified: shouldVerify,
    phone,
  };
}

export async function grantPatientConsent(
  transport: QrScanTransport,
  patientToken: string,
  registry: CleanupRegistry,
  opts: {
    patientProfileId?: string;
    authorizedDoctorId?: string;
    authorizedFacilityId?: string;
    purpose?: string;
    accessScope?: string;
  },
): Promise<string> {
  const res = await transport.createConsent(patientToken, {
    ...(opts.patientProfileId ? { patientId: opts.patientProfileId } : {}),
    consentType: 'TREATMENT',
    purpose: opts.purpose ?? 'E2E QR scan clinical records access',
    ...(opts.authorizedDoctorId ? { authorizedDoctorId: opts.authorizedDoctorId } : {}),
    ...(opts.authorizedFacilityId ? { authorizedFacilityId: opts.authorizedFacilityId } : {}),
    accessScope: opts.accessScope ?? 'ALL',
  });
  if (res.status >= 400 || !res.data?.id) {
    throw new Error(`Grant consent failed (${res.status}): ${res.rawText}`);
  }
  const consentId = String(res.data.id);
  registry.consentIds.push(consentId);
  return consentId;
}

export async function withdrawPatientConsent(
  transport: QrScanTransport,
  patientToken: string,
  consentId: string,
): Promise<void> {
  const res = await transport.withdrawConsent(patientToken, consentId);
  if (res.status >= 400) {
    throw new Error(`Withdraw consent failed (${res.status}): ${res.rawText}`);
  }
}

export async function createSyntheticMedicalRecord(
  transport: QrScanTransport,
  token: string,
  registry: CleanupRegistry,
  opts: {
    patientProfileId?: string;
    title: string;
    category?: string;
    chiefComplaint?: string;
    clinicalNotes?: string;
    diagnosisDescription?: string;
  },
): Promise<{ id: string; title: string }> {
  const res = await transport.createMedicalRecord(token, {
    ...(opts.patientProfileId ? { patientProfileId: opts.patientProfileId } : {}),
    title: opts.title,
    category: opts.category ?? 'GENERAL_MEDICAL',
    chiefComplaint: opts.chiefComplaint ?? 'Routine consultation',
    clinicalNotes: opts.clinicalNotes ?? `Synthetic note for ${opts.title}`,
    diagnoses: [
      {
        code: 'Z00.00',
        description: opts.diagnosisDescription ?? 'General adult medical examination',
        type: 'PRIMARY',
        status: 'ACTIVE',
      },
    ],
  });
  if (res.status >= 400 || !res.data?.id) {
    throw new Error(`Create medical record failed (${res.status}): ${res.rawText}`);
  }
  const recordId = String(res.data.id);
  registry.recordIds.push({ id: recordId, token });
  return { id: recordId, title: opts.title };
}

export async function cleanupSyntheticRegistry(
  transport: QrScanTransport,
  adminToken: string,
  registry: CleanupRegistry,
): Promise<void> {
  for (const consentId of registry.consentIds) {
    try {
      await transport.withdrawConsent(adminToken, consentId);
    } catch {
      // Ignore already withdrawn consents
    }
  }
  for (const rec of registry.recordIds) {
    try {
      await transport.request('DELETE', `/medical-records/${rec.id}`, { token: rec.token });
    } catch {
      // Ignore already deleted records
    }
  }
  for (const facId of registry.facilityIds) {
    try {
      await transport.request('DELETE', `/facilities/${facId}`, { token: adminToken });
    } catch {
      // Ignore
    }
  }
  for (const docId of registry.doctorIds) {
    try {
      await transport.request('DELETE', `/doctors/${docId}`, { token: adminToken });
    } catch {
      // Ignore
    }
  }
  for (const patientToken of registry.patientTokens) {
    try {
      await transport.request('DELETE', '/patients/me', { token: patientToken });
    } catch {
      // Ignore
    }
  }
}
