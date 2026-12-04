import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  CliUsageError,
  filterMatrixCases,
  formatDryRunPlan,
  getUsageText,
  parseCliArgs,
} from './lib/cli.mjs';
import { buildConfig } from './lib/config.mjs';
import { HttpClient } from './lib/http_client.mjs';
import {
  buildApiSummary,
  buildSanitizedR1Report,
  formatR1Markdown,
} from './lib/sanitizer.mjs';
import { runMatrixCases } from './lib/tiers.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
export const DEFAULT_MATRIX_PATH = path.join(__dirname, 'test_matrix.json');

export async function loadTestMatrix(matrixPath = DEFAULT_MATRIX_PATH) {
  const raw = await fs.readFile(matrixPath, 'utf8');
  return JSON.parse(raw);
}

export async function runHarness({
  argv = process.argv.slice(2),
  env = process.env,
  fetchImpl = globalThis.fetch,
  matrixPath = DEFAULT_MATRIX_PATH,
  stdout = (msg) => console.log(msg),
  stderr = (msg) => console.error(msg),
  runTag,
} = {}) {
  let opts;
  try {
    opts = parseCliArgs(argv);
  } catch (err) {
    if (err instanceof CliUsageError) {
      stderr(`${err.message}\n\n${getUsageText()}`);
      return { exitCode: err.exitCode, dryRun: false, summary: null };
    }
    throw err;
  }

  if (opts.help) {
    stdout(getUsageText());
    return { exitCode: 0, dryRun: true, summary: null };
  }

  const matrix = await loadTestMatrix(matrixPath);
  const config = buildConfig({ baseUrl: opts.baseUrl, outDir: opts.outDir, env });
  const selectedCases = filterMatrixCases(matrix, opts.tier);

  if (opts.dryRun) {
    stdout(formatDryRunPlan({ config, matrix, tier: opts.tier, selectedCases }));
    return { exitCode: 0, dryRun: true, selectedCount: selectedCases.length, summary: null };
  }

  const client = new HttpClient({ baseUrl: config.baseUrl, fetchImpl });
  const { results, ctx } = await runMatrixCases({
    cases: selectedCases,
    client,
    config,
    runTag,
  });

  const runMeta = {
    baseUrl: config.baseUrl,
    tier: opts.tier,
    otpVerifyCalls: client.otpVerifyCallCount,
  };
  const r1Report = buildSanitizedR1Report({ runMeta, r1State: ctx.r1State, results });
  const r1Md = formatR1Markdown(r1Report);
  const summary = buildApiSummary({ runMeta, results });

  await fs.mkdir(config.outDir, { recursive: true });
  await fs.writeFile(
    path.join(config.outDir, 'r1_diagnostic_report.json'),
    `${JSON.stringify(r1Report, null, 2)}\n`,
    'utf8',
  );
  await fs.writeFile(path.join(config.outDir, 'r1_diagnostic_report.md'), `${r1Md}\n`, 'utf8');
  await fs.writeFile(
    path.join(config.outDir, 'api_e2e_summary.json'),
    `${JSON.stringify(summary, null, 2)}\n`,
    'utf8',
  );

  stdout(
    `Completed tier=${opts.tier}: ${summary.counts.passed} passed, ${summary.counts.failed} failed, ${summary.counts.skippedAdbOnly} skipped (ADB-only). OTP verify calls: ${client.otpVerifyCallCount}. Evidence written to ${config.outDir}`,
  );
  if (summary.counts.failed > 0) {
    for (const f of results.filter((r) => r.status === 'failed')) {
      stderr(`FAIL ${f.id}: ${f.error}`);
    }
  }

  return {
    exitCode: summary.counts.failed === 0 ? 0 : 1,
    dryRun: false,
    summary,
    r1Report,
  };
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === __filename;
if (isMain) {
  runHarness()
    .then((res) => {
      process.exitCode = res.exitCode;
    })
    .catch((err) => {
      console.error(err?.stack || err);
      process.exitCode = 1;
    });
}
