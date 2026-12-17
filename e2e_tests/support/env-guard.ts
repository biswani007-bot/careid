import assert from 'node:assert/strict';

const rawBaseUrl = (process.env.CAREID_E2E_BASE_URL || 'http://localhost:3001/api/v1').replace(/\/+$/, '');
const rawDoctorWebUrl = (process.env.CAREID_DOCTOR_WEB_URL || 'http://localhost:5173').replace(/\/+$/, '');

export const BASE_URL = rawBaseUrl;
export const DOCTOR_WEB_URL = rawDoctorWebUrl;

const ALLOWED_API_URLS = new Set([
  'http://localhost:3001/api/v1',
  'http://127.0.0.1:3001/api/v1',
]);

const ALLOWED_WEB_URLS = new Set([
  'http://localhost:5173',
  'http://127.0.0.1:5173',
]);

export function assertSafeEnvironment(): void {
  const combined = `${BASE_URL} ${DOCTOR_WEB_URL}`.toLowerCase();
  if (combined.includes('360api.vnvision.in') || combined.includes('vnvision.in')) {
    throw new Error(`SAFETY ABORT: Production domain detected in target URL (${BASE_URL} / ${DOCTOR_WEB_URL}).`);
  }
  if (!ALLOWED_API_URLS.has(BASE_URL)) {
    throw new Error(
      `SAFETY ABORT: BASE_URL "${BASE_URL}" is not an allowed local integration URL (${[...ALLOWED_API_URLS].join(', ')}).`,
    );
  }
  if (!ALLOWED_WEB_URLS.has(DOCTOR_WEB_URL)) {
    throw new Error(
      `SAFETY ABORT: DOCTOR_WEB_URL "${DOCTOR_WEB_URL}" is not an allowed local Doctor Web URL (${[...ALLOWED_WEB_URLS].join(', ')}).`,
    );
  }
}

export async function runPreflightChecks(): Promise<{ apiStatus: number; doctorWebStatus: number }> {
  assertSafeEnvironment();

  const healthRes = await fetch(`${BASE_URL}/health`, {
    method: 'GET',
    signal: AbortSignal.timeout(8000),
  });
  assert.equal(
    healthRes.status,
    200,
    `Preflight failed: GET ${BASE_URL}/health returned HTTP ${healthRes.status}`,
  );

  const webRes = await fetch(DOCTOR_WEB_URL, {
    method: 'GET',
    signal: AbortSignal.timeout(8000),
  });
  assert.equal(
    webRes.status,
    200,
    `Preflight failed: GET ${DOCTOR_WEB_URL} returned HTTP ${webRes.status}`,
  );
  const html = await webRes.text();
  assert.ok(
    html.includes('<div id="root"') || html.includes('<!doctype html') || html.includes('<!DOCTYPE html'),
    `Preflight failed: ${DOCTOR_WEB_URL} did not return expected Doctor Web SPA HTML`,
  );

  return {
    apiStatus: healthRes.status,
    doctorWebStatus: webRes.status,
  };
}
