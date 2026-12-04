import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadTestMatrix, runHarness } from '../api_e2e_harness.mjs';
import { CliUsageError, filterMatrixCases, parseCliArgs } from '../lib/cli.mjs';
import { hasDoubleApiPrefix, normalizeApiEndpoint, normalizeBaseUrl } from '../lib/config.mjs';
import {
  createMinimalJpegBytes,
  createMinimalPdfBytes,
  createMinimalPngBytes,
  sha256Hex,
} from '../lib/fixtures.mjs';
import { extractPaginatedList, HttpClient } from '../lib/http_client.mjs';
import {
  buildSanitizedR1Report,
  formatR1Markdown,
  redactSecretsAndPii,
  redactString,
} from '../lib/sanitizer.mjs';
import { getImplementedRunnerIds } from '../lib/tiers.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const TEST_SCRATCH_ROOT = path.join(__dirname, '.scratch_test_output');

const REQUIRED_FEATURES = [
  'FEAT-VOL-PERSIST',
  'FEAT-AUTH-HARDEN',
  'FEAT-CAT-FILTER',
  'FEAT-DETAILS-ENRICH',
  'FEAT-PAT-CAT',
  'FEAT-DOC-MODELS-CAT',
  'FEAT-URL-BYTES',
  'FEAT-PAT-SCOPING',
  'FEAT-REMOVE-MOCKS-LISTS',
  'FEAT-DETAILS-METADATA',
  'FEAT-VIEWER-PDF-IMG',
  'FEAT-HISTORY-MODALS',
  'FEAT-UNIT-WIDGET-TESTS',
  'FEAT-E2E-SEC-DEVICE',
];

