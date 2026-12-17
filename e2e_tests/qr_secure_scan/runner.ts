import { spawnSync } from 'node:child_process';
import * as fs from 'node:fs';
import * as path from 'node:path';
import { fileURLToPath } from 'node:url';

type RunnerMode = 'contract' | 'live';
type RunnerTier = '1' | '2' | '3' | '4' | 'all';

interface RunnerOptions {
  mode: RunnerMode;
  tier: RunnerTier;
  includeFlutter: boolean;
  includeAppJourney: boolean;
  json: boolean;
  filter?: string;
}

interface TrackStepResult {
  track: string;
  name: string;
  command: string;
  cwd: string;
  exitCode: number;
  passed: number;
  failed: number;
  total: number;
  durationMs: number;
  ok: boolean;
  error?: string;
}

const THIS_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(THIS_DIR, '..', '..');
const BACKEND_DIR = path.join(REPO_ROOT, 'backend');
const PATIENT_APP_DIR = path.join(REPO_ROOT, 'CAREID_patient_app');
const DOCTOR_APP_DIR = path.join(REPO_ROOT, 'CAREID_doctor_app');

const FORBIDDEN_HOST_PATTERNS: RegExp[] = [
  /(^|\.)prod\./i,
  /(^|\.)production\./i,
  /api\.careid\./i,
  /\.careid\.in$/i,
  /\.vnvision\.in$/i,
];
const FORBIDDEN_EXACT_HOSTS = new Set(['360api.vnvision.in', 'qr.vnvision.in']);

const TIER_SPEC_MAP: Record<Exclude<RunnerTier, 'all'>, string> = {
  '1': 'qr-scan-tier1-features.e2e-spec.ts',
  '2': 'qr-scan-tier2-boundary-security.e2e-spec.ts',
  '3': 'qr-scan-tier3-cross-feature.e2e-spec.ts',
  '4': 'qr-scan-tier4-clinical-workflows.e2e-spec.ts',
};

function parseArgs(argv: string[]): RunnerOptions {
  let rawMode = (process.env.QR_E2E_MODE || '').trim().toLowerCase();
  const modeArg = argv.find((a) => a.startsWith('--mode='));
  if (modeArg) {
    rawMode = modeArg.slice('--mode='.length).trim().toLowerCase();
  }
  if (rawMode !== 'contract' && rawMode !== 'live') {
    throw new Error(
      `Invalid or missing --mode / QR_E2E_MODE ('${rawMode}'). Must explicitly specify --mode=contract or --mode=live.`,
    );
  }

  const tierArg = argv.find((a) => a.startsWith('--tier='));
  const rawTier = tierArg ? tierArg.slice('--tier='.length).trim().toLowerCase() : 'all';
  if (!['1', '2', '3', '4', 'all'].includes(rawTier)) {
    throw new Error(`Invalid --tier='${rawTier}'. Expected 1, 2, 3, 4, or all.`);
  }

  const filterArg = argv.find((a) => a.startsWith('--filter='));
  const filter = filterArg ? filterArg.slice('--filter='.length).trim() : undefined;

  return {
    mode: rawMode as RunnerMode,
    tier: rawTier as RunnerTier,
    includeFlutter: argv.includes('--include-flutter'),
    includeAppJourney: argv.includes('--include-app-journey'),
    json: argv.includes('--json'),
    filter: filter && filter.length > 0 ? filter : undefined,
  };
}

function assertSafeTargetUrl(rawUrl: string, label: string): void {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    throw new Error(`SAFETY ABORT: Invalid ${label} URL '${rawUrl}'.`);
  }
  const host = parsed.hostname.toLowerCase();
  if (FORBIDDEN_EXACT_HOSTS.has(host) || FORBIDDEN_HOST_PATTERNS.some((p) => p.test(host))) {
    throw new Error(`SAFETY ABORT: ${label} targets forbidden production host '${parsed.hostname}'.`);
  }
  if (parsed.port === '5432') {
    throw new Error(`SAFETY ABORT: ${label} targets forbidden port 5432.`);
  }
}

