import {
  assertSafeDatabaseUrl,
  assertSafeOutboundUrl,
  assertSafeSyntheticPhone,
  validateQrDeploymentConfigContract,
  validateQrPublicBaseUrlContract,
} from './support/env-guard';
import {
  ALL_DISABLED_SHARED_FIELDS,
  buildExpectedPdfFilename,
  buildSpoofedPngBuffer,
  buildSyntheticPatientA,
  buildSyntheticPatientB,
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

function buildMinimalPdf(pages: Array<{ width: number; height: number }>): string {
  const objects: string[] = [];
  objects.push('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
  const kidRefs = pages.map((_, idx) => `${3 + idx} 0 R`).join(' ');
  objects.push(`2 0 obj\n<< /Type /Pages /Kids [${kidRefs}] /Count ${pages.length} >>\nendobj\n`);
  pages.forEach((p, idx) => {
    objects.push(
      `${3 + idx} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${p.width} ${p.height}] >>\nendobj\n`,
    );
  });

  let pdf = '%PDF-1.4\n';
  const offsets: number[] = [0];
  for (const obj of objects) {
    offsets.push(Buffer.byteLength(pdf, 'latin1'));
    pdf += obj;
  }
  const xrefOffset = Buffer.byteLength(pdf, 'latin1');
  pdf += `xref\n0 ${objects.length + 1}\n`;
  pdf += '0000000000 65535 f \n';
  for (let i = 1; i < offsets.length; i++) {
    pdf += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
  }
  pdf += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`;
  return Buffer.from(pdf, 'latin1').toString('base64');
}

describe('Tier 2 — Boundary, Corner & Negative Security Cases (F01–F14, 70 Tests)', () => {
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

  // =========================================================================
  // F01 Boundaries
  // =========================================================================
  describe('F01 Boundaries: Auth & Profile Validation', () => {
    it('T2-F01-01: Duplicate POST /patients/register for same user returns 400', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f01-01'));
      const dup = await transport.request('POST', '/patients/register', {
        token: pA.accessToken,
        body: {},
      });
      expect(dup.status).toBe(400);
    });

    it('T2-F01-02: PATCH /patients/me/basic rejects invalid dateOfBirth (400)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f01-02'));
      const badDate = await transport.request('PATCH', '/patients/me/basic', {
        token: pA.accessToken,
        body: { dateOfBirth: '2025-02-30' },
      });
      expect(badDate.status).toBe(400);
    });

    it('T2-F01-03: POST /patients/me/photo rejects spoofed PNG header bytes (400)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f01-03'));
      const upload = await transport.uploadPatientPhoto(pA.accessToken, buildSpoofedPngBuffer());
      expect(upload.status).toBe(400);
    });

    it('T2-F01-04: POST /patients/me/photo rejects SSRF loopback photoUrl (400)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f01-04'));
      const ssrf = await transport.request('POST', '/patients/me/photo', {
        token: pA.accessToken,
        body: { photoUrl: 'http://127.0.0.1:8080/internal.png' },
      });
      expect(ssrf.status).toBe(400);
    });

    it('T2-F01-05: Guardrail aborts on seeded historical phone +16505550004 or port 5432', () => {
      expect(() => assertSafeSyntheticPhone('+16505550004')).toThrow(/SAFETY ABORT/);
      expect(() => assertSafeDatabaseUrl('postgresql://u:p@localhost:5432/careid')).toThrow(/SAFETY ABORT/);
    });
  });

  // =========================================================================
  // F02 Boundaries
  // =========================================================================
  describe('F02 Boundaries: Environment Config & Cross-Env Isolation', () => {
    it('T2-F02-01: Rejects localhost, 127.0.0.1, ::1, and 0.0.0.0 as QR_PUBLIC_BASE_URL', () => {
      for (const bad of [
        'http://localhost:3001',
        'http://127.0.0.1:3001',
        'http://[::1]:3001',
        'http://0.0.0.0:3001',
      ]) {
        expect(() => validateQrPublicBaseUrlContract(bad, 'LOCAL')).toThrow();
      }
    });

    it('T2-F02-02: LIVE mode rejects non-HTTPS http://qr.vnvision.in', () => {
      expect(() => validateQrPublicBaseUrlContract('http://qr.vnvision.in', 'LIVE')).toThrow(/https/);
    });

    it('T2-F02-03: Weak or short QR_TOKEN_PEPPER rejected', () => {
      expect(() =>
        validateQrDeploymentConfigContract({
          mode: 'LIVE',
          publicBaseUrl: 'https://qr.vnvision.in',
          pepper: 'changeme',
          encKey: 'a'.repeat(64),
        }),
      ).toThrow();
    });

    it('T2-F02-04: Non-64-hex QR_TOKEN_ENC_KEY rejected', () => {
      expect(() =>
        validateQrDeploymentConfigContract({
          mode: 'LIVE',
          publicBaseUrl: 'https://qr.vnvision.in',
          pepper: 'x'.repeat(40),
          encKey: 'not-64-hex',
        }),
      ).toThrow();
    });

    it('T2-F02-05: Cross-environment isolation — LOCAL token presented in LIVE mode returns INVALID', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f02-05'), {
        enableSharing: true,
      });
      const localQr = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      const localToken = extractTokenFromUrl(localQr.data.qrUrl);

      await transport.setContractDeploymentMode('LIVE');
      const pub = await transport.fetchPublic(`/api/v1/qr/public/${localToken}`);
      expect(pub.data.state).toBe('INVALID');
      expect(pub.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.INVALID);
      expect(() => assertSafeOutboundUrl('https://qr.vnvision.in/q/test')).toThrow(/SAFETY ABORT/);
    });
  });

  // =========================================================================
  // F03 Boundaries
  // =========================================================================
  describe('F03 Boundaries: Token Hygiene & Malformed Input Safety', () => {
    it('T2-F03-01: Consecutive replacements/patients yield unique tokens & unique tokenHashes', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f03-01a'), {
        enableSharing: true,
      });
      const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('t2-f03-01b'), {
        enableSharing: true,
      });
      const q1 = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const q2 = await transport.request('POST', '/qr/me/replace', { token: pA.accessToken, body: {} });
      const q3 = await transport.request('POST', '/qr/me/ensure', { token: pB.accessToken, body: {} });

      expect(new Set([q1.data.qrUrl, q2.data.qrUrl, q3.data.qrUrl]).size).toBe(3);
      const storage = await transport.inspectContractStorage();
      const hashes = storage.qrCodes
        .filter((q) => [q1.data.id, q2.data.id, q3.data.id].includes(q.id))
        .map((q) => q.tokenHash);
      expect(new Set(hashes).size).toBe(3);
    });

    it('T2-F03-02: Non-base64url token characters ($ / <script> / space) safely return INVALID without 500', async () => {
      await transport.setContractDeploymentMode('LIVE');
      for (const bad of ['abc$def', 'bad%20token', '%3Cscript%3Ealert(1)%3C%2Fscript%3E']) {
        const res = await transport.fetchPublic(`/api/v1/qr/public/${bad}`);
        expect(res.status).toBeLessThan(500);
        expect(res.data.state).toBe('INVALID');
      }
    });

    it('T2-F03-03: Oversized 4096-char token safely rejected without 500 or ReDoS', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const hugeToken = 'A'.repeat(4096);
      const res = await transport.fetchPublic(`/api/v1/qr/public/${hugeToken}`);
      expect(res.status).toBeLessThan(500);
      expect(res.data.state).toBe('INVALID');
    });

    it('T2-F03-04: Whitespace-only token (%20) handled safely without stack trace leak', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const res = await transport.fetchPublic('/api/v1/qr/public/%20');
      expect(res.status).toBeLessThan(500);
      expect(res.data.state).toBe('INVALID');
      expect(res.rawText).not.toMatch(/at\s+\w+\s+\(/);
    });

    it('T2-F03-05: Stored QR records never persist plaintext raw token column', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f03-05'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const rawToken = extractTokenFromUrl(ensured.data.qrUrl);
      const storage = await transport.inspectContractStorage();
      const rec = storage.qrCodes.find((q) => q.id === ensured.data.id) as Record<string, unknown>;
      expect(rec.token).toBeUndefined();
      expect(JSON.stringify(rec)).not.toContain(rawToken);
    });
  });

  // =========================================================================
  // F04 Boundaries
  // =========================================================================
  describe('F04 Boundaries: Ensure Lifecycle & Expiration Edge', () => {
    it('T2-F04-01: POST /qr/me/ensure while qrSharingEnabled=false returns 409 QR_SHARING_DISABLED', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f04-01'));
      const res = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: {},
      });
      expect(res.status).toBe(409);
      expect(res.body.code).toBe('QR_SHARING_DISABLED');
    });

    it('T2-F04-02: Token expired by 1 second reports EXPIRED on GET /qr/me and regenerates on ensure', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f04-02'), {
        enableSharing: true,
      });
      const first = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.advanceContractClockMs(24 * 3600 * 1000 + 1000);

      const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(me.data.status).toBe('EXPIRED');

      const renewed = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      expect(renewed.data.regenerated).toBe(true);
      expect(renewed.data.id).not.toBe(first.data.id);
    });

    it('T2-F04-03: Token expiring in 1 second is still ACTIVE on GET /qr/me', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f04-03'), {
        enableSharing: true,
      });
      const first = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.advanceContractClockMs(24 * 3600 * 1000 - 1500);

      const me = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(me.data.status).toBe('ACTIVE');
      expect(me.data.qrUrl).toBe(first.data.qrUrl);
    });

    it('T2-F04-04: POST /qr/me/ensure with unexpected body fields returns 400', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f04-04'), {
        enableSharing: true,
      });
      const bad = await transport.request('POST', '/qr/me/ensure', {
        token: pA.accessToken,
        body: { forceRotate: true, ttlHours: 9999 },
      });
      expect(bad.status).toBe(400);
    });

    it('T2-F04-05: 5 sequential POST /qr/me/ensure calls return identical id & qrUrl', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f04-05'), {
        enableSharing: true,
      });
      const ids = new Set<string>();
      const urls = new Set<string>();
      for (let i = 0; i < 5; i++) {
        const res = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
        ids.add(res.data.id);
        urls.add(res.data.qrUrl);
      }
      expect(ids.size).toBe(1);
      expect(urls.size).toBe(1);
    });
  });

  // =========================================================================
  // F05 Boundaries
  // =========================================================================
  describe('F05 Boundaries: Replace & Revoke Corner Cases', () => {
    it('T2-F05-01: POST /qr/me/replace when qrSharingEnabled=false returns 409', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f05-01'));
      const res = await transport.request('POST', '/qr/me/replace', {
        token: pA.accessToken,
        body: {},
      });
      expect(res.status).toBe(409);
    });

    it('T2-F05-02: POST /qr/me/replace when no active QR exists still issues new active QR', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f05-02'), {
        enableSharing: true,
      });
      const res = await transport.request('POST', '/qr/me/replace', {
        token: pA.accessToken,
        body: {},
      });
      expect(res.status).toBeLessThan(300);
      expect(res.data.status).toBe('ACTIVE');
      expect(res.data.replaced).toBe(true);
    });

    it('T2-F05-03: POST /qr/me/revoke when no active QR exists returns 404/409 without 500', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f05-03'), {
        enableSharing: true,
      });
      const res = await transport.request('POST', '/qr/me/revoke', {
        token: pA.accessToken,
        body: {},
      });
      expect([404, 409]).toContain(res.status);
    });

    it('T2-F05-04: Double-revoke returns clean 400/404/409 without 500', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f05-04'), {
        enableSharing: true,
      });
      await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      expect((await transport.request('POST', '/qr/me/revoke', { token: pA.accessToken, body: {} })).status).toBe(200);
      const second = await transport.request('POST', '/qr/me/revoke', { token: pA.accessToken, body: {} });
      expect([400, 404, 409]).toContain(second.status);
    });

    it('T2-F05-05: Replaced PATIENT_IDENTITY token cannot be restored via POST /qr/:id/restore', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f05-05'), {
        enableSharing: true,
      });
      const first = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.request('POST', '/qr/me/replace', { token: pA.accessToken, body: {} });
      const restore = await transport.request('POST', `/qr/${first.data.id}/restore`, {
        token: pA.accessToken,
        body: {},
      });
      expect([400, 403, 404]).toContain(restore.status);
    });
  });

  // =========================================================================
  // F06 Boundaries
  // =========================================================================
  describe('F06 Boundaries: Preferences Schema Validation', () => {
    it('T2-F06-01: PATCH /qr/preferences with unknown field key rejected (400)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f06-01'));
      const res = await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { ssn: true } },
      });
      expect(res.status).toBe(400);
    });

    it('T2-F06-02: PATCH /qr/preferences with non-boolean field value rejected (400)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f06-02'));
      const res = await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { fullName: 'yes' } },
      });
      expect(res.status).toBe(400);
    });

    it('T2-F06-03: Partial fields update preserves unspecified toggles', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f06-03'));
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: true, fields: { bloodGroup: true } },
      });
      const second = await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { gender: true } },
      });
      expect(second.data.fields.bloodGroup).toBe(true);
      expect(second.data.fields.gender).toBe(true);
      expect(second.data.fields.fullName).toBe(true);
    });

    it('T2-F06-04: All 9 fields set to false with qrSharingEnabled=true persists cleanly', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f06-04'));
      const res = await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: true, fields: ALL_DISABLED_SHARED_FIELDS },
      });
      expect(res.status).toBe(200);
      expect(res.data.qrSharingEnabled).toBe(true);
      expect(res.data.fields).toEqual(ALL_DISABLED_SHARED_FIELDS);
    });

    it('T2-F06-05: Updating preferences does NOT rotate an active QR token', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f06-05'), {
        enableSharing: true,
      });
      const initial = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { bloodGroup: true, emailAddress: true } },
      });
      const after = await transport.request('GET', '/qr/me', { token: pA.accessToken });
      expect(after.data.id).toBe(initial.data.id);
      expect(after.data.qrUrl).toBe(initial.data.qrUrl);
    });
  });

  // =========================================================================
  // F07 Boundaries
  // =========================================================================
  describe('F07 Boundaries: Query Bypass & Empty Field Rendering', () => {
    it('T2-F07-01: ?fields=dateOfBirth,mobileNumber query-param bypass rejected (400)', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f07-01'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const bypass = await transport.fetchPublic(`/api/v1/qr/public/${token}?fields=dateOfBirth,mobileNumber`);
      expect(bypass.status).toBe(400);
    });

    it('T2-F07-02: ?include=medicalRecords, ?select=*, ?expand=prescriptions rejected (400)', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f07-02'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      for (const qs of ['?include=medicalRecords', '?select=*', '?expand=prescriptions']) {
        const res = await transport.fetchPublic(`/api/v1/qr/public/${token}${qs}`);
        expect(res.status).toBe(400);
      }
    });

    it('T2-F07-03: Missing/null enabled fields render exact "Not provided" string (never fabricated)', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f07-03'), {
        withFullProfile: false,
        enableSharing: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { bloodGroup: true, emailAddress: true, residentialAddress: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.patient.fullName).toBe('Not provided');
      expect(pub.data.patient.bloodGroup).toBe('Not provided');
      expect(pub.data.patient.emailAddress).toBe('Not provided');
      expect(pub.data.patient.residentialAddress).toBe('Not provided');
    });

    it('T2-F07-04: Whitespace-only enabled field renders "Not provided"', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f07-04'), {
        withFullProfile: false,
        enableSharing: true,
      });
      await transport.request('PATCH', '/patients/me/basic', {
        token: pA.accessToken,
        body: { firstName: '   ', lastName: '  ' },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(pub.data.patient.fullName).toBe('Not provided');
    });

    it('T2-F07-05: Disabling fullName & careIdNumber and enabling only bloodGroup discloses only bloodGroup', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f07-05'), {
        enableSharing: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { fullName: false, careIdNumber: false, bloodGroup: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(Object.keys(pub.data.patient)).toEqual(['bloodGroup']);
      expect(pub.data.patient.bloodGroup).toBe(pA.spec.bloodGroup);
    });
  });

  // =========================================================================
  // F08 Boundaries
  // =========================================================================
  describe('F08 Boundaries: Public Resolution State Edges', () => {
    it('T2-F08-01: Unknown token returns INVALID with zero account-existence hints', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const res = await transport.fetchPublic('/api/v1/qr/public/nonexistent_token_value_1234567890');
      expect(res.data.state).toBe('INVALID');
      expect(res.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.INVALID);
      expect(res.data.patient).toBeUndefined();
    });

    it('T2-F08-02: Oversized >1024-char token returns INVALID cleanly (not 500)', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const res = await transport.fetchPublic(`/api/v1/qr/public/${'z'.repeat(1500)}`);
      expect(res.status).toBeLessThan(500);
      expect(res.data.state).toBe('INVALID');
    });

    it('T2-F08-03: Token expired by 1 second returns EXPIRED on public API', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f08-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      await transport.advanceContractClockMs(24 * 3600 * 1000 + 1000);
      const res = await transport.fetchPublic(`/api/v1/qr/public/${token}`);
      expect(res.data.state).toBe('EXPIRED');
      expect(res.data.message).toBe(EXPECTED_PUBLIC_STATE_MESSAGES.EXPIRED);
    });

    it('T2-F08-04: Disabled sharing returns DISABLED in LIVE and LOCAL_BLOCKED in LOCAL', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f08-04'), {
        enableSharing: true,
      });
      const localQr = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: false },
      });
      const localPub = await transport.fetchPublic(`/api/v1/qr/public/${extractTokenFromUrl(localQr.data.qrUrl)}`);
      expect(localPub.data.state).toBe('LOCAL_BLOCKED');

      await transport.setContractDeploymentMode('LIVE');
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: true },
      });
      const liveQr = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: false },
      });
      const livePub = await transport.fetchPublic(`/api/v1/qr/public/${extractTokenFromUrl(liveQr.data.qrUrl)}`);
      expect(livePub.data.state).toBe('DISABLED');
    });

    it('T2-F08-05: Soft-deleted QR token returns INVALID/REVOKED (never ACTIVE)', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f08-05'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.softDeleteContractQr(ensured.data.id);

      const pub = await transport.fetchPublic(`/api/v1/qr/public/${extractTokenFromUrl(ensured.data.qrUrl)}`);
      expect(['INVALID', 'REVOKED']).toContain(pub.data.state);
      expect(pub.data.state).not.toBe('ACTIVE');
    });
  });

  // =========================================================================
  // F09 Boundaries
  // =========================================================================
  describe('F09 Boundaries: Public Photo Proxy Security', () => {
    it('T2-F09-01: /photo with expired-by-1s token returns 403/404', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f09-01'), {
        enableSharing: true,
        withPhoto: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { profilePhoto: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      await transport.advanceContractClockMs(24 * 3600 * 1000 + 1000);
      const res = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`);
      expect([403, 404]).toContain(res.status);
    });

    it('T2-F09-02: /photo with revoked token returns 403/404', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f09-02'), {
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

      const res = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`);
      expect([403, 404]).toContain(res.status);
    });

    it('T2-F09-03: /photo when qrSharingEnabled=false returns 403/404', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f09-03'), {
        enableSharing: true,
        withPhoto: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { profilePhoto: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: false },
      });

      const res = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo`);
      expect([403, 404]).toContain(res.status);
    });

    it('T2-F09-04: /photo with ?fields=profilePhoto query bypass rejected (400/403)', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f09-04'), {
        enableSharing: true,
        withPhoto: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const token = extractTokenFromUrl(ensured.data.qrUrl);

      const res = await transport.fetchPublic(`/api/v1/qr/public/${token}/photo?fields=profilePhoto`);
      expect([400, 403]).toContain(res.status);
    });

    it('T2-F09-05: /photo with unknown token returns 403/404 without leaking photo existence', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const res = await transport.fetchPublic('/api/v1/qr/public/unknown_photo_token_123456/photo');
      expect([403, 404]).toContain(res.status);
    });
  });

  // =========================================================================
  // F10 Boundaries
  // =========================================================================
  describe('F10 Boundaries: Public HTML XSS, Leakage & Method Guards', () => {
    it('T2-F10-01: XSS payload in patient name is HTML-escaped in /q/:token', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const spec = buildSyntheticPatientA('t2-f10-01');
      const xssName = `<script>alert(1)</script> & "Co"`;
      const pA = await transport.authenticateSyntheticPatient(spec, { enableSharing: true });
      await transport.request('PATCH', '/patients/me/basic', {
        token: pA.accessToken,
        body: { firstName: xssName, lastName: 'SafeLast' },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const page = await transport.fetchPublic(ensured.data.qrUrl);

      assertPublicHtmlState(page.rawText, 'ACTIVE', {
        expectedVisibleValues: ['&lt;script&gt;alert(1)&lt;/script&gt;'],
        rawXssPayloads: ['<script>alert(1)</script>'],
      });
    });

    it('T2-F10-02: XSS payload in :token path is never reflected unescaped in INVALID HTML', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const rawXss = '<img src=x onerror=alert(1)>';
      const page = await transport.fetchPublic(`/q/${encodeURIComponent(rawXss)}`);
      assertPublicHtmlState(page.rawText, 'INVALID', { rawXssPayloads: [rawXss] });
    });

    it('T2-F10-03: Disabled vs Invalid HTML leaks zero userId, phone, email, or CareID', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f10-03'), {
        enableSharing: true,
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { qrSharingEnabled: false },
      });
      const dis = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(dis.rawText, 'DISABLED', {
        forbiddenValues: [pA.userId, pA.profileId, pA.careIdNumber, pA.spec.phone, pA.spec.email],
      });
    });

    it('T2-F10-04: Missing enabled fields render "Not provided" in HTML', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f10-04'), {
        withFullProfile: false,
        enableSharing: true,
      });
      await transport.request('PATCH', '/qr/preferences', {
        token: pA.accessToken,
        body: { fields: { bloodGroup: true, residentialAddress: true } },
      });
      const ensured = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const page = await transport.fetchPublic(ensured.data.qrUrl);
      assertPublicHtmlState(page.rawText, 'ACTIVE', { expectNotProvidedCount: 3 });
    });

    it('T2-F10-05: POST /q/:token returns 404/405 cleanly', async () => {
      const res = await transport.fetchPublic('/q/some-token-value', { method: 'POST' });
      expect([404, 405]).toContain(res.status);
    });
  });

  // =========================================================================
  // F11 Boundaries
  // =========================================================================
  describe('F11 Boundaries: Access History Pagination & Scoping', () => {
    it('T2-F11-01: Pagination boundaries (limit=0, limit=1000, offset=-1) return 400 safely', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f11-01'));
      for (const qs of ['?limit=0', '?limit=1000', '?offset=-1']) {
        const res = await transport.request('GET', `/qr/access-history${qs}`, { token: pA.accessToken });
        expect(res.status).toBe(400);
      }
    });

    it('T2-F11-02: Empty access history before any scan returns { items: [], total: 0 }', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f11-02'));
      const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      expect(hist.status).toBe(200);
      expect(hist.data).toEqual({ items: [], total: 0 });
    });

    it('T2-F11-03: Scanning invalid token does not pollute Patient A access history', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f11-03'), {
        enableSharing: true,
      });
      await transport.fetchPublic('/api/v1/qr/public/invalid_random_token_9999');
      const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      expect(hist.data.items).toEqual([]);
    });

    it('T2-F11-04: Logs for replaced/revoked tokens retain disclosedFields & tokenPreview without raw token', async () => {
      await transport.setContractDeploymentMode('LIVE');
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f11-04'), {
        enableSharing: true,
      });
      const first = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const rawToken = extractTokenFromUrl(first.data.qrUrl);
      await transport.fetchPublic(`/api/v1/qr/public/${rawToken}`);
      await transport.request('POST', '/qr/me/replace', { token: pA.accessToken, body: {} });

      const hist = await transport.request('GET', '/qr/access-history', { token: pA.accessToken });
      expect(hist.data.items.length).toBe(1);
      expect(hist.data.items[0].tokenPreview).toBe(first.data.tokenPreview);
      expect(hist.rawText).not.toContain(rawToken);
    });

    it('T2-F11-05: Patient A cannot query Patient B /qr/access-history/:patientBProfileId (403)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f11-05'));
      const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('t2-f11-05'));
      const res = await transport.request('GET', `/qr/access-history/${pB.profileId}`, {
        token: pA.accessToken,
      });
      expect(res.status).toBe(403);
    });
  });

  // =========================================================================
  // F12 Boundaries
  // =========================================================================
  describe('F12 Boundaries: Multi-Tenant Auth & Anti-Spoof Rate Limiting', () => {
    it('T2-F12-01: Patient B calling GET /qr/me sees only Patient B QR (never Patient A)', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f12-01'), {
        enableSharing: true,
      });
      const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('t2-f12-01'), {
        enableSharing: true,
      });
      const qA = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const meB = await transport.request('GET', '/qr/me', { token: pB.accessToken });
      expect(meB.data.qrUrl).not.toBe(qA.data.qrUrl);
      expect(meB.data.careIdNumber).toBe(pB.careIdNumber);
    });

    it('T2-F12-02: Patient B attempting POST /qr/:patientAQrId/revoke gets 403', async () => {
      const pA = await transport.authenticateSyntheticPatient(buildSyntheticPatientA('t2-f12-02'), {
        enableSharing: true,
      });
      const pB = await transport.authenticateSyntheticPatient(buildSyntheticPatientB('t2-f12-02'));
      const qA = await transport.request('POST', '/qr/me/ensure', { token: pA.accessToken, body: {} });
      const res = await transport.request('POST', `/qr/${qA.data.id}/revoke`, {
        token: pB.accessToken,
        body: {},
      });
      expect(res.status).toBe(403);
    });

    it('T2-F12-03: Tampered or malformed JWT returns 401 on all private /qr/* endpoints', async () => {
      const badJwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJmYWtlIn0.tampered_signature';
      expect((await transport.request('GET', '/qr/me', { token: badJwt })).status).toBe(401);
      expect((await transport.request('GET', '/qr/preferences', { token: badJwt })).status).toBe(401);
      expect((await transport.request('POST', '/qr/me/ensure', { token: badJwt, body: {} })).status).toBe(401);
    });

    it('T2-F12-04: Public rate-limit burst returns 429 with Retry-After header', async () => {
      let hit429Headers: Headers | null = null;
      for (let i = 0; i < 30; i++) {
        const res = await transport.fetchPublic(`/api/v1/qr/public/burst-${i}`);
        if (res.status === 429) {
          hit429Headers = res.headers;
          break;
        }
      }
      expect(hit429Headers).not.toBeNull();
      expect(Number(hit429Headers!.get('retry-after'))).toBeGreaterThanOrEqual(1);
    });

    it('T2-F12-05: Spoofed X-Forwarded-For IP rotation does NOT bypass rate limiter', async () => {
      let saw429 = false;
      for (let i = 0; i < 30; i++) {
        const res = await transport.fetchPublic(`/api/v1/qr/public/spoof-${i}`, {
          headers: { 'X-Forwarded-For': `203.0.113.${(i % 200) + 1}` },
        });
        if (res.status === 429) {
          saw429 = true;
          break;
        }
      }
      expect(saw429).toBe(true);
    });
  });

  // =========================================================================
  // F13 Boundaries
  // =========================================================================
  describe('F13 Boundaries: QR Quality, Quiet Zone & Obstruction Rejections', () => {
    it('T2-F13-01: quietZoneModules=0 image flagged hasQuietZone=false', () => {
      const url = 'http://192.168.10.110:3001/q/t2-f13-01-no-quiet-zone';
      const qr = generateQr({ url, format: 'png', sizePx: 400, quietZoneModules: 0 });
      const dec = decodeImage(qr.dataBase64, 'png');
      expect(dec.hasQuietZone).toBe(false);
    });

    it('T2-F13-02: Low-contrast QR image yields contrastRatio < 3.0', () => {
      const url = 'http://192.168.10.110:3001/q/t2-f13-02-low-contrast';
      const qr = generateQr({
        url,
        format: 'png',
        sizePx: 400,
        quietZoneModules: 4,
        darkColor: '#999999',
        lightColor: '#cccccc',
      });
      const dec = decodeImage(qr.dataBase64, 'png');
      expect(dec.contrastRatio).toBeLessThan(3.0);
    });

    it('T2-F13-03: Center-obstructed QR (>35% covered) fails decode (ok: false)', () => {
      const url = 'http://192.168.10.110:3001/q/t2-f13-03-obstructed';
      const svgRes = generateQr({ url, format: 'svg', sizePx: 400, quietZoneModules: 4 });
      const rawSvg = Buffer.from(svgRes.dataBase64, 'base64').toString('utf8');
      // Cover central 50% of SVG viewBox with an opaque white blocking rectangle
      const obstructed = rawSvg.replace(
        '</svg>',
        '<rect x="25%" y="25%" width="50%" height="50%" fill="#ffffff"/></svg>',
      );
      // Note: percentage width/height not supported in viewBox coords; extract viewBox width
      const vbMatch = rawSvg.match(/viewBox="0 0 (\d+) (\d+)"/);
      const n = vbMatch ? Number(vbMatch[1]) : 41;
      const box = Math.round(n * 0.55);
      const offset = Math.round((n - box) / 2);
      const exactObstructed = rawSvg.replace(
        '</svg>',
        `<rect x="${offset}" y="${offset}" width="${box}" height="${box}" fill="#ffffff"/></svg>`,
      );
      expect(obstructed).not.toBe(rawSvg);
      const dec = decodeImage(Buffer.from(exactObstructed, 'utf8').toString('base64'), 'svg');
      expect(dec.ok).toBe(false);
    });

    it('T2-F13-04: Long LIVE URL with 64-char token encodes & decodes cleanly', () => {
      const url = `https://qr.vnvision.in/q/${'aB3dE6gH'.repeat(8)}`;
      const qr = generateQr({ url, format: 'png', sizePx: 480, quietZoneModules: 4 });
      const dec = decodeImage(qr.dataBase64, 'png');
      expect(dec.ok).toBe(true);
      expect(dec.decodedUrl).toBe(url);
    });

    it('T2-F13-05: SVG with non-black dark fill (#28006D) rasterizes and decodes cleanly', () => {
      const url = 'http://192.168.10.110:3001/q/t2-f13-05-brand-purple';
      const qr = generateQr({
        url,
        format: 'svg',
        sizePx: 400,
        quietZoneModules: 4,
        darkColor: '#28006D',
      });
      const dec = decodeImage(qr.dataBase64, 'svg');
      expect(dec.ok).toBe(true);
      expect(dec.decodedUrl).toBe(url);
    });
  });

  // =========================================================================
  // F14 Boundaries
  // =========================================================================
  describe('F14 Boundaries: PDF Geometry, Filename Sanitization & PII Leak Rejection', () => {
    const sampleUrl = 'http://192.168.10.110:3001/q/t2-f14-pdf-boundary-token';
    const profile = {
      fullName: 'Asha BoundaryPatient',
      careIdNumber: 'PT-99887766',
      dateOfBirth: '1991-04-18',
      bloodGroup: 'AB+',
      gender: 'FEMALE',
      mobileNumber: '+16505559222',
      emailAddress: 'asha.b@careid.invalid',
      residentialAddress: '55 Pine Road, TestCity',
    };

    it('T2-F14-01: Special characters & traversal in CareID sanitize safely into CareID_QR_<CareID>_<YYYYMMDD>.pdf', () => {
      const fname = buildExpectedPdfFilename('../../PT / 99:88*<Test>', new Date('2026-11-26T00:00:00Z'));
      expect(fname).not.toContain('..');
      expect(fname).not.toContain('/');
      expect(fname).not.toContain('\\');
      expect(fname).toMatch(/^CareID_QR_[A-Za-z0-9_-]+_20261126\.pdf$/);
    });

    it('T2-F14-02: Non-A4 PDF (US Letter 612x792 pt) rejected by inspectPdf', () => {
      const letterPdfB64 = buildMinimalPdf([{ width: 612, height: 792 }]);
      const res = inspectPdf(letterPdfB64);
      expect(res.ok).toBe(false);
      expect(res.error).toContain('Non-A4');
    });

    it('T2-F14-03: 2-page PDF rejected by inspectPdf', () => {
      const twoPagePdfB64 = buildMinimalPdf([
        { width: 595.28, height: 841.89 },
        { width: 595.28, height: 841.89 },
      ]);
      const res = inspectPdf(twoPagePdfB64);
      expect(res.ok).toBe(false);
      expect(res.pageCount).toBe(2);
      expect(res.error).toContain('Expected 1 page');
    });

    it('T2-F14-04: PDF leaking DOB, bloodGroup, phone, email, address, or gender fails with sensitiveTextLeaks', () => {
      const leakingPdf = generateA4Pdf({
        qrUrl: sampleUrl,
        patientName: profile.fullName,
        careIdNumber: profile.careIdNumber,
        issuedAt: '2026-11-26T10:00:00Z',
        expiresAt: '2026-11-27T10:00:00Z',
        mode: 'vector',
        leakSensitiveText:
          'DOB: 18/04/1991 | Blood: AB+ | Gender: Female | Tel: (650) 555-9222 | asha.b@careid.invalid | 55 Pine Road, TestCity',
      });
      const res = inspectPdf(leakingPdf.pdfBase64, { patientProfile: profile });
      expect(res.ok).toBe(false);
      expect(res.sensitiveTextLeaks).toEqual(
        expect.arrayContaining([
          'dateOfBirth',
          'bloodGroup',
          'gender',
          'mobileNumber',
          'emailAddress',
          'residentialAddress',
        ]),
      );
    });

    it('T2-F14-05: PDF whose QR encodes a stale/different token than active qrUrl fails parity check', () => {
      const activeUrl = 'http://192.168.10.110:3001/q/current-active-token-111';
      const staleUrl = 'http://192.168.10.110:3001/q/stale-replaced-token-222';
      const qr = generateQr({ url: activeUrl, format: 'png', sizePx: 400 });
      const stalePdf = generateA4Pdf({
        qrUrl: staleUrl,
        patientName: profile.fullName,
        careIdNumber: profile.careIdNumber,
        issuedAt: '2026-11-26T10:00:00Z',
        expiresAt: '2026-11-27T10:00:00Z',
        mode: 'vector',
      });
      expect(() =>
        assertQrAndPdfParity({
          expectedUrl: activeUrl,
          imageBase64: qr.dataBase64,
          pdfBase64: stalePdf.pdfBase64,
          patientProfile: profile,
        }),
      ).toThrow(/parity mismatch/i);
    });
  });
});
