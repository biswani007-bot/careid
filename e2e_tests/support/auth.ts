import assert from 'node:assert/strict';
import { randomInt } from 'node:crypto';
import { http, assertStatus, unwrapArray } from './http-client.ts';
import { KNOWN_ACTORS, futureDateStr, uniqueTimeSlot } from './fixtures.ts';
import type { CleanupRegistry } from './cleanup.ts';

export interface AuthSession {
  phone: string;
  accessToken: string;
  refreshToken?: string;
  userId: string;
  roles: string[];
  patientProfileId?: string;
  doctorProfileId?: string;
  fullName?: string;
}

const sessionCache = new Map<string, AuthSession>();
const RUN_PHONE_SEED = String((Math.floor(Date.now() / 100) + process.pid + randomInt(0, 10000)) % 10000).padStart(4, '0');
let syntheticSeq = 0;

export function clearTokenCache(phone?: string): void {
  if (phone) {
    for (const key of sessionCache.keys()) {
      if (key.startsWith(`${phone}:`)) {
        sessionCache.delete(key);
      }
    }
  } else {
    sessionCache.clear();
  }
}

export async function resetRateLimits(): Promise<void> {
  const res = await http.post('/test-support/rate-limit/reset', {});
  assertStatus(res, 200, 'POST /test-support/rate-limit/reset');
}

export async function loginByOtp(
  phone: string,
  role?: 'PATIENT' | 'DOCTOR' | 'SUPER_ADMIN',
  forceFresh = false,
): Promise<AuthSession> {
  const cacheKey = `${phone}:${role || 'DEFAULT'}`;
  if (!forceFresh && sessionCache.has(cacheKey)) {
    return sessionCache.get(cacheKey)!;
  }

  const reqBody: Record<string, string> = { phone };
  if (role) reqBody.role = role;

  let reqRes = await http.post<{ challengeId: string; message?: string }>('/auth/otp/request', reqBody);
  if (reqRes.status === 429) {
    await resetRateLimits();
    reqRes = await http.post<{ challengeId: string; message?: string }>('/auth/otp/request', reqBody);
  }
  assertStatus(reqRes, [200, 201], `OTP request for ${phone}`);
  const challengeId = reqRes.data?.challengeId;
  assert.ok(challengeId, `Missing challengeId in OTP request response for ${phone}`);

  const verifyPayload = {
    challengeId,
    otpCode: '123456',
    phone,
    ...(role ? { role } : {}),
  };

  let verifyRes = await http.post<{
    accessToken: string;
    refreshToken?: string;
    user: { id: string; roles?: string[]; role?: string; firstName?: string; lastName?: string };
    roles?: string[];
    doctorProfile?: { id: string; fullName?: string };
  }>('/auth/otp/verify', verifyPayload);

  if (verifyRes.status === 429) {
    await resetRateLimits();
    verifyRes = await http.post('/auth/otp/verify', verifyPayload);
  }

  if (verifyRes.status === 401 || verifyRes.status === 400) {
    const inboxRes = await http.get<{ otpCode?: string }>('/test-support/sms-inbox/latest', {
      query: { phone },
    });
    if (inboxRes.status === 200 && inboxRes.data?.otpCode) {
      verifyRes = await http.post('/auth/otp/verify', {
        challengeId,
        otpCode: inboxRes.data.otpCode,
        phone,
        ...(role ? { role } : {}),
      });
      if (verifyRes.status === 429) {
        await resetRateLimits();
        verifyRes = await http.post('/auth/otp/verify', {
          challengeId,
          otpCode: inboxRes.data.otpCode,
          phone,
          ...(role ? { role } : {}),
        });
      }
    }
  }

  assertStatus(verifyRes, [200, 201], `OTP verify for ${phone}`);
  const token = verifyRes.data?.accessToken;
  assert.ok(token, `Missing accessToken for ${phone}`);

  const user = verifyRes.data?.user;
  const roles = verifyRes.data?.roles || user?.roles || (user?.role ? [user.role] : []);
  const session: AuthSession = {
    phone,
    accessToken: token,
    refreshToken: verifyRes.data?.refreshToken,
    userId: user?.id,
    roles,
    doctorProfileId: verifyRes.data?.doctorProfile?.id,
    fullName: verifyRes.data?.doctorProfile?.fullName,
  };

  sessionCache.set(cacheKey, session);
  return session;
}

