import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { testCase } from '../support/harness.ts';
import { http, assertStatus, unwrapArray } from '../support/http-client.ts';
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
  LEGACY_2026_12_03_REPORT_IDS,
  tagTitle,
  buildMinimalPngBytes,
  buildCorruptedBytes,
  futureDateStr,
} from '../support/fixtures.ts';

function sampleRxItems(tag: string) {
  return [
    {
      drugName: `Cetirizine ${tag}`,
      dosage: '10mg',
      form: 'Tablet',
      route: 'ORAL',
      frequency: 'Once daily',
      durationDays: 7,
      instructions: 'Take at bedtime',
    },
  ];
}

// =============================================================================
// E2E-F1 Boundaries
// =============================================================================

testCase('T2-F1-01', {
  tier: 2,
  feature: 'E2E-F1',
  requirement: 'R1, TEST 4',
  title: 'GET /patients/me/prescriptions?familyMemberId= (empty) or =null never leaks FAMILY_MEMBER rows',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('EmptyFmQuery');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'FmBoundary', cleanup });
    const fmId = String(fm.id);
    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });
    const fmRx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: appt.id, items: sampleRxItems('B1') },
      { token: doctor.accessToken },
    );
    assertStatus(fmRx, 201, 'Create FM rx');
    cleanup.trackPrescription(String(fmRx.data.id), doctor.accessToken);

    for (const val of ['', 'null']) {
      const res = await http.get('/patients/me/prescriptions', {
        token: patient.token,
        query: { familyMemberId: val },
      });
      assertStatus(res, [200, 400], `GET /patients/me/prescriptions?familyMemberId=${val}`);
      if (res.status === 200) {
        const list = unwrapArray(res.data);
        assert.ok(!list.some((r) => r.id === fmRx.data.id), `familyMemberId=${val} leaked FAMILY_MEMBER rx`);
        for (const item of list) {
          assert.equal(item.familyMemberId ?? null, null, `familyMemberId=${val} returned non-null familyMemberId on ${item.id}`);
          assert.equal(item.recipientType, 'SELF', `familyMemberId=${val} returned non-SELF recipientType on ${item.id}`);
        }
      }
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F1-02', {
  tier: 2,
  feature: 'E2E-F1',
  requirement: 'R1',
  title: 'Contradictory GET /records?recipientType=SELF&familyMemberId=<validFmId> rejected with 400',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ContraSelf');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ContraChild', cleanup });
    const res = await http.get('/records', {
      token: patient.token,
      query: { recipientType: 'SELF', familyMemberId: String(fm.id) },
    });
    assertStatus(res, 400, 'Contradictory recipientType=SELF + familyMemberId');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F1-03', {
  tier: 2,
  feature: 'E2E-F1',
  requirement: 'R1, R3',
  title: 'Brand-new onboarded patient returns empty [] across all SELF clinical endpoints (no mock fallback)',
}, async () => {
  const patient = await onboardSyntheticPatient('BrandNewZero');

  for (const path of [
    '/patients/me/prescriptions',
    '/records',
    '/records/dental',
    '/records/vision',
    '/reports',
    `/patients/${patient.patientProfileId}/lab-results`,
  ]) {
    const res = await http.get(path, { token: patient.token });
    assertStatus(res, 200, `Empty check ${path}`);
    const list = unwrapArray(res.data);
    assert.equal(list.length, 0, `Expected 0 records on fresh patient for ${path}, got ${list.length}`);
  }
});

testCase('T2-F1-04', {
  tier: 2,
  feature: 'E2E-F1',
  requirement: 'R1, TEST 4',
  title: 'Patient with only FAMILY_MEMBER records receives [] on all SELF endpoints',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('FmOnlyZeroSelf');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'OnlyChild', cleanup });
    const fmId = String(fm.id);
    const appt = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: fmId,
      cleanup,
    });

    const rx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: fmId, appointmentId: appt.id, items: sampleRxItems('FmOnly') },
      { token: doctor.accessToken },
    );
    assertStatus(rx, 201, 'Create FM rx');
    cleanup.trackPrescription(String(rx.data.id), doctor.accessToken);

    const rec = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('FM Only Rec'), recipientType: 'FAMILY_MEMBER', familyMemberId: fmId },
      { token: patient.token },
    );
    assertStatus(rec, 201, 'Create FM record');
    cleanup.trackRecord(String(rec.data.id), patient.token);

    assert.equal(unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data).length, 0);
    assert.equal(unwrapArray((await http.get('/records', { token: patient.token })).data).length, 0);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F1-05', {
  tier: 2,
  feature: 'E2E-F1',
  requirement: 'R3',
  title: 'GET /records?category=INVALID_CATEGORY handles safely (200 [] or 400) without leaking FM records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('InvalidCat');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'CatChild', cleanup });
    const fmRec = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('FM Hidden'), recipientType: 'FAMILY_MEMBER', familyMemberId: String(fm.id) },
      { token: patient.token },
    );
    assertStatus(fmRec, 201, 'Create FM record');
    cleanup.trackRecord(String(fmRec.data.id), patient.token);

    const res = await http.get('/records', {
      token: patient.token,
      query: { category: 'INVALID_CATEGORY_XYZ' },
    });
    assertStatus(res, [200, 400], 'GET /records?category=INVALID_CATEGORY_XYZ');
    if (res.status === 200) {
      const list = unwrapArray(res.data);
      assert.ok(!list.some((r) => r.id === fmRec.data.id), 'Invalid category leaked FM record');
    }
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F2 Boundaries
// =============================================================================

