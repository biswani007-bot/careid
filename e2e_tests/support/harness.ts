import { redactSecrets } from './http-client.ts';

export type TierNumber = 1 | 2 | 3 | 4;

export interface TestMeta {
  tier: TierNumber;
  feature: string;
  requirement: string;
  title: string;
}

export interface RegisteredTest {
  id: string;
  meta: TestMeta;
  fn: () => Promise<void>;
}

export interface TestResult {
  id: string;
  tier: TierNumber;
  feature: string;
  requirement: string;
  title: string;
  status: 'PASS' | 'FAIL';
  durationMs: number;
  error?: string;
}

const registry: RegisteredTest[] = [];

export function testCase(id: string, meta: TestMeta, fn: () => Promise<void>): void {
  if (registry.some((t) => t.id === id)) {
    throw new Error(`Duplicate testCase ID registered: ${id}`);
  }
  registry.push({ id, meta, fn });
}

export function getRegisteredTests(): RegisteredTest[] {
  return [...registry];
}

export interface RunOptions {
  tier: 'all' | '1' | '2' | '3' | '4';
  filter?: string;
  json: boolean;
}

export interface SummaryReport {
  total: number;
  passed: number;
  failed: number;
  durationMs: number;
  byTier: Record<string, { total: number; passed: number; failed: number }>;
  byFeature: Record<string, { total: number; passed: number; failed: number }>;
  failures: Array<{ id: string; tier: TierNumber; feature: string; title: string; error: string }>;
  results: TestResult[];
}

export async function runRegisteredTests(opts: RunOptions): Promise<{ exitCode: number; summary: SummaryReport }> {
  let selected = getRegisteredTests();
  if (opts.tier !== 'all') {
    const targetTier = Number(opts.tier);
    selected = selected.filter((t) => t.meta.tier === targetTier);
  }
  if (opts.filter) {
    const q = opts.filter.toLowerCase();
    selected = selected.filter(
      (t) =>
        t.id.toLowerCase().includes(q) ||
        t.meta.feature.toLowerCase().includes(q) ||
        t.meta.requirement.toLowerCase().includes(q) ||
        t.meta.title.toLowerCase().includes(q),
    );
  }

  const log = (msg: string) => {
    if (opts.json) {
      process.stderr.write(`${msg}\n`);
    } else {
      process.stdout.write(`${msg}\n`);
    }
  };

  log(`Running ${selected.length} test case(s) (tier=${opts.tier}${opts.filter ? `, filter=${opts.filter}` : ''})...\n`);

  const results: TestResult[] = [];
  const suiteStart = Date.now();

  for (const tc of selected) {
    const start = Date.now();
    try {
      await Promise.race([
        tc.fn(),
        new Promise<never>((_, reject) =>
          setTimeout(() => reject(new Error(`Test timed out after 30000ms`)), 30000),
        ),
      ]);
      const durationMs = Date.now() - start;
      results.push({
        id: tc.id,
        tier: tc.meta.tier,
        feature: tc.meta.feature,
        requirement: tc.meta.requirement,
        title: tc.meta.title,
        status: 'PASS',
        durationMs,
      });
      log(`  [PASS] ${tc.id} (${tc.meta.feature}) — ${tc.meta.title} (${durationMs}ms)`);
    } catch (err: unknown) {
      const durationMs = Date.now() - start;
      const rawMsg = err instanceof Error ? err.message : String(err);
      const error = redactSecrets(rawMsg).split('\n').slice(0, 4).join(' | ');
      results.push({
        id: tc.id,
        tier: tc.meta.tier,
        feature: tc.meta.feature,
        requirement: tc.meta.requirement,
        title: tc.meta.title,
        status: 'FAIL',
        durationMs,
        error,
      });
      log(`  [FAIL] ${tc.id} (${tc.meta.feature}) — ${tc.meta.title} (${durationMs}ms)\n         ${error}`);
    }
  }

  const durationMs = Date.now() - suiteStart;
  const byTier: SummaryReport['byTier'] = {};
  const byFeature: SummaryReport['byFeature'] = {};

  for (const r of results) {
    const tk = `Tier ${r.tier}`;
    byTier[tk] ??= { total: 0, passed: 0, failed: 0 };
    byTier[tk].total += 1;
    if (r.status === 'PASS') byTier[tk].passed += 1;
    else byTier[tk].failed += 1;

    byFeature[r.feature] ??= { total: 0, passed: 0, failed: 0 };
    byFeature[r.feature].total += 1;
    if (r.status === 'PASS') byFeature[r.feature].passed += 1;
    else byFeature[r.feature].failed += 1;
  }

  const passed = results.filter((r) => r.status === 'PASS').length;
  const failed = results.length - passed;
  const failures = results
    .filter((r) => r.status === 'FAIL')
    .map((r) => ({
      id: r.id,
      tier: r.tier,
      feature: r.feature,
      title: r.title,
      error: r.error || 'Unknown error',
    }));

  const summary: SummaryReport = {
    total: results.length,
    passed,
    failed,
    durationMs,
    byTier,
    byFeature,
    failures,
    results,
  };

  if (opts.json) {
    process.stdout.write(`${JSON.stringify(summary, null, 2)}\n`);
  } else {
    log('\n' + '='.repeat(78));
    log(`SUMMARY: ${passed}/${results.length} passed, ${failed} failed (${durationMs}ms)`);
    log('By Tier:');
    for (const [k, v] of Object.entries(byTier)) {
      log(`  ${k}: ${v.passed}/${v.total} passed (${v.failed} failed)`);
    }
    log('By Feature:');
    for (const [k, v] of Object.entries(byFeature)) {
      log(`  ${k}: ${v.passed}/${v.total} passed (${v.failed} failed)`);
    }
    log('='.repeat(78));
  }

  return { exitCode: failed > 0 ? 1 : 0, summary };
}