function createMockBackend({
  corruptDownloadByte = false,
  allowUnauthDoctor = false,
  coerceUploadCategory = false,
  referralsStatus = 200,
} = {}) {
  const PATIENT_A_ID = '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4';
  const PATIENT_B_ID = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
  const AUTH_DOC_USER = 'doc-auth-user-1';
  const AUTH_DOC_PROFILE = '11111111-2222-4333-8444-555555555555';
  const UNAUTH_DOC_USER = 'doc-unauth-user-2';
  const UNAUTH_DOC_PROFILE = '66666666-7777-4888-8999-000000000000';

  const TOKENS = {
    'eyJ.patientA.tok': { userId: 'pat-a-user', role: 'PATIENT', roles: ['PATIENT'], profileId: PATIENT_A_ID },
    'eyJ.patientB.tok': { userId: 'pat-b-user', role: 'PATIENT', roles: ['PATIENT'], profileId: PATIENT_B_ID },
    'eyJ.authDoc.tok': { userId: AUTH_DOC_USER, role: 'DOCTOR', roles: ['DOCTOR'], doctorProfileId: AUTH_DOC_PROFILE },
    'eyJ.unauthDoc.tok': { userId: UNAUTH_DOC_USER, role: 'DOCTOR', roles: ['DOCTOR'], doctorProfileId: UNAUTH_DOC_PROFILE },
  };

  const challenges = new Map();
  const records = [];
  const attachments = [];
  const fileBuffers = new Map();
  let seq = 1;

  function jsonRes(status, payload, extraHeaders = {}) {
    return new Response(JSON.stringify(payload), {
      status,
      headers: { 'Content-Type': 'application/json', ...extraHeaders },
    });
  }

  function okEnvelope(data, statusCode = 200, meta = undefined) {
    return jsonRes(statusCode, {
      success: true,
      statusCode,
      message: 'Operation executed successfully',
      data,
      meta: { timestamp: new Date().toISOString(), ...(meta || {}) },
    });
  }

  function errEnvelope(statusCode, message) {
    return jsonRes(statusCode, {
      success: false,
      statusCode,
      error: statusCode === 403 ? 'Forbidden' : statusCode === 401 ? 'Unauthorized' : 'Bad Request',
      message,
      meta: { timestamp: new Date().toISOString() },
    });
  }

  function authFromHeaders(headers) {
    const raw = headers instanceof Headers ? headers.get('authorization') : headers?.Authorization || headers?.authorization;
    if (!raw || !raw.startsWith('Bearer ')) return null;
    const token = raw.slice('Bearer '.length).trim();
    return TOKENS[token] || null;
  }

  function nextUuid() {
    const n = String(seq++).padStart(12, '0');
    return `12345678-1234-4123-8123-${n}`;
  }

  async function mockFetch(urlStr, init = {}) {
    const u = new URL(urlStr);
    const p = u.pathname;
    const method = (init.method || 'GET').toUpperCase();
    const caller = authFromHeaders(init.headers);

    if (p === '/api/v1/auth/otp/request' && method === 'POST') {
      const body = JSON.parse(init.body);
      const cid = nextUuid();
      challenges.set(cid, body.phone);
      return okEnvelope({ challengeId: cid, message: 'OTP sent' }, 200);
    }

    if (p === '/api/v1/auth/otp/verify' && method === 'POST') {
      const body = JSON.parse(init.body);
      const phone = body.phone || challenges.get(body.challengeId);
      if (phone === '+16505550004') {
        return okEnvelope({ accessToken: 'eyJ.patientA.tok', refreshToken: 'eyJ.refA.tok', user: { id: 'pat-a-user', roles: ['PATIENT'] }, roles: ['PATIENT'] });
      }
      if (phone === '+16505559102') {
        return okEnvelope({ accessToken: 'eyJ.patientB.tok', refreshToken: 'eyJ.refB.tok', user: { id: 'pat-b-user', roles: ['PATIENT'] }, roles: ['PATIENT'] });
      }
      if (phone === '+16505550003') {
        return okEnvelope({
          accessToken: 'eyJ.authDoc.tok',
          refreshToken: 'eyJ.refD1.tok',
          user: { id: AUTH_DOC_USER, roles: ['DOCTOR'] },
          roles: ['DOCTOR'],
          doctorProfile: { id: AUTH_DOC_PROFILE, clinicalPracticeType: 'HUMAN_HEALTHCARE' },
        });
      }
      if (phone === '+16505553388') {
        return okEnvelope({
          accessToken: 'eyJ.unauthDoc.tok',
          refreshToken: 'eyJ.refD2.tok',
          user: { id: UNAUTH_DOC_USER, roles: ['DOCTOR'] },
          roles: ['DOCTOR'],
          doctorProfile: { id: UNAUTH_DOC_PROFILE, clinicalPracticeType: 'HUMAN_HEALTHCARE' },
        });
      }
      return errEnvelope(404, 'Unknown test phone');
    }

    if (!caller) {
      return errEnvelope(401, 'Unauthorized');
    }

    if (p === '/api/v1/patients/me' && method === 'GET') {
      if (caller.role !== 'PATIENT') return errEnvelope(403, 'Forbidden');
      return okEnvelope({ id: caller.profileId, userId: caller.userId });
    }

    // Upload record + file
    if ((p === '/api/v1/records/upload' || p === '/api/v1/medical-records/upload') && method === 'POST') {
      const form = init.body;
      const file = form.get('file');
      const buf = Buffer.from(await file.arrayBuffer());
      if (buf.length < 4) return errEnvelope(400, 'Uploaded file is empty or corrupted');
      const rawCat = String(form.get('category') || 'GENERAL_MEDICAL').toUpperCase();
      const persistedCat = coerceUploadCategory
        ? (['GENERAL_MEDICAL', 'DENTAL', 'VISION'].includes(rawCat) ? rawCat : 'GENERAL_MEDICAL')
        : rawCat;
      const recId = nextUuid();
      const attId = nextUuid();
      const ext = path.extname(file.name) || '.pdf';
      const storedName = `att-${caller.profileId}-${Date.now()}-${seq}${ext}`;
      const storageUrl = `/api/v1/attachments/file/${storedName}`;
      fileBuffers.set(storedName, { buf, ownerId: caller.profileId, mimeType: file.type || 'application/pdf' });

      const att = {
        id: attId,
        medicalRecordId: recId,
        patientProfileId: caller.profileId,
        fileName: storedName,
        originalName: file.name,
        fileSize: buf.length,
        mimeType: file.type || 'application/pdf',
        category: String(form.get('fileCategory') || 'PDF').toUpperCase(),
        storageKey: `attachments/${storedName}`,
        storageUrl,
        createdAt: new Date().toISOString(),
        uploadedAt: new Date().toISOString(),
      };
      attachments.push(att);

      const rec = {
        id: recId,
        patientProfileId: caller.profileId,
        title: String(form.get('title') || 'Uploaded Record'),
        category: persistedCat,
        subCategory: persistedCat,
        status: 'FINAL',
        encounters: [],
        diagnoses: [],
        vitalSigns: [],
        procedures: [],
        addenda: [],
        attachments: [att],
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
      };
      records.push(rec);
      return okEnvelope(rec, 201);
    }

    if ((p === '/api/v1/records' || p === '/api/v1/medical-records') && method === 'POST') {
      const body = JSON.parse(init.body);
      const rec = {
        id: nextUuid(),
        patientProfileId: caller.profileId,
        title: body.title,
        category: body.category || 'GENERAL_MEDICAL',
        subCategory: null,
        status: 'FINAL',
        encounters: [],
        diagnoses: [],
        vitalSigns: [],
        procedures: [],
        addenda: [],
        attachments: [],
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
      };
      records.push(rec);
      return okEnvelope(rec, 201);
    }

    if (p === '/api/v1/attachments' && method === 'POST') {
      const form = init.body;
      const file = form.get('file');
      const buf = Buffer.from(await file.arrayBuffer());
      if (buf.length < 4) return errEnvelope(400, 'Uploaded file is empty or corrupted');
      const ascii4 = buf.subarray(0, 4).toString('ascii');
      const isPng = buf.length >= 12 && buf[0] === 0x89 && buf[1] === 0x50;
      const isJpg = buf.length >= 12 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff;
      if (ascii4 !== '%PDF' && !isPng && !isJpg) {
        return errEnvelope(400, 'File contents do not match a valid document or image format');
      }
      const attId = nextUuid();
      const ext = path.extname(file.name) || '.png';
      const storedName = `att-${caller.profileId}-${Date.now()}-${seq}${ext}`;
      const storageUrl = `/api/v1/attachments/file/${storedName}`;
      fileBuffers.set(storedName, { buf, ownerId: caller.profileId, mimeType: file.type || 'image/png' });
      const att = {
        id: attId,
        medicalRecordId: null,
        patientProfileId: caller.profileId,
        fileName: storedName,
        originalName: file.name,
        fileSize: buf.length,
        mimeType: file.type || 'image/png',
        category: String(form.get('category') || 'IMAGE').toUpperCase(),
        storageKey: `attachments/${storedName}`,
        storageUrl,
        createdAt: new Date().toISOString(),
        uploadedAt: new Date().toISOString(),
      };
      attachments.push(att);
      return okEnvelope(att, 201);
    }

    if ((p === '/api/v1/records' || p === '/api/v1/medical-records') && method === 'GET') {
      const cat = u.searchParams.get('category');
      let own = records.filter((r) => r.patientProfileId === caller.profileId);
      if (cat) {
        const upper = cat.toUpperCase();
        own = own.filter((r) => String(r.category).toUpperCase() === upper);
      }
      return okEnvelope(own);
    }

    if ((p === '/api/v1/records/timeline' || p === '/api/v1/medical-records/timeline') && method === 'GET') {
      const ownRecs = records.filter((r) => r.patientProfileId === caller.profileId);
      return okEnvelope(ownRecs.map((r) => ({ id: r.id, eventType: 'MEDICAL_RECORD', title: r.title, date: r.createdAt })));
    }

    // Attachment stream
    if (p.startsWith('/api/v1/attachments/file/') && method === 'GET') {
      const filename = decodeURIComponent(p.slice('/api/v1/attachments/file/'.length));
      if (!/^att-[a-zA-Z0-9_.-]+$/i.test(filename) || filename.includes('..')) {
        return errEnvelope(400, 'Invalid filename format');
      }
      const entry = fileBuffers.get(filename);
      const uuidMatch = filename.match(/^att-([0-9a-f-]{36})-/i);
      const targetProfile = entry?.ownerId || uuidMatch?.[1];
      if (caller.role === 'PATIENT' && targetProfile !== caller.profileId) {
        return errEnvelope(403, 'Access denied');
      }
      if (caller.role === 'DOCTOR' && caller.userId === UNAUTH_DOC_USER && !allowUnauthDoctor) {
        return errEnvelope(403, 'Access denied');
      }
      if (!entry) {
        return errEnvelope(404, 'Attachment file not found');
      }
      let outBuf = entry.buf;
      if (corruptDownloadByte) {
        outBuf = Buffer.from(outBuf);
        outBuf[outBuf.length - 1] ^= 0xff;
      }
      return new Response(outBuf, {
        status: 200,
        headers: {
          'Content-Type': entry.mimeType,
          'Cache-Control': 'private, no-store, max-age=0, must-revalidate',
          'X-Content-Type-Options': 'nosniff',
        },
      });
    }

    const dlUrlMatch = p.match(/^\/api\/v1\/attachments\/([^/]+)\/download-url$/);
    if (dlUrlMatch && method === 'GET') {
      if (caller.userId === UNAUTH_DOC_USER && !allowUnauthDoctor) {
        return errEnvelope(403, 'Access denied');
      }
      const att = attachments.find((a) => a.id === dlUrlMatch[1]);
      if (!att) return errEnvelope(404, 'Not found');
      return okEnvelope({ downloadUrl: att.storageUrl, expiresInSeconds: 900 });
    }

    // Direct record / addenda / share
    const recDetailMatch = p.match(/^\/api\/v1\/(?:medical-records|records)\/([^/]+)$/);
    if (recDetailMatch && method === 'GET') {
      const rec = records.find((r) => r.id === recDetailMatch[1]);
      if (!rec) return errEnvelope(404, 'Not found');
      if (caller.role === 'PATIENT' && rec.patientProfileId !== caller.profileId) return errEnvelope(403, 'Forbidden');
      if (caller.userId === UNAUTH_DOC_USER && !allowUnauthDoctor) return errEnvelope(403, 'Forbidden');
      return okEnvelope(rec);
    }

    const addendaMatch = p.match(/^\/api\/v1\/(?:medical-records|records)\/([^/]+)\/addenda$/);
    if (addendaMatch) {
      if (method === 'POST') {
        const body = JSON.parse(init.body || '{}');
        const allowedAddendumKeys = new Set(['addendumNotes', 'reason']);
        for (const k of Object.keys(body)) {
          if (!allowedAddendumKeys.has(k)) {
            return errEnvelope(400, `property ${k} should not exist`);
          }
        }
        if (typeof body.addendumNotes !== 'string' || !body.addendumNotes.trim()) {
          return errEnvelope(400, 'addendumNotes must not be empty');
        }
        if (body.reason !== undefined && typeof body.reason !== 'string') {
          return errEnvelope(400, 'reason must be a string');
        }
        if (caller.userId === UNAUTH_DOC_USER && !allowUnauthDoctor) return errEnvelope(403, 'Forbidden');
        const rec = records.find((r) => r.id === addendaMatch[1]);
        if (!rec) return errEnvelope(404, 'Not found');
        const item = {
          id: nextUuid(),
          addendumNotes: body.addendumNotes,
          ...(body.reason !== undefined ? { reason: body.reason } : {}),
          createdAt: new Date().toISOString(),
        };
        rec.addenda.push(item);
        return okEnvelope(item, 201);
      }
      if (caller.userId === UNAUTH_DOC_USER && !allowUnauthDoctor) return errEnvelope(403, 'Forbidden');
      const rec = records.find((r) => r.id === addendaMatch[1]);
      if (!rec) return errEnvelope(404, 'Not found');
      if (method === 'GET') return okEnvelope(rec.addenda);
    }

    const shareMatch = p.match(/^\/api\/v1\/(?:medical-records|records)\/([^/]+)\/share$/);
    if (shareMatch && method === 'POST') {
      const body = JSON.parse(init.body || '{}');
      const allowedShareKeys = new Set(['recipientType', 'recipientTarget', 'purpose', 'expiryHours']);
      for (const k of Object.keys(body)) {
        if (!allowedShareKeys.has(k)) {
          return errEnvelope(400, `property ${k} should not exist`);
        }
      }
      if (typeof body.recipientType !== 'string' || !body.recipientType.trim()) {
        return errEnvelope(400, 'recipientType must be a non-empty string');
      }
      if (typeof body.recipientTarget !== 'string' || !body.recipientTarget.trim()) {
        return errEnvelope(400, 'recipientTarget must be a non-empty string');
      }
      if (typeof body.purpose !== 'string' || !body.purpose.trim()) {
        return errEnvelope(400, 'purpose must be a non-empty string');
      }
      if (body.expiryHours !== undefined && (typeof body.expiryHours !== 'number' || Number.isNaN(body.expiryHours))) {
        return errEnvelope(400, 'expiryHours must be a number');
      }
      if (caller.userId === UNAUTH_DOC_USER && !allowUnauthDoctor) return errEnvelope(403, 'Forbidden');
      return okEnvelope({ shareToken: 'mock-crypto-share-token-abc123' }, 201);
    }

    // Doctor endpoints
    if (p === '/api/v1/doctors/patients' && method === 'GET') {
      if (caller.userId === UNAUTH_DOC_USER) return okEnvelope([], 200, { totalItems: 0, page: 1, limit: 20 });
      return okEnvelope(
        [{ id: PATIENT_A_ID, firstName: 'Jane', lastName: 'Doe', status: 'ACTIVE' }],
        200,
        { totalItems: 1, page: 1, limit: 20 },
      );
    }

    if ((p === '/api/v1/appointments/doctor/my-appointments' || p === '/api/v1/appointments/doctor/me') && method === 'GET') {
      if (!['DOCTOR', 'VETERINARIAN', 'DOCTOR_VET'].includes(caller.role)) {
        return errEnvelope(403, 'Forbidden');
      }
      const page = Number(u.searchParams.get('page') || 1);
      const limit = Number(u.searchParams.get('limit') || 10);
      return okEnvelope([], 200, { totalItems: 0, page, limit, totalPages: 1 });
    }

    if (p === '/api/v1/referrals' && method === 'GET') {
      if (referralsStatus !== 200) {
        return errEnvelope(referralsStatus, 'Referrals error');
      }
      return okEnvelope([], 200, { totalItems: 0, page: 1, limit: 10, totalPages: 1 });
    }

    if (p === '/api/v1/doctors/pets' && method === 'GET') {
      return errEnvelope(403, 'Clinical Safety Gate R1: Accredited veterinarians only');
    }

    const docPatMatch = p.match(/^\/api\/v1\/doctors\/patients\/([^/]+)(\/.*)?$/);
    if (docPatMatch) {
      const targetPid = docPatMatch[1];
      const sub = docPatMatch[2] || '';
      if (sub === '/pets') {
        return errEnvelope(403, 'Clinical Safety Gate R1: Accredited veterinarians only');
      }
      if (caller.userId === UNAUTH_DOC_USER && !allowUnauthDoctor) {
        return errEnvelope(403, 'Doctor not authorized for this patient');
      }
      if (targetPid !== PATIENT_A_ID) {
        return errEnvelope(403, 'Patient not authorized for this doctor');
      }
      if (!sub) {
        return okEnvelope({ id: PATIENT_A_ID, status: 'ACTIVE' });
      }
      if (sub === '/medical-records') {
        const cat = u.searchParams.get('category');
        const limit = Number(u.searchParams.get('limit') || 20);
        const page = Number(u.searchParams.get('page') || 1);
        const startDate = u.searchParams.get('startDate');
        const endDate = u.searchParams.get('endDate');

        if (cat && cat.toUpperCase() === 'PET') {
          return okEnvelope([], 200, { totalItems: 0, page, limit, totalPages: 1 });
        }

        let filtered = records.filter(
          (r) => r.patientProfileId === targetPid && String(r.category).toUpperCase() !== 'PET',
        );
        if (cat) {
          const upper = cat.toUpperCase();
          filtered = filtered.filter((r) => String(r.category).toUpperCase() === upper);
        }
        if (startDate && endDate && new Date(startDate) > new Date(endDate)) {
          filtered = [];
        }
        const totalItems = filtered.length;
        const start = (page - 1) * limit;
        const paged = filtered.slice(start, start + limit);
        return okEnvelope(paged, 200, {
          totalItems,
          page,
          limit,
          totalPages: Math.max(1, Math.ceil(totalItems / limit)),
        });
      }
      if (sub === '/medical-records/timeline') {
        const items = [
          ...records
            .filter((r) => r.patientProfileId === targetPid)
            .map((r) => ({ id: r.id, eventType: 'MEDICAL_RECORD', title: r.title, category: r.category, date: r.createdAt, details: r })),
          ...attachments
            .filter((a) => a.patientProfileId === targetPid && !a.medicalRecordId)
            .map((a) => ({ id: a.id, eventType: 'ATTACHMENT', title: a.originalName, category: a.category, date: a.createdAt, details: a })),
        ];
        return okEnvelope(items, 200, { totalItems: items.length, page: 1, limit: 100 });
      }
      if (sub === '/dental-records') {
        return okEnvelope(records.filter((r) => r.patientProfileId === targetPid && r.category === 'DENTAL'));
      }
      if (sub === '/vision-records') {
        return okEnvelope(records.filter((r) => r.patientProfileId === targetPid && r.category === 'VISION'));
      }
      if (sub === '/lab-results') {
        return okEnvelope(records.filter((r) => r.patientProfileId === targetPid && r.category === 'LAB_REPORT'));
      }
    }

    return errEnvelope(404, `Mock route not found: ${method} ${p}`);
  }

  return { fetch: mockFetch };
}

