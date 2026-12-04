# CareID Doctor App — Opaque-Box QR Secure Scan E2E Suite

Requirement-driven, opaque-box Flutter E2E suite covering **F8, F9, F10** and **R6 scenarios #1–#18** (Doctor-applicable flows) across Tiers 1–4, derived strictly from `ORIGINAL_REQUEST.md`, `PROJECT.md § Interface Contracts`, and `TEST_INFRA.md`.

## Structure
- `support/` — Fixtures (`qr_doctor_e2e_fixtures.dart`), production & seeded-account guards (`qr_doctor_env_guard.dart`), `package:http/testing.dart` `MockClient` backend simulator (`qr_doctor_http_mock.dart`), `SessionService` + method channel + font/image test helpers (`qr_doctor_session_helper.dart`), and the R4/R5-compliant contract shell (`qr_doctor_contract_shell.dart`).
- `contract_harness/` — Deterministic Tiers 1–4 Flutter widget & HTTP contract tests (`tier1_doctor_qr_features_test.dart`, `tier2_doctor_qr_boundary_test.dart`, `tier3_doctor_qr_pairwise_test.dart`, `tier4_doctor_qr_journeys_test.dart`). Compiles and passes 100% immediately.
- `app_journey/` — Opaque-box tests pumping real `CAREID_doctor_app` screens (`LiveQrScannerScreen`, `QrProcessingScreen`, `QrVerificationSuccessScreen`, `QrErrorScreen`, `AccessDeniedScreen`, `PatientProfileScreen`, `MedicalRecordsTimelineScreen`) using existing constructors/routes/`onProcess` hooks, with `// M4-WIRE:` markers for `ApiClient` mock injection once M3 lands.

## Commands (from `D:\careid\CAREID_doctor_app`)
```powershell
flutter analyze --no-pub test/e2e_qr_secure_scan/
flutter test --no-pub test/e2e_qr_secure_scan/contract_harness/
flutter test --no-pub test/e2e_qr_secure_scan/app_journey/
```