export async function getKnownPatient(
  actorKey: 'biswaswagat' | 'biswaPatient' | 'isoAlpha' | 'isoBeta',
): Promise<AuthSession> {
  const actor = KNOWN_ACTORS.patients[actorKey];
  const session = await loginByOtp(actor.phone, 'PATIENT');
  return {
    ...session,
    patientProfileId: actor.patientProfileId,
    fullName: actor.fullName,
  };
}

export async function getKnownDoctor(
  actorKey: 'drSarah' | 'drSwagat' | 'drJohn' | 'drEmilyVet',
): Promise<AuthSession> {
  const actor = KNOWN_ACTORS.doctors[actorKey];
  const session = await loginByOtp(actor.phone, 'DOCTOR');
  return {
    ...session,
    doctorProfileId: session.doctorProfileId || actor.doctorProfileId,
    fullName: session.fullName || actor.fullName,
  };
}

export interface SyntheticPatient {
  phone: string;
  token: string;
  userId: string;
  patientProfileId: string;
  firstName: string;
  lastName: string;
  fullName: string;
}

function nextSyntheticPhones(): { phone: string; emergencyPhone: string; tag: string } {
  syntheticSeq += 1;
  const seqStr = String(syntheticSeq).padStart(3, '0');
  const tag = `${RUN_PHONE_SEED}${seqStr}`;
  // 15-digit E.164 under +16505559... (matches AuthService.isSyntheticTestIdentity & RequestOtpDto)
  return {
    phone: `+16505559${tag}`,
    emergencyPhone: `+16505558${tag}`,
    tag,
  };
}

export async function onboardSyntheticPatient(label = 'SynthPatient'): Promise<SyntheticPatient> {
  const { phone, emergencyPhone, tag: uniqueTag } = nextSyntheticPhones();
  const session = await loginByOtp(phone, 'PATIENT', true);

  const firstName = label.replace(/[^a-zA-Z0-9]/g, '').slice(0, 14) || 'Synth';
  const lastName = `E2E${uniqueTag}`;

  const demoRes = await http.post<{ profileId: string }>(
    '/patients/onboarding/demographics',
    {
      firstName,
      lastName,
      dateOfBirth: '1992-05-14',
      gender: 'Other',
      bloodGroup: 'O+',
      address: '100 Integration Test Way',
    },
    { token: session.accessToken },
  );
  assertStatus(demoRes, [200, 201], `Onboard demographics for ${phone}`);

  const ecRes = await http.post(
    '/patients/onboarding/emergency-contact',
    {
      name: `EC ${lastName}`,
      relationship: 'Sibling',
      phone: emergencyPhone,
    },
    { token: session.accessToken },
  );
  assertStatus(ecRes, [200, 201], `Onboard emergency-contact for ${phone}`);

  const insRes = await http.post(
    '/patients/onboarding/insurance',
    {
      providerName: 'CareID Test Mutual',
      policyNumber: `POL-E2E-${uniqueTag}`,
      coverageDetails: 'Integration E2E Plan',
      expiryDate: '2029-12-31',
    },
    { token: session.accessToken },
  );
  assertStatus(insRes, [200, 201], `Onboard insurance for ${phone}`);

  const hcRes = await http.post('/patients/onboarding/health-card', {}, { token: session.accessToken });
  assertStatus(hcRes, [200, 201], `Onboard health-card for ${phone}`);

  const compRes = await http.post('/patients/onboarding/complete', {}, { token: session.accessToken });
  assertStatus(compRes, [200, 201], `Onboard complete for ${phone}`);

  const profileRes = await http.get<{ id: string; firstName?: string; lastName?: string }>(
    '/patients/me/full',
    { token: session.accessToken },
  );
  assertStatus(profileRes, 200, `GET /patients/me/full for ${phone}`);
  const patientProfileId = profileRes.data?.id || demoRes.data?.profileId;
  assert.ok(patientProfileId, `Missing patientProfileId for ${phone}`);

  // Guard against stale phone reuse: freshly onboarded synthetic patient must have 0 records & 0 family members
  const initRecordsRes = await http.get('/records', { token: session.accessToken });
  assertStatus(initRecordsRes, 200, `Initial empty GET /records for ${phone}`);
  assert.equal(
    unwrapArray(initRecordsRes.data).length,
    0,
    `Synthetic patient ${phone} has pre-existing /records — possible phone collision`,
  );

  const initFamilyRes = await http.get('/family/members', { token: session.accessToken });
  assertStatus(initFamilyRes, 200, `Initial empty GET /family/members for ${phone}`);
  assert.equal(
    unwrapArray(initFamilyRes.data).length,
    0,
    `Synthetic patient ${phone} has pre-existing /family/members — possible phone collision`,
  );

  return {
    phone,
    token: session.accessToken,
    userId: session.userId,
    patientProfileId,
    firstName,
    lastName,
    fullName: `${firstName} ${lastName}`,
  };
}

