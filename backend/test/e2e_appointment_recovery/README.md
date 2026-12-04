# Appointment Details & Cancellation Recovery — Backend API E2E Suite (F14)

Requirement-driven, opaque-box E2E API suite covering Tiers 1–4 (`E2E-F1`..`E2E-F12`) derived from `ORIGINAL_REQUEST.md` and `PROJECT.md § Interface Contracts`.

## Modes (`APPT_E2E_MODE`)
- `APPT_E2E_MODE=contract` — Launches the ephemeral in-process `node:http` `ContractReferenceServer` (`127.0.0.1:0`) enforcing `PROJECT.md § Interface Contracts` (auth, IDOR `403`, consent withdrawal `403`, referral linkage, direct-vs-referral, duplicate cancel `409`/`400`, `returnReferral`, slot overlap `409`, validation errors `400`).
- `APPT_E2E_MODE=live` — Targets the integration backend (`APPT_E2E_API_BASE_URL`, default `http://localhost:3001/api/v1`). Refuses port `5432`, production hosts, and seeded accounts (`+16505550003`, `+16505550004`). All synthetic actors use `+1XXX5559XXX` and are cleaned up in `afterAll`.

## Commands (from `D:\careid\backend`)
```powershell
npx --no-install tsc -p test/e2e_appointment_recovery/tsconfig.json --noEmit
$env:APPT_E2E_MODE='contract'; npx --no-install jest --config test/e2e_appointment_recovery/jest.e2e.config.js --no-coverage --runInBand
```
