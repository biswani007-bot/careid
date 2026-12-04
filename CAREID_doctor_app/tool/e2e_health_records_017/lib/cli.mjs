import { maskPhone } from './config.mjs';

const VALID_TIERS = new Set(['1', '2', '3', '4', 'all']);

export class CliUsageError extends Error {
  constructor(message) {
    super(message);
    this.name = 'CliUsageError';
    this.exitCode = 2;
  }
}

export function getUsageText() {
  return [
    'Usage: node api_e2e_harness.mjs [options]',
    '',
    'Options:',
    '  --dry-run            Validate test_matrix.json and print selected plan without network calls',
    '  --tier <1|2|3|4|all> Select tier to execute (default: all)',
    '  --base-url <url>     Backend API base URL (default: CAREID_API_BASE_URL or http://localhost:3001/api/v1)',
    '  --out-dir <path>     Evidence output directory (default: audit_reports/HEALTH_RECORDS_017/evidence)',
    '  -h, --help           Show this help text',
  ].join('\n');
}

export function parseCliArgs(argv) {
  const opts = {
    dryRun: false,
    tier: 'all',
    baseUrl: undefined,
    outDir: undefined,
    help: false,
  };

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--dry-run') {
      opts.dryRun = true;
    } else if (arg === '--help' || arg === '-h') {
      opts.help = true;
    } else if (arg === '--tier') {
      const next = argv[++i];
      if (!next || !VALID_TIERS.has(String(next).toLowerCase())) {
        throw new CliUsageError(`Invalid --tier value: ${next ?? '(missing)'}`);
      }
      opts.tier = String(next).toLowerCase();
    } else if (arg.startsWith('--tier=')) {
      const val = arg.slice('--tier='.length).toLowerCase();
      if (!VALID_TIERS.has(val)) {
        throw new CliUsageError(`Invalid --tier value: ${val}`);
      }
      opts.tier = val;
    } else if (arg === '--base-url') {
      const next = argv[++i];
      if (!next) {
        throw new CliUsageError('Missing value for --base-url');
      }
      opts.baseUrl = next;
    } else if (arg.startsWith('--base-url=')) {
      const val = arg.slice('--base-url='.length);
      if (!val) {
        throw new CliUsageError('Missing value for --base-url');
      }
      opts.baseUrl = val;
    } else if (arg === '--out-dir') {
      const next = argv[++i];
      if (!next) {
        throw new CliUsageError('Missing value for --out-dir');
      }
      opts.outDir = next;
    } else if (arg.startsWith('--out-dir=')) {
      const val = arg.slice('--out-dir='.length);
      if (!val) {
        throw new CliUsageError('Missing value for --out-dir');
      }
      opts.outDir = val;
    } else {
      throw new CliUsageError(`Unknown CLI option: ${arg}`);
    }
  }

  return opts;
}

export function filterMatrixCases(matrix, tier) {
  const cases = Array.isArray(matrix?.cases) ? matrix.cases : [];
  if (!tier || tier === 'all') {
    return cases;
  }
  const tierNum = Number(tier);
  return cases.filter((c) => Number(c.tier) === tierNum);
}

export function formatDryRunPlan({ config, matrix, tier, selectedCases }) {
  const apiCases = selectedCases.filter((c) => c.surface === 'api' || c.surface === 'both');
  const adbOnlyCases = selectedCases.filter((c) => c.surface === 'adb');
  const lines = [
    `Track: ${matrix.track} (v${matrix.version})`,
    `Mode: DRY-RUN (zero network requests)`,
    `Base URL: ${config.baseUrl}`,
    `Out Dir: ${config.outDir}`,
    `Tier Filter: ${tier}`,
    `Matrix Totals: ${matrix.cases.length} total | ${selectedCases.length} selected (${apiCases.length} API/both, ${adbOnlyCases.length} ADB-only)`,
    'Personas (masked):',
    `  - patientA: ${maskPhone(config.personas.patientA.phone)} (${config.personas.patientA.role})`,
    `  - patientB: ${maskPhone(config.personas.patientB.phone)} (${config.personas.patientB.role})`,
    `  - authDoctor: ${maskPhone(config.personas.authDoctor.phone)} (${config.personas.authDoctor.role})`,
    `  - unauthDoctor: ${maskPhone(config.personas.unauthDoctor.phone)} (${config.personas.unauthDoctor.role})`,
    'Selected API / Cross-Surface Cases:',
    ...apiCases.map((c) => `  [Tier ${c.tier}] ${c.id} (${c.surface}) - ${c.title}`),
  ];
  return lines.join('\n');
}
