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

describe('QR Scan Tier 3 — Cross-Feature Pairwise Interactions (10 Tests)', () => {
  const transport = new QrScanTransport();
  const registry: CleanupRegistry = createCleanupRegistry();
  let adminToken = '';
  let facilityA: FacilityFixture;
  let facilityB: FacilityFixture;
  let doctor1: DoctorSession;
  let doctor2: DoctorSession;

  beforeAll(async () => {
    await transport.init();
    adminToken = await transport.getAdminAccessToken();
    facilityA = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'Tier3 Clinic Alpha',
    });
    facilityB = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'Tier3 Clinic Beta',
    });
    doctor1 = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierThree One',
      primarySpecialization: 'Internal Medicine',
      clinicalPracticeType: 'HUMAN_HEALTHCARE',
      verified: true,
      facilityId: facilityA.id,
    });
    doctor2 = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierThree Two',
      primarySpecialization: 'Family Medicine',
      clinicalPracticeType: 'HUMAN_HEALTHCARE',
      verified: true,
      facilityId: facilityB.id,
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

  it('T3-01 (F2 x F3 x QR/PDF Parity): Canonical CAREID-QR-V1 PNG & A4 PDF (vector+raster) decode identically and verify via POST /qr/verify (R6 #1, #2)', async () => {
    const spec = buildSyntheticPatientA('t3-01');
    const patient = await provisionSyntheticPatient(transport, registry, { spec });
    const qr = await transport.ensureMyQr(patient.accessToken);
    const payload: string = qr.data.qrPayload;
    expect(payload.startsWith(CANONICAL_QR_PREFIX)).toBe(true);

    const png = generateQr({ url: payload, format: 'png', sizePx: 420, quietZoneModules: 4 });
    const vecPdf = generateA4Pdf({
      qrUrl: payload,
      patientName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
      mode: 'vector',
    });
    const rasPdf = generateA4Pdf({
      qrUrl: payload,
      patientName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
      mode: 'raster',
    });

    const piiGuardProfile = {
      fullName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      dateOfBirth: spec.dateOfBirth,
      bloodGroup: spec.bloodGroup,
      gender: spec.gender,
      mobileNumber: spec.phone,
      emailAddress: spec.email,
    };

    const vecParity = assertQrAndPdfParity({
      expectedUrl: payload,
      imageBase64: png.dataBase64,
      pdfBase64: vecPdf.pdfBase64,
      patientProfile: piiGuardProfile,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
    });
    const rasParity = assertQrAndPdfParity({
      expectedUrl: payload,
      imageBase64: png.dataBase64,
      pdfBase64: rasPdf.pdfBase64,
      patientProfile: piiGuardProfile,
      issuedAt: qr.data.issuedAt,
      expiresAt: qr.data.expiresAt,
    });

    for (const decoded of [vecParity.imageResult.decodedUrl!, vecParity.pdfResult.decodedUrl!, rasParity.pdfResult.decodedUrl!]) {
      const verifyRes = await transport.verifyQr(doctor1.accessToken, { token: decoded });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(true);
      expect(verifyRes.data.patient.id).toBe(patient.patientProfileId);
      expect(verifyRes.data.patient.patientNumber).toBe(patient.careIdNumber);
    }
  });

  it('T3-02 (F2 x F5 x PDF Rotation): Replacing QR invalidates prior PDF/PNG token and verifies new canonical PDF/PNG (R6 #12)', async () => {
    const spec = buildSyntheticPatientA('t3-02');
    const patient = await provisionSyntheticPatient(transport, registry, { spec });
    const v1 = await transport.ensureMyQr(patient.accessToken);
    const png1 = generateQr({ url: v1.data.qrPayload, format: 'png' });
    const decoded1 = decodeImage(png1.dataBase64, 'png').decodedUrl!;
    expect(decoded1).toBe(v1.data.qrPayload);

    const v2 = await transport.replaceMyQr(patient.accessToken);
    expect(v2.status).toBe(200);
    expect(v2.data.replaced).toBe(true);
    expect(v2.data.qrPayload).not.toBe(v1.data.qrPayload);

    const pdf2 = generateA4Pdf({
      qrUrl: v2.data.qrPayload,
      patientName: spec.fullName,
      careIdNumber: patient.careIdNumber,
      issuedAt: v2.data.issuedAt,
      expiresAt: v2.data.expiresAt,
      mode: 'vector',
    });
    const png2 = generateQr({ url: v2.data.qrPayload, format: 'png' });
    const parity2 = assertQrAndPdfParity({
      expectedUrl: v2.data.qrPayload,
      imageBase64: png2.dataBase64,
      pdfBase64: pdf2.pdfBase64,
      patientProfile: { fullName: spec.fullName, careIdNumber: patient.careIdNumber },
      issuedAt: v2.data.issuedAt,
      expiresAt: v2.data.expiresAt,
    });

    const oldVerify = await transport.verifyQr(doctor1.accessToken, { token: decoded1 });
    expect(oldVerify.status).toBe(200);
    expect(oldVerify.data.isValid).toBe(false);
    expect(['ROTATED', 'REVOKED']).toContain(oldVerify.data.status);
    expect(oldVerify.data.patient).toBeUndefined();

    const newVerify = await transport.verifyQr(doctor1.accessToken, { token: parity2.pdfResult.decodedUrl! });
    expect(newVerify.status).toBe(200);
    expect(newVerify.data.isValid).toBe(true);
    expect(newVerify.data.patient.id).toBe(patient.patientProfileId);
    expect(newVerify.data.patient.patientNumber).toBe(patient.careIdNumber);
  });

  it('T3-03 (F3 x F5 x Legacy Allowlist): All allowlisted legacy /q/<token> origins verify without outbound fetch and fail after revoke (R6 #5, #8)', async () => {
    const patient = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-03'),
    });
    const qr = await transport.ensureMyQr(patient.accessToken);
    const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);

    for (const origin of ALLOWLISTED_LEGACY_ORIGINS) {
      const legacyUrl = `${origin}/q/${rawToken}`;
      const res = await transport.verifyQr(doctor1.accessToken, { token: legacyUrl });
      expect(res.status).toBe(200);
      expect(res.data.isValid).toBe(true);
      expect(res.data.patient.id).toBe(patient.patientProfileId);
    }

    if (transport.isContractMode) {
      const storage = await transport.inspectContractStorage();
      expect(storage.outboundFetchAttempts).toBe(0);
    }

    await transport.revokeMyQr(patient.accessToken);
    const revokedLegacy = await transport.verifyQr(doctor1.accessToken, {
      token: `${ALLOWLISTED_LEGACY_ORIGINS[0]}/q/${rawToken}`,
    });
    expect(revokedLegacy.status).toBe(200);
    expect(revokedLegacy.data.isValid).toBe(false);
    expect(revokedLegacy.data.status).toBe('REVOKED');
  });

  it('T3-04 (F4 x F5 Consent Lifecycle): Verify -> 403 records -> grant consent -> 200 records & timeline -> withdraw consent -> 403 (R6 #11, #17)', async () => {
    const patient = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-04'),
    });
    const record = await createSyntheticMedicalRecord(transport, patient.accessToken, registry, {
      title: 'Spirometry Followup Panel',
    });
    const qr = await transport.ensureMyQr(patient.accessToken);

    const beforeVerify = await transport.verifyQr(doctor1.accessToken, { token: qr.data.qrPayload });
    expect(beforeVerify.data.isValid).toBe(true);
    expect(beforeVerify.data.clinicalAccess.hasRecordAccess).toBe(false);

    const deniedRec = await transport.getDoctorPatientRecords(doctor1.accessToken, patient.patientProfileId);
    expect(deniedRec.status).toBe(403);

    const consentId = await grantPatientConsent(transport, patient.accessToken, registry, {
      patientProfileId: patient.patientProfileId,
      authorizedDoctorId: doctor1.doctorProfileId,
    });

    const grantedVerify = await transport.verifyQr(doctor1.accessToken, { token: qr.data.qrPayload });
    expect(grantedVerify.data.isValid).toBe(true);
    expect(grantedVerify.data.clinicalAccess.hasRecordAccess).toBe(true);

    const grantedRec = await transport.getDoctorPatientRecords(doctor1.accessToken, patient.patientProfileId);
    expect(grantedRec.status).toBe(200);
    const recItems = Array.isArray(grantedRec.data)
      ? grantedRec.data
      : grantedRec.data.data || grantedRec.data.items || [];
    expect(recItems.some((r: any) => r.id === record.id)).toBe(true);

    const timelineRes = await transport.getDoctorPatientTimeline(doctor1.accessToken, patient.patientProfileId);
    expect(timelineRes.status).toBe(200);

    await withdrawPatientConsent(transport, patient.accessToken, consentId);

    const afterWithdrawVerify = await transport.verifyQr(doctor1.accessToken, { token: qr.data.qrPayload });
    expect(afterWithdrawVerify.data.isValid).toBe(true);
    expect(afterWithdrawVerify.data.clinicalAccess.hasRecordAccess).toBe(false);

    const deniedAfterWithdraw = await transport.getDoctorPatientRecords(
      doctor1.accessToken,
      patient.patientProfileId,
    );
    expect(deniedAfterWithdraw.status).toBe(403);
  });

  it('T3-05 (F2 x F3 x F4 Cross-Patient Isolation): Patient A consent & QR never expose Patient B identity or records (R6 #9, #11)', async () => {
    const patientA = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-05-a'),
    });
    const patientB = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientB('t3-05-b'),
    });

    const recA = await createSyntheticMedicalRecord(transport, patientA.accessToken, registry, {
      title: 'Patient A Isolated Lipid Panel',
    });
    const recB = await createSyntheticMedicalRecord(transport, patientB.accessToken, registry, {
      title: 'Patient B Secret Psychiatry Note',
    });

    await grantPatientConsent(transport, patientA.accessToken, registry, {
      patientProfileId: patientA.patientProfileId,
      authorizedDoctorId: doctor1.doctorProfileId,
    });

    const qrA = await transport.ensureMyQr(patientA.accessToken);
    const qrB = await transport.ensureMyQr(patientB.accessToken);

    const vA = await transport.verifyQr(doctor1.accessToken, { token: qrA.data.qrPayload });
    expect(vA.data.isValid).toBe(true);
    expect(vA.data.patient.id).toBe(patientA.patientProfileId);
    expect(vA.data.patient.fullName).toBe(patientA.fullName);
    expect(vA.data.clinicalAccess.hasRecordAccess).toBe(true);

    const docRecA = await transport.getDoctorPatientRecords(doctor1.accessToken, patientA.patientProfileId);
    expect(docRecA.status).toBe(200);
    expect(docRecA.rawText).toContain(recA.id);
    expect(docRecA.rawText).not.toContain(recB.id);
    expect(docRecA.rawText).not.toContain(patientB.patientProfileId);

    const vB = await transport.verifyQr(doctor1.accessToken, { token: qrB.data.qrPayload });
    expect(vB.data.isValid).toBe(true);
    expect(vB.data.patient.id).toBe(patientB.patientProfileId);
    expect(vB.data.patient.fullName).toBe(patientB.fullName);
    expect(vB.data.clinicalAccess.hasRecordAccess).toBe(false);

    const docRecB = await transport.getDoctorPatientRecords(doctor1.accessToken, patientB.patientProfileId);
    expect(docRecB.status).toBe(403);
  });

  it('T3-06 (F3 x F4 Multi-Doctor Consent Isolation): Consent granted to Doctor 1 does not authorize Doctor 2 (R6 #11)', async () => {
    const patient = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-06'),
    });
    await createSyntheticMedicalRecord(transport, patient.accessToken, registry, {
      title: 'Doctor1 Exclusive Record',
    });
    await grantPatientConsent(transport, patient.accessToken, registry, {
      patientProfileId: patient.patientProfileId,
      authorizedDoctorId: doctor1.doctorProfileId,
    });

    const qr = await transport.ensureMyQr(patient.accessToken);

    const vDoc1 = await transport.verifyQr(doctor1.accessToken, { token: qr.data.qrPayload });
    expect(vDoc1.data.isValid).toBe(true);
    expect(vDoc1.data.clinicalAccess.hasRecordAccess).toBe(true);

    const vDoc2 = await transport.verifyQr(doctor2.accessToken, { token: qr.data.qrPayload });
    expect(vDoc2.data.isValid).toBe(true);
    expect(vDoc2.data.clinicalAccess.hasRecordAccess).toBe(false);

    const recDoc2 = await transport.getDoctorPatientRecords(doctor2.accessToken, patient.patientProfileId);
    expect(recDoc2.status).toBe(403);
  });

  it('T3-07 (F2 x F5 Preferences Toggle): Disabling sharing blocks ensure (409) & verify (DISABLED); re-enabling restores same active QR', async () => {
    const patient = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-07'),
    });
    const qr1 = await transport.ensureMyQr(patient.accessToken);

    await transport.updateQrPreferences(patient.accessToken, { qrSharingEnabled: false });

    const ensureDisabled = await transport.ensureMyQr(patient.accessToken);
    expect(ensureDisabled.status).toBe(409);

    const verifyDisabled = await transport.verifyQr(doctor1.accessToken, { token: qr1.data.qrPayload });
    expect(verifyDisabled.status).toBe(200);
    expect(verifyDisabled.data.isValid).toBe(false);
    expect(verifyDisabled.data.status).toBe('DISABLED');

    await transport.updateQrPreferences(patient.accessToken, { qrSharingEnabled: true });
    const meReenabled = await transport.getMyQr(patient.accessToken);
    expect(meReenabled.status).toBe(200);
    expect(meReenabled.data.status).toBe('ACTIVE');
    expect(meReenabled.data.qrPayload).toBe(qr1.data.qrPayload);

    const verifyReenabled = await transport.verifyQr(doctor1.accessToken, { token: qr1.data.qrPayload });
    expect(verifyReenabled.status).toBe(200);
    expect(verifyReenabled.data.isValid).toBe(true);
  });

  it('T3-08 (F2 x F5 Session Logout & Account Switch): Logout invalidates Patient A session; Patient B session yields only B QR (R6 #9, #13)', async () => {
    const patientA = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-08-a'),
    });
    const qrA = await transport.ensureMyQr(patientA.accessToken);

    const logoutRes = await transport.logout(patientA.accessToken, patientA.refreshToken);
    expect([200, 201]).toContain(logoutRes.status);

    if (transport.isContractMode) {
      const staleMe = await transport.getMyQr(patientA.accessToken);
      expect(staleMe.status).toBe(401);
    }

    const patientB = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientB('t3-08-b'),
    });
    const qrB = await transport.ensureMyQr(patientB.accessToken);
    expect(qrB.data.qrPayload).not.toBe(qrA.data.qrPayload);
    expect(qrB.data.careIdNumber).toBe(patientB.careIdNumber);
    expect(qrB.data.careIdNumber).not.toBe(patientA.careIdNumber);

    const verifyB = await transport.verifyQr(doctor1.accessToken, { token: qrB.data.qrPayload });
    expect(verifyB.data.isValid).toBe(true);
    expect(verifyB.data.patient.id).toBe(patientB.patientProfileId);
    expect(verifyB.data.patient.id).not.toBe(patientA.patientProfileId);
  });

  it('T3-09 (F2 x F5 Deployment Environment Isolation): QR issued in LOCAL mode is rejected if verified in LIVE mode (contract mode)', async () => {
    const patient = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-09'),
    });
    const localQr = await transport.ensureMyQr(patient.accessToken);
    expect(localQr.data.environment).toBe('LOCAL');

    if (!transport.isContractMode) {
      // In live mode, verify returned environment matches server deployment mode without mutating server config
      expect(['LOCAL', 'LIVE']).toContain(localQr.data.environment);
      return;
    }

    await transport.setContractDeploymentMode('LIVE');
    const crossEnvVerify = await transport.verifyQr(doctor1.accessToken, { token: localQr.data.qrPayload });
    expect(crossEnvVerify.status).toBe(200);
    expect(crossEnvVerify.data.isValid).toBe(false);
    expect(crossEnvVerify.data.status).toBe('INVALID');

    const liveQr = await transport.ensureMyQr(patient.accessToken);
    expect(liveQr.data.environment).toBe('LIVE');
    expect(liveQr.data.qrPayload).not.toBe(localQr.data.qrPayload);
    const liveVerify = await transport.verifyQr(doctor1.accessToken, { token: liveQr.data.qrPayload });
    expect(liveVerify.data.isValid).toBe(true);
  });

  it('T3-10 (F4 x F5 Consent + Revocation Precedence): Active clinical consent does not override revoked QR token (R6 #5, #11)', async () => {
    const patient = await provisionSyntheticPatient(transport, registry, {
      spec: buildSyntheticPatientA('t3-10'),
    });
    await grantPatientConsent(transport, patient.accessToken, registry, {
      patientProfileId: patient.patientProfileId,
      authorizedDoctorId: doctor1.doctorProfileId,
    });
    const qr = await transport.ensureMyQr(patient.accessToken);
    await transport.revokeMyQr(patient.accessToken);

    const verifyRevoked = await transport.verifyQr(doctor1.accessToken, { token: qr.data.qrPayload });
    expect(verifyRevoked.status).toBe(200);
    expect(verifyRevoked.data.isValid).toBe(false);
    expect(verifyRevoked.data.status).toBe('REVOKED');
    expect(verifyRevoked.data.patient).toBeUndefined();
  });
});
