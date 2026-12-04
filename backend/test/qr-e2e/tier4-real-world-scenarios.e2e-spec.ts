import { assertSafeOutboundUrl } from './support/env-guard';
import {
  ALL_ENABLED_SHARED_FIELDS,
  buildExpectedPdfFilename,
  buildSyntheticPatientA,
  buildSyntheticPatientB,
  buildTestPngBuffer,
  DEFAULT_SHARED_FIELDS,
  EXPECTED_PUBLIC_STATE_MESSAGES,
} from './support/fixtures';
import { assertPublicHtmlState } from './support/html-assertions';
import { QrE2eTransport } from './support/transport';
import {
  assertQrAndPdfParity,
  decodeImage,
  generateA4Pdf,
  generateQr,
} from './verifiers/qr-pdf-verifier';

describe('Tier 4 — Real-World Application Scenarios (7 End-to-End Journeys)', () => {
  const transport = new QrE2eTransport();

  beforeAll(async () => {
    await transport.init();
  });

  afterAll(async () => {
    await transport.close();
  });

  beforeEach(async () => {
    await transport.resetContractClock();
    await transport.setContractDeploymentMode('LOCAL');
    await transport.setContractUnavailable(false);
    await transport.resetRateLimits();
  });

  function extractTokenFromUrl(qrUrl: string): string {
    return qrUrl.slice(qrUrl.lastIndexOf('/q/') + 3);
  }

  it('T4-01: Full Patient A Onboarding, LOCAL Blocked Scan, App/PDF QR Parity, Access History & Revoke', async () => {
    const spec = buildSyntheticPatientA('t4-01');
    const pA = await transport.authenticateSyntheticPatient(spec, {
      withFullProfile: true,
      withPhoto: true,
      enableSharing: false,
    });

    // 1. Default sharing is OFF -> GET /qr/me returns DISABLED
    const initialMe = await transport.request('GET', '/qr/me', { token: pA.accessToken });
    expect(initialMe.data.status).toBe('DISABLED');
    expect(initialMe.data.qrSharingEnabled).toBe(false);

    // 2. Opt in to sharing
    const prefs = await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { qrSharingEnabled: true },
    });
    expect(prefs.data.qrSharingEnabled).toBe(true);
    expect(prefs.data.fields).toEqual(DEFAULT_SHARED_FIELDS);

    // 3. Stabilize active QR (ensure twice + GET /qr/me)
    const e1 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const e2 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
    expect(e1.data.qrUrl).toMatch(/^http:\/\/192\.168\.10\.110:3001\/q\/[A-Za-z0-9_-]+$/);
    expect(e2.data.qrUrl).toBe(e1.data.qrUrl);
    expect(me.data.qrUrl).toBe(e1.data.qrUrl);

    // 4. Generate app QR PNG + 1-page A4 vector & raster PDFs and prove exact QR parity + zero PII leaks
    const appQrPng = generateQr({ url: me.data.qrUrl, format: 'png', sizePx: 420, quietZoneModules: 4 });
    const vecPdf = generateA4Pdf({
      qrUrl: me.data.qrUrl,
      patientName: spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: me.data.issuedAt,
      expiresAt: me.data.expiresAt,
      mode: 'vector',
    });
    const rasPdf = generateA4Pdf({
      qrUrl: me.data.qrUrl,
      patientName: spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: me.data.issuedAt,
      expiresAt: me.data.expiresAt,
      mode: 'raster',
    });

    const patientProfile = {
      fullName: spec.fullName,
      careIdNumber: pA.careIdNumber,
      dateOfBirth: spec.dateOfBirth,
      bloodGroup: spec.bloodGroup,
      gender: spec.gender,
      mobileNumber: spec.phone,
      emailAddress: spec.email,
      residentialAddress: spec.formattedAddress,
    };
    const vecParity = assertQrAndPdfParity({
      expectedUrl: me.data.qrUrl,
      imageBase64: appQrPng.dataBase64,
      pdfBase64: vecPdf.pdfBase64,
      patientProfile,
      issuedAt: me.data.issuedAt,
      expiresAt: me.data.expiresAt,
    });
    assertQrAndPdfParity({
      expectedUrl: me.data.qrUrl,
      imageBase64: appQrPng.dataBase64,
      pdfBase64: rasPdf.pdfBase64,
      patientProfile,
    });
    expect(buildExpectedPdfFilename(pA.careIdNumber)).toMatch(/^CareID_QR_PT-.*_\d{8}\.pdf$/);

    // 5. Scan decoded PDF QR URL against LOCAL integration endpoint -> must block with zero PII
    const decodedPdfUrl = vecParity.pdfResult.decodedUrl!;
    const token = extractTokenFromUrl(decodedPdfUrl);
    const localApi = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(localApi.data.state).toBe('LOCAL_BLOCKED');
    expect(localApi.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.LOCAL_BLOCKED);

    const localHtml = await transport.fetchPublic(decodedPdfUrl);
    assertPublicHtmlState(localHtml.rawText, 'LOCAL_BLOCKED', {
      forbiddenValues: [spec.fullName, pA.careIdNumber, spec.bloodGroup, spec.phone, spec.email],
    });

    // 6. Access History shows BLOCKED_LOCAL_ENV with zero raw tokens
    const history = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
    expect(history.data.items.length).toBeGreaterThanOrEqual(2);
    expect(history.data.items[0].accessOutcome).toBe('BLOCKED_LOCAL_ENV');
    expect(history.rawText).not.toContain(token);

    // 7. Revoke QR and verify GET /qr/me reflects REVOKED
    await transport.request('POST', '/qr/me/revoke', { token: pA.accessToken, body: {} });
    const meRevoked = await transport.request('GET', '/qr/me', { token: pA.accessToken });
    expect(meRevoked.data.status).toBe('REVOKED');
  });

  it('T4-02: LIVE Mode Clinic Walk-In Scan, Dynamic Preferences Update & Sharing Disable', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const spec = buildSyntheticPatientA('t4-02');
    const photoBytes = buildTestPngBuffer(32, 32, [30, 90, 200]);
    const pA = await transport.authenticateSyntheticPatient(spec, {
      withFullProfile: true,
      enableSharing: true,
    });
    await transport.uploadPatientPhoto(pA.accessToken, photoBytes);

    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    expect(ensured.data.qrUrl).toMatch(/^https:\/\/qr\.vnvision\.in\/q\/[A-Za-z0-9_-]+$/);
    expect(() => assertSafeOutboundUrl(ensured.data.qrUrl)).toThrow(/SAFETY ABORT/);
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    // 1. Default scan discloses only fullName + careIdNumber
    const scan1 = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(scan1.data.state).toBe('ACTIVE');
    expect(Object.keys(scan1.data.patient).sort()).toEqual(['careIdNumber', 'fullName']);

    const html1 = await transport.fetchPublic(ensured.data.qrUrl);
    assertPublicHtmlState(html1.rawText, 'ACTIVE', {
      expectedVisibleValues: [spec.fullName, pA.careIdNumber],
      forbiddenValues: [spec.bloodGroup, spec.dateOfBirth, spec.email, spec.phone],
    });

    // 2. Patient toggles bloodGroup + profilePhoto ON; same QR discloses them immediately
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: { bloodGroup: true, profilePhoto: true } },
    });
    const scan2 = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(scan2.data.patient.bloodGroup).toBe(spec.bloodGroup);
    expect(scan2.data.patient.photoUrl).toBe(`/api/v1/qr/public/${token}/photo`);

    const photoRes = await transport.fetchPublic(scan2.data.patient.photoUrl);
    expect(photoRes.status).toBe(200);
    expect(photoRes.rawBuffer).toEqual(photoBytes);

    // 3. Patient disables sharing -> public page immediately switches to DISABLED
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { qrSharingEnabled: false },
    });
    const htmlDisabled = await transport.fetchPublic(ensured.data.qrUrl);
    assertPublicHtmlState(htmlDisabled.rawText, 'DISABLED', {
      forbiddenValues: [spec.fullName, pA.careIdNumber, spec.bloodGroup],
    });
  });

  it('T4-03: Multi-Patient Isolation, Logout/Account Switch & Admin Audit Governance', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t4-03a'), {
      enableSharing: true,
    });
    const qA = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const tokenA = extractTokenFromUrl(qA.data.qrUrl);
    await transport.fetchPublic(`/api/v1/qr/public/${tokenA}`);

    // Logout Patient A -> Login Patient B
    await transport.request('POST', '/auth/logout', {
      token: pA.accessToken,
      body: { refreshToken: pA.refreshToken },
    });
    const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('t4-03b'), {
      enableSharing: true,
    });

    // Patient B sees only Patient B identity and cannot touch Patient A QR or history
    const meB = await transport.request('GET', '/qr/me', { token: pB.accessToken });
    expect(meB.data.careIdNumber).toBe(pB.careIdNumber);
    expect(meB.data.patientName).toBe(pB.spec.fullName);
    expect((await transport.request('POST', `/qr/${qA.data.id}/revoke`, { token: pB.accessToken, body: {} })).status).toBe(403);
    expect((await transport.request('GET', `/qr/access-history/${pA.profileId}`, { token: pB.accessToken })).status).toBe(403);

    // Admin retrieves Patient A audit trail with zero raw tokens
    const adminToken = await transport.getAdminAccessToken();
    const adminHist = await transport.request('GET', `/qr/access-history/${pA.profileId}`, {
      token: adminToken,
    });
    expect(adminHist.status).toBe(200);
    expect(adminHist.data.items.length).toBe(1);
    expect(adminHist.data.items[0].viewerIdentity).toBe('Anonymous viewer');
    expect(adminHist.rawText).not.toContain(tokenA);
  });

  it('T4-04: Lost/Compromised Printout Replacement & Old PDF Invalidation', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const spec = buildSyntheticPatientA('t4-04');
    const pA = await transport.authenticateSyntheticPatient(spec, {
      enableSharing: true,
      withPhoto: true,
    });
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: { profilePhoto: true } },
    });

    const first = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const pdf1 = generateA4Pdf({
      qrUrl: first.data.qrUrl,
      patientName: spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: first.data.issuedAt,
      expiresAt: first.data.expiresAt,
      mode: 'vector',
    });
    const png1 = generateQr({ url: first.data.qrUrl, format: 'png' });
    const parity1 = assertQrAndPdfParity({
      expectedUrl: first.data.qrUrl,
      imageBase64: png1.dataBase64,
      pdfBase64: pdf1.pdfBase64,
      patientProfile: { fullName: spec.fullName, careIdNumber: pA.careIdNumber },
    });

    // Replace active QR
    const replaced = await transport.request('POST', '/qr/me/replace', { token: pA.accessToken, body: {} });
    const pdf2 = generateA4Pdf({
      qrUrl: replaced.data.qrUrl,
      patientName: spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: replaced.data.issuedAt,
      expiresAt: replaced.data.expiresAt,
      mode: 'vector',
    });
    const png2 = generateQr({ url: replaced.data.qrUrl, format: 'png' });
    const parity2 = assertQrAndPdfParity({
      expectedUrl: replaced.data.qrUrl,
      imageBase64: png2.dataBase64,
      pdfBase64: pdf2.pdfBase64,
      patientProfile: { fullName: spec.fullName, careIdNumber: pA.careIdNumber },
    });
    expect(parity2.pdfResult.decodedUrl).not.toBe(parity1.pdfResult.decodedUrl);

    // Old PDF QR is revoked + blocks photo; new PDF QR works
    const oldToken = extractTokenFromUrl(parity1.pdfResult.decodedUrl!);
    const newToken = extractTokenFromUrl(parity2.pdfResult.decodedUrl!);
    expect((await transport.fetchPublic(`/api/v1/qr/public/${oldToken}`)).data.state).toBe('REVOKED');
    expect((await transport.fetchPublic(`/api/v1/qr/public/${oldToken}/photo`)).status).toBe(404);
    expect((await transport.fetchPublic(`/api/v1/qr/public/${newToken}`)).data.state).toBe('ACTIVE');
    expect((await transport.fetchPublic(`/api/v1/qr/public/${newToken}/photo`)).status).toBe(200);
  });

  it('T4-05: 24-Hour Expiration & Seamless Renewal Lifecycle with New PDF Parity', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const spec = buildSyntheticPatientA('t4-05');
    const pA = await transport.authenticateSyntheticPatient(spec, { enableSharing: true });
    const q1 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const t1 = extractTokenFromUrl(q1.data.qrUrl);

    // Advance clock past 24h TTL
    await transport.advanceContractClockMs(24 * 3600 * 1000 + 1000);
    const expiredHtml = await transport.fetchPublic(q1.data.qrUrl);
    assertPublicHtmlState(expiredHtml.rawText, 'EXPIRED', {
      forbiddenValues: [spec.fullName, pA.careIdNumber],
    });
    expect((await transport.fetchPublic(`/api/v1/qr/public/${t1}`)).data.state).toBe('EXPIRED');

    // Renew via POST /qr/me/ensure
    const q2 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    expect(q2.data.regenerated).toBe(true);
    const pdf2 = generateA4Pdf({
      qrUrl: q2.data.qrUrl,
      patientName: spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: q2.data.issuedAt,
      expiresAt: q2.data.expiresAt,
      mode: 'vector',
    });
    const png2 = generateQr({ url: q2.data.qrUrl, format: 'png' });
    assertQrAndPdfParity({
      expectedUrl: q2.data.qrUrl,
      imageBase64: png2.dataBase64,
      pdfBase64: pdf2.pdfBase64,
      patientProfile: { fullName: spec.fullName, careIdNumber: pA.careIdNumber },
    });

    const activeHtml = await transport.fetchPublic(q2.data.qrUrl);
    assertPublicHtmlState(activeHtml.rawText, 'ACTIVE', {
      expectedVisibleValues: [spec.fullName, pA.careIdNumber],
    });
  });

  it('T4-06: Partial/Incomplete Profile, XSS Escaping & Adversarial Scanner Abuse', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t4-06'), {
      withFullProfile: false,
      enableSharing: true,
    });
    const xssFirst = '<script>alert("xss")</script>';
    await transport.request('PATCH', '/patients/me/basic', {
      token: pA.accessToken,
      body: { firstName: xssFirst, lastName: 'Partial' },
    });
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: ALL_ENABLED_SHARED_FIELDS },
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    // 1. HTML escapes XSS and renders "Not provided" for missing fields
    const page = await transport.fetchPublic(ensured.data.qrUrl);
    assertPublicHtmlState(page.rawText, 'ACTIVE', {
      expectedVisibleValues: ['&lt;script&gt;alert(&quot;xss&quot;)&lt;/script&gt; Partial', pA.careIdNumber],
      rawXssPayloads: [xssFirst],
      expectNotProvidedCount: 4,
    });

    // 2. Query-param bypass rejected (400)
    const bypass = await transport.fetchPublic(`/api/v1/qr/public/${token}?fields=dateOfBirth,medicalRecords`);
    expect(bypass.status).toBe(400);

    // 3. Burst flood triggers 429 even with spoofed X-Forwarded-For
    let rateLimited = false;
    for (let i = 0; i < 30; i++) {
      const res = await transport.fetchPublic(`/api/v1/qr/public/${token}`, {
        headers: { 'X-Forwarded-For': `198.51.100.${(i % 100) + 1}` },
      });
      if (res.status === 429) {
        rateLimited = true;
        break;
      }
    }
    expect(rateLimited).toBe(true);
  });

  it('T4-07: Cross-Environment Token Isolation (LOCAL -> LIVE) & Unavailable Backend Resilience', async () => {
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t4-07'), {
      enableSharing: true,
    });
    const localQr = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const pngLocal = generateQr({ url: localQr.data.qrUrl, format: 'png' });
    const decoded = decodeImage(pngLocal.dataBase64, 'png');
    expect(decoded.decodedUrl).toBe(localQr.data.qrUrl);
    const localToken = extractTokenFromUrl(decoded.decodedUrl!);

    // Switching resolver to LIVE must reject LOCAL-issued token as INVALID
    await transport.setContractDeploymentMode('LIVE');
    const crossEnv = await transport.fetchPublic(`/api/v1/qr/public/${localToken}`);
    expect(crossEnv.data.state).toBe('INVALID');
    expect(crossEnv.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.INVALID);

    // Simulated backend unavailability renders exact UNAVAILABLE state banner cleanly
    await transport.setContractUnavailable(true);
    const unavailHtml = await transport.fetchPublic(`/q/${localToken}`);
    expect(unavailHtml.status).toBe(503);
    assertPublicHtmlState(unavailHtml.rawText, 'UNAVAILABLE', {
      forbiddenValues: [pA.spec.fullName, pA.careIdNumber],
    });
  });
});