testCase('T2-F2-01', {
  tier: 2,
  feature: 'E2E-F2',
  requirement: 'R1, R4',
  title: 'Malformed familyMemberId ("not-a-uuid") is rejected with 400/404 (never falls back to SELF or 500)',
}, async () => {
  const patient = await onboardSyntheticPatient('BadUuid');
  const rxRes = await http.get('/patients/me/prescriptions', {
    token: patient.token,
    query: { familyMemberId: 'not-a-uuid' },
  });
  assertStatus(rxRes, [400, 404], 'Malformed UUID on prescriptions');

  const recRes = await http.get('/records', {
    token: patient.token,
    query: { familyMemberId: 'not-a-uuid' },
  });
  assertStatus(recRes, [400, 404], 'Malformed UUID on records');
});

testCase('T2-F2-02', {
  tier: 2,
  feature: 'E2E-F2',
  requirement: 'R1, R4',
  title: 'Nonexistent UUIDv4 familyMemberId is rejected with 404/403 (never falls back to SELF)',
}, async () => {
  const patient = await onboardSyntheticPatient('MissingUuid');
  const fakeUuid = randomUUID();

  const rxRes = await http.get('/patients/me/prescriptions', {
    token: patient.token,
    query: { familyMemberId: fakeUuid },
  });
  assertStatus(rxRes, [403, 404], 'Nonexistent familyMemberId on prescriptions');

  const recRes = await http.get('/records', {
    token: patient.token,
    query: { familyMemberId: fakeUuid },
  });
  assertStatus(recRes, [403, 404], 'Nonexistent familyMemberId on records');
});

testCase('T2-F2-03', {
  tier: 2,
  feature: 'E2E-F2',
  requirement: 'R1, R4',
  title: 'Querying an ARCHIVED family member ID is rejected with 403/404',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ArchivedFm');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ToArchive', cleanup });
    const fmId = String(fm.id);
    const archRes = await http.del(`/family/members/${fmId}`, { token: patient.token });
    assertStatus(archRes, 200, 'Archive synthetic family member');

    const recRes = await http.get('/records', { token: patient.token, query: { familyMemberId: fmId } });
    assertStatus(recRes, [403, 404], 'Query records for archived family member');

    const rxRes = await http.get('/patients/me/prescriptions', { token: patient.token, query: { familyMemberId: fmId } });
    assertStatus(rxRes, [403, 404], 'Query prescriptions for archived family member');

    // Read-only check on Sophia Davis (pre-existing archived member on biswaswagat)
    const biswa = await getKnownPatient('biswaswagat');
    const sophiaRes = await http.get('/records', {
      token: biswa.accessToken,
      query: { familyMemberId: KNOWN_ACTORS.familyMembers.sophiaArchived.id },
    });
    assertStatus(sophiaRes, [403, 404], 'Query records for pre-existing archived Sophia Davis');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F2-04', {
  tier: 2,
  feature: 'E2E-F2',
  requirement: 'R1 (no patientName matching)',
  title: 'Two family members sharing exact same fullName isolate strictly by UUID, never by name matching',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('AlexSame');
    const sharedName = `${patient.firstName} ${patient.lastName}`;
    const fm1 = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: sharedName, cleanup });
    const fm2 = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: sharedName, cleanup });

    const rSelf = await http.post<Record<string, unknown>>('/records', { title: tagTitle('SameName Self'), recipientType: 'SELF' }, { token: patient.token });
    const r1 = await http.post<Record<string, unknown>>('/records', { title: tagTitle('SameName Fm1'), recipientType: 'FAMILY_MEMBER', familyMemberId: String(fm1.id) }, { token: patient.token });
    const r2 = await http.post<Record<string, unknown>>('/records', { title: tagTitle('SameName Fm2'), recipientType: 'FAMILY_MEMBER', familyMemberId: String(fm2.id) }, { token: patient.token });
    assertStatus(rSelf, 201, 'Create Self');
    assertStatus(r1, 201, 'Create Fm1');
    assertStatus(r2, 201, 'Create Fm2');
    cleanup.trackRecord(String(rSelf.data.id), patient.token);
    cleanup.trackRecord(String(r1.data.id), patient.token);
    cleanup.trackRecord(String(r2.data.id), patient.token);

    const list1 = unwrapArray((await http.get('/records', { token: patient.token, query: { familyMemberId: String(fm1.id) } })).data);
    assert.deepEqual(list1.map((x) => x.id), [r1.data.id], 'Member 1 must see only r1');

    const list2 = unwrapArray((await http.get('/records', { token: patient.token, query: { familyMemberId: String(fm2.id) } })).data);
    assert.deepEqual(list2.map((x) => x.id), [r2.data.id], 'Member 2 must see only r2');

    const listS = unwrapArray((await http.get('/records', { token: patient.token })).data);
    assert.deepEqual(listS.map((x) => x.id), [rSelf.data.id], 'SELF must see only rSelf');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F2-05', {
  tier: 2,
  feature: 'E2E-F2',
  requirement: 'R1',
  title: 'Newly created family member with 0 records receives [] even when parent SELF has multiple records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ParentHasRecs');
    const r1 = await http.post<Record<string, unknown>>('/records', { title: tagTitle('ParentRec1'), recipientType: 'SELF' }, { token: patient.token });
    assertStatus(r1, 201, 'Create parent SELF record');
    cleanup.trackRecord(String(r1.data.id), patient.token);

    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'EmptyNewChild', cleanup });
    const fmId = String(fm.id);

    assert.equal(unwrapArray((await http.get('/records', { token: patient.token, query: { familyMemberId: fmId } })).data).length, 0);
    assert.equal(unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token, query: { familyMemberId: fmId } })).data).length, 0);
    assert.equal(unwrapArray((await http.get('/reports', { token: patient.token, query: { familyMemberId: fmId } })).data).length, 0);
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F3 Boundaries
// =============================================================================

