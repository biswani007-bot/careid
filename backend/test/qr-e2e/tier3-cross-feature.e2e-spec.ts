import {
  ALL_ENABLED_SHARED_FIELDS,
  buildSyntheticPatientA,
  buildSyntheticPatientB,
  buildTestPngBuffer,
  EXPECTED_PUBLIC_STATE_MESSAGES,
} from './support/fixtures';
import { assertPublicHtmlState } from './support/html-assertions';
import { QrE2eTransport } from './support/transport';
import {
  assertQrAndPdfParity,
  decodeImage,
  generateA4Pdf,
  generateQr,
  inspectPdf,
} from './verifiers/qr-pdf-verifier';

describe('Tier 3 — Cross-Feature Pairwise Interactions (16 Tests)', () => {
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

  it('T3-01 (F06 x F07 x F08): Dynamic preference toggle reflects immediately on same active QR token', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-01'), {
      enableSharing: true,
    });
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: { bloodGroup: true, gender: true } },
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    const scan1 = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(scan1.data.patient.bloodGroup).toBe(pA.spec.bloodGroup);
    expect(scan1.data.patient.gender).toBe(pA.spec.gender);

    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: { bloodGroup: false } },
    });

    const scan2 = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(scan2.data.patient.bloodGroup).toBeUndefined();
    expect(scan2.data.patient.gender).toBe(pA.spec.gender);
  });

  it('T3-02 (F05 x F08 x F11 x F14): Replace invalidates old PDF QR, updates new PDF QR (CareID unchanged), and logs both scans', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-02'), {
      enableSharing: true,
    });
    const first = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const pdf1 = generateA4Pdf({
      qrUrl: first.data.qrUrl,
      patientName: pA.spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: first.data.issuedAt,
      expiresAt: first.data.expiresAt,
      mode: 'vector',
    });
    const qr1 = generateQr({ url: first.data.qrUrl, format: 'png' });
    assertQrAndPdfParity({
      expectedUrl: first.data.qrUrl,
      imageBase64: qr1.dataBase64,
      pdfBase64: pdf1.pdfBase64,
      patientProfile: { fullName: pA.spec.fullName, careIdNumber: pA.careIdNumber },
    });

    const replaced = await transport.request('POST', '/qr/me/replace', {
      token: pA.accessToken,
      body: {},
    });
    const oldScan = await transport.fetchPublic(`/api/v1/qr/public/${extractTokenFromUrl(first.data.qrUrl)}`);
    expect(oldScan.data.state).toBe('REVOKED');

    const pdf2 = generateA4Pdf({
      qrUrl: replaced.data.qrUrl,
      patientName: pA.spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: replaced.data.issuedAt,
      expiresAt: replaced.data.expiresAt,
      mode: 'vector',
    });
    const qr2 = generateQr({ url: replaced.data.qrUrl, format: 'png' });
    assertQrAndPdfParity({
      expectedUrl: replaced.data.qrUrl,
      imageBase64: qr2.dataBase64,
      pdfBase64: pdf2.pdfBase64,
      patientProfile: { fullName: pA.spec.fullName, careIdNumber: pA.careIdNumber },
    });
    const newScan = await transport.fetchPublic(`/api/v1/qr/public/${extractTokenFromUrl(replaced.data.qrUrl)}`);
    expect(newScan.data.state).toBe('ACTIVE');
    expect(newScan.data.patient.careIdNumber).toBe(pA.careIdNumber);

    const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
    expect(hist.data.items.length).toBe(2);
    expect(hist.data.items.map((i: any) => i.accessOutcome)).toEqual(
      expect.arrayContaining(['ALLOWED', 'DENIED_REVOKED']),
    );
  });

  it('T3-03 (F04 x F06 x F08): Disable sharing -> DISABLED -> re-enable sharing -> ACTIVE again', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-03'), {
      enableSharing: true,
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { qrSharingEnabled: false },
    });
    const whileDisabled = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(whileDisabled.data.state).toBe('DISABLED');
    expect(whileDisabled.data.patient).toBeUndefined();

    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { qrSharingEnabled: true },
    });
    const afterReenable = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(afterReenable.data.state).toBe('ACTIVE');
    expect(afterReenable.data.patient.fullName).toBe(pA.spec.fullName);
  });

  it('T3-04 (F01 x F04 x F12): Account switch (A logout -> B login) yields zero Patient A leakage', async () => {
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-04a'), {
      enableSharing: true,
    });
    const qA = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });

    const logout = await transport.request('POST', '/auth/logout', {
      token: pA.accessToken,
      body: { refreshToken: pA.refreshToken },
    });
    expect(logout.status).toBe(200);

    const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('t3-04b'), {
      enableSharing: true,
    });
    const meB = await transport.request('GET', '/qr/me', { token: pB.accessToken });
    expect(meB.data.careIdNumber).toBe(pB.careIdNumber);
    expect(meB.data.careIdNumber).not.toBe(pA.careIdNumber);
    expect(meB.data.patientName).toBe(pB.spec.fullName);
    expect(meB.data.qrUrl).not.toBe(qA.data.qrUrl);
  });

  it('T3-05 (F01 x F06 x F09): Upload photo -> profilePhoto=false blocks /photo -> true streams PNG -> delete returns 404', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-05'), {
      enableSharing: true,
    });
    const pngBytes = buildTestPngBuffer(24, 24, [15, 160, 120]);
    const up = await transport.uploadPatientPhoto(pA.accessToken, pngBytes);
    expect(up.status).toBeLessThan(300);

    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    expect((await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`)).status).toBe(404);

    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: { profilePhoto: true } },
    });
    const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(pub.data.patient.photoUrl).toBe(`/api/v1/qr/public/${token}/photo`);

    const streamed = await transport.fetchPublic(pub.data.patient.photoUrl);
    expect(streamed.status).toBe(200);
    expect(streamed.rawBuffer).toEqual(pngBytes);

    await transport.request('DELETE', '/patients/me/photo', { token: pA.accessToken });
    const pubAfterDel = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(pubAfterDel.data.patient.photoUrl).toBeNull();
    expect((await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`)).status).toBe(404);
  });

  it('T3-06 (F04 x F08 x F11): Expiry by 1s -> scan logs DENIED_EXPIRED -> ensure renews -> new scan ACTIVE', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-06'), {
      enableSharing: true,
    });
    const first = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const t1 = extractTokenFromUrl(first.data.qrUrl);

    await transport.advanceContractClockMs(24 * 3600 * 1000 + 1000);
    const expiredScan = await transport.fetchPublic(`/api/v1/qr/public/${t1}`);
    expect(expiredScan.data.state).toBe('EXPIRED');

    const renewed = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const t2 = extractTokenFromUrl(renewed.data.qrUrl);
    const activeScan = await transport.fetchPublic(`/api/v1/qr/public/${t2}`);
    expect(activeScan.data.state).toBe('ACTIVE');

    const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
    expect(hist.data.items.map((i: any) => i.accessOutcome)).toEqual(
      expect.arrayContaining(['DENIED_EXPIRED', 'ALLOWED']),
    );
  });

  it('T3-07 (F04 x F13 x F14): Repeated GET/ensure + PNG + Vector PDF + Raster PDF all decode identical qrUrl', async () => {
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-07'), {
      enableSharing: true,
    });
    const e1 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const e2 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
    expect(e2.data.qrUrl).toBe(e1.data.qrUrl);
    expect(me.data.qrUrl).toBe(e1.data.qrUrl);

    const png = generateQr({ url: me.data.qrUrl, format: 'png' });
    const vecPdf = generateA4Pdf({
      qrUrl: me.data.qrUrl,
      patientName: pA.spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: me.data.issuedAt,
      expiresAt: me.data.expiresAt,
      mode: 'vector',
    });
    const rasPdf = generateA4Pdf({
      qrUrl: me.data.qrUrl,
      patientName: pA.spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: me.data.issuedAt,
      expiresAt: me.data.expiresAt,
      mode: 'raster',
    });

    const p1 = assertQrAndPdfParity({
      expectedUrl: me.data.qrUrl,
      imageBase64: png.dataBase64,
      pdfBase64: vecPdf.pdfBase64,
      patientProfile: { fullName: pA.spec.fullName, careIdNumber: pA.careIdNumber },
    });
    const p2 = assertQrAndPdfParity({
      expectedUrl: me.data.qrUrl,
      imageBase64: png.dataBase64,
      pdfBase64: rasPdf.pdfBase64,
      patientProfile: { fullName: pA.spec.fullName, careIdNumber: pA.careIdNumber },
    });
    expect(p1.pdfResult.decodedUrl).toBe(p2.pdfResult.decodedUrl);
  });

  it('T3-08 (F02 x F08 x F10 x F11): LOCAL scan returns LOCAL_BLOCKED JSON + HTML and logs BLOCKED_LOCAL_ENV', async () => {
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-08'), {
      enableSharing: true,
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    const jsonRes = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(jsonRes.data.state).toBe('LOCAL_BLOCKED');
    expect(jsonRes.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.LOCAL_BLOCKED);

    const htmlRes = await transport.fetchPublic(ensured.data.qrUrl);
    assertPublicHtmlState(htmlRes.rawText, 'LOCAL_BLOCKED', {
      forbiddenValues: [pA.spec.fullName, pA.careIdNumber, pA.spec.bloodGroup],
    });

    const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
    expect(hist.data.items.length).toBe(2);
    expect(hist.data.items[0].accessOutcome).toBe('BLOCKED_LOCAL_ENV');
    expect(hist.data.items[0].disclosedFields).toEqual([]);
  });

  it('T3-09 (F02 x F03 x F08): LOCAL-issued token rejected as INVALID in LIVE resolver even when sharing enabled', async () => {
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-09'), {
      enableSharing: true,
    });
    const localQr = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const localToken = extractTokenFromUrl(localQr.data.qrUrl);

    await transport.setContractDeploymentMode('LIVE');
    const pub = await transport.fetchPublic(`/api/v1/qr/public/${localToken}`);
    expect(pub.data.state).toBe('INVALID');
  });

  it('T3-10 (F07 x F08 x F10): Partial profile with all 9 fields enabled shows "Not provided" in JSON & HTML', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-10'), {
      withFullProfile: false,
      enableSharing: true,
    });
    await transport.request('PATCH', '/patients/me/basic', {
      token: pA.accessToken,
      body: { firstName: pA.spec.firstName, lastName: pA.spec.lastName },
    });
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: ALL_ENABLED_SHARED_FIELDS },
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    const jsonRes = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(jsonRes.data.patient.bloodGroup).toBe('Not provided');
    expect(jsonRes.data.patient.residentialAddress).toBe('Not provided');

    const htmlRes = await transport.fetchPublic(ensured.data.qrUrl);
    assertPublicHtmlState(htmlRes.rawText, 'ACTIVE', {
      expectedVisibleValues: [pA.spec.fullName, pA.careIdNumber],
      expectNotProvidedCount: 4,
    });
  });

  it('T3-11 (F05 x F09 x F11): Revoking active QR immediately blocks /photo and records DENIED_REVOKED', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-11'), {
      enableSharing: true,
      withPhoto: true,
    });
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: { profilePhoto: true } },
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    await transport.request('POST', '/qr/me/revoke', { token: pA.accessToken, body: {} });
    expect((await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`)).status).toBe(404);

    const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
    expect(pub.data.state).toBe('REVOKED');
    const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
    expect(hist.data.items[0].accessOutcome).toBe('DENIED_REVOKED');
  });

  it('T3-12 (F07 x F12): Query-parameter bypass (?fields=dateOfBirth,mobileNumber) returns 400 and logs 0 disclosures', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-12'), {
      enableSharing: true,
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const token = extractTokenFromUrl(ensured.data.qrUrl);

    const bypass = await transport.fetchPublic(`/api/v1/qr/public/${token}?fields=dateOfBirth,mobileNumber`);
    expect(bypass.status).toBe(400);
    expect(bypass.rawText).not.toContain(pA.spec.dateOfBirth);
    expect(bypass.rawText).not.toContain(pA.spec.phone);

    const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
    expect(hist.data.items).toEqual([]);
  });

  it('T3-13 (F01 x F12 x F11): Patient B gets 403 on Patient A history while Admin gets 200 without raw tokens', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-13'), {
      enableSharing: true,
    });
    const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('t3-13'));
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const rawToken = extractTokenFromUrl(ensured.data.qrUrl);
    await transport.fetchPublic(`/api/v1/qr/public/${rawToken}`);

    expect(
      (await transport.request('GET', `/qr/access-history/${pA.profileId}`, { token: pB.accessToken })).status,
    ).toBe(403);

    const adminToken = await transport.getAdminAccessToken();
    const adminHist = await transport.request('GET', `/qr/access-history/${pA.profileId}`, {
      token: adminToken,
    });
    expect(adminHist.status).toBe(200);
    expect(adminHist.data.items.length).toBe(1);
    expect(adminHist.rawText).not.toContain(rawToken);
  });

  it('T3-14 (F04 x F05 x F13): PNG decode before & after replace validates old token REVOKED and new token ACTIVE', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-14'), {
      enableSharing: true,
    });
    const q1 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const png1 = generateQr({ url: q1.data.qrUrl, format: 'png' });
    const d1 = decodeImage(png1.dataBase64, 'png');
    expect(d1.decodedUrl).toBe(q1.data.qrUrl);

    const q2 = await transport.request('POST', '/qr/me/replace', { token: pA.accessToken, body: {} });
    const png2 = generateQr({ url: q2.data.qrUrl, format: 'png' });
    const d2 = decodeImage(png2.dataBase64, 'png');
    expect(d2.decodedUrl).toBe(q2.data.qrUrl);
    expect(d2.decodedUrl).not.toBe(d1.decodedUrl);

    const scan1 = await transport.fetchPublic(`/api/v1/qr/public/${extractTokenFromUrl(d1.decodedUrl!)}`);
    const scan2 = await transport.fetchPublic(`/api/v1/qr/public/${extractTokenFromUrl(d2.decodedUrl!)}`);
    expect(scan1.data.state).toBe('REVOKED');
    expect(scan2.data.state).toBe('ACTIVE');
  });

  it('T3-15 (F06 x F14): Enabling all 9 sharing fields does NOT leak sensitive PII into generated A4 PDF', async () => {
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-15'), {
      enableSharing: true,
    });
    await transport.request('PATCH', '/qr/preferences', {
      token: pA.accessToken,
      body: { fields: ALL_ENABLED_SHARED_FIELDS },
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
    const pdf = generateA4Pdf({
      qrUrl: ensured.data.qrUrl,
      patientName: pA.spec.fullName,
      careIdNumber: pA.careIdNumber,
      issuedAt: ensured.data.issuedAt,
      expiresAt: ensured.data.expiresAt,
      mode: 'vector',
    });

    const insp = inspectPdf(pdf.pdfBase64, {
      patientProfile: {
        fullName: pA.spec.fullName,
        careIdNumber: pA.careIdNumber,
        dateOfBirth: pA.spec.dateOfBirth,
        bloodGroup: pA.spec.bloodGroup,
        gender: pA.spec.gender,
        mobileNumber: pA.spec.phone,
        emailAddress: pA.spec.email,
        residentialAddress: pA.spec.formattedAddress,
      },
    });
    expect(insp.ok).toBe(true);
    expect(insp.sensitiveTextLeaks).toEqual([]);
  });

  it('T3-16 (F01 x F04 x F10): Updating patient name reflects in GET /qr/me & LIVE /q/:token without rotating QR', async () => {
    await transport.setContractDeploymentMode('LIVE');
    const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t3-16'), {
      enableSharing: true,
    });
    const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });

    await transport.request('PATCH', '/patients/me/basic', {
      token: pA.accessToken,
      body: { firstName: 'UpdatedFirst', lastName: 'UpdatedLast' },
    });

    const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
    expect(me.data.qrUrl).toBe(ensured.data.qrUrl);
    expect(me.data.patientName).toBe('UpdatedFirst UpdatedLast');

    const html = await transport.fetchPublic(ensured.data.qrUrl);
    assertPublicHtmlState(html.rawText, 'ACTIVE', {
      expectedVisibleValues: ['UpdatedFirst UpdatedLast', pA.careIdNumber],
    });
  });
});