test('test_matrix.json satisfies 4-tier thresholds, unique IDs, all 14 features, and 100% API runner coverage', async () => {
  const matrix = await loadTestMatrix();
  assert.equal(matrix.track, 'CAREID-DOCTOR-HEALTH-RECORDS-017');
  assert.equal(matrix.cases.length, 95);

  const byTier = { 1: 0, 2: 0, 3: 0, 4: 0 };
  const tier1ByArea = {};
  const tier2ByArea = {};
  const ids = new Set();
  const coveredFeatures = new Set();

  for (const c of matrix.cases) {
    assert.equal(ids.has(c.id), false, `Duplicate case ID ${c.id}`);
    ids.add(c.id);
    assert.ok(['api', 'adb', 'both'].includes(c.surface), `Invalid surface on ${c.id}`);
    byTier[c.tier] += 1;
    if (c.tier === 1) tier1ByArea[c.featureArea] = (tier1ByArea[c.featureArea] || 0) + 1;
    if (c.tier === 2) tier2ByArea[c.featureArea] = (tier2ByArea[c.featureArea] || 0) + 1;
    for (const fid of c.featureIds) {
      coveredFeatures.add(fid);
    }
  }

  assert.equal(byTier[1], 40);
  assert.equal(byTier[2], 40);
  assert.equal(byTier[3], 10);
  assert.equal(byTier[4], 5);

  assert.equal(Object.keys(tier1ByArea).length, 8);
  assert.equal(Object.keys(tier2ByArea).length, 8);
  for (const count of Object.values(tier1ByArea)) assert.equal(count, 5);
  for (const count of Object.values(tier2ByArea)) assert.equal(count, 5);

  for (const reqFeat of REQUIRED_FEATURES) {
    assert.ok(coveredFeatures.has(reqFeat), `Missing coverage for ${reqFeat}`);
  }

  const implemented = new Set(getImplementedRunnerIds());
  for (const c of matrix.cases) {
    if (c.surface === 'api' || c.surface === 'both') {
      assert.ok(implemented.has(c.runnerId || c.id), `Missing API runner for ${c.id}`);
    }
  }
});