testCase('T2-F3-01', {
  tier: 2,
  feature: 'E2E-F3',
  requirement: 'R2, Contract §2',
  title: 'POST prescription with recipientType=SELF and non-null familyMemberId is rejected with 400',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('RxSelfWithFm');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'MismatchChild', cleanup });
    await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const res = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', familyMemberId: String(fm.id), items: sampleRxItems('BadSelf') },
      { token: doctor.accessToken },
    );
    assertStatus(res, 400, 'Reject recipientType=SELF with non-null familyMemberId');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F3-02', {
  tier: 2,
  feature: 'E2E-F3',
  requirement: 'R2, Contract §2',
  title: 'POST prescription with recipientType=FAMILY_MEMBER and missing/null familyMemberId rejected with 400',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('RxFmNoId');
    const doctor = await getKnownDoctor('drSarah');
    await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const res = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: null, items: sampleRxItems('MissingFm') },
      { token: doctor.accessToken },
    );
    assertStatus(res, 400, 'Reject recipientType=FAMILY_MEMBER without familyMemberId');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F3-03', {
  tier: 2,
  feature: 'E2E-F3',
  requirement: 'R2, Contract §2',
  title: 'POST prescription with appointmentId for Member A but payload specifying Member B or SELF rejected (400/403)',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ApptMismatch');
    const doctor = await getKnownDoctor('drSarah');
    const fmA = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'MemberA', cleanup });
    const fmB = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'MemberB', cleanup });

    const apptA = await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'FAMILY_MEMBER',
      familyMemberId: String(fmA.id),
      cleanup,
    });

    const wrongMemberRes = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: String(fmB.id),
        appointmentId: apptA.id,
        items: sampleRxItems('MismatchB'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(wrongMemberRes, [400, 403], 'Reject prescription with Member B ID against Member A appointment');

    const wrongSelfRes = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'SELF',
        appointmentId: apptA.id,
        items: sampleRxItems('MismatchSelf'),
      },
      { token: doctor.accessToken },
    );
    assertStatus(wrongSelfRes, [400, 403], 'Reject prescription with SELF against Member A appointment');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F3-04', {
  tier: 2,
  feature: 'E2E-F3',
  requirement: 'R2',
  title: 'POST prescription with empty items [] or durationDays: 0 is rejected with 400',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('RxInvalidItems');
    const doctor = await getKnownDoctor('drSarah');
    await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const emptyRes = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', items: [] },
      { token: doctor.accessToken },
    );
    assertStatus(emptyRes, 400, 'Reject empty items[]');

    const badDurRes = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      {
        recipientType: 'SELF',
        items: [{ drugName: 'Ibuprofen', dosage: '200mg', form: 'Tablet', frequency: 'BID', durationDays: 0 }],
      },
      { token: doctor.accessToken },
    );
    assertStatus(badDurRes, 400, 'Reject durationDays: 0');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F3-05', {
  tier: 2,
  feature: 'E2E-F3',
  requirement: 'R2, TEST 8',
  title: 'POST prescription with familyMemberId belonging to DIFFERENT patient rejected (403/404) & never attached to booking account',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patA = await onboardSyntheticPatient('RxPatA');
    const patB = await onboardSyntheticPatient('RxPatB');
    const doctor = await getKnownDoctor('drSarah');
    const fmB = await createSyntheticFamilyMember({ patientToken: patB.token, fullName: 'PatBChild', cleanup });
    await bookSyntheticAppointment({ patientToken: patA.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const beforeCount = unwrapArray((await http.get('/patients/me/prescriptions', { token: patA.token })).data).length;

    const res = await http.post(
      `/doctors/patients/${patA.patientProfileId}/prescriptions`,
      { recipientType: 'FAMILY_MEMBER', familyMemberId: String(fmB.id), items: sampleRxItems('CrossPat') },
      { token: doctor.accessToken },
    );
    assertStatus(res, [403, 404], 'Reject foreign familyMemberId on prescription creation');

    const afterCount = unwrapArray((await http.get('/patients/me/prescriptions', { token: patA.token })).data).length;
    assert.equal(afterCount, beforeCount, 'Rejected prescription must not silently attach to patA SELF');
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F4 Boundaries
// =============================================================================

testCase('T2-F4-01', {
  tier: 2,
  feature: 'E2E-F4',
  requirement: 'R3',
  title: 'Upload unsupported file extension/MIME (.exe / text/html) to POST /records/upload rejected with 400 and persists zero orphan records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('BadMime');
    const fd = new FormData();
    fd.append('file', new Blob(['<html>bad</html>'], { type: 'text/html' }), 'payload.html');
    fd.append('title', tagTitle('Invalid MIME'));
    fd.append('category', 'GENERAL_MEDICAL');

    const res = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
    if (res.status === 201 && res.data?.id) {
      cleanup.trackRecord(String(res.data.id), patient.token);
    }
    assertStatus(res, 400, 'Reject unsupported HTML/EXE upload');

    const recRes = await http.get('/records', { token: patient.token });
    assertStatus(recRes, 200, 'GET /records after rejected invalid-MIME upload');
    const orphaned = unwrapArray(recRes.data);
    for (const r of orphaned) {
      if (r.id) cleanup.trackRecord(String(r.id), patient.token);
    }
    assert.equal(orphaned.length, 0, `Rejected invalid-MIME upload persisted ${orphaned.length} orphaned record(s)`);
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F4-02', {
  tier: 2,
  feature: 'E2E-F4',
  requirement: 'R3',
  title: 'Path-traversal fileName (../../etc/passwd) to POST /reports rejected with 400',
}, async () => {
  const patient = await onboardSyntheticPatient('PathTrav');
  const res = await http.post(
    '/reports',
    {
      title: tagTitle('Traversal Test'),
      category: 'LAB',
      fileName: '../../etc/passwd',
      fileSize: 512,
      mimeType: 'application/pdf',
      storageUrl: 'https://cdn.careid.test/e2e/trav.pdf',
    },
    { token: patient.token },
  );
  assertStatus(res, 400, 'Reject path-traversal fileName');
});

testCase('T2-F4-03', {
  tier: 2,
  feature: 'E2E-F4',
  requirement: 'R3',
  title: 'Corrupted fake PNG magic bytes and >15MB fileSize rejected with 400/413 and zero orphan records',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('CorruptBytes');
    const fd = new FormData();
    fd.append('file', new Blob([buildCorruptedBytes()], { type: 'image/png' }), 'corrupt.png');
    fd.append('title', tagTitle('Corrupted PNG'));
    fd.append('category', 'GENERAL_MEDICAL');

    const uploadRes = await http.upload<Record<string, unknown>>('/records/upload', fd, { token: patient.token });
    if (uploadRes.status === 201 && uploadRes.data?.id) {
      cleanup.trackRecord(String(uploadRes.data.id), patient.token);
    }
    assertStatus(uploadRes, [400, 413], 'Reject corrupted fake PNG magic bytes');

    const recRes = await http.get('/records', { token: patient.token });
    assertStatus(recRes, 200, 'GET /records after rejected corrupted PNG upload');
    const orphaned = unwrapArray(recRes.data);
    for (const r of orphaned) {
      if (r.id) cleanup.trackRecord(String(r.id), patient.token);
    }
    assert.equal(orphaned.length, 0, `Rejected corrupted-PNG upload persisted ${orphaned.length} orphaned record(s)`);

    const oversizeRep = await http.post(
      '/reports',
      {
        title: tagTitle('Oversize Report'),
        category: 'LAB',
        fileName: 'huge.pdf',
        fileSize: 20 * 1024 * 1024,
        mimeType: 'application/pdf',
        storageUrl: 'https://cdn.careid.test/e2e/huge.pdf',
      },
      { token: patient.token },
    );
    assertStatus(oversizeRep, [400, 413], 'Reject >15MB report fileSize');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F4-04', {
  tier: 2,
  feature: 'E2E-F4',
  requirement: 'R3, TEST 6',
  title: 'Soft-deleted record disappears from GET /records and restored record reappears without duplication',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SoftDelRestore');
    const createRes = await http.post<Record<string, unknown>>(
      '/records',
      { title: tagTitle('DeleteRestore'), category: 'GENERAL_MEDICAL', recipientType: 'SELF' },
      { token: patient.token },
    );
    assertStatus(createRes, 201, 'Create record');
    const recId = String(createRes.data.id);
    cleanup.trackRecord(recId, patient.token);

    assertStatus(await http.del(`/records/${recId}`, { token: patient.token }), 200, 'Soft-delete record');
    const afterDel = unwrapArray((await http.get('/records', { token: patient.token })).data);
    assert.ok(!afterDel.some((r) => r.id === recId), 'Soft-deleted record must not appear in active list');

    assertStatus(await http.post(`/records/${recId}/restore`, {}, { token: patient.token }), 200, 'Restore record');
    const afterRestore = unwrapArray((await http.get('/records', { token: patient.token })).data);
    const matches = afterRestore.filter((r) => r.id === recId);
    assert.equal(matches.length, 1, 'Restored record must appear exactly once');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F4-05', {
  tier: 2,
  feature: 'E2E-F4',
  requirement: 'R3, TEST 6',
  title: 'Discontinue prescription requires reason (400 without reason); with reason keeps sourceType="Prescribed by Doctor"',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('DiscontinueRx');
    const doctor = await getKnownDoctor('drSarah');
    const appt = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const createRes = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: appt.id, items: sampleRxItems('Disc') },
      { token: doctor.accessToken },
    );
    assertStatus(createRes, 201, 'Create rx');
    const rxId = String(createRes.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);

    const badDisc = await http.patch(`/prescriptions/${rxId}/discontinue`, {}, { token: doctor.accessToken });
    assertStatus(badDisc, 400, 'Discontinue without reason must return 400');

    const okDisc = await http.patch<Record<string, unknown>>(
      `/prescriptions/${rxId}/discontinue`,
      { reason: '[E2E-TEST] Therapy completed' },
      { token: doctor.accessToken },
    );
    assertStatus(okDisc, 200, 'Discontinue with reason');
    assert.equal(okDisc.data.status, 'DISCONTINUED');

    const list = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    const found = list.find((r) => r.id === rxId);
    assert.ok(found, 'Discontinued rx still visible in history');
    assert.equal(found.sourceType, 'Prescribed by Doctor');
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F5 Boundaries
// =============================================================================

testCase('T2-F5-01', {
  tier: 2,
  feature: 'E2E-F5',
  requirement: 'R1, R4, TEST 8',
  title: 'Unauthenticated / malformed JWT requests to prescriptions, records, family, wallet return 401',
}, async () => {
  const paths = [
    { method: 'GET', path: '/patients/me/prescriptions' },
    { method: 'GET', path: '/records' },
    { method: 'GET', path: '/family/members' },
    { method: 'POST', path: '/wallet/google/save-link' },
  ];
  for (const item of paths) {
    const noTok = item.method === 'GET' ? await http.get(item.path) : await http.post(item.path, {});
    assertStatus(noTok, 401, `No token ${item.method} ${item.path}`);

    const badTok = item.method === 'GET'
      ? await http.get(item.path, { token: 'invalid.jwt.token' })
      : await http.post(item.path, {}, { token: 'invalid.jwt.token' });
    assertStatus(badTok, 401, `Bad token ${item.method} ${item.path}`);
  }
});

testCase('T2-F5-02', {
  tier: 2,
  feature: 'E2E-F5',
  requirement: 'R2, TEST 8',
  title: 'Patient role attempting doctor-only prescription creation or discontinue rejected with 403',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('PatRoleBlock');
    const doctor = await getKnownDoctor('drSarah');
    const appt = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });

    const patCreate = await http.post(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', items: sampleRxItems('PatForbidden') },
      { token: patient.token },
    );
    assertStatus(patCreate, 403, 'Patient cannot POST doctor prescription');

    const docRx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: appt.id, items: sampleRxItems('DocOnly') },
      { token: doctor.accessToken },
    );
    assertStatus(docRx, 201, 'Doctor create rx for discontinue auth check');
    const rxId = String(docRx.data.id);
    cleanup.trackPrescription(rxId, doctor.accessToken);
    const patDisc = await http.patch(`/prescriptions/${rxId}/discontinue`, { reason: 'Spoof' }, { token: patient.token });
    assertStatus(patDisc, 403, 'Patient cannot discontinue prescription');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F5-03', {
  tier: 2,
  feature: 'E2E-F5',
  requirement: 'R4, TEST 8',
  title: 'Doctor seeing main patient SELF only is rejected (403) when accessing unshared family member profile',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('SelfDocOnly');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'UnsharedChild', cleanup });

    await bookSyntheticAppointment({
      patientToken: patient.token,
      doctorProfileId: doctor.doctorProfileId!,
      recipientType: 'SELF',
      cleanup,
    });

    const res = await http.get(`/doctors/clinical-subjects/family/${fm.id}/profile`, {
      token: doctor.accessToken,
    });
    assertStatus(res, 403, 'Doctor with SELF appointment only must NOT access unshared family member clinical profile');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F5-04', {
  tier: 2,
  feature: 'E2E-F5',
  requirement: 'R4, TEST 8',
  title: 'Patient A attempting GET/PATCH/DELETE/consent on Patient B family member rejected with 403',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patA = await onboardSyntheticPatient('CrossFmActorA');
    const patB = await onboardSyntheticPatient('CrossFmTargetB');
    const fmB = await createSyntheticFamilyMember({ patientToken: patB.token, fullName: 'PatBProtected', cleanup });
    const fmBId = String(fmB.id);

    assertStatus(await http.get(`/family/members/${fmBId}`, { token: patA.token }), 403, 'GET foreign family member');
    assertStatus(await http.patch(`/family/members/${fmBId}`, { fullName: 'Hacked' }, { token: patA.token }), 403, 'PATCH foreign family member');
    assertStatus(await http.del(`/family/members/${fmBId}`, { token: patA.token }), 403, 'DELETE foreign family member');
    assertStatus(
      await http.post('/family/consents', { familyMemberId: fmBId, category: 'MEDICAL_RECORDS' }, { token: patA.token }),
      403,
      'POST consent for foreign family member',
    );
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F5-05', {
  tier: 2,
  feature: 'E2E-F5',
  requirement: 'R1, R2',
  title: 'Non-whitelisted spoofed fields (patientName) rejected with 400 on POST /appointments and POST /records',
}, async () => {
  const patient = await onboardSyntheticPatient('ForbidExtra');
  const doctor = await getKnownDoctor('drSarah');

  const badAppt = await http.post(
    '/appointments',
    {
      doctorProfileId: doctor.doctorProfileId,
      appointmentDate: futureDateStr(50),
      startTime: '11:00',
      recipientType: 'SELF',
      patientName: 'Spoofed Name',
    },
    { token: patient.token },
  );
  assertStatus(badAppt, 400, 'Reject non-whitelisted patientName on POST /appointments');

  const badRec = await http.post(
    '/records',
    {
      title: tagTitle('Spoofed Field'),
      patientName: 'Spoofed Name',
    },
    { token: patient.token },
  );
  assertStatus(badRec, 400, 'Reject non-whitelisted patientName on POST /records');
});

