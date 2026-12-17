const API = 'http://127.0.0.1:3001/api/v1';

async function req(method, url, token, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`${API}${url}`, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json;
  try { json = JSON.parse(text); } catch { json = text; }
  return { status: res.status, data: json };
}

async function loginOtp(phone) {
  const r1 = await req('POST', '/auth/otp/request', null, { phone });
  const cid = r1.data?.data?.challengeId || r1.data?.challengeId;
  const r2 = await req('POST', '/auth/otp/verify', null, { challengeId: cid, otpCode: '123456' });
  return r2.data?.data?.accessToken || r2.data?.accessToken;
}

async function main() {
  // Fresh first-time patient with NO prior allergy or medication records
  const ts = Date.now();
  const newPhone = `+1555${String(ts).slice(-7)}`;
  const patToken = await loginOtp(newPhone);
  const regRes = await req('POST', '/patients/register', patToken, {
    firstName: 'FirstTime',
    lastName: `Patient${String(ts).slice(-4)}`,
    dateOfBirth: '1992-04-10',
    gender: 'FEMALE',
    email: `ft.${ts}@careid.test`,
  });
  const pMe = await req('GET', '/patients/me', patToken);
  let patientProfileId = pMe.data?.data?.id || regRes.data?.data?.id || regRes.data?.id;

  const docToken = await loginOtp('+16505550003');
  const dMe = await req('GET', '/doctors/me', docToken);
  const doctorProfileId = dMe.data?.data?.id || dMe.data?.id;

  // Book appointment for first-time patient
  const slotHour = 10 + (Math.floor(ts / 1000) % 7);
  const book = await req('POST', '/appointments', patToken, {
    doctorProfileId,
    appointmentDate: '2026-12-26',
    startTime: `${String(slotHour).padStart(2, '0')}:30`,
    durationMinutes: 30,
    type: 'IN_PERSON',
    reason: 'First-Time Patient Consultation',
  });
  const aptId = book.data?.data?.id || book.data?.id;
  if (!patientProfileId) patientProfileId = book.data?.data?.patientProfileId || start?.data?.data?.bookingAccountId;
  const start = await req('POST', `/appointments/${aptId}/start-visit`, docToken, {});
  const encId = start.data?.data?.encounterId || start.data?.encounterId;
  if (!patientProfileId) patientProfileId = start.data?.data?.bookingAccountId;
  console.log('First-time patient setup:', { patientProfileId, aptId, encId });

  const safeMed = [{ drugName: 'Cetirizine', dosage: '10 mg', form: 'Tablet', route: 'ORAL', frequency: 'Once Daily (OD)', durationDays: 5 }];
  const unsafeMed = [{ drugName: 'Amoxicillin', dosage: '500 mg', form: 'Capsule', route: 'ORAL', frequency: 'TID', durationDays: 7 }];

  // State 1: Unassessed first-time patient -> allergyHistoryState=NO_HISTORICAL_RECORDS, medicationHistoryState=NO_HISTORICAL_RECORDS, issuable=false
  const s1 = await req('POST', '/prescriptions/check-interactions', docToken, {
    patientProfileId, recipientType: 'SELF', clinicalSubjectId: patientProfileId, appointmentId: aptId, encounterId: encId, medications: safeMed,
  });
  console.log('State 1 (No historical records):', s1.status, {
    allergyState: s1.data?.data?.allergyHistoryState,
    medState: s1.data?.data?.medicationHistoryState,
    issuable: s1.data?.data?.issuable,
  });

  // State 2: Unknown history -> allergyHistoryState=UNKNOWN, medicationHistoryState=UNKNOWN, issuable=true (does NOT fabricate NKDA)
  const s2 = await req('POST', '/prescriptions/check-interactions', docToken, {
    patientProfileId, recipientType: 'SELF', clinicalSubjectId: patientIdOr(patientProfileId), appointmentId: aptId, encounterId: encId,
    allergyStatus: 'UNKNOWN', medicationHistoryStatus: 'UNKNOWN', medications: safeMed,
  });
  console.log('State 2 (Unknown history):', s2.status, {
    allergyState: s2.data?.data?.allergyHistoryState,
    medState: s2.data?.data?.medicationHistoryState,
    issuable: s2.data?.data?.issuable,
  });

  // State 3: Unsafe prescription with current-visit allergy (Penicillin + Amoxicillin) -> issuable=false & POST rejected 400
  const s3 = await req('POST', '/prescriptions/check-interactions', docToken, {
    patientProfileId, recipientType: 'SELF', clinicalSubjectId: patientProfileId, appointmentId: aptId, encounterId: encId,
    allergyStatus: 'ASSESSED_PRESENT', assessedAllergies: ['Penicillin'], medications: unsafeMed,
  });
  const s3Post = await req('POST', `/doctors/patients/${patientProfileId}/prescriptions`, docToken, {
    appointmentId: aptId, encounterId: encId, recipientType: 'SELF', clinicalSubjectType: 'SELF',
    clinicalSubjectId: patientProfileId, bookingAccountId: patientProfileId,
    idempotencyKey: `rx_unsafe_${ts}`, diagnosis: 'Pharyngitis', status: 'ACTIVE',
    allergyStatus: 'ASSESSED_PRESENT', assessedAllergies: ['Penicillin'], items: unsafeMed,
  });
  console.log('State 3 (Unsafe Amoxicillin + Penicillin allergy):', { checkIssuable: s3.data?.data?.issuable, severity: s3.data?.data?.severity, postStatus: s3Post.status });

  // State 4: Confirmed Negative (NKDA) + Safe Med -> issuable=true, Rx issued, appointment COMPLETED, visible in Patient App
  const rxRes = await req('POST', `/doctors/patients/${patientProfileId}/prescriptions`, docToken, {
    appointmentId: aptId, encounterId: encId, recipientType: 'SELF', clinicalSubjectType: 'SELF',
    clinicalSubjectId: patientProfileId, bookingAccountId: patientProfileId,
    idempotencyKey: `rx_nkda_${ts}`,
    chiefComplaint: 'Seasonal sneezing', symptoms: 'Sneezing for 2 days', diagnosis: 'Allergic Rhinitis',
    medicalAdvice: 'Stay hydrated', followUpInstructions: 'Return in 7 days if needed',
    allergyStatus: 'ASSESSED_NONE', medicationHistoryStatus: 'ASSESSED_NONE',
    status: 'ACTIVE', items: safeMed,
  });
  const rxId = rxRes.data?.data?.id;
  const aptAfter = await req('GET', `/appointments/${aptId}`, docToken);
  const patRx = await req('GET', `/patients/${patientProfileId}/prescriptions`, patToken);
  const synced = (patRx.data?.data || []).some((p) => p.id === rxId);
  console.log('State 4 (First-time NKDA issuance):', { rxStatus: rxRes.status, rxId, aptStatus: aptAfter.data?.data?.status, syncedToPatientApp: synced });
}

function patientIdOr(id) { return id; }

main().catch((e) => { console.error(e); process.exit(1); });
