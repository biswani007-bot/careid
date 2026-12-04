import * as crypto from 'crypto';
import {
  CANONICAL_QR_PREFIX,
  extractOpaqueTokenFromCanonical,
  OPAQUE_TOKEN_REGEX,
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
} from './support/qr-scan-fixtures';
import { QrScanTransport } from './support/qr-scan-transport';

describe('QR Scan Tier 1 — Requirement-Driven Feature Coverage (F2–F5, 20 Tests)', () => {
  const transport = new QrScanTransport();
  const registry: CleanupRegistry = createCleanupRegistry();
  let adminToken = '';
  let facility: FacilityFixture;
  let verifiedDoctor: DoctorSession;

  beforeAll(async () => {
    await transport.init();
    adminToken = await transport.getAdminAccessToken();
    facility = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'Tier1 QR Test Clinic',
    });
    verifiedDoctor = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierOne Human',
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

  // =========================================================================
  // F2 — Canonical Backend QR Payload (CAREID-QR-V1:<opaque-token>)
  // =========================================================================
  describe('F2: Canonical Backend QR Payload', () => {
    it('T1-F2-01: POST /qr/me/ensure issues canonical CAREID-QR-V1:<opaque-token> with qrUrl=null (R6 #1)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f2-01'),
      });
      const res = await transport.ensureMyQr(patient.accessToken);
      expect(res.status).toBe(200);
      expect(res.data.status).toBe('ACTIVE');
      expect(typeof res.data.qrPayload).toBe('string');
      expect(res.data.qrPayload.startsWith(CANONICAL_QR_PREFIX)).toBe(true);
      expect(res.data.tokenFormat).toBe('CAREID-QR-V1');
      expect(res.data.qrUrl).toBeNull();
      const rawToken = extractOpaqueTokenFromCanonical(res.data.qrPayload);
      expect(rawToken).toMatch(OPAQUE_TOKEN_REGEX);
    });

    it('T1-F2-02: Canonical QR payload embeds zero public URLs, PII, raw DB patient IDs, or auth credentials', async () => {
      const spec = buildSyntheticPatientA('t1-f2-02');
      const patient = await provisionSyntheticPatient(transport, registry, { spec });
      const res = await transport.ensureMyQr(patient.accessToken);
      const payload: string = res.data.qrPayload;

      expect(payload).not.toMatch(/https?:\/\//i);
      expect(payload).not.toContain(patient.patientProfileId);
      expect(payload).not.toContain(patient.userId);
      expect(payload).not.toContain(patient.careIdNumber);
      expect(payload).not.toContain(spec.firstName);
      expect(payload).not.toContain(spec.lastName);
      expect(payload).not.toContain(spec.phone);
      expect(payload).not.toContain(spec.email);
      expect(payload).not.toContain('Bearer ');
    });

    it('T1-F2-03: GET /qr/me returns active canonical qrPayload and repeated ensure is idempotent (regenerated=false)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f2-03'),
      });
      const first = await transport.ensureMyQr(patient.accessToken);
      expect(first.status).toBe(200);
      expect(first.data.regenerated).toBe(true);

      const me = await transport.getMyQr(patient.accessToken);
      expect(me.status).toBe(200);
      expect(me.data.status).toBe('ACTIVE');
      expect(me.data.qrPayload).toBe(first.data.qrPayload);
      expect(me.data.qrUrl).toBeNull();

      const second = await transport.ensureMyQr(patient.accessToken);
      expect(second.status).toBe(200);
      expect(second.data.regenerated).toBe(false);
      expect(second.data.qrPayload).toBe(first.data.qrPayload);
    });

    it('T1-F2-04: Patient A and Patient B receive distinct unpredictable opaque QR tokens', async () => {
      const patientA = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f2-04'),
      });
      const patientB = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientB('t1-f2-04'),
      });
      const qrA = await transport.ensureMyQr(patientA.accessToken);
      const qrB = await transport.ensureMyQr(patientB.accessToken);

      expect(qrA.data.qrPayload).not.toBe(qrB.data.qrPayload);
      const tokA = extractOpaqueTokenFromCanonical(qrA.data.qrPayload);
      const tokB = extractOpaqueTokenFromCanonical(qrB.data.qrPayload);
      expect(tokA).not.toBe(tokB);
      expect(tokA.length).toBeGreaterThanOrEqual(32);
      expect(tokB.length).toBeGreaterThanOrEqual(32);
    });

    it('T1-F2-05: Storage and logs never store raw canonical token in plaintext (contract storage verification)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f2-05'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);

      if (transport.isContractMode) {
        const storage = await transport.inspectContractStorage();
        const serialized = JSON.stringify(storage);
        expect(serialized).not.toContain(rawToken);
      } else {
        expect(qr.data.tokenPreview).toBeTruthy();
        expect(qr.data.tokenPreview).not.toBe(rawToken);
      }
    });
  });

  // =========================================================================
  // F3 — Authenticated Backend QR Verification & Legacy Token Lookup
  // =========================================================================
  describe('F3: Authenticated Backend QR Verification & Legacy Lookup', () => {
    it('T1-F3-01: Verified doctor verifies valid CAREID-QR-V1 payload and resolves backend patient identity (R6 #2)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f3-01'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: qr.data.qrPayload,
        deviceInfo: 'CareID-E2E-Android-14',
        location: '30.2672,-97.7431',
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(true);
      expect(['VALID', 'ACTIVE']).toContain(verifyRes.data.status);
      expect(verifyRes.data.entityType).toBe('PATIENT_IDENTITY');
      expect(verifyRes.data.entityId).toBe(patient.patientProfileId);
      expect(verifyRes.data.patient).toBeDefined();
      expect(verifyRes.data.patient.id).toBe(patient.patientProfileId);
      expect(verifyRes.data.patient.patientNumber).toBe(patient.careIdNumber);
      expect(verifyRes.data.patient.fullName).toBe(patient.fullName);
    });

    it('T1-F3-02: Unknown canonical token CAREID-QR-V1:<unknown> is rejected cleanly as INVALID (R6 #3)', async () => {
      const unknownToken = `${CANONICAL_QR_PREFIX}${crypto.randomBytes(32).toString('base64url')}`;
      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: unknownToken,
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(false);
      expect(verifyRes.data.status).toBe('INVALID');
      if (verifyRes.data.errorCode) {
        expect(verifyRes.data.errorCode).toBe('QR_INVALID');
      }
      expect(verifyRes.data.patient).toBeUndefined();
    });

    it('T1-F3-03: Allowlisted legacy /q/<token> URL is verified locally without external HTTP fetch (R6 #8)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f3-03'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);
      const legacyUrl = `http://192.168.10.110:3001/q/${rawToken}`;

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: legacyUrl,
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(true);
      expect(verifyRes.data.entityId).toBe(patient.patientProfileId);
      expect(verifyRes.data.patient.id).toBe(patient.patientProfileId);

      if (transport.isContractMode) {
        const storage = await transport.inspectContractStorage();
        expect(storage.outboundFetchAttempts).toBe(0);
      }
    });

    it('T1-F3-04: Legacy HVQR-* entity QR token remains supported on POST /qr/verify (R6 #8)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f3-04'),
      });
      const genRes = await transport.request<any>('POST', '/qr', {
        token: patient.accessToken,
        body: {
          entityId: patient.patientProfileId,
          entityType: 'CUSTOM',
          validityDays: 30,
        },
      });
      expect([200, 201]).toContain(genRes.status);
      expect(genRes.data.token).toMatch(/^HVQR-/);

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: genRes.data.token,
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(true);
      expect(verifyRes.data.entityType).toBe('CUSTOM');
      expect(verifyRes.data.entityId).toBe(patient.patientProfileId);
    });

    it('T1-F3-05: Verified scan records audit entry in GET /qr/access-history without exposing raw token', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f3-05'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: qr.data.qrPayload,
        deviceInfo: 'CareID-Doctor-Tablet',
      });
      expect(verifyRes.data.isValid).toBe(true);

      const historyRes = await transport.getMyAccessHistory(patient.accessToken);
      expect(historyRes.status).toBe(200);
      expect(Array.isArray(historyRes.data.items)).toBe(true);
      expect(historyRes.data.total).toBeGreaterThanOrEqual(1);
      expect(JSON.stringify(historyRes.data)).not.toContain(rawToken);
    });
  });

  // =========================================================================
  // F4 — Doctor Auth, Role/Verification Guard & Clinical Consent Enforcement
  // =========================================================================
  describe('F4: Doctor Auth, Role Guard & Clinical Consent Enforcement', () => {
    it('T1-F4-01: Verified doctor navigates from verified patient.id to GET /doctors/patients/:id (R6 #16)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f4-01'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: qr.data.qrPayload,
      });
      expect(verifyRes.data.isValid).toBe(true);
      const resolvedPatientId = verifyRes.data.patient.id;

      const profileRes = await transport.getDoctorPatientProfile(verifiedDoctor.accessToken, resolvedPatientId);
      expect(profileRes.status).toBe(200);
      expect(profileRes.data.id).toBe(patient.patientProfileId);
      expect(profileRes.data.patientNumber).toBe(patient.careIdNumber);
    });

    it('T1-F4-02: ADMIN role is authorized to verify a canonical patient QR token', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f4-02'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const verifyRes = await transport.verifyQr(adminToken, {
        token: qr.data.qrPayload,
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(true);
      expect(verifyRes.data.entityId).toBe(patient.patientProfileId);
    });

    it('T1-F4-03: Unauthenticated POST /qr/verify fails with 401 Unauthorized (R6 #10)', async () => {
      const verifyRes = await transport.verifyQr(undefined, {
        token: `${CANONICAL_QR_PREFIX}someDummyOpaqueToken12345`,
      });
      expect(verifyRes.status).toBe(401);
    });

    it('T1-F4-04: QR verification alone does NOT grant unrestricted clinical record access (R6 #11)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f4-04'),
      });
      await createSyntheticMedicalRecord(transport, patient.accessToken, registry, {
        title: 'Private Oncology Followup',
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: qr.data.qrPayload,
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(true);
      expect(verifyRes.data.clinicalAccess).toBeDefined();
      expect(verifyRes.data.clinicalAccess.hasRecordAccess).toBe(false);

      const recordsRes = await transport.getDoctorPatientRecords(
        verifiedDoctor.accessToken,
        patient.patientProfileId,
      );
      expect(recordsRes.status).toBe(403);
    });

    it('T1-F4-05: Explicit patient consent grants doctor medical-records access and updates clinicalAccess (R6 #11)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f4-05'),
      });
      const rec = await createSyntheticMedicalRecord(transport, patient.accessToken, registry, {
        title: 'Annual Wellness Checkup',
      });
      await grantPatientConsent(transport, patient.accessToken, registry, {
        patientProfileId: patient.patientProfileId,
        authorizedDoctorId: verifiedDoctor.doctorProfileId,
      });

      const qr = await transport.ensureMyQr(patient.accessToken);
      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: qr.data.qrPayload,
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(true);
      expect(verifyRes.data.clinicalAccess.hasRecordAccess).toBe(true);

      const recordsRes = await transport.getDoctorPatientRecords(
        verifiedDoctor.accessToken,
        patient.patientProfileId,
      );
      expect(recordsRes.status).toBe(200);
      const items = Array.isArray(recordsRes.data)
        ? recordsRes.data
        : recordsRes.data.data || recordsRes.data.items || [];
      expect(items.some((r: any) => r.id === rec.id)).toBe(true);
    });
  });

  // =========================================================================
  // F5 — QR Lifecycle & Public Web Hygiene
  // =========================================================================
  describe('F5: QR Lifecycle & Public Web Hygiene', () => {
    it('T1-F5-01: POST /qr/me/replace rotates QR, issues new token, and invalidates old token (R6 #12)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f5-01'),
      });
      const v1 = await transport.ensureMyQr(patient.accessToken);
      const v2 = await transport.replaceMyQr(patient.accessToken);

      expect(v2.status).toBe(200);
      expect(v2.data.replaced).toBe(true);
      expect(v2.data.status).toBe('ACTIVE');
      expect(v2.data.qrPayload).toMatch(/^CAREID-QR-V1:/);
      expect(v2.data.qrPayload).not.toBe(v1.data.qrPayload);

      const verifyOld = await transport.verifyQr(verifiedDoctor.accessToken, { token: v1.data.qrPayload });
      expect(verifyOld.status).toBe(200);
      expect(verifyOld.data.isValid).toBe(false);
      expect(['ROTATED', 'REVOKED']).toContain(verifyOld.data.status);

      const verifyNew = await transport.verifyQr(verifiedDoctor.accessToken, { token: v2.data.qrPayload });
      expect(verifyNew.status).toBe(200);
      expect(verifyNew.data.isValid).toBe(true);
      expect(verifyNew.data.patient.id).toBe(patient.patientProfileId);
    });

    it('T1-F5-02: POST /qr/me/revoke revokes QR and verification rejects it as REVOKED (R6 #5)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f5-02'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const revokeRes = await transport.revokeMyQr(patient.accessToken);
      expect(revokeRes.status).toBe(200);
      expect(revokeRes.data.status).toBe('REVOKED');
      expect(revokeRes.data.qrPayload).toBeNull();

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(false);
      expect(verifyRes.data.status).toBe('REVOKED');
      if (verifyRes.data.errorCode) {
        expect(verifyRes.data.errorCode).toBe('QR_REVOKED');
      }
      expect(verifyRes.data.patient).toBeUndefined();
    });

    it('T1-F5-03: Expired QR is rejected as EXPIRED by POST /qr/verify and omitted from GET /qr/me (R6 #4)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f5-03'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      if (!transport.isContractMode && process.env.QR_E2E_ALLOW_EXPIRED_TEST !== 'true') {
        // In live mode without clock control, verify expired check only when explicitly enabled
        expect(qr.data.expiresAt).toBeTruthy();
        return;
      }

      await transport.advanceContractClockMs(25 * 60 * 60 * 1000);

      const meRes = await transport.getMyQr(patient.accessToken);
      expect(meRes.status).toBe(200);
      expect(meRes.data.status).toBe('EXPIRED');
      expect(meRes.data.qrPayload).toBeNull();

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(false);
      expect(verifyRes.data.status).toBe('EXPIRED');
      if (verifyRes.data.errorCode) {
        expect(verifyRes.data.errorCode).toBe('QR_EXPIRED');
      }
      expect(verifyRes.data.patient).toBeUndefined();
    });

    it('T1-F5-04: GET/PATCH /qr/preferences manages qrSharingEnabled cleanly', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t1-f5-04'),
        enableSharing: false,
      });

      const initial = await transport.getQrPreferences(patient.accessToken);
      expect(initial.status).toBe(200);
      expect(initial.data.qrSharingEnabled).toBe(false);

      const enabled = await transport.updateQrPreferences(patient.accessToken, { qrSharingEnabled: true });
      expect(enabled.status).toBe(200);
      expect(enabled.data.qrSharingEnabled).toBe(true);
    });

    it('T1-F5-05: Anonymous public endpoints expose zero patient PII in LOCAL and LIVE modes', async () => {
      const spec = buildSyntheticPatientA('t1-f5-05');
      const patient = await provisionSyntheticPatient(transport, registry, { spec });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);

      for (const mode of ['LOCAL', 'LIVE'] as const) {
        await transport.setContractDeploymentMode(mode);
        const pubJson = await transport.fetchPublic(`/api/v1/qr/public/${rawToken}`);
        expect(pubJson.status).toBeLessThan(500);
        expect(pubJson.rawText).not.toContain(spec.firstName);
        expect(pubJson.rawText).not.toContain(spec.lastName);
        expect(pubJson.rawText).not.toContain(patient.careIdNumber);
        expect(pubJson.rawText).not.toContain(spec.phone);

        const pubHtml = await transport.fetchPublic(`/q/${rawToken}`);
        expect(pubHtml.status).toBeLessThan(500);
        expect(pubHtml.rawText).not.toContain(spec.firstName);
        expect(pubHtml.rawText).not.toContain(spec.lastName);
        expect(pubHtml.rawText).not.toContain(patient.careIdNumber);
        expect(pubHtml.rawText).not.toContain(spec.phone);
      }
    });
  });
});