// =============================================================================
// E2E-F6 Boundaries
// =============================================================================

testCase('T2-F6-01', {
  tier: 2,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'GET /reports?familyMemberId=<testing> returns 0 legacy unscoped 2026-12-03 rows (read-only)',
}, async () => {
  const biswa = await getKnownPatient('biswaswagat');
  const res = await http.get('/reports', {
    token: biswa.accessToken,
    query: { familyMemberId: KNOWN_ACTORS.familyMembers.testing.id },
  });
  assertStatus(res, 200, 'GET /reports?familyMemberId=testing');
  const list = unwrapArray(res.data);
  for (const id of LEGACY_2026_12_03_REPORT_IDS) {
    assert.ok(!list.some((r) => r.id === id), `Legacy unscoped report ${id} leaked under testing`);
  }
});

testCase('T2-F6-02', {
  tier: 2,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Legacy unscoped prescription reports in GET /reports (SELF) retain familyMemberId=null & isAmbiguousOwnership=true',
}, async () => {
  const biswa = await getKnownPatient('biswaswagat');
  const res = await http.get('/reports', { token: biswa.accessToken, query: { category: 'PRESCRIPTION' } });
  assertStatus(res, 200, 'GET /reports?category=PRESCRIPTION (SELF)');
  const list = unwrapArray(res.data);

  for (const id of LEGACY_2026_12_03_REPORT_IDS) {
    const row = list.find((r) => r.id === id);
    assert.ok(row, `Legacy report ${id} missing in SELF PRESCRIPTION reports`);
    assert.equal(row.familyMemberId ?? null, null);
    assert.equal(row.isAmbiguousOwnership, true);
  }
});