let slotSequence = 1;

export async function bookSyntheticAppointment(opts: {
  patientToken: string;
  doctorProfileId: string;
  recipientType?: 'SELF' | 'FAMILY_MEMBER';
  familyMemberId?: string;
  reason?: string;
  daysAhead?: number;
  cleanup?: CleanupRegistry;
}): Promise<Record<string, unknown>> {
  slotSequence += 1;
  const appointmentDate = futureDateStr(opts.daysAhead ?? 45 + (slotSequence % 30));
  const startTime = uniqueTimeSlot(slotSequence);

  const body: Record<string, unknown> = {
    doctorProfileId: opts.doctorProfileId,
    appointmentDate,
    startTime,
    durationMinutes: 15,
    type: 'IN_PERSON',
    reason: opts.reason || '[E2E-TEST] Consultation',
  };
  if (opts.recipientType !== undefined) {
    body.recipientType = opts.recipientType;
  }
  if (opts.familyMemberId !== undefined) {
    body.familyMemberId = opts.familyMemberId;
  }

  const res = await http.post<Record<string, unknown>>('/appointments', body, {
    token: opts.patientToken,
  });
  assertStatus(res, 201, 'Book synthetic appointment');
  const id = String(res.data?.id || '');
  assert.ok(id, 'Booked appointment missing id');
  if (opts.cleanup) {
    opts.cleanup.trackAppointment(id, opts.patientToken);
  }
  return res.data;
}

export async function createSyntheticFamilyMember(opts: {
  patientToken: string;
  fullName: string;
  relationship?: string;
  relationshipType?: string;
  phone?: string;
  cleanup?: CleanupRegistry;
}): Promise<Record<string, unknown>> {
  syntheticSeq += 1;
  const fmPhone = opts.phone || `+16505556${RUN_PHONE_SEED}${String(syntheticSeq).padStart(3, '0')}`;
  const res = await http.post<Record<string, unknown>>(
    '/family/members',
    {
      fullName: opts.fullName,
      phone: fmPhone,
      relationship: opts.relationship || 'Sibling',
      relationshipType: opts.relationshipType || 'SIBLING',
      notes: '[E2E-TEST] Synthetic family member',
    },
    { token: opts.patientToken },
  );
  assertStatus(res, 201, `Create family member ${opts.fullName}`);
  const id = String(res.data?.id || '');
  assert.ok(id, 'Created family member missing id');
  if (opts.cleanup) {
    opts.cleanup.trackFamilyMember(id, opts.patientToken);
  }
  return res.data;
}
