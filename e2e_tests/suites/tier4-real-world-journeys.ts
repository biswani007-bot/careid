import assert from 'node:assert/strict';
import { testCase } from '../support/harness.ts';
import { http, assertStatus, unwrapArray, apiGetRawUrl } from '../support/http-client.ts';
import { DOCTOR_WEB_URL } from '../support/env-guard.ts';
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
  HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS,
  LEGACY_2026_12_03_REPORT_IDS,
  tagTitle,
  buildMinimalPngBytes,
  buildMinimalPdfBytes,
  decodeJwt,
  scanLiveDoctorWebAndFrontends,
  listGitTrackedSecretFiles,
} from '../support/fixtures.ts';

function sampleRxItems(tag: string) {
  return [
    {
      drugName: `Metformin ${tag}`,
      dosage: '500mg',
      form: 'Tablet',
      route: 'ORAL',
      frequency: 'Twice daily (BID)',
      durationDays: 14,
      instructions: 'Take with breakfast and dinner',
    },
  ];
}

// =============================================================================
// Tier 4 — Real-World Clinical Journey Scenarios (6 Scenarios)
// =============================================================================

testCase('T4-01', {
  tier: 4,
  feature: 'E2E-F1 + E2E-F3 + E2E-F8',
  requirement: 'R1, R2, TEST 1, 3, 4',
  title: 'biswaswagat SELF read-only isolation + full synthetic SELF prescription journey (Doctor -> Backend -> Patient SELF, excluded from FM)',
}, async () => {
  // 1. Read-only verification of biswaswagat SELF vs testing
  const biswa = await getKnownPatient('biswaswagat');
  const biswaSelfRx = unwrapArray((await http.get('/patients/me/prescriptions', { token: biswa.accessToken })).data);
  const biswaTestingRx = unwrapArray((await http.get('/patients/me/prescriptions', {
    token: biswa.accessToken,
    query: { familyMemberId: KNOWN_ACTORS.familyMembers.testing.id },
  })).data);

  for (const histId of HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS) {
    assert.ok(biswaSelfRx.some((r) => r.id === histId), `biswaswagat SELF missing historical rx ${histId}`);
    assert.ok(!biswaTestingRx.some((r) => r.id === histId), `biswaswagat SELF rx ${histId} leaked into testing`);
  }

  // 2. Full write-and-cleanup SELF clinical journey on isolated synthetic patient + Dr. Sarah Jenkins
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('JourneySelf');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'JourneyTestingSibling', cleanup });
    const fmId = String(fm.id);

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      reason: tagTitle('Annual wellness consultation'),
      cleanup,
    });
    assert.equal(appt.recipientType, 'SELF');
    assert.equal(appt.familyMemberId ?? null, null);

    const rxRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'SELF',
        familyMemberId: null,
        appointmentId: appt.id,
        diagnosisCode: 'Z00.00',
        notes: tagTitle('Journey SELF prescription'),
        items: sampleRxItems('JourneySelf'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(rxRes, 201, 'Create Journey SELF rx');
    const rxId = String(rxRes.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);

    const docView = unwrapArray((await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: doctor.accessToken,
      query: { recipientType: 'SELF' },
    })).data);
    assert.ok(docView.some((r) => r.id === rxId && r.recipientType === 'SELF' && (r.familyMemberId ?? null) === null));

    const patSelfView = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    assert.ok(patSelfView.some((r) => r.id === rxId && r.sourceType === 'Prescribed by Doctor'));

    const patFmView = unwrapArray((await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmId },
    })).data);
    assert.ok(!patFmView.some((r) => r.id === rxId), 'SELF rx leaked into family member view');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T4-02', {
  tier: 4,
  feature: 'E2E-F2 + E2E-F3 + E2E-F8',
  requirement: 'R1, R2, TEST 2, 3, 4',
  title: 'testing/yhhvg read-only isolation + full synthetic FAMILY_MEMBER prescription journey (excluded from SELF & sibling)',
}, async () => {
  // 1. Read-only verification on biswaswagat -> testing & yhhvg + Dr. swagat prakash
  const biswa = await getKnownPatient('biswaswagat');
  const drSwagat = await getKnownDoctor('drSwagat');
  const testingId = KNOWN_ACTORS.familyMembers.testing.id;
  const yhhvgId = KNOWN_ACTORS.familyMembers.yhhvg.id;

  const drTestingProfile = await http.get(`/doctors/clinical-subjects/family/${testingId}/profile`, {
    token: drSwagat.accessToken,
  });
  assertStatus(drTestingProfile, 200, 'Doctor Swagat read-only GET testing profile');
  const profData = (drTestingProfile.data as Record<string, unknown>)?.data as Record<string, unknown> || drTestingProfile.data;
  assert.equal(profData.familyMemberId, testingId);
  assert.equal(profData.fullName, 'testing');

  const patTestingRx = unwrapArray((await http.get('/patients/me/prescriptions', {
    token: biswa.accessToken,
    query: { familyMemberId: testingId },
  })).data);
  for (const r of patTestingRx) {
    assert.equal(r.familyMemberId, testingId);
  }
  const patYhhvgRx = unwrapArray((await http.get('/patients/me/prescriptions', {
    token: biswa.accessToken,
    query: { familyMemberId: yhhvgId },
  })).data);
  for (const r of patYhhvgRx) {
    assert.equal(r.familyMemberId, yhhvgId);
  }

  // 2. Full write-and-cleanup FAMILY_MEMBER clinical journey on isolated synthetic patient + Dr. Sarah Jenkins
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('JourneyParent');
    const doctor = await getKnownDoctor('drSarah');
    const fmTesting = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'testing-synth', cleanup });
    const fmSibling = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'yhhvg-synth', cleanup });
    const fmTargetId = String(fmTesting.id);
    const fmSibId = String(fmSibling.id);

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmTargetId,
      reason: tagTitle('Family pediatric consultation'),
      cleanup,
    });
    assert.equal(appt.recipientType, 'FAMILY_MEMBER');
    assert.equal(appt.familyMemberId, fmTargetId);

    const docSubjProf = await http.get<Record<string, unknown>>(
      `/doctors/clinical-subjects/family/${fmTargetId}/profile`,
      { token: doctor.accessToken },
    );
    assertStatus(docSubjProf, 200, 'Doctor views synthetic family clinical profile');
    const subjData = (docSubjProf.data?.data as Record<string, unknown>) || docSubjProf.data;
    assert.equal(subjData.fullName, 'testing-synth');
    assert.equal(subjData.subjectType, 'FAMILY_MEMBER');

    const rxRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: fmTargetId,
        appointmentId: appt.id,
        diagnosisCode: 'J02.9',
        notes: tagTitle('Journey FAMILY_MEMBER prescription'),
        items: sampleRxItems('JourneyFm'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(rxRes, 201, 'Create Journey FAMILY_MEMBER rx');
    const rxId = String(rxRes.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);
    assert.equal(rxRes.data.familyMemberId, fmTargetId);
    assert.equal(rxRes.data.clinicalSubjectName, 'testing-synth');

    const targetList = unwrapArray((await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmTargetId },
    })).data);
    assert.ok(targetList.some((r) => r.id === rxId), 'FM prescription must appear under target member');

    const selfList = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    assert.ok(!selfList.some((r) => r.id === rxId), 'FM prescription must NOT appear under SELF');

    const sibList = unwrapArray((await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmSibId },
    })).data);
    assert.ok(!sibList.some((r) => r.id === rxId), 'FM prescription must NOT appear under sibling member');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T4-03', {
  tier: 4,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Read-only historical unscoped audit: biswaswagat 2026-12-03 reports & historical prescriptions preserved without reassignment',
}, async () => {
  const biswa = await getKnownPatient('biswaswagat');

  // 1. Check all 6 legacy 2026-12-03 medical_reports under SELF
  const selfReports = unwrapArray((await http.get('/reports', { token: biswa.accessToken })).data);
  for (const legacyId of LEGACY_2026_12_03_REPORT_IDS) {
    const row = selfReports.find((r) => r.id === legacyId);
    assert.ok(row, `Legacy 2026-12-03 report ${legacyId} must remain preserved`);
    assert.equal(row.familyMemberId ?? null, null, `Legacy report ${legacyId} must stay familyMemberId=null`);
    assert.equal(row.isAmbiguousOwnership, true, `Legacy report ${legacyId} must be flagged isAmbiguousOwnership=true`);
  }

  // 2. Verify NONE of them leaked into testing or yhhvg
  for (const fm of [KNOWN_ACTORS.familyMembers.testing, KNOWN_ACTORS.familyMembers.yhhvg]) {
    const fmReports = unwrapArray((await http.get('/reports', {
      token: biswa.accessToken,
      query: { familyMemberId: fm.id },
    })).data);
    for (const legacyId of LEGACY_2026_12_03_REPORT_IDS) {
      assert.ok(!fmReports.some((r) => r.id === legacyId), `Legacy report ${legacyId} leaked to ${fm.fullName}`);
    }
  }

  // 3. Verify historical prescriptions retain ownership
  const selfRx = unwrapArray((await http.get('/patients/me/prescriptions', { token: biswa.accessToken })).data);
  for (const histId of HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS) {
    const rx = selfRx.find((r) => r.id === histId);
    assert.ok(rx, `Historical prescription ${histId} missing`);
    assert.equal(rx.patientProfileId, KNOWN_ACTORS.patients.biswaswagat.patientProfileId);
    assert.equal(rx.familyMemberId ?? null, null);
  }
});

