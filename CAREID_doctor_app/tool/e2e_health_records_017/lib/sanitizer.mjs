const FORBIDDEN_KEYS = new Set([
  'accesstoken',
  'refreshtoken',
  'authorization',
  'x-authorization',
  'x-api-key',
  'password',
  'otpcode',
  'phone',
  'email',
  'firstname',
  'lastname',
  'fullname',
  'patientname',
  'patient_name',
  'doctorname',
  'doctor_name',
  'clinicalnotes',
  'clinical_notes',
  'addendumnotes',
  'addendum_notes',
  'chiefcomplaint',
  'treatmentplan',
  'followupinstructions',
  'notes',
  'description',
  'diagnoses',
  'diagnosis',
  'filecontent',
  'file_content',
  'knownallergies',
  'chronicconditions',
  'address',
  'currentaddress',
  'permanentaddress',
  'rawtext',
]);

const JWT_RE = /eyJ[A-Za-z0-9_-]*\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g;
const BEARER_RE = /Bearer\s+[A-Za-z0-9\-._~+/]+=*/gi;
const E164_PHONE_RE = /(?<![A-Za-z0-9_-])\+[1-9][\d\s().-]{5,20}\d(?![A-Za-z0-9_-])/g;
const LOCAL_FORMATTED_PHONE_RE =
  /(?<![A-Za-z0-9_-])(?:\d[\s.-])?(?:\(\d{3}\)|\d{3})[\s.-]?\d{3}[\s.-]?\d{4}(?![A-Za-z0-9_-])/g;
const LOCAL_5_5_PHONE_RE = /(?<![A-Za-z0-9_-])\d{5}[\s.-]\d{5}(?![A-Za-z0-9_-])/g;
const LOCAL_COMPACT_PHONE_RE = /(?<![A-Za-z0-9_-])\d{10,11}(?![A-Za-z0-9_-])/g;

export function redactString(input) {
  return String(input)
    .replace(BEARER_RE, 'Bearer [REDACTED_TOKEN]')
    .replace(JWT_RE, '[REDACTED_JWT]')
    .replace(E164_PHONE_RE, (match) => {
      const digits = match.replace(/\D/g, '');
      return digits.length >= 7 && digits.length <= 15 ? '[REDACTED_PHONE]' : match;
    })
    .replace(LOCAL_FORMATTED_PHONE_RE, (match) => {
      const digits = match.replace(/\D/g, '');
      return digits.length === 10 || digits.length === 11 ? '[REDACTED_PHONE]' : match;
    })
    .replace(LOCAL_5_5_PHONE_RE, '[REDACTED_PHONE]')
    .replace(LOCAL_COMPACT_PHONE_RE, '[REDACTED_PHONE]');
}

/**
 * Recursively strips/redacts JWTs, Bearer headers, phone numbers,
 * and forbidden clinical/PII fields from any diagnostic structure.
 */
export function redactSecretsAndPii(value, depth = 0) {
  if (depth > 20) {
    return '[REDACTED_MAX_DEPTH]';
  }
  if (value === null || value === undefined) {
    return value;
  }
  if (typeof value === 'string') {
    return redactString(value);
  }
  if (typeof value === 'number' || typeof value === 'boolean') {
    return value;
  }
  if (Array.isArray(value)) {
    return value.map((item) => redactSecretsAndPii(item, depth + 1));
  }
  if (typeof value === 'object') {
    const out = {};
    for (const [key, val] of Object.entries(value)) {
      if (FORBIDDEN_KEYS.has(key.toLowerCase())) {
        out[key] = '[REDACTED]';
      } else {
        out[key] = redactSecretsAndPii(val, depth + 1);
      }
    }
    return out;
  }
  return String(value);
}

/**
 * Builds the strictly allowlisted, PII/JWT-redacted R1 Diagnostic Report.
 */