testCase('T2-F6-03', {
  tier: 2,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Legacy reports titled "Prescription for <fmName>" are NOT string-matched to familyMemberId',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('NoTitleMatch');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ExactTitleMatch', cleanup });
    const fmId = String(fm.id);

    const legacyRep = await http.post<Record<string, unknown>>(
      '/reports',
      {
        title: 'Prescription for ExactTitleMatch',
        category: 'PRESCRIPTION',
        fileName: 'match_trap.pdf',
        fileSize: 600,
        mimeType: 'application/pdf',
        storageUrl: 'https://cdn.careid.test/e2e/match_trap.pdf',
      },
      { token: patient.token },
    );
    assertStatus(legacyRep, 201, 'Create string-trap report');
    cleanup.trackReport(String(legacyRep.data.id), patient.token);

    const fmRx = unwrapArray((await http.get('/patients/me/prescriptions', {
      token: patient.token,
      query: { familyMemberId: fmId },
    })).data);
    assert.ok(!fmRx.some((r) => r.id === legacyRep.data.id), 'String-titled report must NOT match prescriptions');

    const fmReps = unwrapArray((await http.get('/reports', {
      token: patient.token,
      query: { familyMemberId: fmId },
    })).data);
    assert.ok(!fmReps.some((r) => r.id === legacyRep.data.id), 'String-titled report must NOT match familyMemberId');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F6-04', {
  tier: 2,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Doctor GET /doctors/patients/:biswaswagat/prescriptions?familyMemberId=testing excludes legacy unscoped rows (read-only)',
}, async () => {
  const drSwagat = await getKnownDoctor('drSwagat');
  const biswaId = KNOWN_ACTORS.patients.biswaswagat.patientProfileId;
  const testingId = KNOWN_ACTORS.familyMembers.testing.id;

  const res = await http.get(`/doctors/patients/${biswaId}/prescriptions`, {
    token: drSwagat.accessToken,
    query: { familyMemberId: testingId },
  });
  assertStatus(res, 200, 'Doctor GET biswaswagat prescriptions for testing');
  const list = unwrapArray(res.data);

  for (const legacyId of LEGACY_2026_12_03_REPORT_IDS) {
    assert.ok(!list.some((r) => r.id === legacyId), `Doctor family view leaked legacy unscoped report ${legacyId}`);
  }
  for (const item of list) {
    assert.equal(item.familyMemberId, testingId, `Unexpected familyMemberId ${item.familyMemberId} in testing list`);
  }
});

