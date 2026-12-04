import assert from 'node:assert/strict';
import { hasDoubleApiPrefix, normalizeApiEndpoint, normalizeBaseUrl } from './config.mjs';
import {
  createCorruptedBytes,
  createMinimalJpegBytes,
  createMinimalPdfBytes,
  createMinimalPngBytes,
  sha256Hex,
} from './fixtures.mjs';
import { extractPaginatedList } from './http_client.mjs';
import { buildSanitizedR1Report, redactString } from './sanitizer.mjs';

function extractFilenameFromStorageUrl(storageUrl, fallbackFileName) {
  if (storageUrl) {
    const clean = String(storageUrl).split('?')[0];
    const parts = clean.split('/').filter(Boolean);
    if (parts.length > 0) {
      return parts[parts.length - 1];
    }
  }
  return fallbackFileName;
}

export function createRunContext({ client, config, runTag }) {
  const tag = runTag || `E2E-${Date.now()}`;
  const ctx = {
    client,
    config,
    runTag: tag,
    sessions: {},
    fixtures: {
      pdf: null,
      png: null,
      jpeg: null,
      dentalRecords: [],
      visionRecord: null,
      minimalRecord: null,
      richRecord: null,
      clinicalNoteRecord: null,
      labRecord: null,
    },
    r1State: {
      patientIdentityParity: {
        patientAppProfileId: null,
        doctorDirectoryProfileId: null,
        idsMatch: false,
      },
      records: [],
      attachments: [],
      accessControlMatrix: [],
      mappingDiscrepancies: [],
    },
    async getSession(key) {
      if (!ctx.sessions[key]) {
        const persona = ctx.config.personas[key];
        if (!persona) {
          throw new Error(`Unknown persona key: ${key}`);
        }
        ctx.sessions[key] = await ctx.client.authenticatePersona(persona);
      }
      return ctx.sessions[key];
    },
    recordAccessDecision({ actor, endpoint, httpStatus, expectedStatuses }) {
      const allowed = httpStatus >= 200 && httpStatus < 300;
      const decision = allowed ? 'ALLOW' : `DENY_${httpStatus}`;
      const expected = expectedStatuses.join('|');
      const passed = expectedStatuses.includes(httpStatus);
      ctx.r1State.accessControlMatrix.push({
        actor,
        endpoint,
        httpStatus,
        decision,
        expectedDecision: expected,
        passed,
      });
      return passed;
    },
    async ensurePdfFixture() {
      if (ctx.fixtures.pdf) return ctx.fixtures.pdf;
      const patientA = await ctx.getSession('patientA');
      const buf = createMinimalPdfBytes(`${ctx.runTag}-PDF`);
      const sourceSha256 = sha256Hex(buf);
      const res = await ctx.client.uploadMultipart('/records/upload', {
        token: patientA.accessToken,
        fields: {
          category: 'GENERAL_MEDICAL',
          title: `E2E Parity PDF ${ctx.runTag}`,
          notes: 'Automated E2E verification PDF fixture',
          facilityName: 'CAREID Integration Clinic',
          doctorName: 'Dr. Sarah Jenkins',
          fileCategory: 'PDF',
        },
        fileBuffer: buf,
        fileName: `parity-${ctx.runTag}.pdf`,
        mimeType: 'application/pdf',
      });
      assert.equal(res.status, 201, `PDF upload expected 201, got ${res.status}: ${JSON.stringify(res.raw)}`);
      const att = res.data?.attachments?.[0];
      assert.ok(att?.id && att?.storageUrl, 'PDF upload response missing attachment id or storageUrl');
      const fileName = att.fileName || extractFilenameFromStorageUrl(att.storageUrl);
      ctx.fixtures.pdf = {
        record: res.data,
        recordId: res.data.id,
        attachment: att,
        attachmentId: att.id,
        fileName,
        storageUrl: att.storageUrl,
        sourceBytes: buf,
        sourceSha256,
        mimeType: att.mimeType || 'application/pdf',
      };
      ctx.r1State.records.push({
        recordId: res.data.id,
        category: res.data.category,
        subCategory: res.data.subCategory || null,
        status: res.data.status || 'FINAL',
        createdAt: res.data.createdAt || new Date().toISOString(),
        attachmentCount: (res.data.attachments || []).length,
        hasAddendaArray: Array.isArray(res.data.addenda),
      });
      return ctx.fixtures.pdf;
    },
    async ensurePngFixture() {
      if (ctx.fixtures.png) return ctx.fixtures.png;
      const patientA = await ctx.getSession('patientA');
      const buf = createMinimalPngBytes(`${ctx.runTag}-PNG`);
      const sourceSha256 = sha256Hex(buf);
      const res = await ctx.client.uploadMultipart('/attachments', {
        token: patientA.accessToken,
        fields: {
          category: 'IMAGE',
          patientProfileId: patientA.patientProfileId,
        },
        fileBuffer: buf,
        fileName: `parity-${ctx.runTag}.png`,
        mimeType: 'image/png',
      });
      assert.equal(res.status, 201, `PNG upload expected 201, got ${res.status}: ${JSON.stringify(res.raw)}`);
      const att = res.data;
      assert.ok(att?.id && att?.storageUrl, 'PNG upload response missing attachment id or storageUrl');
      const fileName = att.fileName || extractFilenameFromStorageUrl(att.storageUrl);
      ctx.fixtures.png = {
        attachment: att,
        attachmentId: att.id,
        fileName,
        storageUrl: att.storageUrl,
        sourceBytes: buf,
        sourceSha256,
        mimeType: att.mimeType || 'image/png',
      };
      return ctx.fixtures.png;
    },
    async ensureJpegFixture() {
      if (ctx.fixtures.jpeg) return ctx.fixtures.jpeg;
      const patientA = await ctx.getSession('patientA');
      const buf = createMinimalJpegBytes(`${ctx.runTag}-JPG`);
      const sourceSha256 = sha256Hex(buf);
      const res = await ctx.client.uploadMultipart('/records/upload', {
        token: patientA.accessToken,
        fields: {
          category: 'GENERAL_MEDICAL',
          title: `E2E Parity JPEG ${ctx.runTag}`,
          fileCategory: 'IMAGE',
        },
        fileBuffer: buf,
        fileName: `parity-${ctx.runTag}.jpg`,
        mimeType: 'image/jpeg',
      });
      assert.equal(res.status, 201, `JPEG upload expected 201, got ${res.status}: ${JSON.stringify(res.raw)}`);
      const att = res.data?.attachments?.[0];
      assert.ok(att?.id && att?.storageUrl, 'JPEG upload response missing attachment id or storageUrl');
      const fileName = att.fileName || extractFilenameFromStorageUrl(att.storageUrl);
      ctx.fixtures.jpeg = {
        record: res.data,
        recordId: res.data.id,
        attachment: att,
        attachmentId: att.id,
        fileName,
        storageUrl: att.storageUrl,
        sourceBytes: buf,
        sourceSha256,
        mimeType: att.mimeType || 'image/jpeg',
      };
      return ctx.fixtures.jpeg;
    },
    async ensureDentalRecords(minCount = 3) {
      const patientA = await ctx.getSession('patientA');
      const authDoctor = await ctx.getSession('authDoctor');
      const existingRes = await ctx.client.requestJson(
        'GET',
        `/doctors/patients/${patientA.patientProfileId}/medical-records`,
        {
          token: authDoctor.accessToken,
          query: { category: 'DENTAL', limit: 50, page: 1, includeArchived: true },
        },
      );
      const existing = extractPaginatedList(existingRes.raw);
      if (existing.items.length >= minCount) {
        ctx.fixtures.dentalRecords = existing.items;
        return ctx.fixtures.dentalRecords;
      }

      const needed = minCount - existing.items.length;
      const created = [...existing.items];
      for (let i = 0; i < needed; i++) {
        const pdf = createMinimalPdfBytes(`${ctx.runTag}-DENTAL-${i + 1}`);
        const up = await ctx.client.uploadMultipart('/records/upload', {
          token: patientA.accessToken,
          fields: {
            category: 'DENTAL',
            title: `E2E Dental Upload ${ctx.runTag} #${i + 1}`,
            fileCategory: 'PDF',
          },
          fileBuffer: pdf,
          fileName: `dental-${ctx.runTag}-${i + 1}.pdf`,
          mimeType: 'application/pdf',
        });
        assert.equal(up.status, 201, `Dental upload #${i + 1} failed: ${up.status}`);
        created.push(up.data);
      }
      ctx.fixtures.dentalRecords = created;
      return created;
    },
    async ensureVisionRecord() {
      if (ctx.fixtures.visionRecord) return ctx.fixtures.visionRecord;
      const patientA = await ctx.getSession('patientA');
      const pdf = createMinimalPdfBytes(`${ctx.runTag}-VISION`);
      const up = await ctx.client.uploadMultipart('/records/upload', {
        token: patientA.accessToken,
        fields: {
          category: 'VISION',
          title: `E2E Vision Exam ${ctx.runTag}`,
          fileCategory: 'PDF',
        },
        fileBuffer: pdf,
        fileName: `vision-${ctx.runTag}.pdf`,
        mimeType: 'application/pdf',
      });
      assert.equal(up.status, 201, `Vision upload failed: ${up.status}`);
      ctx.fixtures.visionRecord = up.data;
      return up.data;
    },
    async ensureMinimalRecord() {
      if (ctx.fixtures.minimalRecord) return ctx.fixtures.minimalRecord;
      const patientA = await ctx.getSession('patientA');
      const res = await ctx.client.requestJson('POST', '/records', {
        token: patientA.accessToken,
        body: {
          title: `E2E Minimal Record ${ctx.runTag}`,
          category: 'GENERAL_MEDICAL',
        },
      });
      assert.equal(res.status, 201, `Minimal record create expected 201, got ${res.status}`);
      ctx.fixtures.minimalRecord = res.data;
      return res.data;
    },
    async verifyDoctorAttachmentParity(fixture, label) {
      const authDoctor = await ctx.getSession('authDoctor');
      const normalizedUrl = normalizeApiEndpoint(ctx.client.baseUrl, fixture.storageUrl);
      assert.equal(
        hasDoubleApiPrefix(normalizedUrl),
        false,
        `URL normalization produced duplicate /api/v1: ${normalizedUrl}`,
      );

      const dl = await ctx.client.getBytes(fixture.storageUrl, { token: authDoctor.accessToken });
      assert.equal(dl.status, 200, `${label} Doctor retrieval expected 200, got ${dl.status}`);
      assert.equal(
        dl.byteLength,
        fixture.sourceBytes.length,
        `${label} byteLength mismatch: got ${dl.byteLength}, expected ${fixture.sourceBytes.length}`,
      );
      assert.equal(
        dl.sha256,
        fixture.sourceSha256,
        `${label} SHA-256 mismatch: got ${dl.sha256}, expected ${fixture.sourceSha256}`,
      );

      ctx.r1State.attachments.push({
        attachmentId: fixture.attachmentId,
        medicalRecordId: fixture.recordId || null,
        category: fixture.attachment?.category || null,
        mimeType: fixture.mimeType,
        fileSize: fixture.sourceBytes.length,
        uploadTimestamp: fixture.attachment?.createdAt || new Date().toISOString(),
        storageUrlNormalized: normalizedUrl,
        hasDoubleApiPrefix: hasDoubleApiPrefix(normalizedUrl),
        sourceSha256: fixture.sourceSha256,
        downloadedSha256: dl.sha256,
        downloadedByteLength: dl.byteLength,
        sha256Match: dl.sha256 === fixture.sourceSha256,
        doctorRetrievalStatus: dl.status,
      });

      return dl;
    },
  };
  return ctx;
}

