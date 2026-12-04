import {
  assertSafeOutboundUrl,
  assertSafeSyntheticPhone,
  validateQrDeploymentConfigContract,
  validateQrPublicBaseUrlContract,
} from './support/env-guard';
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
  inspectPdf,
} from './verifiers/qr-pdf-verifier';

describe('Tier 1 — Requirement-Driven Feature Coverage (F01–F14, 70 Tests)', () => {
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
    const idx = qrUrl.lastIndexOf('/q/');
    if (idx === -1) throw new Error(`Invalid QR URL format: ${qrUrl}`);
    return qrUrl.slice(idx + 3);
  }

  // =========================================================================
  // F01 — Synthetic Patient Auth & Onboarding Provisioning
  // =========================================================================
  describe('F01: Synthetic Patient Auth & Onboarding Provisioning', () => {
    it('T1-F01-01: Request & verify OTP for synthetic Patient A (+16505559xxx)', async () => {
      const spec = buildSyntheticPatientA('f01-01');
      assertSafeSyntheticPhone(spec.phone);

      const otpReq = await transport.request<{ challengeId: string }>('POST', '/auth/otp/request', {
        body: { phone: spec.phone },
      });
      expect(otpReq.status).toBeLessThan(300);
      expect(otpReq.data.challengeId).toBeTruthy();

      const inbox = await transport.request<{ otpCode: string; to: string }>(
        'GET',
        `/test-support/sms-inbox/latest?phone=${encodeURIComponent(spec.phone)}`,
      );
      expect(inbox.status).toBe(200);
      expect(inbox.data.otpCode).toMatch(/^\d{6}$/);

      const verify = await transport.request<{ accessToken: string; user: { id: string; phone: string } }>(
        'POST',
        '/auth/otp/verify',
        {
          body: {
            challengeId: otpReq.data.challengeId,
            otpCode: inbox.data.otpCode,
            phone: spec.phone,
          },
        },
      );
      expect(verify.status).toBeLessThan(300);
      expect(verify.data.accessToken).toBeTruthy();
      expect(verify.data.user.phone).toBe(spec.phone);
    });

    it('T1-F01-02: Register Patient A returns unique PT-* CareID number', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f01-02'), {
        withFullProfile: false,
      });
      expect(pA.careIdNumber).toMatch(/^PT-/);
      expect(pA.profileId).toBeTruthy();
    });

    it('T1-F01-03: Update basic info (firstName, lastName, dob, gender, bloodGroup)', async () => {
      const spec = buildSyntheticPatientA('f01-03');
      const pA = await transport.authenticateSyntheticPatient(spec, { withFullProfile: false });

      const patch = await transport.request('PATCH', '/patients/me/basic', {
        token: pA.accessToken,
        body: {
          firstName: spec.firstName,
          lastName: spec.lastName,
          dateOfBirth: spec.dateOfBirth,
          gender: spec.gender,
          bloodGroup: spec.bloodGroup,
        },
      });
      expect(patch.status).toBe(200);

      const full = await transport.request('GET', '/patients/me/full', { token: pA.accessToken });
      expect(full.status).toBe(200);
      expect(full.data.firstName).toBe(spec.firstName);
      expect(full.data.lastName).toBe(spec.lastName);
      expect(full.data.bloodGroup).toBe(spec.bloodGroup);
      expect(full.data.gender).toBe(spec.gender);
    });

    it('T1-F01-04: Update contact (email) & address (currentAddress)', async () => {
      const spec = buildSyntheticPatientA('f01-04');
      const pA = await transport.authenticateSyntheticPatient(spec, { withFullProfile: false });

      const cRes = await transport.request('PATCH', '/patients/me/contact', {
        token: pA.accessToken,
        body: { email: spec.email },
      });
      expect(cRes.status).toBe(200);

      const aRes = await transport.request('PATCH', '/patients/me/address', {
        token: pA.accessToken,
        body: { currentAddress: spec.currentAddress },
      });
      expect(aRes.status).toBe(200);

      const full = await transport.request('GET', '/patients/me/full', { token: pA.accessToken });
      expect(full.data.email).toBe(spec.email);
      expect(full.data.address).toContain(spec.currentAddress.line1);
    });

    it('T1-F01-05: Upload valid PNG photo via multipart & verify photoUrl in /patients/me/full', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f01-05'));
      const upload = await transport.uploadPatientPhoto(pA.accessToken, buildTestPngBuffer());
      expect(upload.status).toBeLessThan(300);
      expect(upload.data.photoUrl).toBeTruthy();

      const full = await transport.request('GET', '/patients/me/full', { token: pA.accessToken });
      expect(full.status).toBe(200);
      expect(full.data.photoUrl).toBeTruthy();
    });
  });

  // =========================================================================
  // F02 — QR Environment Config & Host Safety
  // =========================================================================
  describe('F02: QR Environment Config & Host Safety', () => {
    it('T1-F02-01: LOCAL mode sets environment=LOCAL and LAN http://192.168.10.110:3001/q/<token>', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f02-01'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      expect(ensured.status).toBeLessThan(300);
      expect(ensured.data.environment).toBe('LOCAL');
      expect(ensured.data.qrUrl).toMatch(/^http:\/\/192\.168\.10\.110:3001\/q\/[A-Za-z0-9_-]+$/);
    });

    it('T1-F02-02: LIVE mode sets environment=LIVE and https://qr.vnvision.in/q/<token> without outbound traffic', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f02-02'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      expect(ensured.status).toBeLessThan(300);
      expect(ensured.data.environment).toBe('LIVE');
      expect(ensured.data.qrUrl).toMatch(/^https:\/\/qr\.vnvision\.in\/q\/[A-Za-z0-9_-]+$/);
      expect(() => assertSafeOutboundUrl(ensured.data.qrUrl)).toThrow(/SAFETY ABORT/);
    });

    it('T1-F02-03: Default 24h TTL produces expiresAt - issuedAt == 24h', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f02-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const issuedMs = Date.parse(ensured.data.issuedAt);
      const expiresMs = Date.parse(ensured.data.expiresAt);
      expect(expiresMs - issuedMs).toBe(24 * 3600 * 1000);
    });

    it('T1-F02-04: Env validation contract accepts LAN http://192.168.10.110:3001 in LOCAL mode', () => {
      expect(validateQrPublicBaseUrlContract('http://192.168.10.110:3001/', 'LOCAL')).toBe(
        'http://192.168.10.110:3001',
      );
    });

    it('T1-F02-05: Env validation contract accepts https://qr.vnvision.in in LIVE with 64-hex key & >=32-char pepper', () => {
      const cfg = validateQrDeploymentConfigContract({
        mode: 'LIVE',
        publicBaseUrl: 'https://qr.vnvision.in',
        pepper: 'a'.repeat(40),
        encKey: '0123456789abcdef'.repeat(4),
        defaultTtlHours: 24,
      });
      expect(cfg.mode).toBe('LIVE');
      expect(cfg.publicBaseUrl).toBe('https://qr.vnvision.in');
      expect(cfg.defaultTtlHours).toBe(24);
    });
  });

  // =========================================================================
  // F03 — Opaque Token Entropy, Hashing & No-Log Hygiene
  // =========================================================================
  describe('F03: Opaque Token Entropy, Hashing & No-Log Hygiene', () => {
    it('T1-F03-01: Issued token has >=256-bit base64url entropy (len >= 43) and zero PII/CareID', async () => {
      const spec = buildSyntheticPatientA('f03-01');
      const pA = await transport.authenticateSyntheticPatient(spec, { enableSharing: true });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const rawToken = extractTokenFromUrl(ensured.data.qrUrl);
      expect(rawToken.length).toBeGreaterThanOrEqual(43);
      expect(rawToken).toMatch(/^[A-Za-z0-9_-]+$/);
      expect(rawToken).not.toContain(pA.careIdNumber);
      expect(rawToken).not.toContain(spec.firstName);
      expect(rawToken).not.toContain(spec.phone.slice(-4));
    });

    it('T1-F03-02: tokenHash is SHA-256 hex (64 chars) and never equals raw token', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f03-02'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const rawToken = extractTokenFromUrl(ensured.data.qrUrl);
      const storage = await transport.inspectContractStorage();
      const record = storage.qrCodes.find((q) => q.id === ensured.data.id);
      expect(record).toBeDefined();
      expect(record!.tokenHash).toMatch(/^[0-9a-f]{64}$/);
      expect(record!.tokenHash).not.toBe(rawToken);
      expect(record!.encryptedToken).not.toContain(rawToken);
    });

    it('T1-F03-03: Owner GET /qr/me decrypts encryptedToken consistently across calls', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f03-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const me1 = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      const me2 = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(me1.data.qrUrl).toBe(ensured.data.qrUrl);
      expect(me2.data.qrUrl).toBe(ensured.data.qrUrl);
    });

    it('T1-F03-04: tokenPreview masks token safely without exposing full token', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f03-04'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const rawToken = extractTokenFromUrl(ensured.data.qrUrl);
      expect(ensured.data.tokenPreview).toBeTruthy();
      expect(ensured.data.tokenPreview).not.toBe(rawToken);
      expect(ensured.data.tokenPreview.length).toBeLessThan(rawToken.length);
      expect(ensured.data.tokenPreview).toContain(rawToken.slice(-4));
    });

    it('T1-F03-05: Access history & server logs contain zero raw tokens', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f03-05'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const rawToken = extractTokenFromUrl(ensured.data.qrUrl);
      await transport.fetchPublic(`/api/v1/qr/public/${rawToken}`);

      const history = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      expect(history.rawText).not.toContain(rawToken);

      const storage = await transport.inspectContractStorage();
      for (const line of storage.logs) {
        expect(line).not.toContain(rawToken);
      }
    });
  });

  // =========================================================================
  // F04 — Active QR Retrieval & Safe Ensure
  // =========================================================================
  describe('F04: Active QR Retrieval & Safe Ensure', () => {
    it('T1-F04-01: Initial GET /qr/me before opt-in returns status=DISABLED, qrSharingEnabled=false, qrUrl=null', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f04-01'));
      const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(me.status).toBe(200);
      expect(me.data.status).toBe('DISABLED');
      expect(me.data.qrSharingEnabled).toBe(false);
      expect(me.data.qrUrl).toBeNull();
    });

    it('T1-F04-02: After opt-in with no token yet, GET /qr/me returns status=NONE and qrUrl=null', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f04-02'), {
        enableSharing: true,
      });
      const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(me.status).toBe(200);
      expect(me.data.status).toBe('NONE');
      expect(me.data.qrSharingEnabled).toBe(true);
      expect(me.data.qrUrl).toBeNull();
    });

    it('T1-F04-03: First POST /qr/me/ensure issues ACTIVE 24h QR (regenerated=true)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f04-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      expect(ensured.status).toBeLessThan(300);
      expect(ensured.data.status).toBe('ACTIVE');
      expect(ensured.data.regenerated).toBe(true);
      expect(ensured.data.qrUrl).toBeTruthy();
    });

    it('T1-F04-04: Repeated GET /qr/me & POST /qr/me/ensure return identical id and qrUrl (regenerated=false)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f04-04'), {
        enableSharing: true,
      });
      const first = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const second = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });

      expect(second.data.id).toBe(first.data.id);
      expect(second.data.qrUrl).toBe(first.data.qrUrl);
      expect(second.data.regenerated).toBe(false);
      expect(me.data.id).toBe(first.data.id);
      expect(me.data.qrUrl).toBe(first.data.qrUrl);
    });

    it('T1-F04-05: POST /qr/me/ensure after token expiry auto-generates fresh active QR (regenerated=true)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f04-05'), {
        enableSharing: true,
      });
      const first = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      await transport.advanceContractClockMs(24 * 3600 * 1000 + 5000);

      const renewed = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      expect(renewed.status).toBeLessThan(300);
      expect(renewed.data.status).toBe('ACTIVE');
      expect(renewed.data.regenerated).toBe(true);
      expect(renewed.data.id).not.toBe(first.data.id);
      expect(renewed.data.qrUrl).not.toBe(first.data.qrUrl);
    });
  });

  // =========================================================================
  // F05 — Explicit Replacement & Revocation
  // =========================================================================
  describe('F05: Explicit Replacement & Revocation', () => {
    it('T1-F05-01: POST /qr/me/replace issues new id and new qrUrl (replaced=true)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f05-01'), {
        enableSharing: true,
      });
      const initial = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const replaced = await transport.request('POST', '/qr/me/replace', {
        token: pA.accessToken,
        body: {},
      });
      expect(replaced.status).toBeLessThan(300);
      expect(replaced.data.replaced).toBe(true);
      expect(replaced.data.id).not.toBe(initial.data.id);
      expect(replaced.data.qrUrl).not.toBe(initial.data.qrUrl);
    });

    it('T1-F05-02: Replaced prior token has status=REVOKED and fails LIVE scan', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f05-02'), {
        enableSharing: true,
      });
      const initial = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const oldToken = extractTokenFromUrl(initial.data.qrUrl);

      await transport.request('POST', '/qr/me/replace', { token: pA.accessToken, body: {} });

      const oldRecord = await transport.request('GET', `/qr/${initial.data.id}`, {
        token: pA.accessToken,
      });
      expect(oldRecord.data.status).toBe('REVOKED');

      const pubRes = await transport.fetchPublic(`/api/v1/qr/public/${oldToken}`);
      expect(pubRes.data.state).toBe('REVOKED');
    });

    it('T1-F05-03: CareID number (patientNumber) remains unchanged after replace', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f05-03'), {
        enableSharing: true,
      });
      await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.request('POST', '/qr/me/replace', { token: pA.accessToken, body: {} });
      const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(me.data.careIdNumber).toBe(pA.careIdNumber);
    });

    it('T1-F05-04: POST /qr/me/revoke transitions active QR to REVOKED with revokedAt', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f05-04'), {
        enableSharing: true,
      });
      await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const revoked = await transport.request('POST', '/qr/me/revoke', {
        token: pA.accessToken,
        body: {},
      });
      expect(revoked.status).toBe(200);
      expect(revoked.data.status).toBe('REVOKED');
      expect(revoked.data.revokedAt).toBeTruthy();
    });

    it('T1-F05-05: GET /qr/me after revoke reflects REVOKED and POST /qr/me/ensure can issue a fresh QR', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f05-05'), {
        enableSharing: true,
      });
      const first = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      await transport.request('POST', '/qr/me/revoke', { token: pA.accessToken, body: {} });

      const meAfterRevoke = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(meAfterRevoke.data.status).toBe('REVOKED');
      expect(meAfterRevoke.data.qrUrl).toBeNull();

      const fresh = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      expect(fresh.data.status).toBe('ACTIVE');
      expect(fresh.data.regenerated).toBe(true);
      expect(fresh.data.id).not.toBe(first.data.id);
    });
  });

  // =========================================================================
  // F06 — QR Sharing Preferences & Default Opt-In
  // =========================================================================
  describe('F06: QR Sharing Preferences & Default Opt-In', () => {
    it('T1-F06-01: Fresh patient GET /qr/preferences returns qrSharingEnabled=false, fullName & careIdNumber true, 7 others false', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f06-01'));
      const prefs = await transport.request('GET', '/qr/preferences', { token: pA.accessToken });
      expect(prefs.status).toBe(200);
      expect(prefs.data.qrSharingEnabled).toBe(false);
      expect(prefs.data.fields).toEqual(DEFAULT_SHARED_FIELDS);
    });

    it('T1-F06-02: PATCH /qr/preferences enables qrSharingEnabled=true and updates updatedAt', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f06-02'));
      const updated = await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: true },
      });
      expect(updated.status).toBe(200);
      expect(updated.data.qrSharingEnabled).toBe(true);
      expect(updated.data.updatedAt).toBeTruthy();
    });

    it('T1-F06-03: Toggle each optional field ON and verify persistence', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f06-03'));
      const updated = await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: {
          qrSharingEnabled: true,
          fields: ALL_ENABLED_SHARED_FIELDS,
        },
      });
      expect(updated.status).toBe(200);
      expect(updated.data.fields).toEqual(ALL_ENABLED_SHARED_FIELDS);

      const reloaded = await transport.request('GET', '/qr/preferences', { token: pA.accessToken });
      expect(reloaded.data.fields).toEqual(ALL_ENABLED_SHARED_FIELDS);
    });

    it('T1-F06-04: Disable fullName & careIdNumber explicitly and verify persisted', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f06-04'));
      const updated = await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: {
          qrSharingEnabled: true,
          fields: { fullName: false, careIdNumber: false, bloodGroup: true },
        },
      });
      expect(updated.data.fields.fullName).toBe(false);
      expect(updated.data.fields.careIdNumber).toBe(false);
      expect(updated.data.fields.bloodGroup).toBe(true);
    });

    it('T1-F06-05: Disabling qrSharingEnabled preserves field selections for later re-enable', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f06-05'));
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: true, fields: { bloodGroup: true, gender: true } },
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: false },
      });
      const prefs = await transport.request('GET', '/qr/preferences', { token: pA.accessToken });
      expect(prefs.data.qrSharingEnabled).toBe(false);
      expect(prefs.data.fields.bloodGroup).toBe(true);
      expect(prefs.data.fields.gender).toBe(true);
    });
  });

  // =========================================================================
  // F07 — Server-Side Field Filtering & Bypass Prevention
  // =========================================================================
  describe('F07: Server-Side Field Filtering & Bypass Prevention', () => {
    it('T1-F07-01: Default enabled fields return only fullName & careIdNumber in LIVE resolver', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f07-01'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.status).toBe(200);
      expect(pub.data.state).toBe('ACTIVE');
      expect(Object.keys(pub.data.patient).sort()).toEqual(['careIdNumber', 'fullName']);
      expect(pub.data.patient.fullName).toBe(pA.spec.fullName);
      expect(pub.data.patient.careIdNumber).toBe(pA.careIdNumber);
    });

    it('T1-F07-02: Toggling bloodGroup & gender ON exposes only those plus defaults', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f07-02'), {
        enableSharing: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { bloodGroup: true, gender: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(Object.keys(pub.data.patient).sort()).toEqual([
        'bloodGroup',
        'careIdNumber',
        'fullName',
        'gender',
      ]);
      expect(pub.data.patient.bloodGroup).toBe(pA.spec.bloodGroup);
      expect(pub.data.patient.gender).toBe(pA.spec.gender);
    });

    it('T1-F07-03: Enabling all 9 fields discloses all 9 persisted values accurately', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f07-03'), {
        enableSharing: true,
        withPhoto: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: ALL_ENABLED_SHARED_FIELDS },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.patient.fullName).toBe(pA.spec.fullName);
      expect(pub.data.patient.careIdNumber).toBe(pA.careIdNumber);
      expect(pub.data.patient.dateOfBirth).toBe(pA.spec.dateOfBirth);
      expect(pub.data.patient.bloodGroup).toBe(pA.spec.bloodGroup);
      expect(pub.data.patient.gender).toBe(pA.spec.gender);
      expect(pub.data.patient.mobileNumber).toBe(pA.spec.phone);
      expect(pub.data.patient.emailAddress).toBe(pA.spec.email);
      expect(pub.data.patient.residentialAddress).toBe(pA.spec.formattedAddress);
      expect(pub.data.patient.photoUrl).toBe(`/api/v1/qr/public/${token}/photo`);
    });

    it('T1-F07-04: Unselected fields (DOB, phone, email, address) are omitted from patient object', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f07-04'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.patient.dateOfBirth).toBeUndefined();
      expect(pub.data.patient.mobileNumber).toBeUndefined();
      expect(pub.data.patient.emailAddress).toBeUndefined();
      expect(pub.data.patient.residentialAddress).toBeUndefined();
    });

    it('T1-F07-05: Medical documents, prescriptions, clinical notes, and insurance records never appear in public JSON', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f07-05'), {
        enableSharing: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: ALL_ENABLED_SHARED_FIELDS },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);
      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      for (const forbidden of ['medicalDocuments', 'prescriptions', 'clinicalNotes', 'insuranceRecords', 'diagnoses']) {
        expect(pub.data.patient[forbidden]).toBeUndefined();
      }
    });
  });

  // =========================================================================
  // F08 — Public Resolution JSON API
  // =========================================================================
  describe('F08: Public Resolution JSON API', () => {
    it('T1-F08-01: LOCAL mode public JSON returns LOCAL_BLOCKED exact message with zero patient object', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f08-01'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.status).toBe(200);
      expect(pub.data.state).toBe('LOCAL_BLOCKED');
      expect(pub.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.LOCAL_BLOCKED);
      expect(pub.data.patient).toBeUndefined();
      expect(pub.headers.get('cache-control')).toBe('no-store, private');
    });

    it('T1-F08-02: LIVE mode active enabled QR returns ACTIVE state + patient + no-store header', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f08-02'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.status).toBe(200);
      expect(pub.data.state).toBe('ACTIVE');
      expect(pub.data.message).toBeNull();
      expect(pub.data.patient.fullName).toBe(pA.spec.fullName);
      expect(pub.headers.get('cache-control')).toBe('no-store, private');
    });

    it('T1-F08-03: LIVE mode expired QR returns EXPIRED exact message', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f08-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);
      await transport.advanceContractClockMs(24 * 3600 * 1000 + 1000);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.state).toBe('EXPIRED');
      expect(pub.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.EXPIRED);
      expect(pub.headers.get('cache-control')).toBe('no-store, private');
    });

    it('T1-F08-04: LIVE mode revoked QR returns REVOKED exact message', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f08-04'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);
      await transport.request('POST', '/qr/me/revoke', { token: pA.accessToken, body: {} });

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.state).toBe('REVOKED');
      expect(pub.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.REVOKED);
      expect(pub.headers.get('cache-control')).toBe('no-store, private');
    });

    it('T1-F08-05: LIVE mode disabled sharing returns DISABLED exact message', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f08-05'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: false },
      });

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.state).toBe('DISABLED');
      expect(pub.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.DISABLED);
      expect(pub.headers.get('cache-control')).toBe('no-store, private');
    });
  });

  // =========================================================================
  // F09 — Token-Gated Public Photo Proxy
  // =========================================================================
  describe('F09: Token-Gated Public Photo Proxy', () => {
    it('T1-F09-01: LIVE active QR with profilePhoto=true & uploaded photo returns photoUrl', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f09-01'), {
        enableSharing: true,
        withPhoto: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { profilePhoto: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.patient.photoUrl).toBe(`/api/v1/qr/public/${token}/photo`);
    });

    it('T1-F09-02: GET /qr/public/:token/photo streams 200 OK valid PNG bytes with no-store header', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f09-02'), {
        enableSharing: true,
        withPhoto: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { profilePhoto: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const photoRes = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`);
      expect(photoRes.status).toBe(200);
      expect(photoRes.headers.get('content-type')).toMatch(/^image\/(png|jpeg|webp)/);
      expect(photoRes.headers.get('cache-control')).toBe('no-store, private');
      expect(photoRes.rawBuffer.subarray(0, 4)).toEqual(Buffer.from([0x89, 0x50, 0x4e, 0x47]));
    });

    it('T1-F09-03: When profilePhoto=false, photoUrl is null/undefined and /photo returns 403/404', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f09-03'), {
        enableSharing: true,
        withPhoto: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.patient.photoUrl ?? null).toBeNull();

      const photoRes = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`);
      expect([403, 404]).toContain(photoRes.status);
    });

    it('T1-F09-04: When patient has no uploaded photo, photoUrl is null and /photo returns 404', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f09-04'), {
        enableSharing: true,
        withPhoto: false,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { profilePhoto: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.patient.photoUrl).toBeNull();

      const photoRes = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`);
      expect(photoRes.status).toBe(404);
    });

    it('T1-F09-05: In LOCAL mode, /photo is blocked (403/404) even if profilePhoto=true', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f09-05'), {
        enableSharing: true,
        withPhoto: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { profilePhoto: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const photoRes = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`);
      expect([403, 404]).toContain(photoRes.status);
    });
  });

  // =========================================================================
  // F10 — Mobile-Responsive Public Web Viewer (GET /q/:token)
  // =========================================================================
  describe('F10: Mobile-Responsive Public Web Viewer (GET /q/:token)', () => {
    it('T1-F10-01: GET /q/:token mounts outside /api/v1 and returns text/html with no-store header', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f10-01'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });

      const page = await transport.fetchPublic(ensured.data.qrUrl);
      expect(page.status).toBe(200);
      expect(page.headers.get('content-type')).toContain('text/html');
      expect(page.headers.get('cache-control')).toBe('no-store, private');
    });

    it('T1-F10-02: HTML includes mobile viewport meta and zero auth/login/OTP prompts', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f10-02'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const page = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(page.rawText, 'ACTIVE', {
        expectedVisibleValues: [pA.spec.fullName, pA.careIdNumber],
      });
    });

    it('T1-F10-03: LOCAL mode /q/:token renders blocked message with zero PII', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f10-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const page = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(page.rawText, 'LOCAL_BLOCKED', {
        forbiddenValues: [pA.spec.fullName, pA.careIdNumber, pA.spec.bloodGroup, pA.spec.email],
      });
    });

    it('T1-F10-04: LIVE mode /q/:token renders enabled patient fields in HTML without disabled fields', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f10-04'), {
        enableSharing: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { bloodGroup: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const page = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(page.rawText, 'ACTIVE', {
        expectedVisibleValues: [pA.spec.fullName, pA.careIdNumber, pA.spec.bloodGroup],
        forbiddenValues: [pA.spec.dateOfBirth, pA.spec.email, pA.spec.phone],
      });
    });

    it('T1-F10-05: LIVE mode renders exact state messages for EXPIRED, REVOKED, DISABLED, INVALID', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f10-05'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });

      // INVALID
      const inv = await transport.fetchPublic('/q/nonexistent-invalid-token-1234567890');
      assertPublicHtmlState(inv.rawText, 'INVALID');

      // DISABLED
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: false },
      });
      const dis = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(dis.rawText, 'DISABLED', { forbiddenValues: [pA.spec.fullName] });

      // EXPIRED
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: true },
      });
      await transport.advanceContractClockMs(24 * 3600 * 1000 + 2000);
      const exp = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(exp.rawText, 'EXPIRED', { forbiddenValues: [pA.spec.fullName] });

      // REVOKED
      await transport.resetContractClock();
      await transport.request('POST', '/qr/me/revoke', { token: pA.accessToken, body: {} });
      const rev = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(rev.rawText, 'REVOKED', { forbiddenValues: [pA.spec.fullName] });
    });
  });

  // =========================================================================
  // F11 — Access History & Audit Logging
  // =========================================================================
  describe('F11: Access History & Audit Logging', () => {
    it('T1-F11-01: Anonymous scan in LIVE creates scan log returned by GET /qr/access-history', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f11-01'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      expect(hist.status).toBe(200);
      expect(hist.data.total).toBeGreaterThanOrEqual(1);
      expect(hist.data.items.length).toBeGreaterThanOrEqual(1);
    });

    it('T1-F11-02: Audit record includes scannedAt, qrStatus, accessOutcome, disclosedFields, tokenPreview', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f11-02'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      const item = hist.data.items[0];
      expect(item.scannedAt).toBeTruthy();
      expect(item.qrStatus).toBe('ACTIVE');
      expect(item.accessOutcome).toBe('ALLOWED');
      expect(item.disclosedFields).toEqual(expect.arrayContaining(['fullName', 'careIdNumber']));
      expect(item.tokenPreview).toBe(ensured.data.tokenPreview);
    });

    it('T1-F11-03: Unauthenticated scan sets viewerIdentity="Anonymous viewer"', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f11-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      await transport.fetchPublic(ensured.data.qrUrl);
      const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      expect(hist.data.items[0].viewerIdentity).toBe('Anonymous viewer');
    });

    it('T1-F11-04: LOCAL scan logs accessOutcome=BLOCKED_LOCAL_ENV with empty disclosedFields', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f11-04'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      await transport.fetchPublic(ensured.data.qrUrl);
      const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      expect(hist.data.items[0].accessOutcome).toBe('BLOCKED_LOCAL_ENV');
      expect(hist.data.items[0].disclosedFields).toEqual([]);
    });

    it('T1-F11-05: Admin GET /qr/access-history/:patientProfileId returns 200 while Patient B gets 403', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f11-05'), {
        enableSharing: true,
      });
      const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('f11-05'));
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      await transport.fetchPublic(ensured.data.qrUrl);

      const adminToken = await transport.getAdminAccessToken();
      const adminRes = await transport.request('GET', `/qr/access-history/${pA.profileId}`, {
        token: adminToken,
      });
      expect(adminRes.status).toBe(200);
      expect(adminRes.data.items.length).toBeGreaterThanOrEqual(1);

      const pBRes = await transport.request('GET', `/qr/access-history/${pA.profileId}`, {
        token: pB.accessToken,
      });
      expect(pBRes.status).toBe(403);
    });
  });

  // =========================================================================
  // F12 — Cross-Patient Isolation, RBAC & Rate Limiting
  // =========================================================================
  describe('F12: Cross-Patient Isolation, RBAC & Rate Limiting', () => {
    it('T1-F12-01: Unauthenticated calls to /qr/me, /qr/preferences, /qr/access-history return 401', async () => {
      const r1 = await transport.request('GET', '/qr/me');
      const r2 = await transport.request('GET', '/qr/preferences');
      const r3 = await transport.request('GET', '/qr/access-history');
      expect(r1.status).toBe(401);
      expect(r2.status).toBe(401);
      expect(r3.status).toBe(401);
    });

    it('T1-F12-02: Patient B cannot revoke, read, or view scans of Patient A QR (403)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f12-02'), {
        enableSharing: true,
      });
      const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('f12-02'));
      const ensured = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });

      const rGet = await transport.request('GET', `/qr/${ensured.data.id}`, { token: pB.accessToken });
      const rScans = await transport.request('GET', `/qr/${ensured.data.id}/scans`, {
        token: pB.accessToken,
      });
      const rRevoke = await transport.request('POST', `/qr/${ensured.data.id}/revoke`, {
        token: pB.accessToken,
        body: {},
      });
      expect(rGet.status).toBe(403);
      expect(rScans.status).toBe(403);
      expect(rRevoke.status).toBe(403);
    });

    it('T1-F12-03: GET /qr/search & /qr/statistics reject PATIENT (403) and allow ADMIN (200)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('f12-03'));
      const adminToken = await transport.getAdminAccessToken();

      expect((await transport.request('GET', '/qr/search', { token: pA.accessToken })).status).toBe(403);
      expect((await transport.request('GET', '/qr/statistics', { token: pA.accessToken })).status).toBe(403);
      expect((await transport.request('GET', '/qr/search', { token: adminToken })).status).toBe(200);
      expect((await transport.request('GET', '/qr/statistics', { token: adminToken })).status).toBe(200);
    });

    it('T1-F12-04: Public GET /api/v1/qr/public/:token enforces sliding-window rate limit (429)', async () => {
      let saw429 = false;
      for (let i = 0; i < 30; i++) {
        const res = await transport.fetchPublic(`/api/v1/qr/public/rate-limit-probe-${i}`);
        if (res.status === 429) {
          saw429 = true;
          break;
        }
      }
      expect(saw429).toBe(true);
    });

    it('T1-F12-05: Public GET /q/:token enforces sliding-window rate limit (429)', async () => {
      let saw429 = false;
      for (let i = 0; i < 30; i++) {
        const res = await transport.fetchPublic(`/q/rate-limit-html-${i}`);
        if (res.status === 429) {
          saw429 = true;
          break;
        }
      }
      expect(saw429).toBe(true);
    });
  });

  // =========================================================================
  // F13 — Real QR Image Encoding & Decode Verification
  // =========================================================================
  describe('F13: Real QR Image Encoding & Decode Verification', () => {
    it('T1-F13-01: Encode LOCAL qrUrl into PNG and decode via cv2.QRCodeDetector with exact match', () => {
      const url = 'http://192.168.10.110:3001/q/t1-f13-01-opaque-token-1234567890abcdef';
      const qr = generateQr({ url, format: 'png', sizePx: 400, quietZoneModules: 4 });
      const dec = decodeImage(qr.dataBase64, 'png');
      expect(dec.ok).toBe(true);
      expect(dec.decodedUrl).toBe(url);
    });

    it('T1-F13-02: Encode LIVE qrUrl into PNG and decode with exact string match', () => {
      const url = 'https://qr.vnvision.in/q/t1-f13-02-live-opaque-token-1234567890abcdef';
      const qr = generateQr({ url, format: 'png', sizePx: 400, quietZoneModules: 4 });
      const dec = decodeImage(qr.dataBase64, 'png');
      expect(dec.ok).toBe(true);
      expect(dec.decodedUrl).toBe(url);
    });

    it('T1-F13-03: Encode SVG QR and rasterize/decode via qr_pdf_verifier.py with exact match', () => {
      const url = 'http://192.168.10.110:3001/q/t1-f13-03-svg-token-1234567890abcdef';
      const qr = generateQr({ url, format: 'svg', sizePx: 400, quietZoneModules: 4 });
      const dec = decodeImage(qr.dataBase64, 'svg');
      expect(dec.ok).toBe(true);
      expect(dec.decodedUrl).toBe(url);
    });

    it('T1-F13-04: Verify quiet zone (hasQuietZone=true) and high contrast ratio (>= 4.5)', () => {
      const url = 'http://192.168.10.110:3001/q/t1-f13-04-metrics-token-abcdef';
      const qr = generateQr({ url, format: 'png', sizePx: 400, quietZoneModules: 4 });
      const dec = decodeImage(qr.dataBase64, 'png');
      expect(dec.hasQuietZone).toBe(true);
      expect(dec.contrastRatio).toBeGreaterThanOrEqual(4.5);
    });

    it('T1-F13-05: Corrupted or empty image fails decode cleanly (ok: false)', () => {
      const dec = decodeImage(Buffer.from('not-a-valid-image-buffer').toString('base64'), 'png');
      expect(dec.ok).toBe(false);
      expect(dec.decodedUrl).toBeNull();
    });
  });

  // =========================================================================
  // F14 — 1-Page A4 PDF Export, Filename & App/PDF Payload Parity
  // =========================================================================
  describe('F14: 1-Page A4 PDF Export, Filename & App/PDF Payload Parity', () => {
    const sampleUrl = 'http://192.168.10.110:3001/q/t1-f14-pdf-parity-token-abcdef0123456789';
    const profile = {
      fullName: 'Asha SynthPatient',
      careIdNumber: 'PT-20261126-7777',
      dateOfBirth: '1991-04-18',
      bloodGroup: 'O+',
      gender: 'FEMALE',
      mobileNumber: '+16505559111',
      emailAddress: 'asha.f14@careid.invalid',
      residentialAddress: '101 Care Lane, Testville, TestState',
    };

    it('T1-F14-01: Generate 1-page A4 vector PDF and decode QR matching qrUrl', () => {
      const qr = generateQr({ url: sampleUrl, format: 'png', sizePx: 400 });
      const pdf = generateA4Pdf({
        qrUrl: sampleUrl,
        patientName: profile.fullName,
        careIdNumber: profile.careIdNumber,
        issuedAt: '2026-11-26T10:00:00Z',
        expiresAt: '2026-11-27T10:00:00Z',
        mode: 'vector',
      });
      const parity = assertQrAndPdfParity({
        expectedUrl: sampleUrl,
        imageBase64: qr.dataBase64,
        pdfBase64: pdf.pdfBase64,
        patientProfile: profile,
        issuedAt: '2026-11-26T10:00:00Z',
        expiresAt: '2026-11-27T10:00:00Z',
      });
      expect(parity.pdfResult.qrSource).toBe('vector');
      expect(parity.pdfResult.pageCount).toBe(1);
    });

    it('T1-F14-02: Generate 1-page A4 raster PDF and decode QR matching qrUrl', () => {
      const qr = generateQr({ url: sampleUrl, format: 'png', sizePx: 400 });
      const pdf = generateA4Pdf({
        qrUrl: sampleUrl,
        patientName: profile.fullName,
        careIdNumber: profile.careIdNumber,
        issuedAt: '2026-11-26T10:00:00Z',
        expiresAt: '2026-11-27T10:00:00Z',
        mode: 'raster',
      });
      const parity = assertQrAndPdfParity({
        expectedUrl: sampleUrl,
        imageBase64: qr.dataBase64,
        pdfBase64: pdf.pdfBase64,
        patientProfile: profile,
      });
      expect(parity.pdfResult.qrSource).toBe('raster');
    });

    it('T1-F14-03: Extracted PDF text contains CareID, Secure Health Identity, name, CareID number, timestamps, instructions & privacy notice', () => {
      const pdf = generateA4Pdf({
        qrUrl: sampleUrl,
        patientName: profile.fullName,
        careIdNumber: profile.careIdNumber,
        issuedAt: '2026-11-26T10:00:00Z',
        expiresAt: '2026-11-27T10:00:00Z',
        mode: 'vector',
      });
      const insp = inspectPdf(pdf.pdfBase64, {
        patientProfile: profile,
        requiredStrings: [
          'CareID',
          'Secure Health Identity',
          profile.fullName,
          profile.careIdNumber,
          '2026-11-26T10:00:00Z',
          '2026-11-27T10:00:00Z',
          'Scan Instructions:',
          'Anyone with this QR code or its link can view the information you enable until you disable sharing or the QR expires.',
        ],
      });
      expect(insp.ok).toBe(true);
      expect(insp.missingRequiredText).toEqual([]);
    });

    it('T1-F14-04: Extracted PDF text has zero sensitiveTextLeaks (DOB, blood group, phone, email, address)', () => {
      const pdf = generateA4Pdf({
        qrUrl: sampleUrl,
        patientName: profile.fullName,
        careIdNumber: profile.careIdNumber,
        issuedAt: '2026-11-26T10:00:00Z',
        expiresAt: '2026-11-27T10:00:00Z',
        mode: 'vector',
      });
      const insp = inspectPdf(pdf.pdfBase64, { patientProfile: profile });
      expect(insp.ok).toBe(true);
      expect(insp.sensitiveTextLeaks).toEqual([]);
    });

    it('T1-F14-05: Filename matches CareID_QR_<CareID>_<YYYYMMDD>.pdf', () => {
      const fname = buildExpectedPdfFilename(profile.careIdNumber, new Date('2026-11-26T10:00:00Z'));
      expect(fname).toBe('CareID_QR_PT-20261126-7777_20261126.pdf');
    });
  });
});