testCase('T2-F6-05', {
  tier: 2,
  feature: 'E2E-F6',
  requirement: 'R1, TEST 9',
  title: 'Archiving a family member preserves historical SELF prescriptions without deletion or cascade reassignment',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ArchivePreserve');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'TempArchiveChild', cleanup });
    const fmId = String(fm.id);

    const selfAppt = await bookSyntheticAppointment({ patientToken: patient.token, doctorProfileId: doctor.doctorProfileId!, recipientType: 'SELF', cleanup });
    const selfRx = await http.post<Record<string, unknown>>(
      `/doctors/patients/${patient.patientProfileId}/prescriptions`,
      { recipientType: 'SELF', appointmentId: selfAppt.id, items: sampleRxItems('KeepSelf') },
      { token: doctor.accessToken },
    );
    assertStatus(selfRx, 201, 'Create SELF rx');
    const selfRxId = String(selfRx.data.id);
    cleanup.trackPrescription(selfRxId, doctor.accessToken);

    assertStatus(await http.del(`/family/members/${fmId}`, { token: patient.token }), 200, 'Archive family member');

    const selfList = unwrapArray((await http.get('/patients/me/prescriptions', { token: patient.token })).data);
    const preserved = selfList.find((r) => r.id === selfRxId);
    assert.ok(preserved, 'SELF prescription must survive archiving a family member');
    assert.equal(preserved.familyMemberId ?? null, null);
  } finally {
    await cleanup.cleanupAll();
  }
});

