import assert from 'node:assert/strict';
import { testCase } from '../support/harness.ts';
import { http, assertStatus, unwrapArray, formatRawError } from '../support/http-client.ts';
import {
  getKnownPatient,
  getKnownDoctor,
  onboardSyntheticPatient,
  createSyntheticFamilyMember,
  bookSyntheticAppointment,
} from '../support/auth.ts';
import { CleanupRegistry } from '../support/cleanup.ts';
import {
  KNOWN_ACTORS,
  tagTitle,
  buildMinimalPngBytes,
  buildMinimalPdfBytes,
  decodeJwt,
  scanTextForSecrets,
  listGitTrackedSecretFiles,
} from '../support/fixtures.ts';

function sampleRxItems(tag: string) {
  return [
    {
      drugName: `Azithromycin ${tag}`,
      dosage: '250mg',
      form: 'Tablet',
      route: 'ORAL',
      frequency: 'Once daily',
      durationDays: 3,
      instructions: 'Take with water',
    },
  ];
}

testCase('T3-01', {
  tier: 3,
  feature: 'E2E-F8 + E2E-F3 + E2E-F1',
  requirement: 'R1, R2, TEST 1, 3',
  title: 'Full SELF Consultation Loop: Book SELF -> Doctor sees SELF -> Doctor prescribes -> Patient SELF sees ID, FM sees none',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('LoopSelf');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'LoopSelfSibling', cleanup });
    const fmId = String(fm.id);

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });
    assert.equal(appt.recipientType, 'SELF');

    const docAppts = unwrapArray((await http.get('/appointments/doctor/my-appointments', {
      token: doctor.accessToken,
      query: { limit: 100 },
    })).data);
    const seen = docAppts.find((a) => a.id === appt.id);
    assert.ok(seen && seen.recipientType === 'SELF' && (seen.familyMemberId ?? null) === null);

    const rxRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', familyMemberId: null, appointmentId: appt.id, items: sampleRxItems('LoopSelf') },
      { token: doctor.accessToken },
    );
    assertStatus(rxRes, 201, 'Create SELF rx in loop');
    const rxId = String(rxRes.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);

    const selfRxList = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    assert.ok(selfRxList.some((r) => r.id === rxId), 'SELF prescription must appear under SELF');

    const fmRxList = unwrapArray((await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmId },
    })).data);
    assert.ok(!fmRxList.some((r) => r.id === rxId), 'SELF prescription must NOT appear under family member');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-02', {
  tier: 3,
  feature: 'E2E-F8 + E2E-F3 + E2E-F2',
  requirement: 'R1, R2, TEST 2, 4',
  title: 'Full FAMILY_MEMBER Consultation Loop: Book FM -> Doctor fetches FM profile & prescribes -> Patient FM sees ID, SELF sees none',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('LoopFm');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'LoopFmChild', cleanup });
    const fmId = String(fm.id);

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });
    assert.equal(appt.recipientType, 'FAMILY_MEMBER');
    assert.equal(appt.familyMemberId, fmId);

    const fmProfRes = await http.get<Record<string, unknown>>(`/doctors/clinical-subjects/family/${fmId}/profile`, {
      token: doctor.accessToken,
    });
    assertStatus(fmProfRes, 200, 'Doctor GET family clinical profile');
    const fmProf = (fmProfRes.data?.data as Record<string, unknown>) || fmProfRes.data;
    assert.equal(fmProf.fullName, 'LoopFmChild');

    const rxRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: appt.id, items: sampleRxItems('LoopFm') },
      { token: doctor.accessToken },
    );
    assertStatus(rxRes, 201, 'Create FM rx in loop');
    const rxId = String(rxRes.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);
    assert.equal(rxRes.data.clinicalSubjectName, 'LoopFmChild');

    const fmRxList = unwrapArray((await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmId },
    })).data);
    assert.ok(fmRxList.some((r) => r.id === rxId), 'FM prescription must appear under FM query');

    const selfRxList = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    assert.ok(!selfRxList.some((r) => r.id === rxId), 'FM prescription must NOT appear under SELF');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-03', {
  tier: 3,
  feature: 'E2E-F2 + E2E-F4',
  requirement: 'R1, R3, TEST 5, 6',
  title: 'Multi-member switching (A -> B -> SELF -> A) with prescribed + uploaded coexistence and zero stale/merged records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('MultiSwitch');
    const doctor = await getKnownDoctor('drSarah');
    const fmA = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Member Alpha', cleanup });
    const fmB = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Member Beta', cleanup });
    const fmAId = String(fmA.id);
    const fmBId = String(fmB.id);

    const apptA = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmAId, cleanup });
    const apptB = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmBId, cleanup });

    const rxA = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmAId, appointmentId: apptA.id, items: sampleRxItems('Alpha') },
      { token: doctor.accessToken },
    );
    const rxB = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmBId, appointmentId: apptB.id, items: sampleRxItems('Beta') },
      { token: doctor.accessToken },
    );
    assertStatus(rxA, 201, 'Create rxA');
    assertStatus(rxB, 201, 'Create rxB');
    cleanup.trackPrescription(String(rxA.data.id), doctor.accessToken);
    cleanup.trackPrescription(String(rxB.data.id), doctor.accessToken);

    const fdA = new FormData();
    fdA.append('file', new Blob([buildMinimalPngBytes()], { type: 'image/png' }), 'a.png');
    fdA.append('title', tagTitle('Upload A'));
    fdA.append('category', 'GENERAL_MEDICAL');
    fdA.append('recordType', 'Prescription');
    fdA.append('recipientType', 'FAMILY_MEMBER');
    fdA.append('familyMemberId', fmAId);
    const upA = await http.upload<Record<string, unknown>>('/records/upload', fdA, { token: patient.token });
    assertStatus(upA, 201, 'Upload A');
    cleanup.trackRecord(String(upA.data.id), patient.token);

    const fdB = new FormData();
    fdB.append('file', new Blob([buildMinimalPngBytes()], { type: 'image/png' }), 'b.png');
    fdB.append('title', tagTitle('Upload B'));
    fdB.append('category', 'GENERAL_MEDICAL');
    fdB.append('recordType', 'Prescription');
    fdB.append('recipientType', 'FAMILY_MEMBER');
    fdB.append('familyMemberId', fmBId);
    const upB = await http.upload<Record<string, unknown>>('/records/upload', fdB, { token: patient.token });
    assertStatus(upB, 201, 'Upload B');
    cleanup.trackRecord(String(upB.data.id), patient.token);

    // Switch A -> B -> SELF -> A
    const rxListA = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token, query: { familyMemberId: fmAId } })).data);
    const recListA = unwrapArray((await http.get('/records', { token: patient.token, query: { familyMemberId: fmAId } })).data);
    assert.deepEqual(rxListA.map((x) => x.id), [rxA.data.id]);
    assert.deepEqual(recListA.map((x) => x.id), [upA.data.id]);
    assert.equal(rxListA[0].sourceType, 'Prescribed by Doctor');
    assert.equal(recListA[0].sourceType, 'Uploaded by Patient');

    const rxListB = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token, query: { familyMemberId: fmBId } })).data);
    const recListB = unwrapArray((await http.get('/records', { token: patient.token, query: { familyMemberId: fmBId } })).data);
    assert.deepEqual(rxListB.map((x) => x.id), [rxB.data.id]);
    assert.deepEqual(recListB.map((x) => x.id), [upB.data.id]);

    const rxSelf = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    const recSelf = unwrapArray((await http.get('/records', { token: patient.token })).data);
    assert.equal(rxSelf.length, 0);
    assert.equal(recSelf.length, 0);

    const rxListA2 = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token, query: { familyMemberId: fmAId } })).data);
    assert.deepEqual(rxListA2.map((x) => x.id), [rxA.data.id]);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-04', {
  tier: 3,
  feature: 'E2E-F1 + E2E-F2 + E2E-F3',
  requirement: 'R1, R2',
  title: 'Same doctor treats both main patient (SELF) and family member; Doctor scoped queries isolate cleanly',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('DualApptDoc');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'DualChild', cleanup });
    const fmId = String(fm.id);

    const aS = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });
    const aF = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, cleanup });

    const rS = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: aS.id, items: sampleRxItems('DualSelf') },
      { token: doctor.accessToken },
    );
    const rF = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: aF.id, items: sampleRxItems('DualFm') },
      { token: doctor.accessToken },
    );
    assertStatus(rS, 201, 'Create Dual SELF rx');
    assertStatus(rF, 201, 'Create Dual FM rx');
    cleanup.trackPrescription(String(rS.data.id), doctor.accessToken);
    cleanup.trackPrescription(String(rF.data.id), doctor.accessToken);

    const docSelf = unwrapArray((await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: doctor.accessToken,
      query: { recipientType: 'SELF' },
    })).data);
    const docFm = unwrapArray((await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: doctor.accessToken,
      query: { familyMemberId: fmId },
    })).data);

    assert.deepEqual(docSelf.map((x) => x.id), [rS.data.id]);
    assert.deepEqual(docFm.map((x) => x.id), [rF.data.id]);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-05', {
  tier: 3,
  feature: 'E2E-F2 + E2E-F7',
  requirement: 'R5, TEST 10',
  title: 'Google Wallet save-link scoping (SELF vs FAMILY_MEMBER): distinct passObjectIds, valid JWTs, zero PHI',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('WalletScoped');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'WalletScopedChild', cleanup });
    const fmId = String(fm.id);

    const wSelf = await http.post<Record<string, unknown>>('/wallet/google/save-link', {}, { token: patient.token });
    const wFm = await http.post<Record<string, unknown>>('/wallet/google/save-link', { familyMemberId: fmId }, { token: patient.token });
    assertStatus(wSelf, 200, 'Wallet SELF');
    assertStatus(wFm, 200, 'Wallet FM');

    assert.notEqual(wSelf.data.passObjectId, wFm.data.passObjectId);
    const jwtS = decodeJwt(String(wSelf.data.saveUrl).replace('https://pay.google.com/gp/v/save/', ''));
    const jwtF = decodeJwt(String(wFm.data.saveUrl).replace('https://pay.google.com/gp/v/save/', ''));
    assert.equal(jwtS.payload.typ, 'savetowallet');
    assert.equal(jwtF.payload.typ, 'savetowallet');
    assert.ok(!JSON.stringify(jwtS.payload).toLowerCase().includes('prescription'));
    assert.ok(!JSON.stringify(jwtF.payload).toLowerCase().includes('prescription'));
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-06', {
  tier: 3,
  feature: 'E2E-F5 + E2E-F8 + E2E-F3',
  requirement: 'R2, Contract §2',
  title: 'Appointment subject mismatch guard rejects prescribing SELF or Member B against Member A appointment',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SubjGuard');
    const doctor = await getKnownDoctor('drSarah');
    const fmA = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'GuardA', cleanup });
    const fmB = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'GuardB', cleanup });

    const apptA = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: String(fmA.id),
      cleanup,
    });

    const badSelf = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: apptA.id, items: sampleRxItems('GuardSelf') },
      { token: doctor.accessToken },
    );
    assertStatus(badSelf, [400, 403], 'Reject SELF rx on Member A appointment');

    const badB = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: String(fmB.id), appointmentId: apptA.id, items: sampleRxItems('GuardB') },
      { token: doctor.accessToken },
    );
    assertStatus(badB, [400, 403], 'Reject Member B rx on Member A appointment');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-07', {
  tier: 3,
  feature: 'E2E-F2 + E2E-F5',
  requirement: 'R4, TEST 8',
  title: 'Doctor share-grant lifecycle: grant share -> verify grant active -> revoke grant -> revocation persisted',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('GrantLife');
    const drSarah = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'GrantChild', cleanup });
    const fmId = String(fm.id);

    const shareRes = await http.post<Record<string, unknown>>(
      `/family/members/${fmId}/share-doctor`,
      { doctorProfileId: drSarah.doctorProfileId, categories: ['MEDICAL_RECORDS'] },
      { token: patient.token },
    );
    assertStatus(shareRes, 201, 'Share with doctor');
    const grantId = String(shareRes.data?.id || shareRes.data?.grant?.id || '');
    assert.ok(grantId, `Expected grantId in share-doctor response: ${formatRawError(shareRes.data)}`);
    cleanup.trackGrant(fmId, grantId, patient.token);

    const activeGrants = unwrapArray((await http.get(`/family/members/${fmId}/grants`, { token: patient.token })).data);
    assert.ok(activeGrants.some((g) => g.id === grantId && g.isRevoked !== true), 'Grant must be active');

    assertStatus(await http.del(`/family/members/${fmId}/grants/${grantId}`, { token: patient.token }), 200, 'Revoke grant');

    const afterGrants = unwrapArray((await http.get(`/family/members/${fmId}/grants`, { token: patient.token })).data);
    const revoked = afterGrants.find((g) => g.id === grantId);
    assert.ok(!revoked || revoked.isRevoked === true, 'Revoked grant must be marked revoked or removed');

    const docAfterRevokeProf = await http.get(`/doctors/clinical-subjects/family/${fmId}/profile`, {
      token: drSarah.accessToken,
    });
    assertStatus(docAfterRevokeProf, 403, 'Doctor must receive 403 on family clinical profile after grant revocation');

    const docAfterRevokeRx = await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: drSarah.accessToken,
      query: { familyMemberId: fmId },
    });
    assertStatus(docAfterRevokeRx, 403, 'Doctor must receive 403 on family prescriptions after grant revocation');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-08', {
  tier: 3,
  feature: 'E2E-F1 + E2E-F2 + E2E-F4',
  requirement: 'R1, R3, TEST 7',
  title: 'Cross-domain clinical isolation across Lab, Dental, Vision, and Diagnostic Reports (SELF vs FAMILY_MEMBER)',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('CrossDomain');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'DomainChild', cleanup });
    const fmId = String(fm.id);

    await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });
    await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, cleanup });

    const sLab = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/lab-results`,
      { laboratoryName: tagTitle('SelfLabX'), recipientType: 'SELF', testItems: [{ testName: 'Glucose', numericValue: 92, referenceRange: '70-99' }] },
      { token: doctor.accessToken },
    );
    const fLab = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/lab-results`,
      { laboratoryName: tagTitle('FmLabX'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, testItems: [{ testName: 'Glucose', numericValue: 88, referenceRange: '70-99' }] },
      { token: doctor.accessToken },
    );
    assertStatus(sLab, 201, 'Create Self Lab');
    assertStatus(fLab, 201, 'Create Fm Lab');

    const sDent = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/dental-records`,
      { procedureName: tagTitle('SelfProphy'), recipientType: 'SELF' },
      { token: doctor.accessToken },
    );
    const fDent = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/dental-records`,
      { procedureName: tagTitle('FmProphy'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: doctor.accessToken },
    );
    assertStatus(sDent, 201, 'Create Self Dental');
    assertStatus(fDent, 201, 'Create Fm Dental');

    const sVis = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/vision-records`,
      { odSphere: -1.0, osSphere: -1.0, clinicalNotes: tagTitle('SelfVision'), recipientType: 'SELF' },
      { token: doctor.accessToken },
    );
    const fVis = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/vision-records`,
      { odSphere: -2.0, osSphere: -2.0, clinicalNotes: tagTitle('FmVision'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: doctor.accessToken },
    );
    assertStatus(sVis, 201, 'Create Self Vision');
    assertStatus(fVis, 201, 'Create Fm Vision');

    const selfLabs = unwrapArray((await http.get(`/patients/${patient.patientProfileId}/lab-results`, { token: patient.token })).data);
    const fmLabs = unwrapArray((await http.get(`/patients/${patient.patientProfileId}/lab-results`, { token: patient.token, query: { familyMemberId: fmId } })).data);
    assert.deepEqual(selfLabs.map((x) => x.id), [sLab.data.id]);
    assert.deepEqual(fmLabs.map((x) => x.id), [fLab.data.id]);

    const selfDents = unwrapArray((await http.get(`/patients/${patient.patientProfileId}/dental-records`, { token: patient.token })).data);
    const fmDents = unwrapArray((await http.get(`/patients/${patient.patientProfileId}/dental-records`, { token: patient.token, query: { familyMemberId: fmId } })).data);
    assert.deepEqual(selfDents.map((x) => x.id), [sDent.data.id]);
    assert.deepEqual(fmDents.map((x) => x.id), [fDent.data.id]);

    const selfVis = unwrapArray((await http.get(`/patients/${patient.patientProfileId}/vision-records`, { token: patient.token })).data);
    const fmVis = unwrapArray((await http.get(`/patients/${patient.patientProfileId}/vision-records`, { token: patient.token, query: { familyMemberId: fmId } })).data);
    assert.deepEqual(selfVis.map((x) => x.id), [sVis.data.id]);
    assert.deepEqual(fmVis.map((x) => x.id), [fVis.data.id]);

    // Also verify /records/dental, /records/vision, and /referrals ?familyMemberId=... scoping
    const sDentRec = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('SelfRecDent'), category: 'DENTAL', recipientType: 'SELF' },
      { token: patient.token },
    );
    const fDentRec = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('FmRecDent'), category: 'DENTAL', recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: patient.token },
    );
    assertStatus(sDentRec, 201, 'Create SELF dental record');
    assertStatus(fDentRec, 201, 'Create FM dental record');
    cleanup.trackRecord(String(sDentRec.data.id), patient.token);
    cleanup.trackRecord(String(fDentRec.data.id), patient.token);

    const sVisRec = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('SelfRecVis'), category: 'VISION', recipientType: 'SELF' },
      { token: patient.token },
    );
    const fVisRec = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('FmRecVis'), category: 'VISION', recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: patient.token },
    );
    assertStatus(sVisRec, 201, 'Create SELF vision record');
    assertStatus(fVisRec, 201, 'Create FM vision record');
    cleanup.trackRecord(String(sVisRec.data.id), patient.token);
    cleanup.trackRecord(String(fVisRec.data.id), patient.token);

    const recSelfDent = await http.get('/records/dental', { token: patient.token });
    assertStatus(recSelfDent, 200, 'GET /records/dental (SELF)');
    assert.deepEqual(unwrapArray(recSelfDent.data).map((x) => x.id), [sDentRec.data.id]);

    const recFmDent = await http.get('/records/dental', { token: patient.token, query: { familyMemberId: fmId } });
    assertStatus(recFmDent, 200, 'GET /records/dental?familyMemberId');
    assert.deepEqual(unwrapArray(recFmDent.data).map((x) => x.id), [fDentRec.data.id]);

    const recSelfVis = await http.get('/records/vision', { token: patient.token });
    assertStatus(recSelfVis, 200, 'GET /records/vision (SELF)');
    assert.deepEqual(unwrapArray(recSelfVis.data).map((x) => x.id), [sVisRec.data.id]);

    const recFmVis = await http.get('/records/vision', { token: patient.token, query: { familyMemberId: fmId } });
    assertStatus(recFmVis, 200, 'GET /records/vision?familyMemberId');
    assert.deepEqual(unwrapArray(recFmVis.data).map((x) => x.id), [fVisRec.data.id]);

    const selfReferrals = await http.get('/referrals', { token: patient.token });
    assertStatus(selfReferrals, 200, 'GET /referrals (SELF)');
    const fmReferrals = await http.get('/referrals', { token: patient.token, query: { familyMemberId: fmId } });
    assertStatus(fmReferrals, 200, 'GET /referrals?familyMemberId must be accepted (not 400)');
    for (const ref of unwrapArray(fmReferrals.data)) {
      assert.equal(ref.familyMemberId, fmId, 'GET /referrals?familyMemberId leaked non-matching referral');
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-09', {
  tier: 3,
  feature: 'E2E-F6 + E2E-F2 + E2E-F3',
  requirement: 'R1, TEST 9',
  title: 'Legacy unscoped reports coexist with new scoped FAMILY_MEMBER prescription without reassigning legacy rows',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('LegacyCoexist');
    const doctor = await getKnownDoctor('drSarah');

    const legacyRep = await http.post<Record<string, unknown>>(
      '/reports',
      {
        title: 'Prescription for ScopedKid',
        category: 'PRESCRIPTION',
        fileName: 'legacy.pdf',
        fileSize: 900,
        mimeType: 'application/pdf',
        storageUrl: 'https://cdn.careid.test/e2e/legacy.pdf',
      },
      { token: patient.token },
    );
    assertStatus(legacyRep, 201, 'Create legacy unscoped report');
    const legacyId = String(legacyRep.data.id);
    cleanup.trackReport(legacyId, patient.token);

    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ScopedKid', cleanup });
    const fmId = String(fm.id);
    const appt = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, cleanup });

    const fmRx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: appt.id, items: sampleRxItems('ScopedKid') },
      { token: doctor.accessToken },
    );
    assertStatus(fmRx, 201, 'Create scoped FM prescription');
    cleanup.trackPrescription(String(fmRx.data.id), doctor.accessToken);

    const fmReports = unwrapArray((await http.get('/reports', { token: patient.token, query: { familyMemberId: fmId } })).data);
    assert.ok(!fmReports.some((r) => r.id === legacyId), 'Legacy unscoped report must stay out of ScopedKid reports');

    const selfReports = unwrapArray((await http.get('/reports', { token: patient.token })).data);
    const preserved = selfReports.find((r) => r.id === legacyId);
    assert.ok(preserved && (preserved.familyMemberId ?? null) === null && preserved.isAmbiguousOwnership === true);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-10', {
  tier: 3,
  feature: 'E2E-F5 + E2E-F7',
  requirement: 'R5, TEST 8, 10, 12',
  title: 'Unauthorized Wallet familyMemberId rejected AND error response + git contain zero secret keys',
}, async () => {
  const patient = await onboardSyntheticPatient('WalletAuthAudit');
  const foreignRes = await http.post(
    '/wallet/google/save-link',
    { familyMemberId: KNOWN_ACTORS.familyMembers.aaravPatient.id },
    { token: patient.token },
  );
  assertStatus(foreignRes, [403, 404], 'Reject foreign familyMemberId on Wallet save-link');
  assert.deepEqual(scanTextForSecrets(formatRawError(foreignRes.raw), 'wallet 403/404 response'), []);
  assert.deepEqual(listGitTrackedSecretFiles('D:\\careid'), []);
});