testCase('T4-04', {
  tier: 4,
  feature: 'E2E-F1 + E2E-F2 + E2E-F4',
  requirement: 'R3, R4, TEST 5, 6, 7',
  title: 'Multi-subject Patient Vault journey: 2 family members, uploads + labs + dental/vision + prescriptions, switching & no duplicates',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('VaultJourney');
    const doctor = await getKnownDoctor('drSarah');
    const fmA = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'VaultMemberA', cleanup });
    const fmB = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'VaultMemberB', cleanup });
    const fmAId = String(fmA.id);
    const fmBId = String(fmB.id);

    const aS = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });
    const aA = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmAId, cleanup });
    const aB = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmBId, cleanup });

    // Prescriptions for SELF, A, B
    const rxS = await http.post<Record<string, unknown>>(`/doctors/patients/${patient.patientProfileId}/prescriptions`, { recipientType: 'SELF', appointmentId: aS.id, items: sampleRxItems('VS') }, { token: doctor.accessToken });
    const rxA = await http.post<Record<string, unknown>>(`/doctors/patients/${patient.patientProfileId}/prescriptions`, { recipientType: 'FAMILY_MEMBER', familyMemberId: fmAId, appointmentId: aA.id, items: sampleRxItems('VA') }, { token: doctor.accessToken });
    const rxB = await http.post<Record<string, unknown>>(`/doctors/patients/${patient.patientProfileId}/prescriptions`, { recipientType: 'FAMILY_MEMBER', familyMemberId: fmBId, appointmentId: aB.id, items: sampleRxItems('VB') }, { token: doctor.accessToken });
    assertStatus(rxS, 201, 'rxS');
    assertStatus(rxA, 201, 'rxA');
    assertStatus(rxB, 201, 'rxB');
    cleanup.trackPrescription(String(rxS.data.id), doctor.accessToken);
    cleanup.trackPrescription(String(rxA.data.id), doctor.accessToken);
    cleanup.trackPrescription(String(rxB.data.id), doctor.accessToken);

    // Patient uploads for SELF, A, B
    for (const target of [
      { label: 'Self', fmId: undefined as string | undefined },
      { label: 'A', fmId: fmAId },
      { label: 'B', fmId: fmBId },
    ]) {
      const fd = new FormData();
      fd.append('file', new Blob([buildMinimalPdfBytes(`Vault ${target.label}`)], { type: 'application/pdf' }), `vault-${target.label}.pdf`);
      fd.append('title', tagTitle(`Vault Upload ${target.label}`));
      fd.append('category', 'GENERAL_MEDICAL');
      fd.append('recordType', 'Prescription');
      fd.append('recipientType', target.fmId ? 'FAMILY_MEMBER' : 'SELF');
      if (target.fmId) fd.append('familyMemberId', target.fmId);

      const up = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
      assertStatus(up, 201, `Upload ${target.label}`);
      cleanup.trackRecord(String(up.data.id), patient.token);
      assert.equal(up.data.sourceType, 'Uploaded by Patient');
      assert.equal(up.data.isVerified, false);
    }

    // Lab reports for SELF, A, B
    const labS = await http.post<Record<string, unknown>>(`/doctors/patients/${patient.patientProfileId}/lab-results`, { laboratoryName: tagTitle('Lab S'), recipientType: 'SELF', testItems: [{ testName: 'HbA1c', numericValue: 5.4, referenceRange: '4.0-5.6' }] }, { token: doctor.accessToken });
    const labA = await http.post<Record<string, unknown>>(`/doctors/patients/${patient.patientProfileId}/lab-results`, { laboratoryName: tagTitle('Lab A'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmAId, testItems: [{ testName: 'HbA1c', numericValue: 5.1, referenceRange: '4.0-5.6' }] }, { token: doctor.accessToken });
    const labB = await http.post<Record<string, unknown>>(`/doctors/patients/${patient.patientProfileId}/lab-results`, { laboratoryName: tagTitle('Lab B'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmBId, testItems: [{ testName: 'HbA1c', numericValue: 5.8, referenceRange: '4.0-5.6' }] }, { token: doctor.accessToken });
    assertStatus(labS, 201, 'labS');
    assertStatus(labA, 201, 'labA');
    assertStatus(labB, 201, 'labB');

    // Switch SELF -> A -> B -> SELF and verify strict 1:1 counts & zero leakage
    for (const step of [
      { name: 'SELF', fmId: undefined as string | undefined, expectedRx: rxS.data.id, expectedLab: labS.data.id },
      { name: 'Member A', fmId: fmAId, expectedRx: rxA.data.id, expectedLab: labA.data.id },
      { name: 'Member B', fmId: fmBId, expectedRx: rxB.data.id, expectedLab: labB.data.id },
      { name: 'SELF again', fmId: undefined as string | undefined, expectedRx: rxS.data.id, expectedLab: labS.data.id },
    ]) {
      const query = step.fmId ? { familyMemberId: step.fmId } : undefined;
      const rxs = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token, query })).data);
      const recs = unwrapArray((await http.get('/records', { token: patient.token, query })).data);
      const labs = unwrapArray((await http.get(`/patients/${patient.patientProfileId}/lab-results`, { token: patient.token, query })).data);

      assert.equal(rxs.length, 1, `${step.name}: expected 1 rx, got ${rxs.length}`);
      assert.equal(rxs[0].id, step.expectedRx);
      assert.equal(rxs[0].sourceType, 'Prescribed by Doctor');
      assert.equal(rxs[0].isVerified, true);

      assert.equal(recs.length, 1, `${step.name}: expected 1 uploaded record, got ${recs.length}`);
      assert.equal(recs[0].sourceType, 'Uploaded by Patient');
      assert.equal(recs[0].isVerified, false);

      assert.equal(labs.length, 1, `${step.name}: expected 1 lab report, got ${labs.length}`);
      assert.equal(labs[0].id, step.expectedLab);
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T4-05', {
  tier: 4,
  feature: 'E2E-F5',
  requirement: 'R4, TEST 8',
  title: 'Adversarial cross-account & privilege boundary audit against biswaswagat, testing, yhhvg, and Sophia Davis (read-only)',
}, async () => {
  const attackerPat = await onboardSyntheticPatient('AdversaryPat');
  const drJohn = await getKnownDoctor('drJohn');
  const drVet = await getKnownDoctor('drEmilyVet');
  const biswaId = KNOWN_ACTORS.patients.biswaswagat.patientProfileId;
  const testingId = KNOWN_ACTORS.familyMembers.testing.id;
  const yhhvgId = KNOWN_ACTORS.familyMembers.yhhvg.id;
  const sophiaId = KNOWN_ACTORS.familyMembers.sophiaArchived.id;

  // Attacker patient cannot access biswaswagat or testing/yhhvg across any endpoint
  assertStatus(await http.get(`/patients/${biswaId}/prescriptions`, { token: attackerPat.token }), 403, 'Attacker GET biswaswagat rx');
  assertStatus(await http.get('/patients/me/prescriptions', { token: attackerPat.token, query: { familyMemberId: testingId } }), [403, 404], 'Attacker GET testing rx');
  assertStatus(await http.get('/records', { token: attackerPat.token, query: { familyMemberId: yhhvgId } }), [403, 404], 'Attacker GET yhhvg records');
  assertStatus(await http.get('/reports', { token: attackerPat.token, query: { familyMemberId: testingId } }), [403, 404], 'Attacker GET testing reports');
  assertStatus(await http.post('/wallet/google/save-link', { familyMemberId: testingId }, { token: attackerPat.token }), [403, 404], 'Attacker Wallet for testing');

  // Unrelated doctor & Vet doctor blocked from biswaswagat / testing / yhhvg
  assertStatus(await http.get(`/doctors/patients/${biswaId}/prescriptions`, { token: drJohn.accessToken }), 403, 'Unrelated doctor GET biswaswagat rx');
  assertStatus(await http.get(`/doctors/clinical-subjects/family/${testingId}/profile`, { token: drJohn.accessToken }), 403, 'Unrelated doctor GET testing profile');
  assertStatus(await http.get(`/doctors/patients/${biswaId}/prescriptions`, { token: drVet.accessToken }), 403, 'Vet doctor GET biswaswagat rx');
  assertStatus(await http.get(`/doctors/clinical-subjects/family/${yhhvgId}/profile`, { token: drVet.accessToken }), 403, 'Vet doctor GET yhhvg profile');

  // Archived member Sophia Davis rejected for clinical queries on biswaswagat
  const biswa = await getKnownPatient('biswaswagat');
  assertStatus(
    await http.get('/patients/me/prescriptions', { token: biswa.accessToken, query: { familyMemberId: sophiaId } }),
    [403, 404],
    'Archived Sophia Davis rejected on prescriptions',
  );
  assertStatus(
    await http.post('/wallet/google/save-link', { familyMemberId: sophiaId }, { token: biswa.accessToken }),
    [403, 404],
    'Archived Sophia Davis rejected on Wallet save-link',
  );
});