// =============================================================================
// E2E-F7 Boundaries
// =============================================================================

testCase('T2-F7-01', {
  tier: 2,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 10',
  title: 'POST /wallet/google/save-link without JWT returns 401 Unauthorized',
}, async () => {
  const res = await http.post('/wallet/google/save-link', {});
  assertStatus(res, 401, 'Unauthenticated Wallet save-link');
});

testCase('T2-F7-02', {
  tier: 2,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 8, 10',
  title: 'POST /wallet/google/save-link with foreign Patient B familyMemberId rejected with 403/404',
}, async () => {
  const patA = await onboardSyntheticPatient('WalletPatA');
  const foreignFmId = KNOWN_ACTORS.familyMembers.aaravPatient.id;

  const res = await http.post('/wallet/google/save-link', { familyMemberId: foreignFmId }, { token: patA.token });
  assertStatus(res, [403, 404], 'Foreign familyMemberId on Wallet save-link');
});

testCase('T2-F7-03', {
  tier: 2,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 8, 10',
  title: 'POST /wallet/google/save-link with nonexistent or archived familyMemberId rejected with 403/404',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('WalletArchived');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ArchWalletFm', cleanup });
    const fmId = String(fm.id);
    assertStatus(await http.del(`/family/members/${fmId}`, { token: patient.token }), 200, 'Archive FM');

    const archRes = await http.post('/wallet/google/save-link', { familyMemberId: fmId }, { token: patient.token });
    assertStatus(archRes, [403, 404], 'Archived familyMemberId on Wallet save-link');

    const missingRes = await http.post('/wallet/google/save-link', { familyMemberId: randomUUID() }, { token: patient.token });
    assertStatus(missingRes, [403, 404], 'Nonexistent familyMemberId on Wallet save-link');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F7-04', {
  tier: 2,
  feature: 'E2E-F7',
  requirement: 'R5',
  title: 'POST /wallet/google/save-link with non-whitelisted fields rejected with 400',
}, async () => {
  const patient = await onboardSyntheticPatient('WalletExtra');
  const res = await http.post(
    '/wallet/google/save-link',
    { privateKey: 'spoof', issuerId: '0000' },
    { token: patient.token },
  );
  assertStatus(res, 400, 'Non-whitelisted fields on Wallet save-link');
});

