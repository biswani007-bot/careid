import * as crypto from 'crypto';
import {
  ALLOWLISTED_LEGACY_ORIGINS,
  CANONICAL_QR_PREFIX,
  extractOpaqueTokenFromCanonical,
} from './support/qr-scan-env-guard';
import {
  buildSyntheticPatientA,
  buildSyntheticPatientB,
  CleanupRegistry,
  cleanupSyntheticRegistry,
  createCleanupRegistry,
  createSyntheticMedicalRecord,
  DoctorSession,
  FacilityFixture,
  grantPatientConsent,
  provisionSyntheticDoctor,
  provisionSyntheticFacilityAndRoom,
  provisionSyntheticPatient,
  withdrawPatientConsent,
} from './support/qr-scan-fixtures';
import { QrScanTransport } from './support/qr-scan-transport';
import {
  assertQrAndPdfParity,
  decodeImage,
  generateA4Pdf,
  generateQr,
} from './verifiers/qr-pdf-verifier';

describe('QR Scan Tier 4 — Realistic Clinical Workflows (6 End-to-End Scenarios)', () => {
  const transport = new QrScanTransport();
  const registry: CleanupRegistry = createCleanupRegistry();
  let adminToken = '';
  let facility: FacilityFixture;
  let doctor: DoctorSession;

  beforeAll(async () => {
    await transport.init();
    adminToken = await transport.getAdminAccessToken();
    facility = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'Tier4 Clinical Workflow Hospital',
    });
    doctor = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierFour Attending',
      primarySpecialization: 'Internal Medicine',
      clinicalPracticeType: 'HUMAN_HEALTHCARE',
      verified: true,
      facilityId: facility.id,
    });
  });

  afterAll(async () => {
    await cleanupSyntheticRegistry(transport, adminToken, registry);
    await transport.close();
  });

  beforeEach(async () => {
    await transport.resetContractClock();
    await transport.setContractDeploymentMode('LOCAL');
    await transport.setContractUnavailable(false);
    await transport.resetRateLimits();
  });

  it('T4-01: Clinic Check-In — Canonical QR + PNG/PDF parity -> Doctor verify -> Profile (200) -> Records (403) -> Consent grant (200) -> Withdraw (403) -> Audit logs (R6 #1, #2, #11, #16, #17)', async () => {
    const spec = buildSyntheticPatientA('t4-01');
    const patient = await provisionSyntheticPatient(transport, registry, { spec });
    const record = await createSyntheticMedicalRecord(transport, patient.accessToken, registry, {
      title: 'Check-In Baseline ECG',
      chiefComplaint: 'Annual cardiovascular screening',
    });

    // 1. Patient generates canonical QR + PNG + vector & raster A4 PDFs
    const qr = await transport.ensureMyQr(patient.accessToken);
    expect(qr.status).toBe(200);
    expect(qr.data.qrPayload).toMatch(/^CAREID-QR-V1:[A-Za-z0-9_-]{16,128}$/);
    expect(qr.data.qrUrl).toBeNull();
    const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);

    const png = generateQr({ url: qr.data.qrPayload, format: 'png', sizePx: 420, quietZoneModules: 4 });
    const vecPdf = generateA4Pdf({
      qrUrl: qr.data.qrPayload,
      patientName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
      mode: 'vector',
    });
    const rasPdf = generateA4Pdf({
      qrUrl: qr.data.qrPayload,
      patientName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
      mode: 'raster',
    });

    const piiGuard = {
      fullName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      dateOfBirth: spec.dateOfBirth,
      bloodGroup: spec.bloodGroup,
      gender: spec.gender,
      mobileNumber: spec.phone,
      emailAddress: spec.email,
    };
    const vecParity = assertQrAndPdfParity({
      expectedUrl: qr.data.qrPayload,
      imageBase64: png.dataBase64,
      pdfBase64: vecPdf.pdfBase64,
      patientProfile: piiGuard,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
    });
    assertQrAndPdfParity({
      expectedUrl: qr.data.qrPayload,
      imageBase64: png.dataBase64,
      pdfBase64: rasPdf.pdfBase64,
      patientProfile: piiGuard,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
    });

    // 2. Doctor scans decoded PDF QR payload via POST /qr/verify
    const verify1 = await transport.verifyQr(doctor.accessToken, {
      token: vecParity.pdfResult.decodedUrl!,
      deviceInfo: 'CareID-Doctor-CheckIn-01',
    });
    expect(verify1.status).toBe(200);
    expect(verify1.data.isValid).toBe(true);
    expect(verify1.data.patient.id).toBe(patient.patientProfileId);
    expect(verify1.data.patient.fullName).toBe(spec.fullName);
    expect(verify1.data.clinicalAccess.hasRecordAccess).toBe(false);

    // 3. Doctor opens Profile (200) but Records are denied (403) before consent
    const profileRes = await transport.getDoctorPatientProfile(doctor.accessToken, verify1.data.patient.id);
    expect(profileRes.status).toBe(200);
    expect(profileRes.data.id).toBe(patient.patientProfileId);

    const deniedRec = await transport.getDoctorPatientRecords(doctor.accessToken, verify1.data.patient.id);
    expect(deniedRec.status).toBe(403);

    // 4. Patient grants consent -> Doctor re-verifies -> Records & Timeline succeed (200)
    const consentId = await grantPatientConsent(transport, patient.accessToken, registry, {
      patientProfileId: patient.patientProfileId,
      authorizedDoctorId: doctor.doctorProfileId,
    });

    const verify2 = await transport.verifyQr(doctor.accessToken, { token: vecParity.imageResult.decodedUrl! });
    expect(verify2.status).toBe(200);
    expect(verify2.data.isValid).toBe(true);
    expect(verify2.data.clinicalAccess.hasRecordAccess).toBe(true);

    const grantedRec = await transport.getDoctorPatientRecords(doctor.accessToken, verify2.data.patient.id);
    expect(grantedRec.status).toBe(200);
    expect(grantedRec.rawText).toContain(record.id);

    const timeline = await transport.getDoctorPatientTimeline(doctor.accessToken, verify2.data.patient.id);
    expect(timeline.status).toBe(200);

    // 5. Patient withdraws consent -> Records denied again (403)
    await withdrawPatientConsent(transport, patient.accessToken, consentId);
    const afterWithdraw = await transport.getDoctorPatientRecords(doctor.accessToken, patient.patientProfileId);
    expect(afterWithdraw.status).toBe(403);

    // 6. Patient & Admin scan history show entries without leaking raw token
    const myHistory = await transport.getMyAccessHistory(patient.accessToken);
    expect(myHistory.status).toBe(200);
    expect(myHistory.data.total).toBeGreaterThanOrEqual(2);
    expect(myHistory.rawText).not.toContain(rawToken);

    const adminHistory = await transport.getAdminAccessHistory(adminToken, patient.patientProfileId);
    expect(adminHistory.status).toBe(200);
    expect(adminHistory.data.total).toBeGreaterThanOrEqual(2);
    expect(adminHistory.rawText).not.toContain(rawToken);
  });

  it('T4-02: Patient A vs Patient B Strict Cross-Patient Clinical Isolation Across Sequential Scans (R6 #9, #16, #17)', async () => {
    const specA = buildSyntheticPatientA('t4-02-a');
    const specB = buildSyntheticPatientB('t4-02-b');
    const patientA = await provisionSyntheticPatient(transport, registry, { spec: specA });
    const patientB = await provisionSyntheticPatient(transport, registry, { spec: specB });

    const recA = await createSyntheticMedicalRecord(transport, patientA.accessToken, registry, {
      title: 'Patient A Asthma Care Plan',
    });
    const recB = await createSyntheticMedicalRecord(transport, patientB.accessToken, registry, {
      title: 'Patient B Endocrine Panel',
    });

    await grantPatientConsent(transport, patientA.accessToken, registry, {
      patientProfileId: patientA.patientProfileId,
      authorizedDoctorId: doctor.doctorProfileId,
    });

    const qrA = await transport.ensureMyQr(patientA.accessToken);
    const qrB = await transport.ensureMyQr(patientB.accessToken);
    expect(qrA.data.qrPayload).not.toBe(qrB.data.qrPayload);

    // Scan A
    const verifyA = await transport.verifyQr(doctor.accessToken, { token: qrA.data.qrPayload });
    expect(verifyA.data.isValid).toBe(true);
    expect(verifyA.data.patient.id).toBe(patientA.patientProfileId);
    expect(verifyA.data.patient.fullName).toBe(specA.fullName);

    const profA = await transport.getDoctorPatientProfile(doctor.accessToken, verifyA.data.patient.id);
    expect(profA.status).toBe(200);
    expect(profA.data.id).toBe(patientA.patientProfileId);

    const recordsA = await transport.getDoctorPatientRecords(doctor.accessToken, verifyA.data.patient.id);
    expect(recordsA.status).toBe(200);
    expect(recordsA.rawText).toContain(recA.id);
    expect(recordsA.rawText).not.toContain(recB.id);
    expect(recordsA.rawText).not.toContain(specB.fullName);

    // Immediately scan B (no consent yet -> 403)
    const verifyB1 = await transport.verifyQr(doctor.accessToken, { token: qrB.data.qrPayload });
    expect(verifyB1.data.isValid).toBe(true);
    expect(verifyB1.data.patient.id).toBe(patientB.patientProfileId);
    expect(verifyB1.data.patient.fullName).toBe(specB.fullName);
    expect(verifyB1.data.clinicalAccess.hasRecordAccess).toBe(false);

    const deniedB = await transport.getDoctorPatientRecords(doctor.accessToken, verifyB1.data.patient.id);
    expect(deniedB.status).toBe(403);

    // Grant consent for B -> B records contain ONLY B's record
    await grantPatientConsent(transport, patientB.accessToken, registry, {
      patientProfileId: patientB.patientProfileId,
      authorizedDoctorId: doctor.doctorProfileId,
    });
    const recordsB = await transport.getDoctorPatientRecords(doctor.accessToken, verifyB1.data.patient.id);
    expect(recordsB.status).toBe(200);
    expect(recordsB.rawText).toContain(recB.id);
    expect(recordsB.rawText).not.toContain(recA.id);
    expect(recordsB.rawText).not.toContain(specA.fullName);
  });

  it('T4-03: QR Lifecycle Rotation, Revocation & Re-Issuance Journey with Real PDF Decode (R6 #4, #5, #12)', async () => {
    const spec = buildSyntheticPatientA('t4-03');
    const patient = await provisionSyntheticPatient(transport, registry, { spec });

    const qr1 = await transport.ensureMyQr(patient.accessToken);
    const pdf1 = generateA4Pdf({
      qrUrl: qr1.data.qrPayload,
      patientName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      issuedAt: qr1.data.issuedAt,
      expiresAt: qr1.data.expiresAt,
      mode: 'vector',
    });
    const png1 = generateQr({ url: qr1.data.qrPayload, format: 'png' });
    const parity1 = assertQrAndPdfParity({
      expectedUrl: qr1.data.qrPayload,
      imageBase64: png1.dataBase64,
      pdfBase64: pdf1.pdfBase64,
      patientProfile: { fullName: spec.fullName, careIdNumber: patient.careIdNumber },
      issuedAt: qr1.data.issuedAt,
      expiresAt: qr1.data.expiresAt,
    });

    const ok1 = await transport.verifyQr(doctor.accessToken, { token: parity1.pdfResult.decodedUrl! });
    expect(ok1.data.isValid).toBe(true);

    // Rotate -> v1 invalidated, v2 valid
    const qr2 = await transport.replaceMyQr(patient.accessToken);
    expect(qr2.status).toBe(200);
    expect(qr2.data.qrPayload).not.toBe(qr1.data.qrPayload);

    const rej1 = await transport.verifyQr(doctor.accessToken, { token: parity1.pdfResult.decodedUrl! });
    expect(rej1.data.isValid).toBe(false);
    expect(['ROTATED', 'REVOKED']).toContain(rej1.data.status);

    const ok2 = await transport.verifyQr(doctor.accessToken, { token: qr2.data.qrPayload });
    expect(ok2.data.isValid).toBe(true);
    expect(ok2.data.patient.id).toBe(patient.patientProfileId);

    // Revoke v2 -> v2 rejected as REVOKED -> ensure v3 -> v3 valid
    const rev2 = await transport.revokeMyQr(patient.accessToken);
    expect(rev2.status).toBe(200);
    expect(rev2.data.status).toBe('REVOKED');

    const rej2 = await transport.verifyQr(doctor.accessToken, { token: qr2.data.qrPayload });
    expect(rej2.data.isValid).toBe(false);
    expect(rej2.data.status).toBe('REVOKED');

    const qr3 = await transport.ensureMyQr(patient.accessToken);
    expect(qr3.status).toBe(200);
    expect(qr3.data.regenerated).toBe(true);
    expect(qr3.data.qrPayload).not.toBe(qr2.data.qrPayload);

    const ok3 = await transport.verifyQr(doctor.accessToken, { token: qr3.data.qrPayload });
    expect(ok3.data.isValid).toBe(true);
    expect(ok3.data.patient.id).toBe(patient.patientProfileId);
  });

  it('T4-04: Patient Account Switch & Logout Hygiene Journey (R6 #9, #13)', async () => {
    const specA = buildSyntheticPatientA('t4-04-a');
    const specB = buildSyntheticPatientB('t4-04-b');
    const patientA = await provisionSyntheticPatient(transport, registry, { spec: specA });
    const qrA = await transport.ensureMyQr(patientA.accessToken);
    expect(qrA.data.patientName).toBe(specA.fullName);

    const logoutA = await transport.logout(patientA.accessToken, patientA.refreshToken);
    expect([200, 201]).toContain(logoutA.status);

    const patientB = await provisionSyntheticPatient(transport, registry, { spec: specB });
    const qrB = await transport.ensureMyQr(patientB.accessToken);
    expect(qrB.data.patientName).toBe(specB.fullName);
    expect(qrB.data.careIdNumber).toBe(patientB.careIdNumber);
    expect(qrB.data.qrPayload).not.toBe(qrA.data.qrPayload);

    const verifyB = await transport.verifyQr(doctor.accessToken, { token: qrB.data.qrPayload });
    expect(verifyB.data.isValid).toBe(true);
    expect(verifyB.data.patient.id).toBe(patientB.patientProfileId);
    expect(verifyB.data.patient.fullName).toBe(specB.fullName);
    expect(verifyB.data.patient.id).not.toBe(patientA.patientProfileId);
  });

  it('T4-05: Legacy Migration & Adversarial Security Rejection Journey (R6 #3, #6, #7, #8, #9, #10)', async () => {
    const patientA = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t4-05-a'),
    });
    const patientB = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientB('t4-05-b'),
    });
    const qrA = await transport.ensureMyQr(patientA.accessToken);
    const rawTokenA = extractOpaqueTokenFromCanonical(qrA.data.qrPayload);

    // 1. Allowlisted legacy URL encoded inside real PNG decodes & verifies without outbound HTTP
    const legacyUrl = `${ALLOWLISTED_LEGACY_ORIGINS[5]}/q/${rawTokenA}`;
    const legacyPng = generateQr({ url: legacyUrl, format: 'png' });
    const decodedLegacy = decodeImage(legacyPng.dataBase64, 'png').decodedUrl!;
    expect(decodedLegacy).toBe(legacyUrl);

    const legacyVerify = await transport.verifyQr(doctor.accessToken, { token: decodedLegacy });
    expect(legacyVerify.status).toBe(200);
    expect(legacyVerify.data.isValid).toBe(true);
    expect(legacyVerify.data.patient.id).toBe(patientA.patientProfileId);

    if (transport.isContractMode) {
      const storage = await transport.inspectContractStorage();
      expect(storage.outboundFetchAttempts).toBe(0);
    }

    // 2. Reject forged/malformed/unsupported payloads & client patientId injection
    const badPayloads = [
      'https://attacker.invalid/q/' + rawTokenA,
      'HC-12345678',
      'CID-87654321',
      patientB.patientProfileId,
      JSON.stringify({ patientId: patientB.patientProfileId }),
      `${CANONICAL_QR_PREFIX}${crypto.randomBytes(32).toString('base64url')}`,
    ];
    for (const bad of badPayloads) {
      const res = await transport.verifyQr(doctor.accessToken, { token: bad });
      expect(res.status).toBe(200);
      expect(res.data.isValid).toBe(false);
      expect(res.data.patient).toBeUndefined();
    }

    const injected = await transport.verifyQr(doctor.accessToken, {
      token: qrA.data.qrPayload,
      patientId: patientB.patientProfileId,
    });
    expect(injected.status).toBe(400);

    // 3. Unauthorized callers (unauthenticated, patient, vet, unverified, no-facility)
    const unauth = await transport.verifyQr(undefined, { token: qrA.data.qrPayload });
    expect(unauth.status).toBe(401);

    const patientCaller = await transport.verifyQr(patientA.accessToken, { token: qrA.data.qrPayload });
    expect(patientCaller.status).toBe(403);

    const vetDoc = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierFour Vet',
      clinicalPracticeType: 'VETERINARY_MEDICINE',
      verified: true,
      facilityId: facility.id,
    });
    expect((await transport.verifyQr(vetDoc.accessToken, { token: qrA.data.qrPayload })).status).toBe(403);

    const pendingDoc = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierFour Pending',
      clinicalPracticeType: 'HUMAN_HEALTHCARE',
      verified: false,
      facilityId: facility.id,
    });
    expect((await transport.verifyQr(pendingDoc.accessToken, { token: qrA.data.qrPayload })).status).toBe(403);

    const noFacDoc = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierFour NoFac',
      clinicalPracticeType: 'HUMAN_HEALTHCARE',
      verified: true,
    });
    expect((await transport.verifyQr(noFacDoc.accessToken, { token: qrA.data.qrPayload })).status).toBe(403);
  });

  it('T4-06: Concurrent Multi-Frame Burst, Backend Outage (503) & Timeout Recovery Journey (R6 #14, #15, #18)', async () => {
    const patient = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t4-06'),
    });
    const qr = await transport.ensureMyQr(patient.accessToken);
    const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);

    // 1. Concurrent 8-request burst simulates multi-frame camera dispatch
    const burst = await Promise.all(
      Array.from({ length: 8 }, (_, idx) =>
        transport.verifyQr(doctor.accessToken, {
          token: qr.data.qrPayload,
          deviceInfo: `camera-frame-${idx}`,
        }),
      ),
    );
    for (const r of burst) {
      expect(r.status).toBe(200);
      expect(r.data.isValid).toBe(true);
      expect(r.data.patient.id).toBe(patient.patientProfileId);
    }

    // 2. Simulated client timeout aborts cleanly without destabilizing server
    const abortCtrl = new AbortController();
    abortCtrl.abort(new Error('Simulated client timeout'));
    await expect(
      transport.verifyQr(doctor.accessToken, { token: qr.data.qrPayload }, { signal: abortCtrl.signal }),
    ).rejects.toThrow();

    // 3. Simulated 503 outage (contract mode) -> structured 503 without token/stack leak -> recovery
    if (transport.isContractMode) {
      await transport.setContractUnavailable(true);
      const outRes = await transport.verifyQr(doctor.accessToken, { token: qr.data.qrPayload });
      expect(outRes.status).toBe(503);
      expect(outRes.rawText).not.toContain(rawToken);
      expect(outRes.rawText).not.toMatch(/at\s+\w+\s+\(/);
      await transport.setContractUnavailable(false);
    }

    const recovered = await transport.verifyQr(doctor.accessToken, { token: qr.data.qrPayload });
    expect(recovered.status).toBe(200);
    expect(recovered.data.isValid).toBe(true);
    expect(recovered.data.patient.id).toBe(patient.patientProfileId);
  });
});