test('CLI parser and --dry-run execute with zero network calls', async () => {
  const parsed = parseCliArgs(['--dry-run', '--tier=2', '--base-url', 'http://localhost:3001', '--out-dir', 'D:\\tmp']);
  assert.equal(parsed.dryRun, true);
  assert.equal(parsed.tier, '2');
  assert.equal(parsed.baseUrl, 'http://localhost:3001');

  assert.throws(() => parseCliArgs(['--tier', '9']), CliUsageError);
  assert.throws(() => parseCliArgs(['--bogus-flag']), CliUsageError);

  let fetchCalls = 0;
  const output = [];
  const res = await runHarness({
    argv: ['--dry-run', '--tier', 'all'],
    fetchImpl: async () => {
      fetchCalls += 1;
      throw new Error('fetch should never be called during --dry-run');
    },
    stdout: (m) => output.push(m),
  });

  assert.equal(res.exitCode, 0);
  assert.equal(res.dryRun, true);
  assert.equal(res.selectedCount, 95);
  assert.equal(fetchCalls, 0);
  assert.ok(output.join('\n').includes('DRY-RUN'));
});

test('URL normalizer prevents /api/v1/api/v1 duplication across all input forms', () => {
  assert.equal(normalizeBaseUrl('http://localhost:3001/'), 'http://localhost:3001/api/v1');
  assert.equal(normalizeBaseUrl('http://localhost:3001/api/v1/'), 'http://localhost:3001/api/v1');
  assert.equal(normalizeBaseUrl('http://localhost:3001/api/v1/api/v1'), 'http://localhost:3001/api/v1');

  const urls = [
    normalizeApiEndpoint('http://localhost:3001/api/v1', '/api/v1/attachments/file/att-1.pdf'),
    normalizeApiEndpoint('http://localhost:3001', '/api/v1/attachments/file/att-1.pdf'),
    normalizeApiEndpoint('http://localhost:3001/api/v1/', 'attachments/file/att-1.pdf'),
    normalizeApiEndpoint('http://localhost:3001/api/v1', 'http://localhost:3001/api/v1/api/v1/attachments/file/att-1.pdf'),
  ];
  for (const u of urls) {
    assert.equal(hasDoubleApiPrefix(u), false);
    assert.equal(u, 'http://localhost:3001/api/v1/attachments/file/att-1.pdf');
  }
});