testCase('T2-F7-05', {
  tier: 2,
  feature: 'E2E-F7',
  requirement: 'R5, TEST 12',
  title: 'POST /wallet/google/save-link with empty string familyMemberId handled safely without 500 or secret leaks',
}, async () => {
  const patient = await onboardSyntheticPatient('WalletEmptyStr');
  const res = await http.post('/wallet/google/save-link', { familyMemberId: '' }, { token: patient.token });
  assertStatus(res, [200, 400], 'Empty string familyMemberId on Wallet save-link (no 500)');
  const rawStr = JSON.stringify(res.raw);
  assert.ok(!rawStr.includes('BEGIN PRIVATE KEY') && !rawStr.includes('/app/secrets'), 'No secret/path leak');
});

// =============================================================================
// E2E-F8 Boundaries
// =============================================================================

testCase('T2-F8-01', {
  tier: 2,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'POST /appointments with recipientType=FAMILY_MEMBER and omitted familyMemberId rejected with 400',
}, async () => {
  const patient = await onboardSyntheticPatient('ApptNoFmId');
  const doctor = await getKnownDoctor('drSarah');

  const res = await http.post(
    '/appointments',
    {
      doctorProfileId: doctor.doctorProfileId,
      appointmentDate: futureDateStr(55),
      startTime: '10:00',
      recipientType: 'FAMILY_MEMBER',
    },
    { token: patient.token },
  );
  assertStatus(res, 400, 'FAMILY_MEMBER appointment without familyMemberId');
});

testCase('T2-F8-02', {
  tier: 2,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'POST /appointments with recipientType=SELF and non-null familyMemberId rejected with 400',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ApptSelfPlusFm');
    const doctor = await getKnownDoctor('drSarah');
    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'SelfPlusFm', cleanup });

    const res = await http.post(
      '/appointments',
      {
        doctorProfileId: doctor.doctorProfileId,
        appointmentDate: futureDateStr(56),
        startTime: '10:15',
        recipientType: 'SELF',
        familyMemberId: String(fm.id),
      },
      { token: patient.token },
    );
    assertStatus(res, 400, 'SELF appointment with non-null familyMemberId must be rejected');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F8-03', {
  tier: 2,
  feature: 'E2E-F8',
  requirement: 'R2, F10, TEST 8',
  title: 'POST /appointments with foreign or archived familyMemberId rejected with 403/404',
}, async () => {
  const cleanup = new CleanupRegistry();
  try {
    const patient = await onboardSyntheticPatient('ApptBadFm');
    const doctor = await getKnownDoctor('drSarah');

    const foreignRes = await http.post(
      '/appointments',
      {
        doctorProfileId: doctor.doctorProfileId,
        appointmentDate: futureDateStr(57),
        startTime: '10:30',
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: KNOWN_ACTORS.familyMembers.aaravPatient.id,
      },
      { token: patient.token },
    );
    assertStatus(foreignRes, [403, 404], 'Appointment with foreign familyMemberId');

    const fm = await createSyntheticFamilyMember({ patientToken: patient.token, fullName: 'ArchApptFm', cleanup });
    const fmId = String(fm.id);
    assertStatus(await http.del(`/family/members/${fmId}`, { token: patient.token }), 200, 'Archive FM');

    const archRes = await http.post(
      '/appointments',
      {
        doctorProfileId: doctor.doctorProfileId,
        appointmentDate: futureDateStr(58),
        startTime: '10:45',
        recipientType: 'FAMILY_MEMBER',
        familyMemberId: fmId,
      },
      { token: patient.token },
    );
    assertStatus(archRes, [403, 404], 'Appointment with archived familyMemberId');
  } finally {
    await cleanup.cleanupAll();
  }
});

testCase('T2-F8-04', {
  tier: 2,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'POST /appointments targeting veterinary doctor without petId rejected with 400',
}, async () => {
  const patient = await onboardSyntheticPatient('ApptVetNoPet');
  const vet = await getKnownDoctor('drEmilyVet');

  const res = await http.post(
    '/appointments',
    {
      doctorProfileId: vet.doctorProfileId,
      appointmentDate: futureDateStr(59),
      startTime: '11:15',
      recipientType: 'SELF',
    },
    { token: patient.token },
  );
  assertStatus(res, 400, 'Human appointment with veterinary doctor without petId');
});

testCase('T2-F8-05', {
  tier: 2,
  feature: 'E2E-F8',
  requirement: 'R2, F10',
  title: 'POST /appointments with invalid startTime ("25:99") or non-UUID doctorProfileId rejected with 400',
}, async () => {
  const patient = await onboardSyntheticPatient('ApptBadFields');
  const doctor = await getKnownDoctor('drSarah');

  const badTime = await http.post(
    '/appointments',
    {
      doctorProfileId: doctor.doctorProfileId,
      appointmentDate: futureDateStr(60),
      startTime: '25:99',
      recipientType: 'SELF',
    },
    { token: patient.token },
  );
  assertStatus(badTime, 400, 'Invalid startTime 25:99');

  const badDoc = await http.post(
    '/appointments',
    {
      doctorProfileId: 'not-a-uuid',
      appointmentDate: futureDateStr(60),
      startTime: '12:00',
      recipientType: 'SELF',
    },
    { token: patient.token },
  );
  assertStatus(badDoc, 400, 'Non-UUID doctorProfileId');
});