testCase('T3-11', {
  tier: 3,
  feature: 'E2E-F3 + E2E-F4',
  requirement: 'R2, R3, TEST 6',
  title: 'Prescription lifecycle (Create -> Collect -> Preview -> Discontinue) preserves sourceType="Prescribed by Doctor"',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('RxLifecycle');
    const doctor = await getKnownDoctor('drSarah');
    const appt = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const createRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: appt.id, items: sampleRxItems('Life') },
      { token: doctor.accessToken },
    );
    assertStatus(createRes, 201, 'Create rx');
    const rxId = String(createRes.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);

    assertStatus(await http.patch(`/doctors/patients/${patient.patientProfileId}/prescriptions/${rxId}/collect`, {}, { token: doctor.accessToken }), 200, 'Collect rx');
    assertStatus(await http.get(`/prescriptions/${rxId}/preview`, { token: patient.token }), 200, 'Preview rx');
    assertStatus(await http.patch(`/prescriptions/${rxId}/discontinue`, { reason: '[E2E-TEST] Completed' }, { token: doctor.accessToken }), 200, 'Discontinue rx');

    const list = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    const rx = list.find((r) => r.id === rxId);
    assert.ok(rx);
    assert.equal(rx.collected, true);
    assert.equal(rx.status, 'DISCONTINUED');
    assert.equal(rx.sourceType, 'Prescribed by Doctor');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T3-12', {
  tier: 3,
  feature: 'E2E-F8 + E2E-F5',
  requirement: 'R2, R4, TEST 8',
  title: 'Patient books FAMILY_MEMBER appointment with Doctor 1; unrelated Doctor 2 gets 403; Patient cancels cleanly',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('CancelUnrel');
    const drSarah = await getKnownDoctor('drSarah');
    const drJohn = await getKnownDoctor('drJohn');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ApptCancelChild', cleanup });

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: drSarah.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: String(fm.id),
      cleanup,
    });

    const unauthAppt = await http.get(`/appointments/${appt.id}`, { token: drJohn.accessToken });
    assertStatus(unauthAppt, 403, 'Unrelated doctor GET /appointments/:id');

    const unauthFmProf = await http.get(`/doctors/clinical-subjects/family/${fm.id}/profile`, {
      token: drJohn.accessToken,
    });
    assertStatus(unauthFmProf, 403, 'Unrelated doctor GET family clinical profile');

    const cancelRes = await http.patch(
      `/appointments/${appt.id}/cancel`,
      { cancellationReason: '[E2E-TEST] Patient cancelled' },
      { token: patient.token },
    );
    assertStatus(cancelRes, 200, 'Cancel synthetic appointment');
  } finally {
    await cleanup.cleanupAll();
  }
});
