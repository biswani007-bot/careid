import { BASE_URL, DOCTOR_WEB_URL, assertSafeEnvironment, runPreflightChecks } from './support/env-guard.ts';
import { resetRateLimits } from './support/auth.ts';
import { runRegisteredTests, type RunOptions } from './support/harness.ts';

// Register Tiers 1-4 (40 + 40 + 12 + 6 = 98 test cases)
import './suites/tier1-feature-coverage.ts';
import './suites/tier2-boundary-corner.ts';
import './suites/tier3-cross-feature.ts';
import './suites/tier4-real-world-journeys.ts';

function parseArgs(argv: string[]): RunOptions {
  const tierArg = argv.find((a) => a.startsWith('--tier='));
  const rawTier = tierArg ? tierArg.split('=')[1].trim() : 'all';
  const tier = (['1', '2', '3', '4', 'all'].includes(rawTier) ? rawTier : 'all') as RunOptions['tier'];

  const filterArg = argv.find((a) => a.startsWith('--filter='));
  const filter = filterArg ? filterArg.slice('--filter='.length).trim() : undefined;

  const json = argv.includes('--json');
  return { tier, filter, json };
}

function flushStream(stream: NodeJS.WriteStream): Promise<void> {
  return new Promise((resolve) => {
    if (stream.write('')) {
      resolve();
    } else {
      stream.once('drain', resolve);
    }
  });
}

async function main(): Promise<void> {
  const opts = parseArgs(process.argv.slice(2));
  assertSafeEnvironment();

  const log = (msg: string) => {
    if (opts.json) process.stderr.write(`${msg}\n`);
    else process.stdout.write(`${msg}\n`);
  };

  log('='.repeat(78));
  log(' CareID Opaque-Box E2E Test Suite (Tiers 1-4)');
  log(` API Base URL  : ${BASE_URL}`);
  log(` Doctor Web URL: ${DOCTOR_WEB_URL}`);
  log('='.repeat(78));

  const preflight = await runPreflightChecks();
  log(`Preflight OK: API /health=${preflight.apiStatus}, Doctor Web=${preflight.doctorWebStatus}`);

  await resetRateLimits();
  log('Rate limits reset via /test-support/rate-limit/reset.\n');

  const { exitCode } = await runRegisteredTests(opts);
  await Promise.all([flushStream(process.stdout), flushStream(process.stderr)]);
  process.exit(exitCode);
}

main().catch(async (err: unknown) => {
  const msg = err instanceof Error ? err.stack || err.message : String(err);
  process.stderr.write(`FATAL E2E RUNNER ERROR: ${msg}\n`);
  await Promise.all([flushStream(process.stdout), flushStream(process.stderr)]);
  process.exit(1);
});
