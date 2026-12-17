import assert from 'node:assert/strict';
import { testCase } from '../support/harness.ts';
import { http, assertStatus, unwrapArray, formatRawError, apiGetRawUrl } from '../support/http-client.ts';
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
  scanTextForSecrets,
  scanLiveDoctorWebAndFrontends,
  listGitTrackedSecretFiles,
} from '../support/fixtures.ts';

function sampleRxItems(tag: string) {
  return [
    {
      drugName: `Amoxicillin ${tag}`,
      dosage: '500mg',
      form: 'Tablet',
      route: 'ORAL',
      frequency: 'Twice daily (BID)',
      durationDays: 5,
      instructions: 'Take after meals',
    },
  ];
}

// =============================================================================
// E2E-F1: Patient SELF Clinical Isolation (familyMemberId = null)
// =============================================================================

testCase('T1-F1-01', {
  tier: 1,
  feature: 'E2E-F1',
  requirement: 'R1, TEST 1, 4',
  title: 'Patient GET /patients/me/prescriptions returns SELF prescriptions only (familyMemberId === null)',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SelfRxOnly');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({
      patientToken: patient.token,
      fullName: tagTitle('ChildMember'),
      relationship: 'Child',
      relationshipType: 'CHILD',
      cleanup,
    });
    const fmId = String(fm.id);

    const selfAppt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });
    const fmAppt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const selfRxRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'SELF',
        familyMemberId: null,
        appointmentId: selfAppt.id,
        diagnosisCode: 'J00',
        notes: tagTitle('SELF Rx'),
        items: sampleRxItems('Self'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(selfRxRes, 201, 'Create SELF prescription');
    const selfRxId = String(selfRxRes.data?.id);
    cleanup.trackPrescription(selfRxId, doctor.accessToken);

    const fmRxRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: fmId,
        appointmentId: fmAppt.id,
        diagnosisCode: 'J01',
        notes: tagTitle('FM Rx'),
        items: sampleRxItems('Family'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(fmRxRes, 201, 'Create FAMILY_MEMBER prescription');
    const fmRxId = String(fmRxRes.data?.id);
    cleanup.trackPrescription(fmRxId, doctor.accessToken);

    const listRes = await http.get('/patients/me/prescriptions', { token: patient.token });
    assertStatus(listRes, 200, 'GET /patients/me/prescriptions (SELF)');
    const list = unwrapArray(listRes.data);

    assert.ok(list.some((r) => r.id === selfRxId), 'SELF prescription must appear under SELF');
    assert.ok(!list.some((r) => r.id === fmRxId), 'FAMILY_MEMBER prescription must NOT appear under SELF');
    for (const item of list) {
      assert.equal(item.familyMemberId ?? null, null, `Expected familyMemberId=null on SELF rx ${item.id}`);
      assert.equal(item.recipientType, 'SELF', `Expected recipientType='SELF' on rx ${item.id}`);
    }

    const patByIdRes = await http.get(`/patients/${patient.patientProfileId}/prescriptions`, { token: patient.token });
    assertStatus(patByIdRes, 200, 'GET /patients/:patientProfileId/prescriptions (SELF)');
    const patByIdList = unwrapArray(patByIdRes.data);
    assert.ok(patByIdList.some((r) => r.id === selfRxId), 'SELF rx missing in GET /patients/:id/prescriptions');
    assert.ok(!patByIdList.some((r) => r.id === fmRxId), 'FAMILY_MEMBER rx leaked into GET /patients/:id/prescriptions (SELF)');
    for (const item of patByIdList) {
      assert.equal(item.familyMemberId ?? null, null, `Expected familyMemberId=null on /patients/:id/prescriptions rx ${item.id}`);
      assert.equal(item.recipientType, 'SELF', `Expected recipientType='SELF' on /patients/:id/prescriptions rx ${item.id}`);
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F1-02', {
  tier: 1,
  feature: 'E2E-F1',
  requirement: 'R1, R3, TEST 7',
  title: 'Patient GET /records (SELF) excludes FAMILY_MEMBER records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SelfRec');
    const fm = await createSyntheticFamilyMember({
      patientToken: patient.token,
      fullName: tagTitle('SiblingRec'),
      cleanup,
    });
    const fmId = String(fm.id);

    const selfCreate = await http.post<Record<string, unknown>>(
      '/records',
      {
        title: tagTitle('SELF Record'),
        category: 'GENERAL_MEDICAL',
        recipientType: 'SELF',
      },
      { token: patient.token },
    );
    assertStatus(selfCreate, 201, 'Create SELF medical record');
    const selfRecId = String(selfCreate.data?.id);
    cleanup.trackRecord(selfRecId, patient.token);

    const fmCreate = await http.post<Record<string, unknown>>(
      '/records',
      {
        title: tagTitle('FM Record'),
        category: 'GENERAL_MEDICAL',
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: fmId,
      },
      { token: patient.token },
    );
    assertStatus(fmCreate, 201, 'Create FAMILY_MEMBER medical record');
    const fmRecId = String(fmCreate.data?.id);
    cleanup.trackRecord(fmRecId, patient.token);

    const listRes = await http.get('/records', { token: patient.token });
    assertStatus(listRes, 200, 'GET /records (SELF)');
    const records = unwrapArray(listRes.data);

    assert.ok(records.some((r) => r.id === selfRecId), 'SELF record must appear in GET /records');
    assert.ok(!records.some((r) => r.id === fmRecId), 'FAMILY_MEMBER record must NOT appear in SELF GET /records');
    for (const r of records) {
      assert.equal(r.familyMemberId ?? null, null, `Expected familyMemberId=null on SELF record ${r.id}`);
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F1-03', {
  tier: 1,
  feature: 'E2E-F1',
  requirement: 'R1, R3, TEST 7',
  title: 'GET /records/dental & /records/vision (SELF) return only SELF dental/vision records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SelfDentVis');
    const fm = await createSyntheticFamilyMember({
      patientToken: patient.token,
      fullName: tagTitle('DentVisMember'),
      cleanup,
    });
    const fmId = String(fm.id);

    const selfDental = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('SELF Dental'), category: 'DENTAL', recipientType: 'SELF' },
      { token: patient.token },
    );
    assertStatus(selfDental, 201, 'Create SELF dental record');
    cleanup.trackRecord(String(selfDental.data.id), patient.token);

    const fmDental = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('FM Dental'), category: 'DENTAL', recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: patient.token },
    );
    assertStatus(fmDental, 201, 'Create FM dental record');
    cleanup.trackRecord(String(fmDental.data.id), patient.token);

    const selfVision = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('SELF Vision'), category: 'VISION', recipientType: 'SELF' },
      { token: patient.token },
    );
    assertStatus(selfVision, 201, 'Create SELF vision record');
    cleanup.trackRecord(String(selfVision.data.id), patient.token);

    const fmVision = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('FM Vision'), category: 'VISION', recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: patient.token },
    );
    assertStatus(fmVision, 201, 'Create FM vision record');
    cleanup.trackRecord(String(fmVision.data.id), patient.token);

    const dentalRes = await http.get('/records/dental', { token: patient.token });
    assertStatus(dentalRes, 200, 'GET /records/dental (SELF)');
    const dentalList = unwrapArray(dentalRes.data);
    assert.ok(dentalList.some((r) => r.id === selfDental.data.id), 'SELF dental record missing');
    assert.ok(!dentalList.some((r) => r.id === fmDental.data.id), 'FM dental record leaked into SELF');
    for (const r of dentalList) {
      assert.equal(r.familyMemberId ?? null, null, `SELF /records/dental returned non-null familyMemberId on ${r.id}`);
    }

    const fmDentalRes = await http.get('/records/dental', {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(fmDentalRes, 200, 'GET /records/dental?familyMemberId');
    const fmDentalList = unwrapArray(fmDentalRes.data);
    assert.ok(fmDentalList.some((r) => r.id === fmDental.data.id), 'FM dental record missing under ?familyMemberId');
    assert.ok(!fmDentalList.some((r) => r.id === selfDental.data.id), 'SELF dental record leaked into ?familyMemberId');
    for (const r of fmDentalList) {
      assert.equal(r.familyMemberId, fmId, `FM /records/dental returned wrong familyMemberId on ${r.id}`);
    }

    const visionRes = await http.get('/records/vision', { token: patient.token });
    assertStatus(visionRes, 200, 'GET /records/vision (SELF)');
    const visionList = unwrapArray(visionRes.data);
    assert.ok(visionList.some((r) => r.id === selfVision.data.id), 'SELF vision record missing');
    assert.ok(!visionList.some((r) => r.id === fmVision.data.id), 'FM vision record leaked into SELF');
    for (const r of visionList) {
      assert.equal(r.familyMemberId ?? null, null, `SELF /records/vision returned non-null familyMemberId on ${r.id}`);
    }

    const fmVisionRes = await http.get('/records/vision', {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(fmVisionRes, 200, 'GET /records/vision?familyMemberId');
    const fmVisionList = unwrapArray(fmVisionRes.data);
    assert.ok(fmVisionList.some((r) => r.id === fmVision.data.id), 'FM vision record missing under ?familyMemberId');
    assert.ok(!fmVisionList.some((r) => r.id === selfVision.data.id), 'SELF vision record leaked into ?familyMemberId');
    for (const r of fmVisionList) {
      assert.equal(r.familyMemberId, fmId, `FM /records/vision returned wrong familyMemberId on ${r.id}`);
    }

    const selfRefRes = await http.get('/referrals', { token: patient.token });
    assertStatus(selfRefRes, 200, 'GET /referrals (SELF)');
    const fmRefRes = await http.get('/referrals', {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(fmRefRes, 200, 'GET /referrals?familyMemberId must be accepted (not 400)');
    for (const r of unwrapArray(fmRefRes.data)) {
      assert.equal(r.familyMemberId, fmId, 'GET /referrals?familyMemberId leaked non-matching row');
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F1-04', {
  tier: 1,
  feature: 'E2E-F1',
  requirement: 'R1, TEST 7',
  title: 'GET /patients/:id/lab-results & GET /reports (SELF) return only SELF labs and reports',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SelfLabRep');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({
      patientToken: patient.token,
      fullName: tagTitle('LabRepMember'),
      cleanup,
    });
    const fmId = String(fm.id);

    await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });
    await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const selfLab = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/lab-results`,
      {
        laboratoryName: tagTitle('SELF Lab'),
        recipientType: 'SELF',
        testItems: [{ testName: 'Hemoglobin', numericValue: 14.2, unit: 'g/dL', referenceRange: '13.5 - 17.5 g/dL' }],
      },
      { token: doctor.accessToken },
    );
    assertStatus(selfLab, 201, 'Create SELF lab result');

    const fmLab = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/lab-results`,
      {
        laboratoryName: tagTitle('FM Lab'),
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: fmId,
        testItems: [{ testName: 'Hemoglobin', numericValue: 11.8, unit: 'g/dL', referenceRange: '12.0 - 15.5 g/dL' }],
      },
      { token: doctor.accessToken },
    );
    assertStatus(fmLab, 201, 'Create FM lab result');

    const selfRep = await http.post<Record<string, unknown>>(
      '/reports',
      {
        title: tagTitle('SELF Report'),
        category: 'LAB',
        fileName: 'self_lab.pdf',
        fileSize: 1024,
        mimeType: 'application/pdf',
        storageUrl: 'https://cdn.careid.test/e2e/self_lab.pdf',
        recipientType: 'SELF',
      },
      { token: patient.token },
    );
    assertStatus(selfRep, 201, 'Create SELF report');
    cleanup.trackReport(String(selfRep.data.id), patient.token);

    const fmRep = await http.post<Record<string, unknown>>(
      '/reports',
      {
        title: tagTitle('FM Report'),
        category: 'LAB',
        fileName: 'fm_lab.pdf',
        fileSize: 1024,
        mimeType: 'application/pdf',
        storageUrl: 'https://cdn.careid.test/e2e/fm_lab.pdf',
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: fmId,
      },
      { token: patient.token },
    );
    assertStatus(fmRep, 201, 'Create FM report');
    cleanup.trackReport(String(fmRep.data.id), patient.token);

    const labsRes = await http.get(`/patients/${patient.patientProfileId}/lab-results`, { token: patient.token });
    assertStatus(labsRes, 200, 'GET /patients/:id/lab-results (SELF)');
    const labs = unwrapArray(labsRes.data);
    assert.ok(labs.some((l) => l.id === selfLab.data.id), 'SELF lab result missing');
    assert.ok(!labs.some((l) => l.id === fmLab.data.id), 'FM lab result leaked into SELF');

    const repsRes = await http.get('/reports', { token: patient.token });
    assertStatus(repsRes, 200, 'GET /reports (SELF)');
    const reps = unwrapArray(repsRes.data);
    assert.ok(reps.some((r) => r.id === selfRep.data.id), 'SELF report missing');
    assert.ok(!reps.some((r) => r.id === fmRep.data.id), 'FM report leaked into SELF');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F1-05', {
  tier: 1,
  feature: 'E2E-F1',
  requirement: 'R1, R4',
  title: 'Multipart POST /records/upload omitting recipientType and familyMemberId defaults to SELF and appears in GET /records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SelfUpload');
    const fd = new FormData();
    fd.append('file', new Blob([buildMinimalPngBytes()], { type: 'image/png' }), 'self-doc.png');
    fd.append('title', tagTitle('SELF Upload Doc'));
    fd.append('category', 'GENERAL_MEDICAL');
    fd.append('recordType', 'Clinical Note');

    const upRes = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
    assertStatus(upRes, 201, 'POST /records/upload (omitted recipientType/familyMemberId)');
    const recId = String(upRes.data?.id);
    cleanup.trackRecord(recId, patient.token);

    assert.equal(upRes.data.familyMemberId ?? null, null, 'Uploaded SELF record must default to familyMemberId=null');
    assert.equal(upRes.data.recipientType, 'SELF', 'Uploaded SELF record must default to recipientType=SELF');

    const listRes = await http.get('/records', { token: patient.token });
    assertStatus(listRes, 200, 'GET /records after SELF upload');
    const records = unwrapArray(listRes.data);
    assert.ok(records.some((r) => r.id === recId), 'Uploaded SELF record must appear in GET /records');
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F2: Patient FAMILY_MEMBER Clinical Isolation & Switching
// =============================================================================

testCase('T1-F2-01', {
  tier: 1,
  feature: 'E2E-F2',
  requirement: 'R1, TEST 2, 3',
  title: 'GET /patients/me/prescriptions?familyMemberId=<fmId> returns only that member prescriptions',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('FmRxIso');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({
      patientToken: patient.token,
      fullName: tagTitle('TargetFm'),
      cleanup,
    });
    const fmId = String(fm.id);

    const selfAppt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });
    const fmAppt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const selfRx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: selfAppt.id, items: sampleRxItems('Self') },
      { token: doctor.accessToken },
    );
    assertStatus(selfRx, 201, 'Create SELF rx');
    cleanup.trackPrescription(String(selfRx.data.id), doctor.accessToken);

    const fmRx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: fmAppt.id, items: sampleRxItems('Fm') },
      { token: doctor.accessToken },
    );
    assertStatus(fmRx, 201, 'Create FM rx');
    cleanup.trackPrescription(String(fmRx.data.id), doctor.accessToken);

    const fmListRes = await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(fmListRes, 200, 'GET /patients/me/prescriptions?familyMemberId');
    const fmList = unwrapArray(fmListRes.data);

    assert.ok(fmList.some((r) => r.id === fmRx.data.id), 'FM rx must appear under ?familyMemberId');
    assert.ok(!fmList.some((r) => r.id === selfRx.data.id), 'SELF rx must NOT appear under ?familyMemberId');
    for (const item of fmList) {
      assert.equal(item.familyMemberId, fmId);
      assert.equal(item.recipientType, 'FAMILY_MEMBER');
    }

    const patByIdFmRes = await http.get(`/patients/${patient.patientProfileId}/prescriptions`, {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(patByIdFmRes, 200, 'GET /patients/:patientProfileId/prescriptions?familyMemberId');
    const patByIdFmList = unwrapArray(patByIdFmRes.data);
    assert.ok(patByIdFmList.some((r) => r.id === fmRx.data.id), 'FM rx missing in GET /patients/:id/prescriptions?familyMemberId');
    assert.ok(!patByIdFmList.some((r) => r.id === selfRx.data.id), 'SELF rx leaked into GET /patients/:id/prescriptions?familyMemberId');
    for (const item of patByIdFmList) {
      assert.equal(item.familyMemberId, fmId);
      assert.equal(item.recipientType, 'FAMILY_MEMBER');
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F2-02', {
  tier: 1,
  feature: 'E2E-F2',
  requirement: 'R1, R3, TEST 7',
  title: 'GET /records?familyMemberId=<fmId> excludes SELF and sibling member records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('FmRecIso');
    const fmA = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: tagTitle('FmA'), cleanup });
    const fmB = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: tagTitle('FmB'), cleanup });
    const fmAId = String(fmA.id);
    const fmBId = String(fmB.id);

    const rSelf = await http.post<Record<string, unknown>>('/records', { title: tagTitle('RecSelf'), recipientType: 'SELF' }, { token: patient.token });
    const rA = await http.post<Record<string, unknown>>('/records', { title: tagTitle('RecA'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmAId }, { token: patient.token });
    const rB = await http.post<Record<string, unknown>>('/records', { title: tagTitle('RecB'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmBId }, { token: patient.token });
    assertStatus(rSelf, 201, 'Create Self rec');
    assertStatus(rA, 201, 'Create FmA rec');
    assertStatus(rB, 201, 'Create FmB rec');
    cleanup.trackRecord(String(rSelf.data.id), patient.token);
    cleanup.trackRecord(String(rA.data.id), patient.token);
    cleanup.trackRecord(String(rB.data.id), patient.token);

    const resA = await http.get('/records', { token: patient.token, query: { familyMemberId: fmAId } });
    assertStatus(resA, 200, 'GET /records?familyMemberId=fmA');
    const listA = unwrapArray(resA.data);

    assert.ok(listA.some((x) => x.id === rA.data.id), 'Member A record missing');
    assert.ok(!listA.some((x) => x.id === rSelf.data.id), 'SELF record leaked into Member A');
    assert.ok(!listA.some((x) => x.id === rB.data.id), 'Member B record leaked into Member A');
    for (const item of listA) {
      assert.equal(item.familyMemberId, fmAId);
    }

    const fmDent = await http.get('/records/dental', { token: patient.token, query: { familyMemberId: fmAId } });
    assertStatus(fmDent, 200, 'GET /records/dental?familyMemberId=fmA');
    assert.equal(unwrapArray(fmDent.data).length, 0, 'Expected 0 dental records for fmA');

    const fmVis = await http.get('/records/vision', { token: patient.token, query: { familyMemberId: fmAId } });
    assertStatus(fmVis, 200, 'GET /records/vision?familyMemberId=fmA');
    assert.equal(unwrapArray(fmVis.data).length, 0, 'Expected 0 vision records for fmA');

    const fmRefs = await http.get('/referrals', { token: patient.token, query: { familyMemberId: fmAId } });
    assertStatus(fmRefs, 200, 'GET /referrals?familyMemberId=fmA');
    for (const ref of unwrapArray(fmRefs.data)) {
      assert.equal(ref.familyMemberId, fmAId, 'GET /referrals?familyMemberId leaked non-matching referral');
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F2-03', {
  tier: 1,
  feature: 'E2E-F2',
  requirement: 'R1, TEST 7',
  title: 'GET /patients/:id/lab-results?familyMemberId=<fmId> & GET /reports?familyMemberId=<fmId> isolate member data',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('FmLabRep');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: tagTitle('LabFm'), cleanup });
    const fmId = String(fm.id);

    await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });
    await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, cleanup });

    const selfLab = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/lab-results`,
      { laboratoryName: tagTitle('SelfLab'), recipientType: 'SELF', testItems: [{ testName: 'WBC', numericValue: 6.1, referenceRange: '4.5-11.0' }] },
      { token: doctor.accessToken },
    );
    const fmLab = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/lab-results`,
      { laboratoryName: tagTitle('FmLab'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, testItems: [{ testName: 'WBC', numericValue: 7.4, referenceRange: '4.5-11.0' }] },
      { token: doctor.accessToken },
    );
    assertStatus(selfLab, 201, 'Create Self lab');
    assertStatus(fmLab, 201, 'Create Fm lab');

    const selfRep = await http.post<Record<string, unknown>>(
      '/reports',
      { title: tagTitle('SelfRep'), category: 'LAB', fileName: 's.pdf', fileSize: 512, mimeType: 'application/pdf', storageUrl: 'https://cdn.careid.test/e2e/s.pdf', recipientType: 'SELF' },
      { token: patient.token },
    );
    const fmRep = await http.post<Record<string, unknown>>(
      '/reports',
      { title: tagTitle('FmRep'), category: 'LAB', fileName: 'f.pdf', fileSize: 512, mimeType: 'application/pdf', storageUrl: 'https://cdn.careid.test/e2e/f.pdf', recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: patient.token },
    );
    assertStatus(selfRep, 201, 'Create Self rep');
    assertStatus(fmRep, 201, 'Create Fm rep');
    cleanup.trackReport(String(selfRep.data.id), patient.token);
    cleanup.trackReport(String(fmRep.data.id), patient.token);

    const fmLabsRes = await http.get(`/patients/${patient.patientProfileId}/lab-results`, {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(fmLabsRes, 200, 'GET lab-results?familyMemberId');
    const fmLabs = unwrapArray(fmLabsRes.data);
    assert.ok(fmLabs.some((l) => l.id === fmLab.data.id), 'FM lab missing');
    assert.ok(!fmLabs.some((l) => l.id === selfLab.data.id), 'SELF lab leaked into FM');

    const fmRepsRes = await http.get('/reports', {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(fmRepsRes, 200, 'GET reports?familyMemberId');
    const fmReps = unwrapArray(fmRepsRes.data);
    assert.ok(fmReps.some((r) => r.id === fmRep.data.id), 'FM report missing');
    assert.ok(!fmReps.some((r) => r.id === selfRep.data.id), 'SELF report leaked into FM');

    const fmRefsRes = await http.get('/referrals', {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(fmRefsRes, 200, 'GET /referrals?familyMemberId must be accepted (not 400)');
    for (const ref of unwrapArray(fmRefsRes.data)) {
      assert.equal(ref.familyMemberId, fmId, 'GET /referrals?familyMemberId leaked non-matching referral');
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F2-04', {
  tier: 1,
  feature: 'E2E-F2',
  requirement: 'R1, R4, TEST 5',
  title: 'Sequential subject switching (Member A -> Member B -> SELF) shows zero cross-contamination',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SwitchSeq');
    const fmA = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Alice Switch', cleanup });
    const fmB = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Bob Switch', cleanup });
    const fmAId = String(fmA.id);
    const fmBId = String(fmB.id);

    const recS = await http.post<Record<string, unknown>>('/records', { title: tagTitle('SwitchSelf'), recipientType: 'SELF' }, { token: patient.token });
    const recA = await http.post<Record<string, unknown>>('/records', { title: tagTitle('SwitchA'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmAId }, { token: patient.token });
    const recB = await http.post<Record<string, unknown>>('/records', { title: tagTitle('SwitchB'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmBId }, { token: patient.token });
    assertStatus(recS, 201, 'Create Self');
    assertStatus(recA, 201, 'Create A');
    assertStatus(recB, 201, 'Create B');
    cleanup.trackRecord(String(recS.data.id), patient.token);
    cleanup.trackRecord(String(recA.data.id), patient.token);
    cleanup.trackRecord(String(recB.data.id), patient.token);

    const qA = await http.get('/records', { token: patient.token, query: { familyMemberId: fmAId } });
    assertStatus(qA, 200, 'Switch to Member A');
    const listA = unwrapArray(qA.data);
    assert.deepEqual(listA.map((x) => x.id), [recA.data.id]);
    assert.equal(listA[0].clinicalSubjectName, 'Alice Switch');

    const qB = await http.get('/records', { token: patient.token, query: { familyMemberId: fmBId } });
    assertStatus(qB, 200, 'Switch to Member B');
    const listB = unwrapArray(qB.data);
    assert.deepEqual(listB.map((x) => x.id), [recB.data.id]);
    assert.equal(listB[0].clinicalSubjectName, 'Bob Switch');

    const qSelf = await http.get('/records', { token: patient.token });
    assertStatus(qSelf, 200, 'Switch back to SELF');
    const listS = unwrapArray(qSelf.data);
    assert.deepEqual(listS.map((x) => x.id), [recS.data.id]);
    assert.equal(listS[0].familyMemberId ?? null, null);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F2-05', {
  tier: 1,
  feature: 'E2E-F2',
  requirement: 'R1, R3',
  title: 'Multipart POST /records/upload with familyMemberId scopes upload strictly to family member',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('FmUpload');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Clara Upload', cleanup });
    const fmId = String(fm.id);

    const fd = new FormData();
    fd.append('file', new Blob([buildMinimalPngBytes()], { type: 'image/png' }), 'fm-upload.png');
    fd.append('title', tagTitle('FM Upload Doc'));
    fd.append('category', 'GENERAL_MEDICAL');
    fd.append('recordType', 'Prescription');
    fd.append('recipientType', 'FAMILY_MEMBER');
    fd.append('familyMemberId', fmId);

    const upRes = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
    assertStatus(upRes, 201, 'POST /records/upload (FAMILY_MEMBER)');
    const recId = String(upRes.data?.id);
    cleanup.trackRecord(recId, patient.token);

    assert.equal(upRes.data.familyMemberId, fmId);
    assert.equal(upRes.data.recipientType, 'FAMILY_MEMBER');

    const fmList = unwrapArray((await http.get('/records', { token: patient.token, query: { familyMemberId: fmId } })).data);
    assert.ok(fmList.some((r) => r.id === recId), 'Uploaded FM record missing under FM query');

    const selfList = unwrapArray((await http.get('/records', { token: patient.token })).data);
    assert.ok(!selfList.some((r) => r.id === recId), 'Uploaded FM record leaked into SELF query');
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F3: Doctor Prescription Creation & Ownership (SELF vs FAMILY_MEMBER)
// =============================================================================

testCase('T1-F3-01', {
  tier: 1,
  feature: 'E2E-F3',
  requirement: 'R2, TEST 1',
  title: 'Doctor creates SELF prescription; identical ID verified in Doctor GET and Patient SELF GET',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('DocSelfRx');
    const doctor = await getKnownDoctor('drSarah');
    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });

    const createRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'SELF',
        familyMemberId: null,
        appointmentId: appt.id,
        diagnosisCode: 'I10',
        notes: tagTitle('Doctor SELF Rx'),
        items: sampleRxItems('DocSelf'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(createRes, 201, 'Doctor POST SELF prescription');
    const rxId = String(createRes.data?.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);

    assert.equal(createRes.data.recipientType, 'SELF');
    assert.equal(createRes.data.familyMemberId ?? null, null);
    assert.ok(
      String(createRes.data.clinicalSubjectName || '').includes(patient.firstName),
      `Expected clinicalSubjectName to reflect patient ${patient.fullName}, got ${createRes.data.clinicalSubjectName}`,
    );

    const docGet = await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: doctor.accessToken,
      query: { recipientType: 'SELF' },
    });
    assertStatus(docGet, 200, 'Doctor GET SELF prescriptions');
    assert.ok(unwrapArray(docGet.data).some((r) => r.id === rxId), 'Doctor GET missing SELF rx ID');

    const patGet = await http.get('/patients/me/prescriptions', { token: patient.token });
    assertStatus(patGet, 200, 'Patient GET SELF prescriptions');
    assert.ok(unwrapArray(patGet.data).some((r) => r.id === rxId), 'Patient SELF GET missing rx ID');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F3-02', {
  tier: 1,
  feature: 'E2E-F3',
  requirement: 'R2, TEST 2',
  title: 'Doctor creates FAMILY_MEMBER prescription; identical ID verified in Doctor GET and Patient FM GET',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('DocFmRx');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({
      patientToken: patient.token,
      fullName: 'Maya TargetRx',
      cleanup,
    });
    const fmId = String(fm.id);

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const createRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: fmId,
        appointmentId: appt.id,
        diagnosisCode: 'J06.9',
        notes: tagTitle('Doctor FM Rx'),
        items: sampleRxItems('DocFm'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(createRes, 201, 'Doctor POST FAMILY_MEMBER prescription');
    const rxId = String(createRes.data?.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);

    assert.equal(createRes.data.recipientType, 'FAMILY_MEMBER');
    assert.equal(createRes.data.familyMemberId, fmId);
    assert.equal(createRes.data.clinicalSubjectName, 'Maya TargetRx');

    const docGet = await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: doctor.accessToken,
      query: { familyMemberId: fmId },
    });
    assertStatus(docGet, 200, 'Doctor GET FM prescriptions');
    assert.ok(unwrapArray(docGet.data).some((r) => r.id === rxId), 'Doctor FM GET missing rx ID');

    const patGet = await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmId },
    });
    assertStatus(patGet, 200, 'Patient GET FM prescriptions');
    assert.ok(unwrapArray(patGet.data).some((r) => r.id === rxId), 'Patient FM GET missing rx ID');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F3-03', {
  tier: 1,
  feature: 'E2E-F3',
  requirement: 'R2, TEST 1, 2',
  title: 'Doctor scoped GET ?recipientType=SELF vs ?familyMemberId=<fmId> isolates subjects without leakage',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('DocScope');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ScopedChild', cleanup });
    const fmId = String(fm.id);

    const aSelf = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });
    const aFm = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, cleanup });

    const rSelf = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: aSelf.id, items: sampleRxItems('DSelf') },
      { token: doctor.accessToken },
    );
    const rFm = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: aFm.id, items: sampleRxItems('DFm') },
      { token: doctor.accessToken },
    );
    assertStatus(rSelf, 201, 'Create SELF rx');
    assertStatus(rFm, 201, 'Create FM rx');
    cleanup.trackPrescription(String(rSelf.data.id), doctor.accessToken);
    cleanup.trackPrescription(String(rFm.data.id), doctor.accessToken);

    const docSelfList = unwrapArray((await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: doctor.accessToken,
      query: { recipientType: 'SELF' },
    })).data);
    assert.ok(docSelfList.some((x) => x.id === rSelf.data.id), 'Doctor SELF list missing SELF rx');
    assert.ok(!docSelfList.some((x) => x.id === rFm.data.id), 'Doctor SELF list leaked FM rx');

    const docFmList = unwrapArray((await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: doctor.accessToken,
      query: { familyMemberId: fmId },
    })).data);
    assert.ok(docFmList.some((x) => x.id === rFm.data.id), 'Doctor FM list missing FM rx');
    assert.ok(!docFmList.some((x) => x.id === rSelf.data.id), 'Doctor FM list leaked SELF rx');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F3-04', {
  tier: 1,
  feature: 'E2E-F3',
  requirement: 'R2',
  title: 'Doctor GET /doctors/clinical-subjects/family/:fmId/profile returns family clinical identity separately from booking account',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('BookerParent');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Nora Dependent', cleanup });
    const fmId = String(fm.id);

    await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const profRes = await http.get<Record<string, unknown>>(
      `/doctors/clinical-subjects/family/${fmId}/profile`,
      { token: doctor.accessToken },
    );
    assertStatus(profRes, 200, 'GET family clinical subject profile');
    const prof = (profRes.data?.data as Record<string, unknown>) || profRes.data;
    assert.equal(prof.subjectType, 'FAMILY_MEMBER');
    assert.equal(prof.familyMemberId, fmId);
    assert.equal(prof.fullName, 'Nora Dependent');
    assert.notEqual(prof.fullName, prof.bookingUserName, 'Clinical subject name must stay distinct from booking account name');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F3-05', {
  tier: 1,
  feature: 'E2E-F3',
  requirement: 'R2, R3',
  title: 'Doctor collects & previews FAMILY_MEMBER prescription; ownership and medications remain intact',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('CollectPreview');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Leo Collect', cleanup });
    const fmId = String(fm.id);

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const createRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: appt.id, items: sampleRxItems('Collect') },
      { token: doctor.accessToken },
    );
    assertStatus(createRes, 201, 'Create FM rx for collect/preview');
    const rxId = String(createRes.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);

    const collectRes = await http.patch<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions/${rxId}/collect`,
      {},
      { token: doctor.accessToken },
    );
    assertStatus(collectRes, 200, 'PATCH collect prescription');
    assert.equal(collectRes.data.collected, true);
    assert.equal(collectRes.data.familyMemberId, fmId);

    const previewRes = await http.get<Record<string, unknown>>(`/prescriptions/${rxId}/preview`, {
      token: patient.token,
    });
    assertStatus(previewRes, 200, 'GET /prescriptions/:id/preview');
    assert.ok(previewRes.data, 'Preview payload must be non-empty');
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F4: Uploaded vs Prescribed Distinction, Verification & Deduplication
// =============================================================================

testCase('T1-F4-01', {
  tier: 1,
  feature: 'E2E-F4',
  requirement: 'R3, TEST 6',
  title: 'Doctor-issued prescription returns sourceType="Prescribed by Doctor" and isVerified=true',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SourceDocRx');
    const doctor = await getKnownDoctor('drSarah');
    const appt = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const createRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: appt.id, items: sampleRxItems('Verified') },
      { token: doctor.accessToken },
    );
    assertStatus(createRes, 201, 'Create doctor rx');
    cleanup.trackPrescription(String(createRes.data.id), doctor.accessToken);

    assert.equal(createRes.data.sourceType, 'Prescribed by Doctor');
    assert.equal(createRes.data.isVerified, true);
    assert.equal(createRes.data.verificationStatus, 'VERIFIED');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F4-02', {
  tier: 1,
  feature: 'E2E-F4',
  requirement: 'R3, TEST 6',
  title: 'Patient-uploaded prescription document returns sourceType="Uploaded by Patient" and isVerified=false',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SourcePatUp');
    const fd = new FormData();
    fd.append('file', new Blob([buildMinimalPngBytes()], { type: 'image/png' }), 'patient-rx.png');
    fd.append('title', tagTitle('Patient Uploaded Rx'));
    fd.append('category', 'GENERAL_MEDICAL');
    fd.append('recordType', 'Prescription');
    fd.append('recipientType', 'SELF');

    const upRes = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
    assertStatus(upRes, 201, 'Upload patient prescription document');
    cleanup.trackRecord(String(upRes.data.id), patient.token);

    assert.equal(upRes.data.sourceType, 'Uploaded by Patient');
    assert.equal(upRes.data.isVerified, false);
    assert.notEqual(upRes.data.verificationStatus, 'VERIFIED', 'Unbacked patient upload must NOT be marked VERIFIED');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F4-03', {
  tier: 1,
  feature: 'E2E-F4',
  requirement: 'R3, TEST 6',
  title: 'Doctor prescription and patient upload coexist for same subject without duplicate IDs',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('CoexistNoDup');
    const doctor = await getKnownDoctor('drSarah');
    const appt = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const docRx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: appt.id, items: sampleRxItems('Coexist') },
      { token: doctor.accessToken },
    );
    assertStatus(docRx, 201, 'Create doctor rx');
    const docRxId = String(docRx.data.id);
    cleanup.trackPrescription(docRxId, doctor.accessToken);

    const fd = new FormData();
    fd.append('file', new Blob([buildMinimalPdfBytes('Uploaded Rx')], { type: 'application/pdf' }), 'uploaded-rx.pdf');
    fd.append('title', tagTitle('Uploaded Rx Scan'));
    fd.append('category', 'GENERAL_MEDICAL');
    fd.append('recordType', 'Prescription');
    fd.append('recipientType', 'SELF');
    const upRec = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
    assertStatus(upRec, 201, 'Upload patient rx scan');
    const upRecId = String(upRec.data.id);
    cleanup.trackRecord(upRecId, patient.token);

    const rxList = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    const recList = unwrapArray((await http.get('/records', { token: patient.token })).data);

    const rxIds = rxList.map((r) => String(r.id));
    const recIds = recList.map((r) => String(r.id));
    assert.equal(new Set(rxIds).size, rxIds.length, 'Duplicate IDs in prescriptions list');
    assert.equal(new Set(recIds).size, recIds.length, 'Duplicate IDs in records list');
    assert.notEqual(docRxId, upRecId);
    assert.ok(rxIds.includes(docRxId), 'Doctor rx missing from prescriptions');
    assert.ok(recIds.includes(upRecId), 'Uploaded scan missing from records');
    assert.equal(docRx.data.sourceType, 'Prescribed by Doctor');
    assert.equal(upRec.data.sourceType, 'Uploaded by Patient');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F4-04', {
  tier: 1,
  feature: 'E2E-F4',
  requirement: 'R3, TEST 6',
  title: 'Category filtering on GET /records?category=... returns accurate non-duplicated records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('CatFilter');
    const categories = ['LAB_REPORT', 'DENTAL', 'VISION', 'GENERAL_MEDICAL'] as const;
    const createdByCat: Record<string, string> = {};

    for (const cat of categories) {
      const res = await http.post<Record<string, unknown>>(
        '/records',
        { title: tagTitle(`Cat ${cat}`), category: cat, recipientType: 'SELF' },
        { token: patient.token },
      );
      assertStatus(res, 201, `Create ${cat} record`);
      const id = String(res.data.id);
      cleanup.trackRecord(id, patient.token);
      createdByCat[cat] = id;
    }

    for (const cat of categories) {
      const res = await http.get('/records', { token: patient.token, query: { category: cat } });
      assertStatus(res, 200, `GET /records?category=${cat}`);
      const list = unwrapArray(res.data);
      assert.equal(list.length, 1, `Expected exactly 1 record for category=${cat}, got ${list.length}`);
      assert.equal(list[0].id, createdByCat[cat]);
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F4-05', {
  tier: 1,
  feature: 'E2E-F4',
  requirement: 'R3',
  title: 'Uploaded attachment is retrievable via GET /records/:id/attachments and /attachments/:id/download-url with ownership isolation',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('AttRetrieve');
    const otherPatient = await onboardSyntheticPatient('AttOther');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'AttFmChild', cleanup });
    const fmId = String(fm.id);

    const fd = new FormData();
    fd.append('file', new Blob([buildMinimalPngBytes()], { type: 'image/png' }), 'att-check.png');
    fd.append('title', tagTitle('Attachment Retrieval SELF'));
    fd.append('category', 'GENERAL_MEDICAL');
    fd.append('recordType', 'Prescription');
    fd.append('recipientType', 'SELF');

    const upRes = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
    assertStatus(upRes, 201, 'Upload SELF record with attachment');
    const recId = String(upRes.data.id);
    cleanup.trackRecord(recId, patient.token);

    const attListRes = await http.get(`/records/${recId}/attachments`, { token: patient.token });
    assertStatus(attListRes, 200, 'GET /records/:id/attachments');
    const atts = unwrapArray(attListRes.data);
    assert.ok(atts.length >= 1, 'Expected at least 1 attachment on uploaded record');
    const att = atts[0];
    assert.equal(att.mimeType, 'image/png');
    assert.equal(att.medicalRecordId, recId, 'Attachment must reference owning medicalRecordId');
    assert.equal(att.patientProfileId, patient.patientProfileId, 'Attachment must reference owning patientProfileId');
    assert.equal(att.familyMemberId ?? null, null, 'SELF attachment must have familyMemberId=null');
    cleanup.trackAttachment(String(att.id), patient.token);

    const dlRes = await http.get<Record<string, unknown>>(`/attachments/${att.id}/download-url`, { token: patient.token });
    assertStatus(dlRes, 200, 'GET /attachments/:id/download-url');
    assert.ok(dlRes.data?.url || dlRes.data?.downloadUrl || dlRes.data?.storageUrl, 'Expected download URL metadata');

    // FAMILY_MEMBER attachment isolation & cross-patient 403
    const fmFd = new FormData();
    fmFd.append('file', new Blob([buildMinimalPngBytes()], { type: 'image/png' }), 'fm-att-check.png');
    fmFd.append('title', tagTitle('Attachment Retrieval FM'));
    fmFd.append('category', 'GENERAL_MEDICAL');
    fmFd.append('recordType', 'Prescription');
    fmFd.append('recipientType', 'FAMILY_MEMBER');
    fmFd.append('familyMemberId', fmId);

    const fmUpRes = await http.upload<Record<string, unknown>>('/records/upload', fmFd, { token: patient.token });
    assertStatus(fmUpRes, 201, 'Upload FM record with attachment');
    const fmRecId = String(fmUpRes.data.id);
    cleanup.trackRecord(fmRecId, patient.token);

    const fmAttList = unwrapArray((await http.get(`/records/${fmRecId}/attachments`, { token: patient.token })).data);
    assert.ok(fmAttList.length >= 1, 'Expected at least 1 attachment on FM uploaded record');
    const fmAtt = fmAttList[0];
    assert.equal(fmAtt.medicalRecordId, fmRecId);
    assert.equal(fmAtt.familyMemberId, fmId, 'FM attachment must persist familyMemberId');
    cleanup.trackAttachment(String(fmAtt.id), patient.token);

    assertStatus(await http.get(`/records/${recId}/attachments`, { token: otherPatient.token }), 403, 'Foreign patient GET /records/:id/attachments');
    assertStatus(await http.get(`/attachments/${att.id}/download-url`, { token: otherPatient.token }), 403, 'Foreign patient GET /attachments/:id/download-url');
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F5: Clinical Subject Authorization, Ownership & Consent Enforcement
// =============================================================================

testCase('T1-F5-01', {
  tier: 1,
  feature: 'E2E-F5',
  requirement: 'R1, R4, TEST 8',
  title: 'Patient A requesting GET /patients/:patientBId/prescriptions is rejected with 403 Forbidden',
}, async () => {
  const patientA = await onboardSyntheticPatient('AuthPatA');
  const patientB = await getKnownPatient('biswaPatient');

  const res = await http.get(`/patients/${patientB.patientProfileId}/prescriptions`, {
    token: patientA.token,
  });
  assertStatus(res, 403, 'Cross-patient GET prescriptions');
});

testCase('T1-F5-02', {
  tier: 1,
  feature: 'E2E-F5',
  requirement: 'R1, R4, TEST 8',
  title: 'Patient A requesting Patient B familyMemberId on prescriptions or records is rejected (403/404)',
}, async () => {
  const patientA = await onboardSyntheticPatient('AuthFmA');
  const foreignFmId = KNOWN_ACTORS.familyMembers.aaravPatient.id;

  const rxRes = await http.get('/patients/me/prescriptions', {
    token: patientA.token,
    query: { familyMemberId: foreignFmId },
  });
  assertStatus(rxRes, [403, 404], 'Foreign familyMemberId on GET /patients/me/prescriptions');

  const recRes = await http.get('/records', {
    token: patientA.token,
    query: { familyMemberId: foreignFmId },
  });
  assertStatus(recRes, [403, 404], 'Foreign familyMemberId on GET /records');
});

testCase('T1-F5-03', {
  tier: 1,
  feature: 'E2E-F5',
  requirement: 'R2, R4, TEST 8',
  title: 'Unrelated Doctor (no appointment/grant) attempting read/prescribe/family profile is rejected with 403',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('UnrelDocTarget');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'PrivateChild', cleanup });
    const fmId = String(fm.id);
    const drUnrelated = await getKnownDoctor('drJohn');

    const getRx = await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: drUnrelated.accessToken,
    });
    assertStatus(getRx, 403, 'Unrelated doctor GET prescriptions');

    const postRx = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', items: sampleRxItems('Unauth') },
      { token: drUnrelated.accessToken },
    );
    assertStatus(postRx, 403, 'Unrelated doctor POST prescription');

    const getFmProf = await http.get(`/doctors/clinical-subjects/family/${fmId}/profile`, {
      token: drUnrelated.accessToken,
    });
    assertStatus(getFmProf, 403, 'Unrelated doctor GET family clinical profile');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F5-04', {
  tier: 1,
  feature: 'E2E-F5',
  requirement: 'R4, TEST 8',
  title: 'Veterinary doctor attempting to read or prescribe for human patient/family member is rejected with 403',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('HumanTarget');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'HumanChild', cleanup });
    const vet = await getKnownDoctor('drEmilyVet');

    const getRx = await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: vet.accessToken,
    });
    assertStatus(getRx, 403, 'Vet doctor GET human prescriptions');

    const postRx = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', items: sampleRxItems('VetDenied') },
      { token: vet.accessToken },
    );
    assertStatus(postRx, 403, 'Vet doctor POST human prescription');

    const getFm = await http.get(`/doctors/clinical-subjects/family/${fm.id}/profile`, {
      token: vet.accessToken,
    });
    assertStatus(getFm, 403, 'Vet doctor GET human family member profile');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F5-05', {
  tier: 1,
  feature: 'E2E-F5',
  requirement: 'R4',
  title: 'Patient family consent & doctor share-grant lifecycle (grant -> verify -> revoke)',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ConsentGrant');
    const drSarah = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ConsentChild', cleanup });
    const fmId = String(fm.id);

    const consentRes = await http.post<Record<string, unknown>>(
      '/family/consents',
      { familyMemberId: fmId, category: 'MEDICAL_RECORDS', notes: tagTitle('Consent grant') },
      { token: patient.token },
    );
    assertStatus(consentRes, 201, 'POST /family/consents');
    const consentId = String(consentRes.data.id);
    cleanup.trackConsent(consentId, patient.token);
    assert.equal(consentRes.data.isActive, true);

    const shareRes = await http.post<Record<string, unknown>>(
      `/family/members/${fmId}/share-doctor`,
      { doctorProfileId: drSarah.doctorProfileId, categories: ['MEDICAL_RECORDS'] },
      { token: patient.token },
    );
    assertStatus(shareRes, 201, 'POST /family/members/:id/share-doctor');
    const grantId = String(shareRes.data?.id || shareRes.data?.grant?.id || '');
    assert.ok(grantId, `Expected grant id in share-doctor response: ${formatRawError(shareRes.data)}`);
    cleanup.trackGrant(fmId, grantId, patient.token);

    const grantsRes = await http.get(`/family/members/${fmId}/grants`, { token: patient.token });
    assertStatus(grantsRes, 200, 'GET /family/members/:id/grants');
    const grants = unwrapArray(grantsRes.data);
    assert.ok(grants.some((g) => g.id === grantId), 'Created share grant missing in grants list');

    const revokeGrant = await http.del(`/family/members/${fmId}/grants/${grantId}`, { token: patient.token });
    assertStatus(revokeGrant, 200, 'DELETE /family/members/:id/grants/:grantId');

    const revokeConsent = await http.del(`/family/consents/${consentId}`, { token: patient.token });
    assertStatus(revokeConsent, 200, 'DELETE /family/consents/:id');

    const docAfterRevokeProf = await http.get(`/doctors/clinical-subjects/family/${fmId}/profile`, {
      token: drSarah.accessToken,
    });
    assertStatus(docAfterRevokeProf, 403, 'Doctor must receive 403 on family clinical profile after grant & consent revocation');

    const docAfterRevokeRx = await http.get(`/doctors/patients/${patient.patientProfileId}/prescriptions`, {
      token: drSarah.accessToken,
      query: { familyMemberId: fmId },
    });
    assertStatus(docAfterRevokeRx, 403, 'Doctor must receive 403 on family prescriptions after grant & consent revocation');
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F6: Historical / Legacy Unscoped Record Preservation & Reporting
// =============================================================================

testCase('T1-F6-01', {
  tier: 1,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Historical biswaswagat prescriptions retain exact patientProfileId and familyMemberId === null (read-only)',
}, async () => {
  const biswa = await getKnownPatient('biswaswagat');
  const res = await http.get('/patients/me/prescriptions', { token: biswa.accessToken });
  assertStatus(res, 200, 'GET biswaswagat SELF prescriptions');
  const list = unwrapArray(res.data);

  for (const histId of HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS) {
    const match = list.find((p) => p.id === histId);
    assert.ok(match, `Historical prescription ${histId} missing from biswaswagat SELF`);
    assert.equal(match.patientProfileId, KNOWN_ACTORS.patients.biswaswagat.patientProfileId);
    assert.equal(match.familyMemberId ?? null, null, `Historical rx ${histId} must remain familyMemberId=null`);
  }
});

testCase('T1-F6-02', {
  tier: 1,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Legacy unscoped 2026-12-03 medical_reports are NEVER returned under testing or yhhvg (read-only)',
}, async () => {
  const biswa = await getKnownPatient('biswaswagat');

  for (const fm of [KNOWN_ACTORS.familyMembers.testing, KNOWN_ACTORS.familyMembers.yhhvg]) {
    const res = await http.get('/reports', {
      token: biswa.accessToken,
      query: { familyMemberId: fm.id },
    });
    assertStatus(res, 200, `GET /reports?familyMemberId=${fm.fullName}`);
    const list = unwrapArray(res.data);
    for (const legacyId of LEGACY_2026_12_03_REPORT_IDS) {
      assert.ok(
        !list.some((r) => r.id === legacyId),
        `Legacy unscoped report ${legacyId} must NEVER be reassigned to ${fm.fullName}`,
      );
    }
  }
});

testCase('T1-F6-03', {
  tier: 1,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Legacy unscoped 2026-12-03 medical_reports stay preserved with isAmbiguousOwnership=true (read-only)',
}, async () => {
  const biswa = await getKnownPatient('biswaswagat');
  const res = await http.get('/reports', { token: biswa.accessToken });
  assertStatus(res, 200, 'GET /reports for biswaswagat SELF');
  const list = unwrapArray(res.data);

  for (const legacyId of LEGACY_2026_12_03_REPORT_IDS) {
    const row = list.find((r) => r.id === legacyId);
    assert.ok(row, `Legacy 2026-12-03 report ${legacyId} must remain preserved`);
    assert.equal(row.familyMemberId ?? null, null, `Legacy report ${legacyId} must stay familyMemberId=null`);
    assert.equal(
      row.isAmbiguousOwnership,
      true,
      `Legacy unscoped prescription report ${legacyId} must expose isAmbiguousOwnership=true`,
    );
  }
});

testCase('T1-F6-04', {
  tier: 1,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Creating a new family member or family appointment never reassigns historical familyMemberId=null records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('HistNoReassign');
    const doctor = await getKnownDoctor('drSarah');

    const histRep = await http.post<Record<string, unknown>>(
      '/reports',
      {
        title: tagTitle('Prescription for FutureKid'),
        category: 'PRESCRIPTION',
        fileName: 'legacy_rx.pdf',
        fileSize: 800,
        mimeType: 'application/pdf',
        storageUrl: 'https://cdn.careid.test/e2e/legacy_rx.pdf',
      },
      { token: patient.token },
    );
    assertStatus(histRep, 201, 'Create unscoped historical report');
    const histId = String(histRep.data.id);
    cleanup.trackReport(histId, patient.token);

    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'FutureKid', cleanup });
    const fmId = String(fm.id);
    await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const fmReps = unwrapArray((await http.get('/reports', { token: patient.token, query: { familyMemberId: fmId } })).data);
    assert.ok(!fmReps.some((r) => r.id === histId), 'Creating FutureKid must NOT reassign historical unscoped report');

    const selfReps = unwrapArray((await http.get('/reports', { token: patient.token })).data);
    const preserved = selfReps.find((r) => r.id === histId);
    assert.ok(preserved, 'Historical report must remain under SELF');
    assert.equal(preserved.familyMemberId ?? null, null);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F6-05', {
  tier: 1,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Historical biswaswagat prescriptions and 2026-12-03 reports counts remain >= baseline (read-only)',
}, async () => {
  const biswa = await getKnownPatient('biswaswagat');

  const rxList = unwrapArray((await http.get('/patients/me/prescriptions', { token: biswa.accessToken })).data);
  assert.ok(
    rxList.length >= HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS.length,
    `Expected >= ${HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS.length} SELF prescriptions, got ${rxList.length}`,
  );

  const repList = unwrapArray((await http.get('/reports', { token: biswa.accessToken })).data);
  const foundLegacy = LEGACY_2026_12_03_REPORT_IDS.filter((id) => repList.some((r) => r.id === id));
  assert.equal(
    foundLegacy.length,
    LEGACY_2026_12_03_REPORT_IDS.length,
    `Expected all ${LEGACY_2026_12_03_REPORT_IDS.length} legacy 2026-12-03 reports preserved, found ${foundLegacy.length}`,
  );
});

// =============================================================================
// E2E-F7: Google Wallet Pass Save-Link & Credential Security
// =============================================================================

testCase('T1-F7-01', {
  tier: 1,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 10',
  title: 'POST /wallet/google/save-link with {} (SELF) returns valid saveUrl and self_ passObjectId',
}, async () => {
  const patient = await onboardSyntheticPatient('WalletSelf');
  const res = await http.post<Record<string, unknown>>('/wallet/google/save-link', {}, { token: patient.token });
  assertStatus(res, 200, 'POST /wallet/google/save-link (SELF)');

  assert.equal(res.data.success, true);
  assert.equal(res.data.walletProvider, 'GOOGLE');
  assert.ok(
    typeof res.data.saveUrl === 'string' && res.data.saveUrl.startsWith('https://pay.google.com/gp/v/save/'),
    `Unexpected saveUrl: ${String(res.data.saveUrl)}`,
  );
  assert.ok(String(res.data.passObjectId || '').includes('self_'), `Expected self_ passObjectId, got ${res.data.passObjectId}`);
  assert.equal(res.data.issuerId, '3388000000023253229');
  assert.ok(res.data.classId, 'Expected classId in Wallet response');
  assert.ok(res.data.objectId, 'Expected objectId in Wallet response');
});

testCase('T1-F7-02', {
  tier: 1,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 10',
  title: 'POST /wallet/google/save-link with own familyMemberId returns distinct fm_ passObjectId and JWT',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('WalletFm');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'WalletChild', cleanup });
    const fmId = String(fm.id);

    const selfRes = await http.post<Record<string, unknown>>('/wallet/google/save-link', {}, { token: patient.token });
    assertStatus(selfRes, 200, 'Wallet SELF');

    const fmRes = await http.post<Record<string, unknown>>(
      '/wallet/google/save-link',
      { familyMemberId: fmId },
      { token: patient.token },
    );
    assertStatus(fmRes, 200, 'Wallet FAMILY_MEMBER');

    assert.ok(String(fmRes.data.passObjectId || '').includes('fm_'), `Expected fm_ passObjectId, got ${fmRes.data.passObjectId}`);
    assert.notEqual(fmRes.data.passObjectId, selfRes.data.passObjectId, 'SELF and FM passObjectIds must be distinct');
    assert.ok(String(fmRes.data.saveUrl).startsWith('https://pay.google.com/gp/v/save/'));
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F7-03', {
  tier: 1,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 10',
  title: 'Decoded Google Wallet JWT has RS256/savetowallet/google claims and synthetic non-PHI pass payload',
}, async () => {
  const patient = await onboardSyntheticPatient('WalletJwt');
  const res = await http.post<Record<string, unknown>>('/wallet/google/save-link', {}, { token: patient.token });
  assertStatus(res, 200, 'Wallet save-link for JWT inspection');

  const saveUrl = String(res.data.saveUrl);
  const jwtStr = saveUrl.replace('https://pay.google.com/gp/v/save/', '');
  const decoded = decodeJwt(jwtStr);

  assert.equal(decoded.header.alg, 'RS256');
  assert.equal(decoded.header.typ, 'JWT');
  assert.ok(typeof decoded.payload.iss === 'string' && decoded.payload.iss.length > 0, 'Expected non-empty JWT iss claim');
  assert.ok(typeof decoded.payload.iat === 'number' && decoded.payload.iat > 1700000000, 'Expected valid numeric JWT iat claim');
  assert.equal(decoded.payload.typ, 'savetowallet');
  assert.equal(decoded.payload.aud, 'google');
  assert.ok(decoded.signature.length > 20, 'Expected non-empty RS256 signature');

  const innerPayload = decoded.payload.payload as {
    genericClasses?: Array<Record<string, unknown>>;
    genericObjects?: Array<Record<string, unknown>>;
  };
  assert.ok(Array.isArray(innerPayload?.genericClasses) && innerPayload.genericClasses.length === 1, 'Expected 1 genericClass');
  assert.equal(innerPayload.genericClasses[0].id, res.data.classId, 'genericClasses[0].id must match response classId');
  assert.ok(Array.isArray(innerPayload?.genericObjects) && innerPayload.genericObjects.length === 1, 'Expected 1 genericObject');

  const genObj = innerPayload.genericObjects[0];
  assert.equal(genObj.id, res.data.objectId, 'genericObjects[0].id must match response objectId');
  assert.equal(genObj.classId, res.data.classId, 'genericObjects[0].classId must match response classId');
  assert.ok(String(genObj.id).includes('self_'), 'SELF pass genericObject id must be scoped with self_');
  const headerVal = ((genObj.header as Record<string, unknown>)?.defaultValue as Record<string, unknown>)?.value;
  assert.equal(headerVal, 'Test Patient', 'SELF pass header must stay synthetic Test Patient');
  const modulesStr = JSON.stringify(genObj.textModulesData || []);
  assert.ok(modulesStr.includes('SELF') && !modulesStr.includes('FAMILY_MEMBER'), 'SELF pass modules must reflect SELF scope only');

  const serialized = JSON.stringify(innerPayload).toLowerCase();
  for (const forbidden of ['private_key', 'diagnosis', 'prescription', 'amoxicillin', 'hemoglobin', 'icd10', 'medication', 'lab_result']) {
    assert.ok(!serialized.includes(forbidden), `Wallet pass payload must not include sensitive/secret term "${forbidden}"`);
  }
});

testCase('T1-F7-04', {
  tier: 1,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 12',
  title: 'Live Doctor Web bundles (incl. lazy chunks), frontend source trees & built APKs contain zero service-account private keys',
}, async () => {
  const hits = await scanLiveDoctorWebAndFrontends(DOCTOR_WEB_URL, apiGetRawUrl);
  assert.deepEqual(hits, [], `Detected credential leakage in frontend assets/sources: ${hits.join('; ')}`);
});

testCase('T1-F7-05', {
  tier: 1,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 12',
  title: 'Git tracked files exclude secrets/ and Wallet API responses never leak private_key or client_email',
}, async () => {
  const trackedSecrets = listGitTrackedSecretFiles('D:\\careid');
  assert.deepEqual(trackedSecrets, [], `Secret files must NOT be tracked in git: ${trackedSecrets.join(', ')}`);

  const patient = await onboardSyntheticPatient('WalletNoLeak');
  const okRes = await http.post('/wallet/google/save-link', {}, { token: patient.token });
  assertStatus(okRes, 200, 'POST /wallet/google/save-link must succeed before scanning response');
  const okText = formatRawError(okRes.raw);
  assert.deepEqual(scanTextForSecrets(okText, 'wallet ok response'), []);
  assert.ok(!okText.includes('gserviceaccount.com'), 'Wallet API response must not expose service-account email');

  const unauthRes = await http.post('/wallet/google/save-link', {});
  assertStatus(unauthRes, 401, 'Unauthenticated POST /wallet/google/save-link must return 401');
  const errText = formatRawError(unauthRes.raw);
  assert.deepEqual(scanTextForSecrets(errText, 'wallet unauth error response'), []);
});

// =============================================================================
// E2E-F8: Appointment Booking Recipient Propagation (SELF vs FAMILY_MEMBER)
// =============================================================================

testCase('T1-F8-01', {
  tier: 1,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'Patient books SELF appointment; recipientType=SELF, familyMemberId=null, doctor sees patient identity',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('BookSelf');
    const doctor = await getKnownDoctor('drSarah');
    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });

    assert.equal(appt.recipientType, 'SELF');
    assert.equal(appt.familyMemberId ?? null, null);

    const docAppts = unwrapArray((await http.get('/appointments/doctor/my-appointments', {
      token: doctor.accessToken,
      query: { limit: 100 },
    })).data);
    const found = docAppts.find((a) => a.id === appt.id);
    assert.ok(found, 'SELF appointment missing in doctor my-appointments');
    assert.equal(found.recipientType, 'SELF');
    assert.equal(found.familyMemberId ?? null, null);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F8-02', {
  tier: 1,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'Patient books FAMILY_MEMBER appointment; response persists recipientType=FAMILY_MEMBER and familyMemberId',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('BookFm');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'BookedFmChild', cleanup });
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
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F8-03', {
  tier: 1,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'Doctor appointment endpoints preserve FAMILY_MEMBER identity and family member name',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('BookAccount');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'Elena ClinicalSubject', cleanup });
    const fmId = String(fm.id);

    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const detailRes = await http.get<Record<string, unknown>>(`/appointments/${appt.id}`, { token: doctor.accessToken });
    assertStatus(detailRes, 200, 'Doctor GET /appointments/:id');
    assert.equal(detailRes.data.recipientType, 'FAMILY_MEMBER');
    assert.equal(detailRes.data.familyMemberId, fmId);

    const fmObj = detailRes.data.familyMember as Record<string, unknown> | null | undefined;
    assert.ok(
      fmObj && typeof fmObj === 'object',
      `Expected non-null familyMember on FAMILY_MEMBER appointment, got ${formatRawError(detailRes.data)}`,
    );
    assert.equal(fmObj.id, fmId, 'familyMember.id must match booked familyMemberId');
    assert.equal(
      fmObj.fullName,
      'Elena ClinicalSubject',
      `Expected familyMember.fullName to equal "Elena ClinicalSubject", got ${formatRawError(fmObj)}`,
    );
    if (detailRes.data.patient && typeof detailRes.data.patient === 'object') {
      const patObj = detailRes.data.patient as Record<string, unknown>;
      assert.notEqual(
        patObj.fullName,
        'Elena ClinicalSubject',
        'Booking patient identity must remain distinct from familyMember clinical subject',
      );
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F8-04', {
  tier: 1,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'Sequential FAMILY_MEMBER then SELF booking keeps second booking strictly SELF (no sticky state)',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SeqBooking');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'FirstBookedFm', cleanup });

    const first = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: String(fm.id),
      cleanup,
    });
    assert.equal(first.recipientType, 'FAMILY_MEMBER');
    assert.equal(first.familyMemberId, fm.id);

    const second = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });
    assert.equal(second.recipientType, 'SELF');
    assert.equal(second.familyMemberId ?? null, null);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T1-F8-05', {
  tier: 1,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'Patient GET /appointments/patient/my-appointments accurately reflects both SELF and FAMILY_MEMBER bookings',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('PatApptList');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ListFmChild', cleanup });
    const fmId = String(fm.id);

    const selfAppt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });
    const fmAppt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const listRes = await http.get('/appointments/patient/my-appointments', {
      token: patient.token,
      query: { limit: 100 },
    });
    assertStatus(listRes, 200, 'GET /appointments/patient/my-appointments');
    const appts = unwrapArray(listRes.data);

    const foundSelf = appts.find((a) => a.id === selfAppt.id);
    const foundFm = appts.find((a) => a.id === fmAppt.id);
    assert.ok(foundSelf && foundSelf.recipientType === 'SELF' && (foundSelf.familyMemberId ?? null) === null);
    assert.ok(foundFm && foundFm.recipientType === 'FAMILY_MEMBER' && foundFm.familyMemberId === fmId);
  } finally {
    await cleanup.cleanupAll();
  }
});
