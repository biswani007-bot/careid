# CareID Secure QR Scan — Unified E2E Runner

Unified Node.js (`v25.7.0+`, zero extra npm dependencies) orchestrator for the CareID Secure Patient QR Scanning E2E suites (Tiers 1–4).

## Usage

From `D:\careid\e2e_tests\qr_secure_scan`:

```powershell
# Contract mode (offline validation against ContractReferenceServer; safe during M1–M3)
node --experimental-strip-types runner.ts --mode=contract --tier=all

# Run a single tier in contract mode
node --experimental-strip-types runner.ts --mode=contract --tier=1
node --experimental-strip-types runner.ts --mode=contract --tier=4

# Include Patient & Doctor Flutter contract_harness checks + flutter analyze
node --experimental-strip-types runner.ts --mode=contract --tier=all --include-flutter

# Machine-readable JSON summary
node --experimental-strip-types runner.ts --mode=contract --tier=all --json

# Live local integration Docker mode (M4; targets http://localhost:3001/api/v1)
node --experimental-strip-types runner.ts --mode=live --tier=all
```

## CLI Flags
- `--mode=contract|live` (required unless `QR_E2E_MODE` is set)
- `--tier=1|2|3|4|all` (default: `all`)
- `--filter=<substr>` — Jest `-t` test name filter
- `--include-flutter` — Also run `flutter analyze` and `contract_harness/` tests for `CAREID_patient_app` and `CAREID_doctor_app`
- `--include-app-journey` — When used with `--include-flutter`, also run `app_journey/` Flutter tests
- `--json` — Emit aggregated JSON summary on stdout

## Safety Guards
- Rejects production hosts (`360api.vnvision.in`, `qr.vnvision.in`, `.vnvision.in`, `.careid.in`, `prod.`, `production.`).
- Rejects Postgres port `5432` in `DATABASE_URL` or target URLs.
- Protects seeded accounts `+16505550003` and `+16505550004` inside the backend Jest suite; all synthetic test accounts use `+1XXX5559XXX` with `afterAll` cleanup.