function assertSafeEnvironment(mode: RunnerMode): { apiBaseUrl: string } {
  const dbUrl = process.env.DATABASE_URL?.trim();
  if (dbUrl) {
    let parsedDb: URL;
    try {
      parsedDb = new URL(dbUrl);
    } catch {
      throw new Error(`SAFETY ABORT: DATABASE_URL is not a valid URL.`);
    }
    const dbPort = parsedDb.port || '5432';
    if (dbPort === '5432') {
      throw new Error(`SAFETY ABORT: DATABASE_URL points to forbidden Postgres port 5432.`);
    }
    const dbHost = parsedDb.hostname.toLowerCase();
    if (FORBIDDEN_EXACT_HOSTS.has(dbHost) || FORBIDDEN_HOST_PATTERNS.some((p) => p.test(dbHost))) {
      throw new Error(`SAFETY ABORT: DATABASE_URL targets forbidden host '${parsedDb.hostname}'.`);
    }
  }

  const apiBaseUrl = (process.env.QR_E2E_API_BASE_URL || 'http://localhost:3001/api/v1').replace(/\/+$/, '');
  const publicBaseUrl = (process.env.QR_E2E_PUBLIC_BASE_URL || 'http://192.168.10.110:3001').replace(/\/+$/, '');
  const publicFetchUrl = process.env.QR_E2E_PUBLIC_FETCH_URL?.trim();

  if (mode === 'live') {
    assertSafeTargetUrl(apiBaseUrl, 'QR_E2E_API_BASE_URL');
    assertSafeTargetUrl(publicFetchUrl || publicBaseUrl, publicFetchUrl ? 'QR_E2E_PUBLIC_FETCH_URL' : 'QR_E2E_PUBLIC_BASE_URL');
  }

  return { apiBaseUrl };
}

async function checkLiveHealth(apiBaseUrl: string): Promise<void> {
  const healthUrl = `${apiBaseUrl}/health`;
  const res = await fetch(healthUrl, { headers: { Connection: 'close' } });
  if (!res.ok) {
    throw new Error(`Live backend health check failed at ${healthUrl} with HTTP ${res.status}.`);
  }
}

function runShellCommand(
  cmd: string,
  args: string[],
  cwd: string,
  envOverrides?: Record<string, string>,
): { status: number; stdout: string; stderr: string; durationMs: number } {
  const start = Date.now();
  const isWin = process.platform === 'win32';
  const result = isWin
    ? spawnSync('cmd.exe', ['/d', '/s', '/c', [cmd, ...args].map(quoteWinArg).join(' ')], {
        cwd,
        env: { ...process.env, ...(envOverrides || {}) },
        encoding: 'utf8',
        maxBuffer: 30 * 1024 * 1024,
      })
    : spawnSync(cmd, args, {
        cwd,
        env: { ...process.env, ...(envOverrides || {}) },
        encoding: 'utf8',
        maxBuffer: 30 * 1024 * 1024,
      });

  return {
    status: result.status ?? 1,
    stdout: result.stdout || '',
    stderr: result.stderr || '',
    durationMs: Date.now() - start,
  };
}

function quoteWinArg(arg: string): string {
  if (/^[A-Za-z0-9_./:=+-]+$/.test(arg)) return arg;
  return `"${arg.replace(/"/g, '\\"')}"`;
}

function runTypecheck(): TrackStepResult {
  const args = ['--no-install', 'tsc', '-p', 'test/qr-e2e/tsconfig.json', '--noEmit'];
  const res = runShellCommand('npx', args, BACKEND_DIR);
  return {
    track: 'backend',
    name: 'TypeScript typecheck (test/qr-e2e/tsconfig.json)',
    command: `npx ${args.join(' ')}`,
    cwd: BACKEND_DIR,
    exitCode: res.status,
    passed: res.status === 0 ? 1 : 0,
    failed: res.status === 0 ? 0 : 1,
    total: 1,
    durationMs: res.durationMs,
    ok: res.status === 0,
    error: res.status === 0 ? undefined : (res.stderr || res.stdout).trim().slice(0, 2000),
  };
}

function runPythonSelfTest(): TrackStepResult {
  const pythonBin = process.env.PYTHON_BIN?.trim() || 'python';
  const args = ['test/qr-e2e/verifiers/qr_pdf_verifier.py', '--self-test'];
  const res = runShellCommand(pythonBin, args, BACKEND_DIR);
  let passed = 0;
  let failed = 0;
  let total = 0;
  let ok = res.status === 0;
  try {
    const parsed = JSON.parse(res.stdout.trim()) as { ok?: boolean; passed?: number; failed?: number; total?: number };
    passed = Number(parsed.passed ?? 0);
    failed = Number(parsed.failed ?? 0);
    total = Number(parsed.total ?? passed + failed);
    ok = res.status === 0 && Boolean(parsed.ok);
  } catch {
    total = 1;
    passed = res.status === 0 ? 1 : 0;
    failed = res.status === 0 ? 0 : 1;
  }
  return {
    track: 'qr-pdf-verifier',
    name: 'Python QR/PDF verifier self-test',
    command: `${pythonBin} ${args.join(' ')}`,
    cwd: BACKEND_DIR,
    exitCode: res.status,
    passed,
    failed,
    total,
    durationMs: res.durationMs,
    ok,
    error: ok ? undefined : (res.stderr || res.stdout).trim().slice(0, 2000),
  };
}

