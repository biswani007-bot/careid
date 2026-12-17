# CareID Opaque-Box E2E Test Suite

Zero-dependency TypeScript E2E verification suite runnable directly on Node.js `v25.7.0+` via `--experimental-strip-types`.

## Prerequisites
1. Local CareID integration stack running via `D:\careid\docker-compose.integration.yml`:
   - Backend API: `http://localhost:3001/api/v1` (with `ENABLE_TEST_OTP=true`, `ENABLE_LOCAL_SMS_INBOX=true`)
   - Doctor Web SPA: `http://localhost:5173`
2. Node.js `v25.7.0` or later (`node --version`).

## Running the Suite

```powershell
cd D:\careid\e2e_tests
npm test
# or directly:
node --experimental-strip-types runner.ts
```

### Runner CLI Options
- `--tier=1` | `--tier=2` | `--tier=3` | `--tier=4` | `--tier=all` (default: `all`)
- `--filter=<substr>` — Run only tests whose ID, feature, requirement, or title contains `<substr>` (case-insensitive)
- `--json` — Emit structured JSON report to stdout (human-readable progress goes to stderr or is suppressed)

Examples:
```powershell
node --experimental-strip-types runner.ts --tier=1
node --experimental-strip-types runner.ts --filter=T1-F3
node --experimental-strip-types runner.ts --tier=4 --json
```

## Non-Destructive Safety Guarantees
- **Strict Environment Guard (`support/env-guard.ts`)**: Hard-aborts immediately if `CAREID_E2E_BASE_URL` or `CAREID_DOCTOR_WEB_URL` points outside `localhost` / `127.0.0.1` (`3001` / `5173`) or references `360api.vnvision.in`.
- **Pre-Existing Data Preservation**: Pre-existing accounts (`biswaswagat`, `testing`, `yhhvg`, `Sophia Davis`), historical prescriptions, and legacy `2026-12-03` `medical_reports` rows are inspected **read-only** and protected by `PROTECTED_PREEXISTING_IDS` in `support/cleanup.ts`.
- **Isolated Synthetic Writes & Cleanup**: Write tests onboard fresh synthetic patient accounts (`+16505559<runSeed><seq>`), tag synthetic artifacts with `[E2E-TEST-<runId>]`, and clean up ONLY synthetic IDs created during the active run in `finally` blocks.
- **Secret Hygiene**: Never reads, logs, or prints `D:\careid\backend\secrets\`, `private_key`, or Bearer tokens.

## Architecture Overview
- `runner.ts` — CLI entrypoint, preflight checks, rate-limit reset, suite orchestration.
- `support/`:
  - `env-guard.ts` — URL guard and health preflight (`GET /api/v1/health`, `GET http://localhost:5173`).
  - `http-client.ts` — Typed `fetch` wrapper (JSON + `FormData`), NestJS envelope unwrapper, secret-redacting error formatter.
  - `auth.ts` — Rate-limit reset, OTP authentication + token cache, synthetic patient onboarding, doctor authorization helpers.
  - `cleanup.ts` — Per-test/per-run synthetic resource registry & safe `finally` teardown.
  - `fixtures.ts` — Known integration IDs, synthetic PNG/PDF builders, JWT decoder, and TEST 12 frontend/git secret scanner.
  - `harness.ts` — Test registry, tier/filter runner, per-tier & per-feature summary, JSON output mode.
- `suites/`:
  - `tier1-feature-coverage.ts` — 40 feature-coverage tests (`T1-F1-01`..`T1-F8-05`, 5 per feature `E2E-F1`..`E2E-F8`).
  - `tier2-boundary-corner.ts` — 40 boundary & negative tests (`T2-F1-01`..`T2-F8-05`, 5 per feature `E2E-F1`..`E2E-F8`).
  - `tier3-cross-feature.ts` — 12 cross-feature pairwise tests (`T3-01`..`T3-12`).
  - `tier4-real-world-journeys.ts` — 6 real-world clinical journey scenarios (`T4-01`..`T4-06`).