const CASE_RUNNERS = {
  // ─── TIER 1 ────────────────────────────────────────────────────────────────
  async 'T1-F1-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const dirRes = await ctx.client.requestJson('GET', '/doctors/patients', {
      token: authDoctor.accessToken,
      query: { page: 1, limit: 100 },
    });
    assert.equal(dirRes.status, 200, `Expected 200 on /doctors/patients, got ${dirRes.status}`);
    const { items } = extractPaginatedList(dirRes.raw);
    const match = items.find((p) => p.id === patientA.patientProfileId);
    assert.ok(
      match,
      `Patient A profileId ${patientA.patientProfileId} not found in Doctor authorized directory`,
    );
    ctx.r1State.patientIdentityParity = {
      patientAppProfileId: patientA.patientProfileId,
      doctorDirectoryProfileId: match.id,
      idsMatch: patientA.patientProfileId === match.id,
    };
    return `Matched patientProfileId ${match.id}`;
  },

  async 'T1-F1-02'(ctx) {
    const pdf = await ctx.ensurePdfFixture();
    const dl = await ctx.verifyDoctorAttachmentParity(pdf, 'T1-F1-02 PDF');
    assert.equal(dl.bytes.subarray(0, 4).toString('ascii'), '%PDF');
    return `PDF SHA-256 parity verified (${dl.sha256.slice(0, 12)}...)`;
  },

  async 'T1-F1-03'(ctx) {
    const png = await ctx.ensurePngFixture();
    const dl = await ctx.verifyDoctorAttachmentParity(png, 'T1-F1-03 PNG');
    assert.equal(dl.bytes[0], 0x89);
    assert.equal(dl.bytes[1], 0x50);
    return `PNG SHA-256 parity verified (${dl.sha256.slice(0, 12)}...)`;
  },

  async 'T1-F1-04'(ctx) {
    const jpeg = await ctx.ensureJpegFixture();
    const dl = await ctx.verifyDoctorAttachmentParity(jpeg, 'T1-F1-04 JPEG');
    assert.equal(dl.bytes[0], 0xff);
    assert.equal(dl.bytes[1], 0xd8);
    assert.equal(dl.bytes[2], 0xff);
    return `JPEG SHA-256 parity verified (${dl.sha256.slice(0, 12)}...)`;
  },

  async 'T1-F1-05'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();
    const png = await ctx.ensurePngFixture();

    const recRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100, includeArchived: true } },
    );
    assert.equal(recRes.status, 200);
    const { items: records } = extractPaginatedList(recRes.raw);
    assert.ok(
      records.some((r) => r.id === pdf.recordId),
      `Uploaded PDF record ${pdf.recordId} missing from doctor medical-records`,
    );

    const tlRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records/timeline`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100 } },
    );
    assert.equal(tlRes.status, 200);
    const { items: timeline } = extractPaginatedList(tlRes.raw);
    assert.ok(
      timeline.some((t) => t.id === pdf.recordId || t.details?.id === png.attachmentId),
      'Timeline missing uploaded record or unlinked attachment',
    );
    return `Verified medical-records (${records.length}) and timeline (${timeline.length})`;
  },

  async 'T1-F2-01'(ctx) {
    const patientB = await ctx.getSession('patientB');
    const patientA = await ctx.getSession('patientA');
    assert.notEqual(patientA.patientProfileId, patientB.patientProfileId);

    const pdf = await ctx.ensurePdfFixture();
    const png = await ctx.ensurePngFixture();

    const bRecs = await ctx.client.requestJson('GET', '/records', { token: patientB.accessToken });
    assert.equal(bRecs.status, 200);
    const bList = Array.isArray(bRecs.data) ? bRecs.data : extractPaginatedList(bRecs.raw).items;
    assert.equal(
      bList.some((r) => r.id === pdf.recordId),
      false,
      'Patient A record leaked into Patient B /records',
    );

    const bTimeline = await ctx.client.requestJson('GET', '/records/timeline', {
      token: patientB.accessToken,
    });
    assert.equal(bTimeline.status, 200);
    const tlList = Array.isArray(bTimeline.data)
      ? bTimeline.data
      : extractPaginatedList(bTimeline.raw).items;
    assert.equal(
      tlList.some((item) => item.id === pdf.recordId || item.details?.id === png.attachmentId),
      false,
      'Patient A record/attachment leaked into Patient B /records/timeline',
    );
    return 'Zero Patient A -> Patient B list/timeline leakage';
  },

  async 'T1-F2-02'(ctx) {
    const patientB = await ctx.getSession('patientB');
    const pdf = await ctx.ensurePdfFixture();

    const recAttempt = await ctx.client.requestJson('GET', `/records/${pdf.recordId}`, {
      token: patientB.accessToken,
    });
    const recOk = ctx.recordAccessDecision({
      actor: 'patientB',
      endpoint: `/records/${pdf.recordId}`,
      httpStatus: recAttempt.status,
      expectedStatuses: [403],
    });
    assert.ok(recOk, `Patient B GET /records/:id expected 403, got ${recAttempt.status}`);

    const fileAttempt = await ctx.client.getBytes(pdf.storageUrl, {
      token: patientB.accessToken,
    });
    const fileOk = ctx.recordAccessDecision({
      actor: 'patientB',
      endpoint: `/attachments/file/${pdf.fileName}`,
      httpStatus: fileAttempt.status,
      expectedStatuses: [403],
    });
    assert.ok(fileOk, `Patient B GET attachment expected 403, got ${fileAttempt.status}`);
    return 'Patient B blocked (403) on Patient A record and attachment';
  },

  async 'T1-F2-03'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const unauthDoctor = await ctx.getSession('unauthDoctor');
    const endpoints = [
      `/doctors/patients/${patientA.patientProfileId}`,
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      `/doctors/patients/${patientA.patientProfileId}/medical-records/timeline`,
      `/doctors/patients/${patientA.patientProfileId}/lab-results`,
      `/doctors/patients/${patientA.patientProfileId}/dental-records`,
      `/doctors/patients/${patientA.patientProfileId}/vision-records`,
    ];

    for (const ep of endpoints) {
      const res = await ctx.client.requestJson('GET', ep, { token: unauthDoctor.accessToken });
      const ok = ctx.recordAccessDecision({
        actor: 'unauthDoctor',
        endpoint: ep,
        httpStatus: res.status,
        expectedStatuses: [403],
      });
      assert.ok(ok, `unauthDoctor ${ep} expected 403, got ${res.status}`);
    }
    return `All ${endpoints.length} patient-scoped doctor endpoints returned 403 for unauthDoctor`;
  },

  async 'T1-F2-04'(ctx) {
    const unauthDoctor = await ctx.getSession('unauthDoctor');
    const pdf = await ctx.ensurePdfFixture();

    const recRes = await ctx.client.requestJson('GET', `/medical-records/${pdf.recordId}`, {
      token: unauthDoctor.accessToken,
    });
    assert.ok(
      ctx.recordAccessDecision({
        actor: 'unauthDoctor',
        endpoint: `/medical-records/${pdf.recordId}`,
        httpStatus: recRes.status,
        expectedStatuses: [403],
      }),
      `unauthDoctor /medical-records/:id expected 403, got ${recRes.status}`,
    );

    const fileRes = await ctx.client.getBytes(pdf.storageUrl, {
      token: unauthDoctor.accessToken,
    });
    assert.ok(
      ctx.recordAccessDecision({
        actor: 'unauthDoctor',
        endpoint: `/attachments/file/${pdf.fileName}`,
        httpStatus: fileRes.status,
        expectedStatuses: [403],
      }),
      `unauthDoctor /attachments/file/:filename expected 403, got ${fileRes.status}`,
    );

    const dlUrlRes = await ctx.client.requestJson(
      'GET',
      `/attachments/${pdf.attachmentId}/download-url`,
      { token: unauthDoctor.accessToken },
    );
    assert.ok(
      ctx.recordAccessDecision({
        actor: 'unauthDoctor',
        endpoint: `/attachments/${pdf.attachmentId}/download-url`,
        httpStatus: dlUrlRes.status,
        expectedStatuses: [403],
      }),
      `unauthDoctor /attachments/:id/download-url expected 403, got ${dlUrlRes.status}`,
    );
    return 'Direct record, file stream, and download-url all returned 403 for unauthDoctor';
  },

  async 'T1-F2-05'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');

    const patPets = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/pets`,
      { token: authDoctor.accessToken },
    );
    assert.ok(
      ctx.recordAccessDecision({
        actor: 'authDoctor(HUMAN)',
        endpoint: `/doctors/patients/${patientA.patientProfileId}/pets`,
        httpStatus: patPets.status,
        expectedStatuses: [403],
      }),
      `Human doctor /doctors/patients/:id/pets expected 403 (R1 gate), got ${patPets.status}`,
    );

    const dirPets = await ctx.client.requestJson('GET', '/doctors/pets', {
      token: authDoctor.accessToken,
    });
    assert.ok(
      ctx.recordAccessDecision({
        actor: 'authDoctor(HUMAN)',
        endpoint: '/doctors/pets',
        httpStatus: dirPets.status,
        expectedStatuses: [403],
      }),
      `Human doctor /doctors/pets expected 403 (R1 gate), got ${dirPets.status}`,
    );
    return 'Human doctor enforced 403 R1 Vet Gate on both /pets endpoints';
  },

  async 'T1-F3-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    await ctx.ensurePdfFixture();
    await ctx.ensureDentalRecords(1);

    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      {
        token: authDoctor.accessToken,
        query: { category: 'GENERAL_MEDICAL', limit: 50, page: 1, includeArchived: true },
      },
    );
    assert.equal(res.status, 200);
    const { items } = extractPaginatedList(res.raw);
    assert.ok(items.length >= 1, 'Expected >=1 GENERAL_MEDICAL record');
    for (const item of items) {
      const cat = String(item.category || '').toUpperCase();
      assert.notEqual(cat, 'DENTAL', 'DENTAL record leaked into GENERAL_MEDICAL filter');
      assert.notEqual(cat, 'VISION', 'VISION record leaked into GENERAL_MEDICAL filter');
    }
    return `GENERAL_MEDICAL returned ${items.length} scoped records`;
  },

  async 'T1-F3-02'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    await ctx.ensureDentalRecords(1);
    await ctx.ensureVisionRecord();

    const dentalRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { category: 'DENTAL', limit: 50, page: 1 } },
    );
    assert.equal(dentalRes.status, 200);
    const dentalItems = extractPaginatedList(dentalRes.raw).items;
    assert.ok(dentalItems.length >= 1, 'Expected >=1 DENTAL record');
    for (const r of dentalItems) {
      assert.equal(String(r.category).toUpperCase(), 'DENTAL');
    }

    const visionRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { category: 'VISION', limit: 50, page: 1 } },
    );
    assert.equal(visionRes.status, 200);
    const visionItems = extractPaginatedList(visionRes.raw).items;
    assert.ok(visionItems.length >= 1, 'Expected >=1 VISION record');
    for (const r of visionItems) {
      assert.equal(String(r.category).toUpperCase(), 'VISION');
    }

    const specDental = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/dental-records`,
      { token: authDoctor.accessToken },
    );
    const specVision = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/vision-records`,
      { token: authDoctor.accessToken },
    );
    assert.equal(specDental.status, 200);
    assert.equal(specVision.status, 200);
    return `DENTAL (${dentalItems.length}) and VISION (${visionItems.length}) scoped cleanly`;
  },

  async 'T1-F3-03'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');

    const noteRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { category: 'CLINICAL_NOTE', limit: 50, page: 1 } },
    );
    assert.equal(noteRes.status, 200, `CLINICAL_NOTE filter expected 200, got ${noteRes.status}`);

    const labFilterRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { category: 'LAB_REPORT', limit: 50, page: 1 } },
    );
    assert.equal(labFilterRes.status, 200, `LAB_REPORT filter expected 200, got ${labFilterRes.status}`);

    const labEndpointRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/lab-results`,
      { token: authDoctor.accessToken },
    );
    assert.equal(labEndpointRes.status, 200, `/lab-results expected 200, got ${labEndpointRes.status}`);
    return 'Clinical Notes and Lab Reports endpoints/filters returned 200 OK';
  },

  async 'T1-F3-04'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    await ctx.ensurePdfFixture();
    await ctx.ensureDentalRecords(3);

    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      {
        token: authDoctor.accessToken,
        query: { category: 'DENTAL', limit: 2, page: 1, includeArchived: true },
      },
    );
    assert.equal(res.status, 200);
    const { items, totalItems } = extractPaginatedList(res.raw);
    assert.equal(items.length, 2, `Expected exactly 2 DENTAL records for limit=2, got ${items.length}`);
    assert.ok(totalItems >= 3, `Expected meta.totalItems >= 3, got ${totalItems}`);
    for (const r of items) {
      assert.equal(String(r.category).toUpperCase(), 'DENTAL');
    }
    return `Pre-pagination DENTAL filter returned 2 of ${totalItems} records`;
  },

  async 'T1-F3-05'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = createMinimalPdfBytes(`${ctx.runTag}-CAT-ALIGN`);
    const humanCats = ['GENERAL_MEDICAL', 'DENTAL', 'VISION', 'CLINICAL_NOTE', 'LAB_REPORT'];
    const allCats = [...humanCats, 'PET'];
    const uploadedByCat = {};

    for (const cat of allCats) {
      const res = await ctx.client.uploadMultipart('/records/upload', {
        token: patientA.accessToken,
        fields: {
          category: cat,
          title: `E2E Category ${cat} ${ctx.runTag}`,
          fileCategory: 'PDF',
        },
        fileBuffer: pdf,
        fileName: `cat-${cat.toLowerCase()}-${ctx.runTag}.pdf`,
        mimeType: 'application/pdf',
      });
      assert.equal(res.status, 201, `Upload category ${cat} expected 201, got ${res.status}`);
      assert.equal(
        String(res.data?.category || '').toUpperCase(),
        cat,
        `Upload category ${cat} persisted as '${res.data?.category}' instead of '${cat}'`,
      );
      assert.ok(res.data?.id, `Upload category ${cat} missing record id`);
      uploadedByCat[cat] = res.data.id;
    }

    for (const cat of humanCats) {
      const listRes = await ctx.client.requestJson(
        'GET',
        `/doctors/patients/${patientA.patientProfileId}/medical-records`,
        {
          token: authDoctor.accessToken,
          query: { category: cat, limit: 100, page: 1, includeArchived: true },
        },
      );
      assert.equal(listRes.status, 200, `Doctor filter ${cat} expected 200, got ${listRes.status}`);
      const { items } = extractPaginatedList(listRes.raw);
      const match = items.find((r) => r.id === uploadedByCat[cat]);
      assert.ok(match, `Uploaded ${cat} record ${uploadedByCat[cat]} missing from doctor ?category=${cat}`);
      assert.equal(
        String(match.category || '').toUpperCase(),
        cat,
        `Doctor ?category=${cat} returned mismatched category '${match.category}'`,
      );
    }

    // Verify PET persisted on patient side and never misroutes into human Doctor GENERAL_MEDICAL or PET list
    const patPetRes = await ctx.client.requestJson('GET', '/records', {
      token: patientA.accessToken,
      query: { category: 'PET' },
    });
    assert.equal(patPetRes.status, 200, `Patient GET /records?category=PET expected 200, got ${patPetRes.status}`);
    const patPetList = Array.isArray(patPetRes.data)
      ? patPetRes.data
      : extractPaginatedList(patPetRes.raw).items;
    assert.ok(
      patPetList.some((r) => r.id === uploadedByCat.PET),
      `Uploaded PET record ${uploadedByCat.PET} missing from Patient GET /records?category=PET`,
    );

    const docMedRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      {
        token: authDoctor.accessToken,
        query: { category: 'GENERAL_MEDICAL', limit: 100, page: 1, includeArchived: true },
      },
    );
    assert.equal(docMedRes.status, 200);
    const docMedItems = extractPaginatedList(docMedRes.raw).items;
    assert.equal(
      docMedItems.some((r) => r.id === uploadedByCat.PET),
      false,
      'PET record leaked/misrouted into human Doctor GENERAL_MEDICAL list',
    );

    const docPetRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      {
        token: authDoctor.accessToken,
        query: { category: 'PET', limit: 50, page: 1, includeArchived: true },
      },
    );
    assert.equal(docPetRes.status, 200);
    assert.equal(
      extractPaginatedList(docPetRes.raw).items.length,
      0,
      'Human doctor medical-records?category=PET must return 0 records (R1 Vet Gate)',
    );

    return `Verified category alignment and isolation across ${allCats.length} categories (including PET)`;
  },

  async 'T1-F4-01'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const res = await ctx.client.requestJson('GET', '/doctors/patients', {
      token: authDoctor.accessToken,
      query: { page: 1, limit: 50 },
    });
    assert.equal(res.status, 200);
    const { items } = extractPaginatedList(res.raw);
    assert.ok(items.length >= 1, 'Expected >=1 authorized patient in directory');
    for (const p of items) {
      assert.match(String(p.id), /^[0-9a-f-]{36}$/i, `Invalid patient UUID: ${p.id}`);
      assert.notEqual(String(p.id), 'eleanor-vance-mock');
    }
    return `Directory returned ${items.length} UUID-keyed real patients`;
  },

  async 'T1-F5-04'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    await ctx.ensurePdfFixture();

    const startDate = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
    const endDate = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { startDate, endDate, limit: 50, page: 1 } },
    );
    assert.equal(res.status, 200);
    const { items } = extractPaginatedList(res.raw);
    assert.ok(items.length >= 1, 'Expected >=1 record within current 48h window');
    return `Date-scoped query returned ${items.length} records`;
  },

  async 'T1-F6-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();

    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 50, includeArchived: true } },
    );
    assert.equal(res.status, 200);
    const { items } = extractPaginatedList(res.raw);
    const target = items.find((r) => r.id === pdf.recordId) || items[0];
    assert.ok(target, 'Expected at least 1 medical record');
    assert.ok(Array.isArray(target.addenda), 'MedicalRecord missing addenda[] array (FEAT-DETAILS-ENRICH)');
    assert.ok(Array.isArray(target.attachments), 'MedicalRecord missing attachments[] array');
    assert.ok(Array.isArray(target.encounters), 'MedicalRecord missing encounters[] array');
    assert.ok(Array.isArray(target.diagnoses), 'MedicalRecord missing diagnoses[] array');
    return `Record ${target.id} verified with addenda[], attachments[], encounters[], diagnoses[]`;
  },

  async 'T1-F6-02'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const png = await ctx.ensurePngFixture();

    const tlRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records/timeline`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100 } },
    );
    assert.equal(tlRes.status, 200);
    const { items } = extractPaginatedList(tlRes.raw);
    const attEvent = items.find(
      (i) => i.eventType === 'ATTACHMENT' && (i.details?.id === png.attachmentId || i.id === png.attachmentId),
    );
    assert.ok(attEvent, `Unlinked ATTACHMENT ${png.attachmentId} missing from timeline`);
    const requiredKeys = [
      'id',
      'fileName',
      'originalName',
      'mimeType',
      'fileSize',
      'storageUrl',
      'category',
      'uploadedAt',
    ];
    for (const key of requiredKeys) {
      assert.ok(
        attEvent.details && attEvent.details[key] !== undefined && attEvent.details[key] !== null,
        `Timeline ATTACHMENT.details missing enriched field '${key}'`,
      );
    }
    return 'Timeline ATTACHMENT enriched with all 8 required metadata fields';
  },

  async 'T1-F6-03'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();

    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 50, includeArchived: true } },
    );
    assert.equal(res.status, 200);
    const { items } = extractPaginatedList(res.raw);
    const rec = items.find((r) => r.id === pdf.recordId);
    assert.ok(rec, `Record ${pdf.recordId} not found`);
    assert.ok(rec.title.includes(ctx.runTag), 'Title does not match uploaded backend record');
    return `Verified backend metadata parity for record ${rec.id}`;
  },

  async 'T1-F6-05'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();
    const noteText = `E2E clinical addendum verification ${ctx.runTag}`;

    const addRes = await ctx.client.requestJson(
      'POST',
      `/medical-records/${pdf.recordId}/addenda`,
      {
        token: authDoctor.accessToken,
        body: { addendumNotes: noteText, reason: 'E2E Verification' },
      },
    );
    assert.equal(addRes.status, 201, `Create addendum expected 201, got ${addRes.status}`);

    const listRes = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100, includeArchived: true } },
    );
    assert.equal(listRes.status, 200);
    const { items } = extractPaginatedList(listRes.raw);
    const updated = items.find((r) => r.id === pdf.recordId);
    assert.ok(updated && Array.isArray(updated.addenda) && updated.addenda.length >= 1, 'Addendum missing from subsequent record fetch');
    return `Addendum appended and retrieved (${updated.addenda.length} addenda)`;
  },

  async 'T1-F7-01'(ctx) {
    const pdf = await ctx.ensurePdfFixture();
    const normalized = normalizeApiEndpoint(ctx.client.baseUrl, pdf.storageUrl);
    assert.equal(hasDoubleApiPrefix(normalized), false);
    const authDoctor = await ctx.getSession('authDoctor');
    const dl = await ctx.client.getBytes(pdf.storageUrl, { token: authDoctor.accessToken });
    assert.equal(dl.status, 200);
    assert.equal(hasDoubleApiPrefix(dl.url), false);
    return `Normalized storageUrl cleanly to ${dl.url}`;
  },

  async 'T1-F7-02'(ctx) {
    const pdf = await ctx.ensurePdfFixture();
    const dl = await ctx.verifyDoctorAttachmentParity(pdf, 'T1-F7-02 PDF Stream');
    const contentType = dl.headers?.get?.('content-type') || '';
    if (contentType) {
      assert.ok(contentType.includes('application/pdf'), `Unexpected PDF Content-Type: ${contentType}`);
    }
    return `PDF streamed cleanly (${dl.byteLength} B)`;
  },

  async 'T1-F7-03'(ctx) {
    const png = await ctx.ensurePngFixture();
    const dl = await ctx.verifyDoctorAttachmentParity(png, 'T1-F7-03 PNG Stream');
    const contentType = dl.headers?.get?.('content-type') || '';
    if (contentType) {
      assert.ok(contentType.includes('image/png'), `Unexpected PNG Content-Type: ${contentType}`);
    }
    return `PNG streamed cleanly (${dl.byteLength} B)`;
  },

  async 'T1-F7-04'(ctx) {
    const pdf = await ctx.ensurePdfFixture();
    const png = await ctx.ensurePngFixture();
    const jpeg = await ctx.ensureJpegFixture();
    await ctx.verifyDoctorAttachmentParity(pdf, 'T1-F7-04 PDF');
    await ctx.verifyDoctorAttachmentParity(png, 'T1-F7-04 PNG');
    await ctx.verifyDoctorAttachmentParity(jpeg, 'T1-F7-04 JPEG');
    return 'Exact SHA-256 parity verified across PDF, PNG, and JPEG';
  },

  async 'T1-F8-03'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();
    const res = await ctx.client.requestJson('GET', `/medical-records/${pdf.recordId}`, {
      token: authDoctor.accessToken,
    });
    assert.equal(res.status, 200, `Authorized doctor GET /medical-records/:id expected 200, got ${res.status}`);
    assert.equal(res.data?.id, pdf.recordId);
    return `Verified accessible historical record ${pdf.recordId}`;
  },

  async 'T1-F8-05'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const patRes = await ctx.client.requestJson('GET', '/doctors/patients', {
      token: authDoctor.accessToken,
      query: { page: 1, limit: 10 },
    });
    assert.equal(patRes.status, 200, `/doctors/patients regression failed: ${patRes.status}`);

    const apptRes = await ctx.client.requestJson('GET', '/appointments/doctor/my-appointments', {
      token: authDoctor.accessToken,
      query: { page: 1, limit: 10 },
    });
    assert.equal(apptRes.status, 200, `/appointments/doctor/my-appointments regression failed: ${apptRes.status}`);
    assert.ok(
      Array.isArray(extractPaginatedList(apptRes.raw).items),
      '/appointments/doctor/my-appointments response missing paginated data[]',
    );

    const refRes = await ctx.client.requestJson('GET', '/referrals', {
      token: authDoctor.accessToken,
      query: { page: 1, limit: 10 },
    });
    assert.equal(refRes.status, 200, `/referrals regression failed: ${refRes.status}`);
    assert.ok(
      Array.isArray(extractPaginatedList(refRes.raw).items),
      '/referrals response missing paginated data[]',
    );
    return 'Protected Doctor APIs returned healthy responses with zero regression';
  },

  // ─── TIER 2 (Boundary & Corner Cases) ──────────────────────────────────────
  async 'T2-F1-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const res = await ctx.client.uploadMultipart('/attachments', {
      token: patientA.accessToken,
      fields: { category: 'PDF', patientProfileId: patientA.patientProfileId },
      fileBuffer: Buffer.alloc(0),
      fileName: `empty-${ctx.runTag}.pdf`,
      mimeType: 'application/pdf',
    });
    assert.equal(res.status, 400, `Zero-byte upload expected 400, got ${res.status}`);
    return 'Zero-byte upload rejected with 400';
  },

  async 'T2-F1-02'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const res = await ctx.client.uploadMultipart('/attachments', {
      token: patientA.accessToken,
      fields: { category: 'PDF', patientProfileId: patientA.patientProfileId },
      fileBuffer: createCorruptedBytes(),
      fileName: `spoofed-${ctx.runTag}.pdf`,
      mimeType: 'application/pdf',
    });
    assert.equal(res.status, 400, `Invalid magic-byte upload expected 400, got ${res.status}`);
    return 'Spoofed PDF magic bytes rejected with 400';
  },

  async 'T2-F1-03'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const png = await ctx.ensurePngFixture();

    const tl = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records/timeline`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100 } },
    );
    assert.equal(tl.status, 200);
    const { items } = extractPaginatedList(tl.raw);
    const found = items.find((e) => e.eventType === 'ATTACHMENT' && e.details?.id === png.attachmentId);
    assert.ok(found, 'Unlinked attachment missing from Doctor timeline');
    await ctx.verifyDoctorAttachmentParity(png, 'T2-F1-03 Unlinked PNG');
    return 'Unlinked attachment surfaced in timeline and verified byte-for-byte';
  },

  async 'T2-F1-04'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const buf = createMinimalPdfBytes(`${ctx.runTag}-SPECIAL`);
    const expectedSha = sha256Hex(buf);
    const specialTitle = `Lipid/Panel & Glucose (95%) — Üñîçødé ${ctx.runTag}`;

    const up = await ctx.client.uploadMultipart('/records/upload', {
      token: patientA.accessToken,
      fields: {
        category: 'GENERAL_MEDICAL',
        title: specialTitle,
        notes: 'Quotes "double" & <angle> tags; backslash \\ safe',
        fileCategory: 'PDF',
      },
      fileBuffer: buf,
      fileName: `special-${ctx.runTag}.pdf`,
      mimeType: 'application/pdf',
    });
    assert.equal(up.status, 201);
    const att = up.data.attachments?.[0];
    assert.ok(att?.storageUrl);
    const dl = await ctx.client.getBytes(att.storageUrl, { token: authDoctor.accessToken });
    assert.equal(dl.status, 200);
    assert.equal(dl.sha256, expectedSha);
    assert.equal(up.data.title, specialTitle);
    return 'Special-character metadata + PDF binary parity verified';
  },

  async 'T2-F1-05'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const res = await ctx.client.getBytes(
      '/attachments/file/att-00000000-0000-0000-0000-000000000000-missing.pdf',
      { token: authDoctor.accessToken },
    );
    assert.ok([403, 404].includes(res.status), `Missing attachment expected 404 (or 403), got ${res.status}`);
    assert.notEqual(res.status, 500, 'Missing attachment must never throw 500');
    return `Missing attachment returned HTTP ${res.status}`;
  },

  async 'T2-F2-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const pdf = await ctx.ensurePdfFixture();

    const r1 = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
    );
    assert.equal(r1.status, 401, `Unauthenticated records expected 401, got ${r1.status}`);

    const r2 = await ctx.client.getBytes(pdf.storageUrl);
    assert.equal(r2.status, 401, `Unauthenticated attachment expected 401, got ${r2.status}`);
    return 'Unauthenticated endpoints returned 401 Unauthorized';
  },

  async 'T2-F2-02'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const pdf = await ctx.ensurePdfFixture();
    const badJwt = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJpbnZhbGlkIn0.invalidsignature';

    const r1 = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: badJwt },
    );
    assert.equal(r1.status, 401);

    const r2 = await ctx.client.getBytes(pdf.storageUrl, { token: badJwt });
    assert.equal(r2.status, 401);
    return 'Malformed Bearer JWT rejected with 401 Unauthorized';
  },

  async 'T2-F2-03'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const r1 = await ctx.client.getBytes('/attachments/file/invalid-prefix.pdf', {
      token: authDoctor.accessToken,
    });
    assert.equal(r1.status, 400, `Invalid attachment prefix expected 400, got ${r1.status}`);

    const r2 = await ctx.client.getBytes('/attachments/file/att-..%2F..%2Fetc%2Fpasswd', {
      token: authDoctor.accessToken,
    });
    assert.ok([400, 404].includes(r2.status), `Traversal attempt expected 400/404, got ${r2.status}`);
    return 'Path traversal / invalid filename blocked cleanly';
  },

  async 'T2-F2-04'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const missingUuid = '00000000-0000-4000-8000-000000000099';
    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${missingUuid}/medical-records`,
      { token: authDoctor.accessToken },
    );
    assert.ok([403, 404].includes(res.status), `Non-existent UUID expected 403/404, got ${res.status}`);
    return `Non-existent UUID rejected cleanly with HTTP ${res.status}`;
  },

  async 'T2-F3-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    await ctx.ensureDentalRecords(3);

    const p1 = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { category: 'DENTAL', limit: 1, page: 1 } },
    );
    const p2 = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { category: 'DENTAL', limit: 1, page: 2 } },
    );
    assert.equal(p1.status, 200);
    assert.equal(p2.status, 200);
    const l1 = extractPaginatedList(p1.raw);
    const l2 = extractPaginatedList(p2.raw);
    assert.equal(l1.items.length, 1);
    assert.equal(l2.items.length, 1);
    assert.notEqual(l1.items[0].id, l2.items[0].id, 'Page 1 and Page 2 returned duplicate record');
    assert.equal(l1.totalItems, l2.totalItems, 'totalItems changed across pages');
    return `limit=1 page 1 & page 2 disjoint with totalItems=${l1.totalItems}`;
  },

  async 'T2-F3-02'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { category: 'NON_EXISTENT_CATEGORY_XYZ', limit: 10, page: 1 } },
    );
    assert.ok([200, 400].includes(res.status), `Expected 200 empty or 400, got ${res.status}`);
    if (res.status === 200) {
      const { items } = extractPaginatedList(res.raw);
      assert.equal(items.length, 0, 'Unknown category should not leak existing records');
    }
    return `Unknown category handled cleanly (${res.status})`;
  },

  async 'T2-F3-03'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    for (const alias of ['LAB_REPORT', 'LAB_RESULT', 'CLINICAL_NOTE']) {
      const res = await ctx.client.requestJson(
        'GET',
        `/doctors/patients/${patientA.patientProfileId}/medical-records`,
        { token: authDoctor.accessToken, query: { category: alias, limit: 10, page: 1 } },
      );
      assert.equal(res.status, 200, `Alias ${alias} returned ${res.status}`);
    }
    return 'Category aliases LAB_REPORT, LAB_RESULT, CLINICAL_NOTE accepted cleanly';
  },

  async 'T2-F3-04'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const rFalse = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { includeArchived: false, limit: 50, page: 1 } },
    );
    const rTrue = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { includeArchived: true, limit: 50, page: 1 } },
    );
    assert.equal(rFalse.status, 200);
    assert.equal(rTrue.status, 200);
    const lFalse = extractPaginatedList(rFalse.raw);
    const lTrue = extractPaginatedList(rTrue.raw);
    assert.ok(lTrue.totalItems >= lFalse.totalItems, 'includeArchived=true totalItems should be >= false');
    return `includeArchived false=${lFalse.totalItems}, true=${lTrue.totalItems}`;
  },

  async 'T2-F4-01'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const docProfileId = authDoctor.doctorProfileId || authDoctor.userId;
    assert.ok(docProfileId, 'Doctor profile/user ID required');
    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${docProfileId}/medical-records`,
      { token: authDoctor.accessToken },
    );
    assert.ok([403, 404].includes(res.status), `Using doctorProfileId as patientId must fail 403/404, got ${res.status}`);
    return `Doctor ID rejected as patient scope (${res.status})`;
  },

  async 'T2-F4-04'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const patientB = await ctx.getSession('patientB');
    const authDoctor = await ctx.getSession('authDoctor');
    const res = await ctx.client.requestJson('GET', '/doctors/patients', {
      token: authDoctor.accessToken,
      query: { page: 1, limit: 100 },
    });
    assert.equal(res.status, 200);
    const { items } = extractPaginatedList(res.raw);
    assert.ok(items.some((p) => p.id === patientA.patientProfileId), 'Patient A missing from directory');
    assert.equal(items.some((p) => p.id === patientB.patientProfileId), false, 'Unauthorized Patient B leaked into directory');
    return 'Directory search includes Patient A and excludes Patient B';
  },

  async 'T2-F5-03'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      {
        token: authDoctor.accessToken,
        query: {
          startDate: '2099-12-31T00:00:00.000Z',
          endDate: '2020-01-01T00:00:00.000Z',
          limit: 10,
          page: 1,
        },
      },
    );
    assert.ok([200, 400].includes(res.status), `Inverted dates expected 200/400, got ${res.status}`);
    if (res.status === 200) {
      assert.equal(extractPaginatedList(res.raw).items.length, 0);
    }
    return `Inverted date range handled cleanly (${res.status})`;
  },

  async 'T2-F5-04'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const res = await ctx.client.requestJson('GET', '/doctors/patients', {
      token: authDoctor.accessToken,
      query: { search: "%_'", page: 1, limit: 10 },
    });
    assert.equal(res.status, 200, `Directory special-char search failed with ${res.status}`);
    return 'Directory search escaped SQL/regex metacharacters cleanly';
  },

  async 'T2-F6-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const minimal = await ctx.ensureMinimalRecord();
    const res = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100, includeArchived: true } },
    );
    assert.equal(res.status, 200);
    const { items } = extractPaginatedList(res.raw);
    const rec = items.find((r) => r.id === minimal.id);
    assert.ok(rec, `Minimal record ${minimal.id} missing`);
    for (const arrField of ['encounters', 'diagnoses', 'vitalSigns', 'procedures', 'addenda', 'attachments']) {
      assert.ok(Array.isArray(rec[arrField]), `Minimal record field '${arrField}' must be an array`);
    }
    return 'Minimal record returned non-null arrays for all optional collections';
  },

  async 'T2-F6-02'(ctx) {
    const unauthDoctor = await ctx.getSession('unauthDoctor');
    const pdf = await ctx.ensurePdfFixture();
    const postRes = await ctx.client.requestJson(
      'POST',
      `/medical-records/${pdf.recordId}/addenda`,
      { token: unauthDoctor.accessToken, body: { addendumNotes: 'Unauthorized addendum attempt' } },
    );
    assert.equal(postRes.status, 403, `unauthDoctor POST addenda expected 403, got ${postRes.status}`);

    const getRes = await ctx.client.requestJson(
      'GET',
      `/medical-records/${pdf.recordId}/addenda`,
      { token: unauthDoctor.accessToken },
    );
    assert.equal(getRes.status, 403, `unauthDoctor GET addenda expected 403, got ${getRes.status}`);
    return 'Unauthorized doctor blocked (403) on addenda GET/POST';
  },

  async 'T2-F6-03'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();
    const res = await ctx.client.requestJson(
      'POST',
      `/medical-records/${pdf.recordId}/addenda`,
      { token: authDoctor.accessToken, body: { addendumNotes: '' } },
    );
    assert.equal(res.status, 400, `Empty addendumNotes expected 400, got ${res.status}`);
    return 'Empty addendumNotes rejected with 400';
  },

  async 'T2-F7-01'(ctx) {
    const variants = [
      ['http://localhost:3001', '/api/v1/attachments/file/att-1.pdf'],
      ['http://localhost:3001/', '/api/v1/attachments/file/att-1.pdf'],
      ['http://localhost:3001/api/v1', '/api/v1/attachments/file/att-1.pdf'],
      ['http://localhost:3001/api/v1/', 'attachments/file/att-1.pdf'],
      ['http://localhost:3001/api/v1/api/v1', '/api/v1/attachments/file/att-1.pdf'],
    ];
    for (const [base, rel] of variants) {
      const normalizedBase = normalizeBaseUrl(base);
      const joined = normalizeApiEndpoint(normalizedBase, rel);
      assert.equal(hasDoubleApiPrefix(joined), false, `Double prefix in ${joined}`);
      assert.equal(joined, 'http://localhost:3001/api/v1/attachments/file/att-1.pdf');
    }
    return `Verified ${variants.length} URL normalization permutations`;
  },

  async 'T2-F7-02'(ctx) {
    const pdf = await ctx.ensurePdfFixture();
    const authDoctor = await ctx.getSession('authDoctor');
    const dl = await ctx.client.getBytes(pdf.storageUrl, { token: authDoctor.accessToken });
    assert.equal(dl.status, 200);
    const cacheCtrl = dl.headers?.get?.('cache-control') || '';
    const nosniff = dl.headers?.get?.('x-content-type-options') || '';
    assert.ok(cacheCtrl.includes('no-store'), `Expected private/no-store Cache-Control, got: ${cacheCtrl}`);
    assert.equal(nosniff.toLowerCase(), 'nosniff', `Expected nosniff header, got: ${nosniff}`);
    return 'Security headers Cache-Control (no-store) and X-Content-Type-Options (nosniff) verified';
  },

  async 'T2-F7-05'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const unauthDoctor = await ctx.getSession('unauthDoctor');
    const pdf = await ctx.ensurePdfFixture();

    const okRes = await ctx.client.requestJson(
      'GET',
      `/attachments/${pdf.attachmentId}/download-url`,
      { token: authDoctor.accessToken },
    );
    assert.equal(okRes.status, 200, `authDoctor download-url expected 200, got ${okRes.status}`);
    assert.ok(okRes.data?.downloadUrl, 'Expected downloadUrl in response');

    const denyRes = await ctx.client.requestJson(
      'GET',
      `/attachments/${pdf.attachmentId}/download-url`,
      { token: unauthDoctor.accessToken },
    );
    assert.equal(denyRes.status, 403, `unauthDoctor download-url expected 403, got ${denyRes.status}`);
    return 'Presigned download-url enforces doctor access (200 vs 403)';
  },

  async 'T2-F8-04'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const unauthDoctor = await ctx.getSession('unauthDoctor');
    const pdf = await ctx.ensurePdfFixture();

    const denyRes = await ctx.client.requestJson(
      'POST',
      `/medical-records/${pdf.recordId}/share`,
      {
        token: unauthDoctor.accessToken,
        body: {
          recipientType: 'DOCTOR',
          recipientTarget: unauthDoctor.doctorProfileId || '00000000-0000-4000-8000-000000000001',
          purpose: 'IDOR_TEST',
          expiryHours: 1,
        },
      },
    );
    assert.equal(denyRes.status, 403, `unauthDoctor share expected 403, got ${denyRes.status}`);

    const okRes = await ctx.client.requestJson(
      'POST',
      `/medical-records/${pdf.recordId}/share`,
      {
        token: authDoctor.accessToken,
        body: {
          recipientType: 'DOCTOR',
          recipientTarget: authDoctor.doctorProfileId || '11111111-2222-4333-8444-555555555555',
          purpose: 'CONSULTATION',
          expiryHours: 24,
        },
      },
    );
    assert.ok([200, 201].includes(okRes.status), `authDoctor share expected 200/201, got ${okRes.status}`);
    assert.ok(okRes.data?.shareToken, 'Expected cryptographic shareToken');
    return 'Share grant authorization and token issuance verified';
  },

  async 'T2-F8-05'(ctx) {
    const dummyJwt = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c';
    const report = buildSanitizedR1Report({
      runMeta: {
        baseUrl: ctx.client.baseUrl,
        tier: '2',
        secretLeakTest: `Bearer ${dummyJwt} +16505550004`,
      },
      r1State: {
        patientIdentityParity: {
          patientAppProfileId: '11111111-1111-1111-1111-111111111111',
          doctorDirectoryProfileId: '11111111-1111-1111-1111-111111111111',
          idsMatch: true,
        },
        mappingDiscrepancies: [`Token leaked: Bearer ${dummyJwt} phone +16505550004`],
      },
      results: [{ status: 'passed' }],
    });
    const serialized = JSON.stringify(report);
    assert.equal(serialized.includes('eyJhbGciOi'), false, 'JWT survived sanitizer');
    assert.equal(serialized.includes('+16505550004'), false, 'Phone survived sanitizer');
    assert.equal(redactString(`Bearer ${dummyJwt}`).includes(dummyJwt), false);
    return 'Sanitizer scrubbed JWTs, Bearer headers, and E.164 phones';
  },

  // ─── TIER 3 (Pairwise Combinatorial) ───────────────────────────────────────
  async 'T3-PAIR-01'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    await ctx.ensurePdfFixture();
    await ctx.ensureDentalRecords(3);
    await ctx.ensureVisionRecord();

    for (const cat of ['GENERAL_MEDICAL', 'DENTAL', 'VISION']) {
      const res = await ctx.client.requestJson(
        'GET',
        `/doctors/patients/${patientA.patientProfileId}/medical-records`,
        { token: authDoctor.accessToken, query: { category: cat, limit: 2, page: 1 } },
      );
      assert.equal(res.status, 200);
      const { items, totalItems } = extractPaginatedList(res.raw);
      assert.ok(items.length <= 2);
      for (const r of items) {
        assert.equal(String(r.category).toUpperCase(), cat);
      }
      if (cat === 'DENTAL') {
        assert.equal(items.length, 2);
        assert.ok(totalItems >= 3);
      }
    }
    return 'Pairwise Category x Pagination verified across GENERAL_MEDICAL, DENTAL, VISION';
  },

  async 'T3-PAIR-04'(ctx) {
    const pdf = await ctx.ensurePdfFixture();
    const png = await ctx.ensurePngFixture();
    const jpeg = await ctx.ensureJpegFixture();
    await ctx.verifyDoctorAttachmentParity(pdf, 'T3-PAIR-04 PDF');
    await ctx.verifyDoctorAttachmentParity(png, 'T3-PAIR-04 PNG');
    await ctx.verifyDoctorAttachmentParity(jpeg, 'T3-PAIR-04 JPEG');
    return 'Pairwise Format (PDF/PNG/JPEG) x Endpoint (/records/upload & /attachments) SHA-256 parity passed';
  },

  async 'T3-PAIR-05'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const patientB = await ctx.getSession('patientB');
    const authDoctor = await ctx.getSession('authDoctor');
    const unauthDoctor = await ctx.getSession('unauthDoctor');
    const pdf = await ctx.ensurePdfFixture();

    const matrix = [
      { actor: 'authDoctor', token: authDoctor.accessToken, ep: `/doctors/patients/${patientA.patientProfileId}/medical-records`, expect: 200 },
      { actor: 'authDoctor', token: authDoctor.accessToken, ep: `/doctors/patients/${patientA.patientProfileId}/pets`, expect: 403 },
      { actor: 'unauthDoctor', token: unauthDoctor.accessToken, ep: `/doctors/patients/${patientA.patientProfileId}/medical-records`, expect: 403 },
      { actor: 'unauthDoctor', token: unauthDoctor.accessToken, ep: `/doctors/patients/${patientA.patientProfileId}/dental-records`, expect: 403 },
      { actor: 'unauthDoctor', token: unauthDoctor.accessToken, ep: `/doctors/patients/${patientA.patientProfileId}/vision-records`, expect: 403 },
      { actor: 'unauthDoctor', token: unauthDoctor.accessToken, ep: `/doctors/patients/${patientA.patientProfileId}/lab-results`, expect: 403 },
      { actor: 'patientB', token: patientB.accessToken, ep: `/records/${pdf.recordId}`, expect: 403 },
      { actor: 'patientA', token: patientA.accessToken, ep: `/records/${pdf.recordId}`, expect: 200 },
    ];

    for (const row of matrix) {
      const res = await ctx.client.requestJson('GET', row.ep, { token: row.token });
      ctx.recordAccessDecision({
        actor: row.actor,
        endpoint: row.ep,
        httpStatus: res.status,
        expectedStatuses: [row.expect],
      });
      assert.equal(res.status, row.expect, `${row.actor} ${row.ep} expected ${row.expect}, got ${res.status}`);
    }
    return `Pairwise Actor x Endpoint matrix (${matrix.length} checks) passed`;
  },

  async 'T3-PAIR-07'(ctx) {
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();
    const minimal = await ctx.ensureMinimalRecord();

    const add = await ctx.client.requestJson('POST', `/medical-records/${minimal.id}/addenda`, {
      token: authDoctor.accessToken,
      body: { addendumNotes: `Pairwise addendum ${ctx.runTag}` },
    });
    assert.equal(add.status, 201);

    const rFull = await ctx.client.requestJson('GET', `/medical-records/${pdf.recordId}`, {
      token: authDoctor.accessToken,
    });
    const rMin = await ctx.client.requestJson('GET', `/medical-records/${minimal.id}`, {
      token: authDoctor.accessToken,
    });
    assert.equal(rFull.status, 200);
    assert.equal(rMin.status, 200);
    assert.ok(Array.isArray(rMin.data.addenda) && rMin.data.addenda.length >= 1);
    return 'Pairwise Full vs Minimal metadata + Addendum verified';
  },

  async 'T3-PAIR-08'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const dir = await ctx.client.requestJson('GET', '/doctors/patients', {
      token: authDoctor.accessToken,
      query: { page: 1, limit: 20 },
    });
    const prof = await ctx.client.requestJson('GET', `/doctors/patients/${patientA.patientProfileId}`, {
      token: authDoctor.accessToken,
    });
    const recs = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 20 } },
    );
    assert.equal(dir.status, 200);
    assert.equal(prof.status, 200);
    assert.equal(recs.status, 200);
    assert.equal(prof.data?.id, patientA.patientProfileId);
    return 'Protected DoctorService callers returned valid contracts';
  },

  async 'T3-PAIR-10'(ctx) {
    const patientA = await ctx.getSession('patientA');
    const authDoctor = await ctx.getSession('authDoctor');
    const pdf = await ctx.ensurePdfFixture();
    const png = await ctx.ensurePngFixture();

    const recs = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100 } },
    );
    const tl = await ctx.client.requestJson(
      'GET',
      `/doctors/patients/${patientA.patientProfileId}/medical-records/timeline`,
      { token: authDoctor.accessToken, query: { page: 1, limit: 100 } },
    );
    assert.equal(recs.status, 200);
    assert.equal(tl.status, 200);
    const recItems = extractPaginatedList(recs.raw).items;
    const tlItems = extractPaginatedList(tl.raw).items;
    assert.ok(recItems.some((r) => r.id === pdf.recordId));
    assert.ok(tlItems.some((t) => t.eventType === 'MEDICAL_RECORD' && t.id === pdf.recordId));
    assert.ok(tlItems.some((t) => t.eventType === 'ATTACHMENT' && t.details?.id === png.attachmentId));
    return 'Linked record & unlinked attachment both surfaced accurately';
  },

  // ─── TIER 4 (Real-World Clinical Journeys) ─────────────────────────────────
  async 'T4-RW-01'(ctx) {
    await CASE_RUNNERS['T1-F1-01'](ctx);
    await CASE_RUNNERS['T1-F1-02'](ctx);
    await CASE_RUNNERS['T1-F1-03'](ctx);
    await CASE_RUNNERS['T1-F1-04'](ctx);
    await CASE_RUNNERS['T1-F3-02'](ctx);
    await CASE_RUNNERS['T1-F3-04'](ctx);
    return 'Journey 1 API parity & 7-category lifecycle passed';
  },

  async 'T4-RW-02'(ctx) {
    await CASE_RUNNERS['T1-F7-01'](ctx);
    await CASE_RUNNERS['T1-F7-04'](ctx);
    await CASE_RUNNERS['T2-F7-02'](ctx);
    await CASE_RUNNERS['T2-F7-05'](ctx);
    return 'Journey 2 attachment streaming, headers, and SHA-256 parity passed';
  },

  async 'T4-RW-03'(ctx) {
    await CASE_RUNNERS['T1-F6-01'](ctx);
    await CASE_RUNNERS['T1-F6-02'](ctx);
    await CASE_RUNNERS['T1-F6-05'](ctx);
    await CASE_RUNNERS['T2-F6-01'](ctx);
    await CASE_RUNNERS['T1-F8-03'](ctx);
    return 'Journey 3 metadata completeness, addenda, and history existence check passed';
  },

  async 'T4-RW-04'(ctx) {
    await CASE_RUNNERS['T1-F2-01'](ctx);
    await CASE_RUNNERS['T1-F2-02'](ctx);
    await CASE_RUNNERS['T1-F2-03'](ctx);
    await CASE_RUNNERS['T1-F2-04'](ctx);
    await CASE_RUNNERS['T1-F2-05'](ctx);
    return 'Journey 4 Patient A/B isolation, unauthDoctor 403, and Vet R1 403 gate passed';
  },

  async 'T4-RW-05'(ctx) {
    await CASE_RUNNERS['T2-F2-01'](ctx);
    await CASE_RUNNERS['T2-F2-02'](ctx);
    await CASE_RUNNERS['T1-F8-05'](ctx);
    return 'Journey 5 401 unauthorized handling & protected workflow regression guard passed';
  },
};

export function getImplementedRunnerIds() {
  return Object.keys(CASE_RUNNERS);
}

export async function runMatrixCases({ cases, client, config, runTag }) {
  const ctx = createRunContext({ client, config, runTag });
  const results = [];

  for (const testCase of cases) {
    const started = Date.now();
    if (testCase.surface === 'adb') {
      results.push({
        id: testCase.id,
        tier: testCase.tier,
        surface: testCase.surface,
        status: 'skipped_adb_only',
        durationMs: 0,
        detail: 'ADB-only UI case executed by adb_e2e_harness.py',
        error: null,
      });
      continue;
    }

    const runner = CASE_RUNNERS[testCase.runnerId || testCase.id];
    if (!runner) {
      results.push({
        id: testCase.id,
        tier: testCase.tier,
        surface: testCase.surface,
        status: 'failed',
        durationMs: Date.now() - started,
        detail: null,
        error: `Missing API runner implementation for ${testCase.id}`,
      });
      continue;
    }

    try {
      const detail = await runner(ctx);
      results.push({
        id: testCase.id,
        tier: testCase.tier,
        surface: testCase.surface,
        status: 'passed',
        durationMs: Date.now() - started,
        detail: redactString(detail || 'OK'),
        error: null,
      });
    } catch (err) {
      results.push({
        id: testCase.id,
        tier: testCase.tier,
        surface: testCase.surface,
        status: 'failed',
        durationMs: Date.now() - started,
        detail: null,
        error: redactString(err?.message || String(err)),
      });
    }
  }

  return { results, ctx };
}