test('Envelope unwrapper handles PaginatedResponseDto meta.totalItems and /doctors/pets nested payload', () => {
  const std = extractPaginatedList({
    success: true,
    data: [{ id: 'r1' }, { id: 'r2' }],
    meta: { totalItems: 9, page: 1, limit: 2 },
  });
  assert.equal(std.items.length, 2);
  assert.equal(std.totalItems, 9);

  const pets = extractPaginatedList({
    success: true,
    data: { data: [{ id: 'pet1' }], total: 4, page: 1, limit: 20 },
    meta: { timestamp: '2026-12-01T00:00:00Z' },
  });
  assert.equal(pets.items.length, 1);
  assert.equal(pets.totalItems, 4);
});

test('Binary fixtures emit valid PDF/PNG/JPEG magic bytes and detect 1-byte SHA-256 tamper', () => {
  const pdf = createMinimalPdfBytes('UNIT-PDF');
  assert.equal(pdf.subarray(0, 5).toString('ascii'), '%PDF-');
  assert.ok(pdf.toString('ascii').includes('xref'));
  assert.ok(pdf.toString('ascii').includes('%%EOF'));

  const png = createMinimalPngBytes('UNIT-PNG');
  assert.deepEqual([...png.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  assert.ok(png.includes(Buffer.from('IHDR')));
  assert.ok(png.includes(Buffer.from('IDAT')));
  assert.ok(png.includes(Buffer.from('IEND')));

  const jpg = createMinimalJpegBytes('UNIT-JPG');
  assert.deepEqual([...jpg.subarray(0, 3)], [0xff, 0xd8, 0xff]);
  assert.deepEqual([...jpg.subarray(-2)], [0xff, 0xd9]);
  assert.ok(jpg.length >= 12);

  const tampered = Buffer.from(pdf);
  tampered[10] ^= 0x01;
  assert.notEqual(sha256Hex(pdf), sha256Hex(tampered));
});

test('Sanitizer strips JWTs, Bearer headers, E.164 phones, and clinical PII fields', () => {
  const jwt = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyMSJ9.abc123def456';
  const input = {
    accessToken: jwt,
    clinicalNotes: 'Patient reports chest pain',
    phone: '+16505550004',
    detail: `Auth header Bearer ${jwt} for +16505553388`,
    patientProfileId: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
  };
  const redacted = redactSecretsAndPii(input);
  const serialized = JSON.stringify(redacted);

  assert.equal(serialized.includes(jwt), false);
  assert.equal(serialized.includes('chest pain'), false);
  assert.equal(serialized.includes('+16505550004'), false);
  assert.equal(serialized.includes('+16505553388'), false);
  assert.equal(redacted.patientProfileId, '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4');

  const report = buildSanitizedR1Report({
    runMeta: { baseUrl: 'http://localhost:3001/api/v1', tier: 'all' },
    r1State: {
      patientIdentityParity: {
        patientAppProfileId: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
        doctorDirectoryProfileId: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
        idsMatch: true,
      },
      mappingDiscrepancies: [`Header leaked Bearer ${jwt}`],
    },
    results: [{ status: 'passed' }],
  });
  const md = formatR1Markdown(report);
  assert.equal(md.includes(jwt), false);
  assert.ok(md.includes('3896bc97-bd3b-40ae-80c1-0cc0455ca3a4'));
});

test('HttpClient caches persona sessions and issues only 1 otp/verify per persona', async () => {
  const backend = createMockBackend();
  const client = new HttpClient({ baseUrl: 'http://localhost:3001/api/v1', fetchImpl: backend.fetch });
  const persona = { key: 'patientA', phone: '+16505550004', role: 'PATIENT', otp: '123456' };

  const s1 = await client.authenticatePersona(persona);
  const s2 = await client.authenticatePersona(persona);
  assert.equal(s1.patientProfileId, '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4');
  assert.equal(s1.accessToken, s2.accessToken);
  assert.equal(client.otpVerifyCallCount, 1);
});

test('Full Tiers 1-4 harness executes offline against mocked backend and writes sanitized evidence', async (t) => {
  const outDir = path.join(TEST_SCRATCH_ROOT, `run-${Date.now()}`);
  t.after(async () => {
    await fs.rm(TEST_SCRATCH_ROOT, { recursive: true, force: true });
  });

  const backend = createMockBackend();
  const logs = [];
  const res = await runHarness({
    argv: ['--tier', 'all', '--base-url', 'http://localhost:3001/api/v1', '--out-dir', outDir],
    fetchImpl: backend.fetch,
    stdout: (m) => logs.push(m),
    stderr: (m) => logs.push(m),
    runTag: 'OFFLINE-MOCK-RUN',
  });

  const matrix = await loadTestMatrix();
  const expectedApiCount = matrix.cases.filter((c) => c.surface === 'api' || c.surface === 'both').length;
  const expectedAdbOnlyCount = matrix.cases.filter((c) => c.surface === 'adb').length;

  assert.equal(res.exitCode, 0, `Expected exit 0, got ${res.exitCode}: ${logs.join('\n')}`);
  assert.equal(res.summary.otpVerifyCalls, 4, 'Must authenticate 4 personas once each');
  assert.equal(res.summary.counts.failed, 0);
  assert.equal(res.summary.counts.executedApiCases, expectedApiCount);
  assert.equal(res.summary.counts.skippedAdbOnly, expectedAdbOnlyCount);

  const r1Json = await fs.readFile(path.join(outDir, 'r1_diagnostic_report.json'), 'utf8');
  const r1Md = await fs.readFile(path.join(outDir, 'r1_diagnostic_report.md'), 'utf8');
  const sumJson = await fs.readFile(path.join(outDir, 'api_e2e_summary.json'), 'utf8');

  assert.equal(r1Json.includes('eyJ.patientA'), false);
  assert.equal(r1Md.includes('eyJ.authDoc'), false);
  assert.equal(sumJson.includes('+16505550004'), false);
  assert.equal(JSON.parse(r1Json).overallStatus, 'PASS');
});

test('Harness catches SHA-256 mismatch and unauthorized 403 bypasses as failures', async (t) => {
  const outDir = path.join(TEST_SCRATCH_ROOT, `fail-${Date.now()}`);
  t.after(async () => {
    await fs.rm(TEST_SCRATCH_ROOT, { recursive: true, force: true });
  });

  const brokenBackend = createMockBackend({ corruptDownloadByte: true, allowUnauthDoctor: true });
  const res = await runHarness({
    argv: ['--tier', '1', '--out-dir', outDir],
    fetchImpl: brokenBackend.fetch,
    stdout: () => {},
    stderr: () => {},
    runTag: 'OFFLINE-FAIL-RUN',
  });

  assert.equal(res.exitCode, 1);
  assert.ok(res.summary.counts.failed > 0);
  const failedIds = new Set(
    res.summary.results.filter((r) => r.status === 'failed').map((r) => r.id),
  );
  assert.ok(failedIds.has('T1-F1-02'), 'Expected T1-F1-02 to catch SHA-256 mismatch');
  assert.ok(failedIds.has('T1-F2-03'), 'Expected T1-F2-03 to catch unauthDoctor 403 bypass');
});

test('Sanitizer hardening scrubs expanded clinical/PII keys, formatted/local phones, short JWTs, and depth > 20', () => {
  const shortJwt = 'eyJ.patientA.tok';
  let deep = { secretLeak: `Call 9876543210 with ${shortJwt}` };
  for (let i = 0; i < 23; i++) {
    deep = { nested: deep };
  }

  const input = {
    diagnoses: [{ code: 'J06.9', description: 'Acute URI secret' }],
    diagnosis: 'Hypertension secret',
    patientName: 'Jane Secret Doe',
    patient_name: 'Jane Underscore Doe',
    doctorName: 'Dr. Secret House',
    fileContent: 'RAW_PDF_SECRET_CONTENT',
    file_content: 'RAW_UNDERSCORE_CONTENT',
    clinical_notes: 'Confidential clinical note text',
    addendumNotes: 'Confidential addendum text',
    'X-Authorization': `Bearer ${shortJwt}`,
    'X-Api-Key': 'super-secret-api-key-12345',
    phoneList: [
      'Spaced E164: +1 650 555 0004',
      'Compact 10: 9876543210',
      'Dashed local: 650-555-0004',
      'Paren local: (650) 555-0004',
      'Compact 11: 09876543210',
      'Indian 5+5: 98765 43210',
      `Short JWT: ${shortJwt}`,
    ],
    deepTree: deep,
    safeUuid: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
    safeTimestamp: '2026-12-01T13:28:16.123Z',
  };

  const redacted = redactSecretsAndPii(input);
  const serialized = JSON.stringify(redacted);

  for (const forbiddenNeedle of [
    'Acute URI secret',
    'Hypertension secret',
    'Jane Secret Doe',
    'Jane Underscore Doe',
    'Dr. Secret House',
    'RAW_PDF_SECRET_CONTENT',
    'RAW_UNDERSCORE_CONTENT',
    'Confidential clinical note text',
    'Confidential addendum text',
    'super-secret-api-key-12345',
    '+1 650 555 0004',
    '9876543210',
    '650-555-0004',
    '(650) 555-0004',
    '09876543210',
    '98765 43210',
    shortJwt,
    'secretLeak',
  ]) {
    assert.equal(serialized.includes(forbiddenNeedle), false, `Sanitizer leaked '${forbiddenNeedle}'`);
  }

  assert.equal(redacted.safeUuid, '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4');
  assert.equal(redacted.safeTimestamp, '2026-12-01T13:28:16.123Z');
  assert.ok(serialized.includes('[REDACTED_MAX_DEPTH]'), 'Expected [REDACTED_MAX_DEPTH] sentinel at depth > 20');
  assert.equal(redactString('Call 98765 43210 or +1 650 555 0004'), 'Call [REDACTED_PHONE] or [REDACTED_PHONE]');

  const md = formatR1Markdown({
    generatedAt: '2026-12-01T13:28:16Z',
    baseUrl: 'http://localhost:3001/api/v1',
    overallStatus: 'PASS',
    redactionApplied: true,
    patientIdentityParity: {
      patientAppProfileId: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
      doctorDirectoryProfileId: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
      idsMatch: true,
    },
    attachments: [],
    accessControlMatrix: [],
    mappingDiscrepancies: [
      `Leaked ${shortJwt} and phone (650) 555-0004 and 9876543210`,
    ],
  });
  assert.equal(md.includes(shortJwt), false);
  assert.equal(md.includes('(650) 555-0004'), false);
  assert.equal(md.includes('9876543210'), false);
});

test('URL normalizer strips query/hash on baseUrl and ignores query strings in hasDoubleApiPrefix', () => {
  assert.equal(
    normalizeBaseUrl('http://localhost:3001/api/v1?foo=bar'),
    'http://localhost:3001/api/v1',
  );
  assert.equal(
    normalizeBaseUrl('http://localhost:3001?foo=bar#hash'),
    'http://localhost:3001/api/v1',
  );
  assert.equal(
    normalizeBaseUrl('http://localhost:3001/api/v1/api/v1/?foo=bar#hash'),
    'http://localhost:3001/api/v1',
  );
  assert.equal(
    hasDoubleApiPrefix('http://localhost:3001/api/v1/attachments/file/x.pdf?redirect=/api/v1/api/v1/y'),
    false,
  );
  assert.equal(
    hasDoubleApiPrefix('http://localhost:3001/api/v1/api/v1/attachments/file/x.pdf?redirect=1'),
    true,
  );
});

test('Contract regression guards catch category coercion, /referrals 404, and non-whitelisted DTO payloads', async (t) => {
  const outDir = path.join(TEST_SCRATCH_ROOT, `contract-reg-${Date.now()}`);
  t.after(async () => {
    await fs.rm(TEST_SCRATCH_ROOT, { recursive: true, force: true });
  });

  const brokenBackend = createMockBackend({ coerceUploadCategory: true, referralsStatus: 404 });
  const res = await runHarness({
    argv: ['--tier', '1', '--out-dir', outDir],
    fetchImpl: brokenBackend.fetch,
    stdout: () => {},
    stderr: () => {},
    runTag: 'OFFLINE-CONTRACT-REG',
  });

  assert.equal(res.exitCode, 1);
  const failedIds = new Set(
    res.summary.results.filter((r) => r.status === 'failed').map((r) => r.id),
  );
  assert.ok(failedIds.has('T1-F3-05'), 'Expected T1-F3-05 to fail when upload coerces categories');
  assert.ok(failedIds.has('T1-F8-05'), 'Expected T1-F8-05 to fail when GET /referrals returns 404');

  // Verify mock backend enforces NestJS global ValidationPipe DTO rules & removed /doctors/appointments
  const strictBackend = createMockBackend();
  const client = new HttpClient({ baseUrl: 'http://localhost:3001/api/v1', fetchImpl: strictBackend.fetch });
  const patSession = await client.authenticatePersona({
    key: 'patientA',
    phone: '+16505550004',
    role: 'PATIENT',
    otp: '123456',
  });
  const docSession = await client.authenticatePersona({
    key: 'authDoctor',
    phone: '+16505550003',
    role: 'DOCTOR',
    otp: '123456',
  });
  const unauthDocSession = await client.authenticatePersona({
    key: 'unauthDoctor',
    phone: '+16505553388',
    role: 'DOCTOR',
    otp: '123456',
  });

  const rec = await client.requestJson('POST', '/records', {
    token: patSession.accessToken,
    body: { title: 'DTO Validation Check', category: 'GENERAL_MEDICAL' },
  });
  assert.equal(rec.status, 201);

  const legacyShareAuth = await client.requestJson('POST', `/medical-records/${rec.data.id}/share`, {
    token: docSession.accessToken,
    body: { purpose: 'CONSULTATION', expiresInHours: 24 },
  });
  assert.equal(legacyShareAuth.status, 400, 'Mock must reject non-whitelisted expiresInHours with 400');

  const legacyShareUnauth = await client.requestJson('POST', `/medical-records/${rec.data.id}/share`, {
    token: unauthDocSession.accessToken,
    body: { purpose: 'IDOR_TEST', expiresInHours: 1 },
  });
  assert.equal(legacyShareUnauth.status, 400, 'DTO 400 validation must run before 403 auth check');

  const bogusAddendum = await client.requestJson('POST', `/medical-records/${rec.data.id}/addenda`, {
    token: docSession.accessToken,
    body: { addendumNotes: 'Valid note', unexpectedField: 'should fail' },
  });
  assert.equal(bogusAddendum.status, 400, 'Mock must reject non-whitelisted addendum property with 400');

  const oldApptRoute = await client.requestJson('GET', '/doctors/appointments', {
    token: docSession.accessToken,
  });
  assert.equal(oldApptRoute.status, 404, 'Legacy /doctors/appointments route must not exist');

  const newApptRoute = await client.requestJson('GET', '/appointments/doctor/my-appointments', {
    token: docSession.accessToken,
    query: { page: 1, limit: 10 },
  });
  assert.equal(newApptRoute.status, 200);
});