testCase('T4-06', {
  tier: 4,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 10, 12',
  title: 'End-to-end Google Wallet pass generation (SELF + FAMILY_MEMBER), JWT signature/PHI audit & full secret-leakage scan',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('WalletJourney');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'WalletJourneyKid', cleanup });
    const fmId = String(fm.id);

    const selfWallet = await http.post<Record<string, unknown>>('/wallet/google/save-link', {}, { token: patient.token });
    assertStatus(selfWallet, 200, 'Wallet SELF save-link');
    const fmWallet = await http.post<Record<string, unknown>>('/wallet/google/save-link', { familyMemberId: fmId }, { token: patient.token });
    assertStatus(fmWallet, 200, 'Wallet FM save-link');

    assert.notEqual(selfWallet.data.passObjectId, fmWallet.data.passObjectId);
    assert.equal(selfWallet.data.issuerId, '3388000000023253229');

    for (const check of [
      { resData: selfWallet.data, isFm: false },
      { resData: fmWallet.data, isFm: true },
    ]) {
      const { resData, isFm } = check;
      const saveUrl = String(resData.saveUrl);
      assert.ok(saveUrl.startsWith('https://pay.google.com/gp/v/save/'));
      const decoded = decodeJwt(saveUrl.replace('https://pay.google.com/gp/v/save/', ''));
      assert.equal(decoded.header.alg, 'RS256');
      assert.equal(decoded.header.typ, 'JWT');
      assert.ok(typeof decoded.payload.iss === 'string' && decoded.payload.iss.length > 0, 'Expected JWT iss claim');
      assert.ok(typeof decoded.payload.iat === 'number' && decoded.payload.iat > 1700000000, 'Expected JWT iat claim');
      assert.equal(decoded.payload.typ, 'savetowallet');
      assert.equal(decoded.payload.aud, 'google');

      const inner = decoded.payload.payload as {
        genericClasses?: Array<Record<string, unknown>>;
        genericObjects?: Array<Record<string, unknown>>;
      };
      assert.ok(Array.isArray(inner?.genericClasses) && inner.genericClasses.length === 1, 'Expected 1 genericClass');
      assert.equal(inner.genericClasses[0].id, resData.classId, 'genericClasses[0].id must match classId');
      assert.ok(Array.isArray(inner?.genericObjects) && inner.genericObjects.length === 1, 'Expected 1 genericObject');

      const obj = inner.genericObjects[0];
      assert.equal(obj.id, resData.objectId, 'genericObjects[0].id must match objectId');
      assert.equal(obj.classId, resData.classId, 'genericObjects[0].classId must match classId');
      assert.ok(String(obj.id).includes(isFm ? 'fm_' : 'self_'), `Expected ${isFm ? 'fm_' : 'self_'} prefix on object id`);
      const headerVal = ((obj.header as Record<string, unknown>)?.defaultValue as Record<string, unknown>)?.value;
      assert.equal(headerVal, isFm ? 'Test Family Subject' : 'Test Patient');

      const serialized = JSON.stringify(inner).toLowerCase();
      for (const forbidden of ['private_key', 'diagnosis', 'prescription', 'amoxicillin', 'hemoglobin', 'icd10', 'walletjourneykid']) {
        assert.ok(!serialized.includes(forbidden), `Wallet pass payload must not include "${forbidden}"`);
      }
    }

    // Full secret scan across Doctor Web live assets (incl. lazy chunks) + local frontend repos + built APKs + git ls-files
    const hits = await scanLiveDoctorWebAndFrontends(DOCTOR_WEB_URL, apiGetRawUrl);
    assert.deepEqual(hits, [], `Secret leakage detected: ${hits.join('; ')}`);

    const tracked = listGitTrackedSecretFiles('D:\\careid');
    assert.deepEqual(tracked, [], `Tracked secret files found in git: ${tracked.join(', ')}`);
  } finally {
    await cleanup.cleanupAll();
  }
});
