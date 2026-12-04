# CAREID Doctor App Health Records E2E Test Suite (`CAREID-DOCTOR-HEALTH-RECORDS-017`)

Zero-dependency API & Security Parity Harness (`Node.js v25+` ES Modules), 4-Tier 95-case shared opaque-box `test_matrix.json`, and Redmi 8A (`efe59a450606`) ADB E2E harness.

## Test Matrix Overview (`test_matrix.json`)
- **Tier 1 (Feature Coverage)**: 40 cases (`T1-F1-01`..`T1-F8-05`, 5 per feature area `F1`–`F8`)
- **Tier 2 (Boundary & Corner Cases)**: 40 cases (`T2-F1-01`..`T2-F8-05`, 5 per feature area `F1`–`F8`)
- **Tier 3 (Cross-Feature Pairwise)**: 10 cases (`T3-PAIR-01`..`T3-PAIR-10`)
- **Tier 4 (Real-World Clinical Journeys)**: 5 cases (`T4-RW-01`..`T4-RW-05`)
- **Total**: **95** cases covering all 14 `PROJECT.md` features (`FEAT-VOL-PERSIST`..`FEAT-E2E-SEC-DEVICE`).

## Running the API & Security Parity Harness (`api_e2e_harness.mjs`)

### Dry-Run (Zero Network Calls)
```powershell
node d:\careid\CAREID_doctor_app\tool\e2e_health_records_017\api_e2e_harness.mjs --dry-run --tier all
```

### Offline Self-Tests (Mocked `fetch`)
```powershell
node --test d:\careid\CAREID_doctor_app\tool\e2e_health_records_017\tests\api_e2e_harness.test.mjs
```

### Live Execution Against Local Integration Backend (Final Milestone)
> **Note:** During initial harness construction, verification was performed **offline only** (`--dry-run` and `node --test` with mocked `fetch`) because M1 backend restarts were in progress. Live execution against `http://localhost:3001/api/v1` occurs in the Final Milestone once M1–M3 services are running.

```powershell
node d:\careid\CAREID_doctor_app\tool\e2e_health_records_017\api_e2e_harness.mjs --tier all --base-url http://localhost:3001/api/v1 --out-dir d:\careid\CAREID_doctor_app\audit_reports\HEALTH_RECORDS_017\evidence
```

### CLI Options
- `--dry-run` — Validate `test_matrix.json` and print the execution plan without making HTTP requests.
- `--tier <1|2|3|4|all>` — Run or dry-run a specific tier or `all` (default: `all`).
- `--base-url <url>` — API base URL (default: `CAREID_API_BASE_URL` or `http://localhost:3001/api/v1`). Normalizes trailing slashes and strips redundant `/api/v1` prefixes.
- `--out-dir <path>` — Output directory for sanitized `r1_diagnostic_report.json`, `r1_diagnostic_report.md`, and `api_e2e_summary.json`.

### Environment Variable Overrides (Optional)
- `CAREID_API_BASE_URL`
- `CAREID_E2E_OUT_DIR`
- `CAREID_E2E_PATIENT_A_PHONE` (default `+16505550004`)
- `CAREID_E2E_PATIENT_B_PHONE` (default `+16505559102`)
- `CAREID_E2E_AUTH_DOCTOR_PHONE` (default `+16505550003`)
- `CAREID_E2E_UNAUTH_DOCTOR_PHONE` (default `+16505553388`)
- `CAREID_E2E_OTP` (default `123456`)

## Running the Redmi 8A ADB E2E Harness (`adb_e2e_harness.py`)

Zero-dependency Python 3 (`stdlib` only) physical-device harness covering all **52** `adb`/`both` scenarios in `test_matrix.json` (`25` Tier 1 + `15` Tier 2 + `7` Tier 3 + `5` Tier 4).

### Dry-Run (Zero ADB Calls, No Files Written Unless `--plan-out` Is Passed)
```powershell
python d:\careid\CAREID_doctor_app\tool\e2e_health_records_017\adb_e2e_harness.py --dry-run --tier all
```
- Pass `--plan-out <path>` only when you explicitly want the dry-run JSON written to disk (`plan_file=stdout_only` otherwise).
- Phone numbers and OTPs are masked (`<REDACTED_PHONE>`, `<REDACTED_OTP>`) in dry-run output.

### Offline Self-Tests (Mocked ADB Subprocess Runner)
```powershell
python -m unittest discover -s d:\careid\CAREID_doctor_app\tool\e2e_health_records_017\tests -v
```

### Live Execution Against Redmi 8A (`efe59a450606`)
```powershell
python d:\careid\CAREID_doctor_app\tool\e2e_health_records_017\adb_e2e_harness.py --tier all --serial efe59a450606 --evidence-dir d:\careid\CAREID_doctor_app\audit_reports\HEALTH_RECORDS_017\evidence
```

### CLI Options
- `--dry-run` — Validate all 52 scenarios and `720x1520` coordinate scaling without running ADB.
- `--tier <1|2|3|4|all>` — Run or dry-run a specific tier or `all` (default: `all`).
- `--serial <id>` — ADB device serial (default: `efe59a450606`).
- `--evidence-dir <path>` — Output directory for mounted screenshots, sanitized logs, and `adb_e2e_summary.json`.
- `--plan-out <path>` — Optional explicit file path for `--dry-run` JSON plan output.
- `--skip-login` — Reuse existing authenticated `FlutterSharedPreferences` session.
- `--strict-ui-xml` — Fail (instead of recording `"unverified"`) if `uiautomator dump` cannot obtain UI XML (e.g., `could not get idle state`).

### M3 Route Argument & Android PrintSpooler Notes
- **Challenge 3 — M3 `/document-viewer` `Map<String, dynamic>` Argument Expectation**: Scenario `T2-F7-03` launches the app warm (`launch_app`) and dispatches `am start -n com.careid.doctor/.MainActivity --es route /document-viewer --es args '{"id":..., "title":..., "documentUrl":..., "mimeType":..., "patientId":...}'`. Because `MainActivity.onNewIntent` delivers decoded JSON as `Map<String, dynamic>` to `AppRoutes.navigatorKey` only when the Flutter engine is already warm, M3 `MedicalDocumentViewerScreen._resolveRecord` MUST support `Map<String, dynamic>` route arguments (`id`, `title`, `documentUrl`, `mimeType`, `patientId`) in addition to `MedicalRecordItem`.
- **Android PrintSpooler Focus**: Print scenarios (`T1-F7-05`, `T3-PAIR-06`, `T4-RW-02`) pass `require_main_activity=False` when capturing the Android PrintSpooler sheet and dismiss it with `KEYCODE_BACK` before returning to the app.
