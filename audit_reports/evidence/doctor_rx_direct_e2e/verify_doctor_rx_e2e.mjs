import fs from 'node:fs';
import path from 'node:path';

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
  if (r1.status !== 200 && r1.status !== 201) {
    throw new Error(`OTP request failed for ${phone}: ${r1.status} ${JSON.stringify(r1.data)}`);
  }
  const challengeId = r1.data?.data?.challengeId || r1.data?.challengeId;
  const r2 = await req('POST', '/auth/otp/verify', null, { challengeId, otpCode: '123456' });
  if (r2.status !== 200 && r2.status !== 201) {
    throw new Error(`OTP verify failed for ${phone}: ${r2.status} ${JSON.stringify(r2.data)}`);
  }
  return r2.data?.data?.accessToken || r2.data?.accessToken;
}

async function main() {
  const patientToken = await loginOtp('+16505557863');
  const doctorToken = await loginOtp('+16505550003');

  // 1. Get patient & doctor profiles
  const pMe = await req('GET', '/patients/me', patientToken);
  const patientProfileId = pMe.data?.data?.id || pMe.data?.id;
  const dMe = await req('GET', '/doctors/me', doctorToken);
  const doctorProfileId = dMe.data?.data?.id || dMe.data?.id;
  console.log('Profiles:', { patientProfileId, doctorProfileId });

  // 2. Book an appointment as patient on a fresh date/time
  const randHour = 10 + (Math.floor(Date.now() / 1000) % 7);
  const slotTime = `${String(randHour).padStart(2, '0')}:30`;
  const dateStr = '2026-12-23';
  const bookRes = await req('POST', '/appointments', patientToken, {
    doctorProfileId,
    appointmentDate: dateStr,
    startTime: slotTime,
    durationMinutes: 30,
    type: 'IN_PERSON',
    reason: 'E2E Direct Rx Workflow Test',
  });
  const aptId = bookRes.data?.data?.id || bookRes.data?.id;
  console.log('Booked Appointment:', bookRes.status, aptId);

  // 3. Doctor starts visit
  const startRes = await req('POST', `/appointments/${aptId}/start-visit`, doctorToken, {});
  const encounterId = startRes.data?.data?.encounterId || startRes.data?.encounterId;
  console.log('Start Visit:', startRes.status, { encounterId, status: startRes.data?.data?.status || startRes.data?.status });

  // 4. Doctor checks interactions
  const idemKey = `e2e_rx_${Date.now()}`;
  const checkRes = await req('POST', '/prescriptions/check-interactions', doctorToken, {
    patientProfileId,
    recipientType: 'SELF',
    clinicalSubjectId: patientProfileId,
    appointmentId: aptId,
    encounterId,
    medications: [{
      drugName: 'Cetirizine',
      dosage: '10 mg',
      form: 'Tablet',
      route: 'ORAL',
      frequency: 'Once Daily (OD)',
      durationDays: 5,
      instructions: 'Take at bedtime',
    }],
  });
  console.log('Interaction Check:', checkRes.status, checkRes.data?.data?.screeningStatus || checkRes.data?.screeningStatus);

  // 5. Issue Prescription (ACTIVE)
  const rxPayload = {
    appointmentId: aptId,
    encounterId,
    recipientType: 'SELF',
    clinicalSubjectType: 'SELF',
    clinicalSubjectId: patientProfileId,
    bookingAccountId: patientProfileId,
    idempotencyKey: idemKey,
    title: 'Rx: Allergic Rhinitis E2E',
    chiefComplaint: 'Nasal congestion and sneezing',
    symptoms: 'Rhinorrhea, sneezing, itchy eyes for 3 days',
    diagnosis: 'Allergic Rhinitis',
    additionalDiagnosis: 'Mild Conjunctivitis',
    clinicalFindings: 'Swollen pale nasal turbinates',
    medicalAdvice: 'Avoid dust/pollen triggers and maintain hydration',
    followUpInstructions: 'Follow up in 7 days if symptoms persist',
    status: 'ACTIVE',
    items: [{
      drugName: 'Cetirizine',
      dosage: '10 mg',
      form: 'Tablet',
      route: 'ORAL',
      frequency: 'Once Daily (OD)',
      durationDays: 5,
      instructions: 'Take at bedtime',
    }],
  };
  const rxRes = await req('POST', `/doctors/patients/${patientProfileId}/prescriptions`, doctorToken, rxPayload);
  const rxId = rxRes.data?.data?.id || rxRes.data?.id;
  console.log('Issued Rx:', rxRes.status, rxId);

  // 6. Retry with same idempotencyKey -> must return same rxId, no duplicate
  const retryRes = await req('POST', `/doctors/patients/${patientProfileId}/prescriptions`, doctorToken, rxPayload);
  const retryId = retryRes.data?.data?.id || retryRes.data?.id;
  console.log('Idempotency Retry:', retryRes.status, { sameId: rxId === retryId });

  // 7. Verify Appointment is now COMPLETED
  const aptCheck = await req('GET', `/appointments/${aptId}`, doctorToken);
  const aptStatus = aptCheck.data?.data?.status || aptCheck.data?.status;
  console.log('Appointment Status After Rx Issuance:', aptStatus);

  // 8. Verify Patient App sees the issued prescription
  const patRxRes = await req('GET', '/prescriptions?limit=50', patientToken);
  const patRxList = patRxRes.data?.data?.items || patRxRes.data?.data || patRxRes.data?.items || patRxRes.data || [];
  const foundInPatient = Array.isArray(patRxList) && patRxList.some((p) => p.id === rxId);
  console.log('Visible in Patient App:', foundInPatient, 'count:', Array.isArray(patRxList) ? patRxList.length : 'N/A');

  // 9. Book/grant access for Leo Alpha (c38d3ee3-5faf-4d5e-b42d-18cff0cddf30) & verify Family Member Supporting Document endpoint
  await req('POST', '/appointments', patientToken, {
    doctorProfileId,
    appointmentDate: dateStr,
    startTime: '11:00',
    durationMinutes: 30,
    type: 'IN_PERSON',
    recipientType: 'FAMILY_MEMBER',
    familyMemberId: 'c38d3ee3-5faf-4d5e-b42d-18cff0cddf30',
    reason: 'Pediatric checkup',
  });
  const famRecs = await req('GET', '/doctors/clinical-subjects/family/c38d3ee3-5faf-4d5e-b42d-18cff0cddf30/medical-records', doctorToken);
  console.log('Family Member Medical Records:', famRecs.status, JSON.stringify(famRecs.data).slice(0, 600));
  const famRows = famRecs.data?.data || [];
  const firstAtt = famRows[0]?.attachments?.[0];
  if (firstAtt?.storageUrl) {
    const dl = await fetch(`http://127.0.0.1:3001${firstAtt.storageUrl}`, {
      headers: { Authorization: `Bearer ${doctorToken}` },
    });
    const buf = Buffer.from(await dl.arrayBuffer());
    console.log('Family Attachment Download:', dl.status, buf.slice(0, 5).toString('latin1'));
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