export function buildSanitizedR1Report({ runMeta = {}, r1State = {}, results = [] } = {}) {
  const failedCases = results.filter((r) => r.status === 'failed').length;
  const passedCases = results.filter((r) => r.status === 'passed').length;

  const rawReport = {
    track: 'CAREID-DOCTOR-HEALTH-RECORDS-017',
    reportType: 'R1_DIAGNOSTIC_AND_PARITY',
    generatedAt: new Date().toISOString(),
    baseUrl: runMeta.baseUrl || '',
    tierFilter: runMeta.tier || 'all',
    overallStatus: failedCases === 0 ? 'PASS' : 'FAIL',
    redactionApplied: true,
    patientIdentityParity: {
      patientAppProfileId: r1State.patientIdentityParity?.patientAppProfileId || null,
      doctorDirectoryProfileId: r1State.patientIdentityParity?.doctorDirectoryProfileId || null,
      idsMatch: Boolean(r1State.patientIdentityParity?.idsMatch),
    },
    records: (r1State.records || []).map((rec) => ({
      recordId: rec.recordId || null,
      category: rec.category || null,
      subCategory: rec.subCategory || null,
      status: rec.status || null,
      createdAt: rec.createdAt || null,
      attachmentCount: Number(rec.attachmentCount ?? 0),
      hasAddendaArray: Boolean(rec.hasAddendaArray),
    })),
    attachments: (r1State.attachments || []).map((att) => ({
      attachmentId: att.attachmentId || null,
      medicalRecordId: att.medicalRecordId || null,
      category: att.category || null,
      mimeType: att.mimeType || null,
      fileSize: Number(att.fileSize ?? 0),
      uploadTimestamp: att.uploadTimestamp || null,
      storageUrlNormalized: att.storageUrlNormalized || null,
      hasDoubleApiPrefix: Boolean(att.hasDoubleApiPrefix),
      sourceSha256: att.sourceSha256 || null,
      downloadedSha256: att.downloadedSha256 || null,
      downloadedByteLength: Number(att.downloadedByteLength ?? 0),
      sha256Match: Boolean(att.sha256Match),
      doctorRetrievalStatus: Number(att.doctorRetrievalStatus ?? 0),
    })),
    accessControlMatrix: (r1State.accessControlMatrix || []).map((entry) => ({
      actor: entry.actor,
      endpoint: entry.endpoint,
      httpStatus: Number(entry.httpStatus),
      decision: entry.decision,
      expectedDecision: entry.expectedDecision,
      passed: Boolean(entry.passed),
    })),
    mappingDiscrepancies: (r1State.mappingDiscrepancies || []).map((d) => String(d)),
    summaryCounts: {
      passed: passedCases,
      failed: failedCases,
      skippedAdbOnly: results.filter((r) => r.status === 'skipped_adb_only').length,
    },
  };

  return redactSecretsAndPii(rawReport);
}

export function formatR1Markdown(report) {
  const safe = redactSecretsAndPii(report);
  const lines = [
    '# R1 Sanitized Diagnostic & Parity Report (`CAREID-DOCTOR-HEALTH-RECORDS-017`)',
    '',
    `- **Generated At**: ${safe.generatedAt}`,
    `- **Base URL**: \`${safe.baseUrl}\``,
    `- **Overall Status**: **${safe.overallStatus}**`,
    `- **Redaction Applied**: \`${safe.redactionApplied}\``,
    '',
    '## 1. Patient Identity Parity',
    `- Patient App Profile ID (\`GET /patients/me\`): \`${safe.patientIdentityParity.patientAppProfileId || 'N/A'}\``,
    `- Doctor Directory Profile ID (\`GET /doctors/patients\`): \`${safe.patientIdentityParity.doctorDirectoryProfileId || 'N/A'}\``,
    `- IDs Match: **${safe.patientIdentityParity.idsMatch}**`,
    '',
    '## 2. Attachment Upload -> Doctor Retrieval SHA-256 Parity',
    '| Attachment ID | Category | MIME Type | Size (B) | HTTP | Double `/api/v1`? | SHA-256 Match |',
    '|---|---|---|---:|---:|---|---|',
    ...(safe.attachments.length > 0
      ? safe.attachments.map(
          (a) =>
            `| \`${a.attachmentId || 'N/A'}\` | ${a.category || 'N/A'} | ${a.mimeType || 'N/A'} | ${a.fileSize} | ${a.doctorRetrievalStatus} | ${a.hasDoubleApiPrefix} | **${a.sha256Match}** |`,
        )
      : ['| _None recorded_ | - | - | 0 | - | - | - |']),
    '',
    '## 3. Access Control Decisions',
    '| Actor | Endpoint | HTTP | Decision | Expected | Pass |',
    '|---|---|---:|---|---|---|',
    ...(safe.accessControlMatrix.length > 0
      ? safe.accessControlMatrix.map(
          (e) =>
            `| ${e.actor} | \`${e.endpoint}\` | ${e.httpStatus} | ${e.decision} | ${e.expectedDecision} | ${e.passed} |`,
        )
      : ['| _None recorded_ | - | - | - | - | - |']),
    '',
    '## 4. Mapping Discrepancies',
    ...(safe.mappingDiscrepancies.length > 0
      ? safe.mappingDiscrepancies.map((d) => `- ${d}`)
      : ['- None detected']),
  ];
  return lines.join('\n');
}

export function buildApiSummary({ runMeta = {}, results = [] } = {}) {
  const passed = results.filter((r) => r.status === 'passed').length;
  const failed = results.filter((r) => r.status === 'failed').length;
  const skippedAdbOnly = results.filter((r) => r.status === 'skipped_adb_only').length;

  return redactSecretsAndPii({
    track: 'CAREID-DOCTOR-HEALTH-RECORDS-017',
    generatedAt: new Date().toISOString(),
    baseUrl: runMeta.baseUrl || '',
    tierFilter: runMeta.tier || 'all',
    otpVerifyCalls: Number(runMeta.otpVerifyCalls ?? 0),
    counts: {
      totalSelected: results.length,
      executedApiCases: passed + failed,
      passed,
      failed,
      skippedAdbOnly,
    },
    results: results.map((r) => ({
      id: r.id,
      tier: r.tier,
      surface: r.surface,
      status: r.status,
      durationMs: r.durationMs,
      detail: r.detail || null,
      error: r.error || null,
    })),
  });
}
