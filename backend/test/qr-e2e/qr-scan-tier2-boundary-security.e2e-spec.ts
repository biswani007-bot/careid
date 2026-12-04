import * as crypto from 'crypto';
import {
  CANONICAL_QR_PREFIX,
  extractOpaqueTokenFromCanonical,
} from './support/qr-scan-env-guard';
import {
  buildSyntheticPatientA,
  buildSyntheticPatientB,
  CleanupRegistry,
  cleanupSyntheticRegistry,
  createCleanupRegistry,
  DoctorSession,
  FacilityFixture,
  provisionSyntheticDoctor,
  provisionSyntheticFacilityAndRoom,
  provisionSyntheticPatient,
} from './support/qr-scan-fixtures';
import { QrScanTransport } from './support/qr-scan-transport';

describe('QR Scan Tier 2 — Boundary, Corner & Negative Security (F2–F5, 24 Tests)', () => {
  const transport = new QrScanTransport();
  const registry: CleanupRegistry = createCleanupRegistry();
  let adminToken = '';
  let facility: FacilityFixture;
  let verifiedDoctor: DoctorSession;

  beforeAll(async () => {
    await transport.init();
    adminToken = await transport.getAdminAccessToken();
    facility = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'Tier2 Security Clinic',
    });
    verifiedDoctor = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. TierTwo Verified',
      primarySpecialization: 'Cardiology',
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
  // F2 — Canonical QR Issuance Boundaries & Isolation
  // =========================================================================
  describe('F2: Canonical QR Issuance Boundaries & Isolation', () => {
    it('T2-F2-01: POST /qr/me/ensure when qrSharingEnabled=false returns 409 QR_SHARING_DISABLED', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f2-01'),
        enableSharing: false,
      });
      const res = await transport.ensureMyQr(patient.accessToken);
      expect(res.status).toBe(409);
      const bodyStr = res.rawText;
      expect(bodyStr).toContain('QR_SHARING_DISABLED');
    });

    it('T2-F2-02: POST /qr/me/replace when qrSharingEnabled=false returns 409 QR_SHARING_DISABLED', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f2-02'),
        enableSharing: false,
      });
      const res = await transport.replaceMyQr(patient.accessToken);
      expect(res.status).toBe(409);
      expect(res.rawText).toContain('QR_SHARING_DISABLED');
    });

    it('T2-F2-03: POST /qr/me/ensure rejects unexpected body fields with 400 (forbidNonWhitelisted)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f2-03'),
      });
      const res = await transport.ensureMyQr(patient.accessToken, {
        patientId: 'forged-patient-id',
        customToken: 'evil',
      });
      expect(res.status).toBe(400);
    });

    it('T2-F2-04: Doctor calling patient-only GET /qr/me is rejected with 403 Forbidden', async () => {
      const res = await transport.getMyQr(verifiedDoctor.accessToken);
      expect(res.status).toBe(403);
    });

    it('T2-F2-05: Patient B cannot view or revoke Patient A QR by ID (403 Forbidden, R6 #9)', async () => {
      const patientA = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f2-05'),
      });
      const patientB = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientB('t2-f2-05'),
      });
      const qrA = await transport.ensureMyQr(patientA.accessToken);
      const qrIdA: string = qrA.data.id;

      const getRes = await transport.request('GET', `/qr/${qrIdA}`, { token: patientB.accessToken });
      expect(getRes.status).toBe(403);

      const revokeRes = await transport.request('POST', `/qr/${qrIdA}/revoke`, {
        token: patientB.accessToken,
        body: { reason: 'cross-patient attack' },
      });
      expect(revokeRes.status).toBe(403);
    });

    it('T2-F2-06: Soft-deleted QR is never returned as active and fails verification', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f2-06'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      if (transport.isContractMode) {
        await transport.softDeleteContractQr(qr.data.id);
      } else {
        const del = await transport.request('DELETE', `/qr/${qr.data.id}`, { token: patient.accessToken });
        expect(del.status).toBe(200);
      }

      const me = await transport.getMyQr(patient.accessToken);
      expect(me.status).toBe(200);
      expect(me.data.qrPayload).toBeNull();

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(false);
    });
  });

  // =========================================================================
  // F3 — Verification Parsing Boundaries, Injection & Concurrency
  // =========================================================================
  describe('F3: Verification Parsing Boundaries, Injection & Concurrency', () => {
    it('T2-F3-01: Malformed payloads (empty, whitespace, missing token, control chars, oversized, sha256) are rejected (R6 #6)', async () => {
      const emptyRes = await transport.verifyQr(verifiedDoctor.accessToken, { token: '' });
      expect([200, 400]).toContain(emptyRes.status);
      if (emptyRes.status === 200) expect(emptyRes.data.isValid).toBe(false);

      const malformedSamples = [
        '   ',
        CANONICAL_QR_PREFIX,
        `${CANONICAL_QR_PREFIX}short`,
        `${CANONICAL_QR_PREFIX}bad\x00token`,
        `${CANONICAL_QR_PREFIX}bad\ntoken`,
        `${CANONICAL_QR_PREFIX}${'A'.repeat(2100)}`,
        `sha256:${'a'.repeat(64)}`,
      ];

      for (const sample of malformedSamples) {
        const res = await transport.verifyQr(verifiedDoctor.accessToken, { token: sample });
        expect([200, 400]).toContain(res.status);
        if (res.status === 200) {
          expect(res.data.isValid).toBe(false);
          expect(['MALFORMED', 'UNSUPPORTED_FORMAT', 'INVALID']).toContain(res.data.status);
          expect(res.data.patient).toBeUndefined();
        }
      }
    });

    it('T2-F3-02: Unsupported URLs, query-param URLs, userinfo URLs & dangerous URI schemes are rejected (R6 #7)', async () => {
      const unsupportedUrls = [
        'https://evil.example.com/q/validLookingOpaqueToken12345',
        'http://localhost:3001/not-q/validLookingOpaqueToken12345',
        'http://192.168.10.110:3001/q/validLookingOpaqueToken12345?fields=all',
        'https://user:pass@qr.vnvision.in/q/validLookingOpaqueToken12345',
        'javascript:alert(1)',
        'careid://patient/123456',
      ];

      for (const url of unsupportedUrls) {
        const res = await transport.verifyQr(verifiedDoctor.accessToken, { token: url });
        expect(res.status).toBe(200);
        expect(res.data.isValid).toBe(false);
        expect(['UNSUPPORTED_FORMAT', 'MALFORMED', 'INVALID']).toContain(res.data.status);
        expect(res.data.patient).toBeUndefined();
      }
    });

    it('T2-F3-03: Card numbers (HC-*, HV360-*, CID-*, PT-CAREID-*), raw UUIDs & raw JSON are rejected (R6 #6, #7)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f3-03'),
      });
      const rejectedInputs = [
        'HC-12345678',
        'HV360-998877',
        'CID-554433',
        patient.careIdNumber,
        patient.patientProfileId,
        JSON.stringify({ patientId: patient.patientProfileId }),
      ];

      for (const badInput of rejectedInputs) {
        const res = await transport.verifyQr(verifiedDoctor.accessToken, { token: badInput });
        expect(res.status).toBe(200);
        expect(res.data.isValid).toBe(false);
        expect(['UNSUPPORTED_FORMAT', 'MALFORMED', 'INVALID']).toContain(res.data.status);
        expect(res.data.patient).toBeUndefined();
      }
    });

    it('T2-F3-04: Client-supplied patientId injection on POST /qr/verify is rejected with 400 (R6 #9)', async () => {
      const patientA = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f3-04-a'),
      });
      const patientB = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientB('t2-f3-04-b'),
      });
      const qrA = await transport.ensureMyQr(patientA.accessToken);

      const injectRes = await transport.verifyQr(verifiedDoctor.accessToken, {
        token: qrA.data.qrPayload,
        patientId: patientB.patientProfileId,
      });
      expect(injectRes.status).toBe(400);
    });

    it('T2-F3-05: Concurrent POST /qr/verify burst (5 simultaneous requests) returns deterministic valid results (R6 #18)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f3-05'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const responses = await Promise.all(
        Array.from({ length: 5 }, (_, idx) =>
          transport.verifyQr(verifiedDoctor.accessToken, {
            token: qr.data.qrPayload,
            deviceInfo: `burst-worker-${idx}`,
          }),
        ),
      );

      for (const r of responses) {
        expect(r.status).toBe(200);
        expect(r.data.isValid).toBe(true);
        expect(r.data.patient.id).toBe(patient.patientProfileId);
      }
    });

    it('T2-F3-06: Single-character tampered canonical token is rejected as INVALID (R6 #3)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f3-06'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);
      const flippedChar = rawToken[0] === 'A' ? 'B' : 'A';
      const tampered = `${CANONICAL_QR_PREFIX}${flippedChar}${rawToken.slice(1)}`;

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, { token: tampered });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(false);
      expect(verifyRes.data.status).toBe('INVALID');
      expect(verifyRes.data.patient).toBeUndefined();
    });
  });

  // =========================================================================
  // F4 — Doctor Auth, Role/Vet/Verification/Facility & Consent Boundaries
  // =========================================================================
  describe('F4: Doctor Auth, Role/Verification/Facility & Consent Boundaries', () => {
    it('T2-F4-01: Forged or invalid JWT on POST /qr/verify fails with 401 Unauthorized (R6 #10)', async () => {
      const forgedJwt = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJmYWtlIn0.invalidsig';
      const res = await transport.verifyQr(forgedJwt, {
        token: `${CANONICAL_QR_PREFIX}${crypto.randomBytes(24).toString('base64url')}`,
      });
      expect(res.status).toBe(401);
    });

    it('T2-F4-02: PATIENT role calling POST /qr/verify is rejected with 403 Forbidden (R6 #10)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f4-02'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const res = await transport.verifyQr(patient.accessToken, { token: qr.data.qrPayload });
      expect(res.status).toBe(403);
    });

    it('T2-F4-03: Pure Veterinarian (VETERINARY_MEDICINE) is rejected with 403 on verify and patient profile', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f4-03'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const vetDoc = await provisionSyntheticDoctor(transport, adminToken, registry, {
        fullName: 'Dr. Pure Vet',
        primarySpecialization: 'Veterinary Surgery',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        verified: true,
        facilityId: facility.id,
      });

      const verifyRes = await transport.verifyQr(vetDoc.accessToken, { token: qr.data.qrPayload });
      expect(verifyRes.status).toBe(403);

      const profRes = await transport.getDoctorPatientProfile(vetDoc.accessToken, patient.patientProfileId);
      expect(profRes.status).toBe(403);
    });

    it('T2-F4-04: Unverified (PENDING) human doctor is rejected with 403 on verify and patient profile', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f4-04'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const pendingDoc = await provisionSyntheticDoctor(transport, adminToken, registry, {
        fullName: 'Dr. Pending Verification',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        verified: false,
        facilityId: facility.id,
      });

      const verifyRes = await transport.verifyQr(pendingDoc.accessToken, { token: qr.data.qrPayload });
      expect(verifyRes.status).toBe(403);

      const profRes = await transport.getDoctorPatientProfile(
        pendingDoc.accessToken,
        patient.patientProfileId,
      );
      expect(profRes.status).toBe(403);
    });

    it('T2-F4-05: Verified human doctor with NO active facility is rejected with 403 on verify', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f4-05'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const noFacilityDoc = await provisionSyntheticDoctor(transport, adminToken, registry, {
        fullName: 'Dr. No Facility',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        verified: true,
        facilityId: undefined,
      });

      const verifyRes = await transport.verifyQr(noFacilityDoc.accessToken, { token: qr.data.qrPayload });
      expect(verifyRes.status).toBe(403);
    });

    it('T2-F4-06: Cross-patient consent grant is blocked (403) and timeline denies unconsented doctor (403)', async () => {
      const patientA = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f4-06-a'),
      });
      const patientB = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientB('t2-f4-06-b'),
      });

      const crossConsent = await transport.createConsent(patientB.accessToken, {
        patientId: patientA.patientProfileId,
        purpose: 'Unauthorized cross-patient consent attempt',
        authorizedDoctorId: verifiedDoctor.doctorProfileId,
      });
      expect(crossConsent.status).toBe(403);

      const timelineRes = await transport.getDoctorPatientTimeline(
        verifiedDoctor.accessToken,
        patientA.patientProfileId,
      );
      expect(timelineRes.status).toBe(403);
    });
  });

  // =========================================================================
  // F5 — Lifecycle, Error Handling, Timeouts & Public Hygiene
  // =========================================================================
  describe('F5: Lifecycle, Error Handling, Timeouts & Public Hygiene', () => {
    it('T2-F5-01: POST /qr/me/revoke with no active QR returns 404 Not Found', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f5-01'),
      });
      const res = await transport.revokeMyQr(patient.accessToken);
      expect(res.status).toBe(404);
    });

    it('T2-F5-02: Disabling QR sharing causes POST /qr/verify to reject active token as DISABLED', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f5-02'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      await transport.updateQrPreferences(patient.accessToken, { qrSharingEnabled: false });

      const verifyRes = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.data.isValid).toBe(false);
      expect(verifyRes.data.status).toBe('DISABLED');
      if (verifyRes.data.errorCode) {
        expect(verifyRes.data.errorCode).toBe('QR_SHARING_DISABLED');
      }
      expect(verifyRes.data.patient).toBeUndefined();
    });

    it('T2-F5-03: Boundary TTL check — valid just before expiry, EXPIRED at/after expiry (R6 #4)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f5-03'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      if (!transport.isContractMode) {
        expect(Date.parse(qr.data.expiresAt)).toBeGreaterThan(Date.parse(qr.data.issuedAt));
        return;
      }

      // 23h 59m 50s -> still valid
      await transport.advanceContractClockMs(24 * 60 * 60 * 1000 - 10_000);
      const justBefore = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(justBefore.status).toBe(200);
      expect(justBefore.data.isValid).toBe(true);

      // +15s -> past 24h TTL -> EXPIRED
      await transport.advanceContractClockMs(15_000);
      const afterExpiry = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(afterExpiry.status).toBe(200);
      expect(afterExpiry.data.isValid).toBe(false);
      expect(afterExpiry.data.status).toBe('EXPIRED');
    });

    it('T2-F5-04: Backend unavailable (503) returns structured error with zero stack traces or token leaks (R6 #15)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f5-04'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);
      const rawToken = extractOpaqueTokenFromCanonical(qr.data.qrPayload);

      if (!transport.isContractMode) {
        // In live mode, verify structured 404/400 error responses do not expose stack traces
        const errRes = await transport.verifyQr(verifiedDoctor.accessToken, { token: 'BAD-FORMAT' });
        expect(errRes.rawText).not.toMatch(/at\s+\w+\s+\(/);
        return;
      }

      await transport.setContractUnavailable(true);
      const res = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(res.status).toBe(503);
      expect(res.rawText).not.toContain(rawToken);
      expect(res.rawText).not.toMatch(/at\s+\w+\s+\(/);
    });

    it('T2-F5-05: Client AbortController timeout aborts POST /qr/verify cleanly without server disruption (R6 #14)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f5-05'),
      });
      const qr = await transport.ensureMyQr(patient.accessToken);

      const controller = new AbortController();
      controller.abort(new Error('Simulated network timeout'));
      await expect(
        transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload }, { signal: controller.signal }),
      ).rejects.toThrow();

      // Server remains healthy immediately after aborted request
      const followUp = await transport.verifyQr(verifiedDoctor.accessToken, { token: qr.data.qrPayload });
      expect(followUp.status).toBe(200);
      expect(followUp.data.isValid).toBe(true);
    });

    it('T2-F5-06: Patient cannot query admin scan-history endpoint (403) and admin history validates UUID (400)', async () => {
      const patient = await provisionSyntheticPatient(transport, registry, {
        spec: buildSyntheticPatientA('t2-f5-06'),
      });
      const forbiddenRes = await transport.getAdminAccessHistory(
        patient.accessToken,
        patient.patientProfileId,
      );
      expect(forbiddenRes.status).toBe(403);

      const badUuid = await transport.getAdminAccessHistory(adminToken, 'not-a-uuid');
      expect([400, 404]).toContain(badUuid.status);
    });
  });
});