function runBackendJest(opts: RunnerOptions): TrackStepResult {
  const args = [
    '--no-install',
    'jest',
    '--config',
    'test/qr-e2e/jest.qr-scan.e2e.config.js',
    '--no-coverage',
    '--runInBand',
    '--json',
  ];
  if (opts.tier !== 'all') {
    args.push(TIER_SPEC_MAP[opts.tier]);
  }
  if (opts.filter) {
    args.push('-t', opts.filter);
  }

  const res = runShellCommand('npx', args, BACKEND_DIR, { QR_E2E_MODE: opts.mode });

  let passed = 0;
  let failed = 0;
  let total = 0;
  let parsedOk = false;
  let errSnippet: string | undefined;

  const jsonStart = res.stdout.indexOf('{');
  if (jsonStart >= 0) {
    try {
      const jestJson = JSON.parse(res.stdout.slice(jsonStart)) as {
        success?: boolean;
        numPassedTests?: number;
        numFailedTests?: number;
        numTotalTests?: number;
        testResults?: Array<{ message?: string; status?: string }>;
      };
      passed = Number(jestJson.numPassedTests ?? 0);
      failed = Number(jestJson.numFailedTests ?? 0);
      total = Number(jestJson.numTotalTests ?? passed + failed);
      parsedOk = Boolean(jestJson.success) && res.status === 0;
      if (!parsedOk && Array.isArray(jestJson.testResults)) {
        const failMsgs = jestJson.testResults
          .filter((tr) => tr.status === 'failed' && tr.message)
          .map((tr) => tr.message!)
          .join('\n');
        if (failMsgs) errSnippet = failMsgs.slice(0, 3000);
      }
    } catch {
      parsedOk = false;
    }
  }

  if (total === 0 && res.status !== 0) {
    total = 1;
    failed = 1;
    errSnippet = errSnippet || (res.stderr || res.stdout).trim().slice(0, 2000);
  }

  return {
    track: 'backend',
    name: `Backend QR Scan Jest E2E (mode=${opts.mode}, tier=${opts.tier})`,
    command: `npx ${args.join(' ')}`,
    cwd: BACKEND_DIR,
    exitCode: res.status,
    passed,
    failed,
    total,
    durationMs: res.durationMs,
    ok: parsedOk,
    error: parsedOk ? undefined : errSnippet,
  };
}

function parseFlutterMachineCounts(stdout: string, exitCode: number): { passed: number; failed: number; total: number } {
  const testResults = new Map<number, { result?: string; skipped?: boolean; hidden?: boolean }>();
  for (const line of stdout.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed.startsWith('{')) continue;
    try {
      const evt = JSON.parse(trimmed) as {
        type?: string;
        test?: { id?: number; name?: string };
        testID?: number;
        result?: string;
        skipped?: boolean;
        hidden?: boolean;
      };
      if (evt.type === 'testStart' && evt.test?.id !== undefined) {
        testResults.set(evt.test.id, {});
      } else if (evt.type === 'testDone' && evt.testID !== undefined) {
        testResults.set(evt.testID, {
          result: evt.result,
          skipped: evt.skipped,
          hidden: evt.hidden,
        });
      }
    } catch {
      // Ignore non-JSON lines
    }
  }

  let passed = 0;
  let failed = 0;
  for (const entry of testResults.values()) {
    if (entry.hidden || entry.skipped) continue;
    if (entry.result === 'success') passed += 1;
    else if (entry.result) failed += 1;
  }
  const total = passed + failed;
  if (total === 0) {
    return exitCode === 0 ? { passed: 1, failed: 0, total: 1 } : { passed: 0, failed: 1, total: 1 };
  }
  return { passed, failed, total };
}

