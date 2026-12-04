# CareID QR Identity-Sharing — Requirement-Driven Opaque-Box E2E Suite

Located at `D:\careid\backend\test\qr-e2e\` with zero edits to `backend/src/` or `backend/package.json`.

## Suite Structure
### Secure Patient QR Scanning Suite (`jest.qr-scan.e2e.config.js`, R2–R6)
- `qr-scan-tier1-features.e2e-spec.ts` — 20 isolated feature tests (`T1-F2-01` .. `T1-F5-05`, 5 per feature F2–F5)
- `qr-scan-tier2-boundary-security.e2e-spec.ts` — 24 boundary, corner, RBAC, and negative security tests (`T2-F2-01` .. `T2-F5-06`, 6 per feature F2–F5)
- `qr-scan-tier3-cross-feature.e2e-spec.ts` — 10 cross-feature pairwise interaction tests (`T3-01` .. `T3-10`)
- `qr-scan-tier4-clinical-workflows.e2e-spec.ts` — 6 end-to-end clinical workflow journeys (`T4-01` .. `T4-06`)
- `support/qr-scan-*.ts` — Dual-mode (`contract` / `live`) env guard, synthetic doctor/facility/patient/consent fixtures, transport, and `QrScanContractServer` (`keepAliveTimeout = 60_000`)

### Legacy Public-URL QR Suite (`jest.e2e.config.js`)
- `tier1-feature-coverage.e2e-spec.ts` — 70 isolated feature tests (`T1-F01-01` .. `T1-F14-05`)
- `tier2-boundary-corner.e2e-spec.ts` — 70 boundary, corner, and negative security tests (`T2-F01-01` .. `T2-F14-05`)
- `tier3-cross-feature.e2e-spec.ts` — 16 cross-feature pairwise interaction tests (`T3-01` .. `T3-16`)
- `tier4-real-world-scenarios.e2e-spec.ts` — 7 end-to-end real-world scenarios (`T4-01` .. `T4-07`)
- `verifiers/qr_pdf_verifier.py` & `verifiers/qr-pdf-verifier.ts` — Real QR PNG/SVG & 1-page A4 PDF (raster + vector `ContentStream`) decode verifier using global Python `3.14.3` (`cv2.QRCodeDetector` + `pypdf` + `PIL` + `numpy`)
- `support/` — Dual-transport opaque-box harness (`env-guard.ts`, `fixtures.ts`, `html-assertions.ts`, `transport.ts`, `contract-reference-server.ts`)

## Prerequisites
- Node.js `v25.7.0+` (run commands from `D:\careid\backend` using existing `node_modules` via `npx --no-install`)
- Global `python` (`Python 3.14.3`) on `PATH` with `opencv-python`, `pypdf`, `pillow`, `numpy` (do NOT use stale `backend\ocr-env`)

## Running Python QR/PDF Verifier Standalone (M3 Offline)
```powershell
cd D:\careid\backend
python test/qr-e2e/verifiers/qr_pdf_verifier.py --help
python test/qr-e2e/verifiers/qr_pdf_verifier.py --self-test
```

## Running in Contract Mode (M3 Offline Validation Only)
`QR_E2E_MODE` must be explicitly set (`contract` or `live`); if unset or invalid, the suite aborts immediately.
`QR_E2E_MODE=contract` validates the test harness, parsers, QR/PDF parity verifier, and `PROJECT.md` Interface Contracts against an ephemeral in-process `127.0.0.1` HTTP reference server — **never** treat `contract` mode as real Backend integration.
```powershell
cd D:\careid\backend
npx --no-install tsc -p test/qr-e2e/tsconfig.json --noEmit
$env:QR_E2E_MODE = "contract"
npx --no-install jest --config test/qr-e2e/jest.e2e.config.js --no-coverage --runInBand
```

## Running in Live Integration Mode (M4 Execution)
Requires approved integration DB migration (port `5433`) and integration Docker rebuild (`http://localhost:3001`):
```powershell
cd D:\careid\backend
$env:QR_E2E_MODE = "live"
$env:QR_E2E_API_BASE_URL = "http://localhost:3001/api/v1"
$env:QR_E2E_PUBLIC_BASE_URL = "http://192.168.10.110:3001"
# Optional if host firewall blocks LAN IP loopback while backend is on localhost:3001:
# $env:QR_E2E_PUBLIC_FETCH_URL = "http://localhost:3001"
# Optional admin/doctor JWTs for role-hardening & admin audit tests:
# $env:QR_E2E_ADMIN_JWT = "<synthetic-admin-jwt>"
# $env:QR_E2E_DOCTOR_JWT = "<synthetic-doctor-jwt>"
npx --no-install jest --config test/qr-e2e/jest.e2e.config.js --no-coverage --runInBand
```

## Safety Guardrails
- Aborts immediately if `QR_E2E_MODE` is unset or invalid.
- Aborts immediately if `DATABASE_URL` or any target URL points to port `5432`, a production host, or `+16505550004`.
- Never sends outbound HTTP traffic to `https://qr.vnvision.in` (external LIVE DNS/HTTPS remains `BLOCKED` pending approval).
- Never mutates `backend/src/`, `backend/prisma/`, `package.json`, or runs Prisma migrations / Docker commands.