function runFlutterAppChecks(
  appLabel: string,
  appDir: string,
  includeAppJourney: boolean,
): TrackStepResult[] {
  const results: TrackStepResult[] = [];
  const e2eRel = 'test/e2e_qr_secure_scan';
  if (!fs.existsSync(path.join(appDir, e2eRel))) {
    results.push({
      track: appLabel,
      name: `${appLabel} QR Secure Scan E2E`,
      command: 'N/A',
      cwd: appDir,
      exitCode: 1,
      passed: 0,
      failed: 1,
      total: 1,
      durationMs: 0,
      ok: false,
      error: `Missing directory ${path.join(appDir, e2eRel)}`,
    });
    return results;
  }

  const analyzeArgs = ['analyze', '--no-pub', `${e2eRel}/`];
  const analyzeRes = runShellCommand('flutter', analyzeArgs, appDir);
  results.push({
    track: appLabel,
    name: `${appLabel} flutter analyze`,
    command: `flutter ${analyzeArgs.join(' ')}`,
    cwd: appDir,
    exitCode: analyzeRes.status,
    passed: analyzeRes.status === 0 ? 1 : 0,
    failed: analyzeRes.status === 0 ? 0 : 1,
    total: 1,
    durationMs: analyzeRes.durationMs,
    ok: analyzeRes.status === 0,
    error: analyzeRes.status === 0 ? undefined : (analyzeRes.stderr || analyzeRes.stdout).trim().slice(0, 2000),
  });

  const targets = includeAppJourney
    ? [`${e2eRel}/contract_harness/`, `${e2eRel}/app_journey/`]
    : [`${e2eRel}/contract_harness/`];

  for (const target of targets) {
    const testArgs = ['test', '--no-pub', '--reporter', 'json', target];
    const testRes = runShellCommand('flutter', testArgs, appDir);
    const counts = parseFlutterMachineCounts(testRes.stdout, testRes.status);
    results.push({
      track: appLabel,
      name: `${appLabel} ${target}`,
      command: `flutter ${testArgs.join(' ')}`,
      cwd: appDir,
      exitCode: testRes.status,
      passed: counts.passed,
      failed: counts.failed,
      total: counts.total,
      durationMs: testRes.durationMs,
      ok: testRes.status === 0 && counts.failed === 0,
      error: testRes.status === 0 ? undefined : (testRes.stderr || testRes.stdout).trim().slice(0, 2000),
    });
  }

  return results;
}

async function main(): Promise<void> {
  const opts = parseArgs(process.argv.slice(2));
  const { apiBaseUrl } = assertSafeEnvironment(opts.mode);

  const log = (line: string) => {
    const stream = opts.json ? process.stderr : process.stdout;
    stream.write(`${line}\n`);
  };

  log('='.repeat(78));
  log(' CareID Secure QR Scan — Unified Opaque-Box E2E Runner (Tiers 1-4)');
  log(` Mode           : ${opts.mode}`);
  log(` Tier           : ${opts.tier}`);
  log(` Include Flutter: ${opts.includeFlutter}`);
  if (opts.mode === 'live') {
    log(` Live API Base  : ${apiBaseUrl}`);
  }
  if (opts.filter) {
    log(` Filter         : ${opts.filter}`);
  }
  log('='.repeat(78));

  if (opts.mode === 'live') {
    await checkLiveHealth(apiBaseUrl);
    log(`[Preflight] Live backend healthy at ${apiBaseUrl}/health`);
  }

  const steps: TrackStepResult[] = [];

  log('[1/3] Running backend QR E2E TypeScript check...');
  steps.push(runTypecheck());

  log('[2/3] Running Python QR/PDF verifier self-test...');
  steps.push(runPythonSelfTest());

  log(`[3/3] Running Backend QR Scan Jest suite (mode=${opts.mode}, tier=${opts.tier})...`);
  steps.push(runBackendJest(opts));

  if (opts.includeFlutter) {
    log('[Flutter 1/2] Running Patient App QR E2E suite...');
    steps.push(...runFlutterAppChecks('flutter-patient', PATIENT_APP_DIR, opts.includeAppJourney));

    log('[Flutter 2/2] Running Doctor App QR E2E suite...');
    steps.push(...runFlutterAppChecks('flutter-doctor', DOCTOR_APP_DIR, opts.includeAppJourney));
  }

  const totals = steps.reduce(
    (acc, s) => {
      acc.passed += s.passed;
      acc.failed += s.failed;
      acc.total += s.total;
      acc.durationMs += s.durationMs;
      return acc;
    },
    { passed: 0, failed: 0, total: 0, durationMs: 0 },
  );
  const allOk = steps.every((s) => s.ok);

  if (opts.json) {
    process.stdout.write(
      JSON.stringify(
        {
          ok: allOk,
          mode: opts.mode,
          tier: opts.tier,
          includeFlutter: opts.includeFlutter,
          totals,
          steps,
        },
        null,
        2,
      ) + '\n',
    );
  } else {
    log('\n' + '-'.repeat(78));
    for (const s of steps) {
      const badge = s.ok ? 'PASS' : 'FAIL';
      log(
        `[${badge}] ${s.name} — ${s.passed}/${s.total} passed (${s.failed} failed, ${s.durationMs}ms)`,
      );
      if (!s.ok && s.error) {
        log(`  Error: ${s.error}`);
      }
    }
    log('-'.repeat(78));
    log(
      `TOTAL: ${totals.passed}/${totals.total} passed, ${totals.failed} failed (${totals.durationMs}ms) — ${
        allOk ? 'PASS' : 'FAIL'
      }`,
    );
  }

  process.exit(allOk ? 0 : 1);
}

main().catch((err: unknown) => {
  const msg = err instanceof Error ? err.stack || err.message : String(err);
  process.stderr.write(`FATAL RUNNER ERROR: ${msg}\n`);
  process.exit(1);
});
