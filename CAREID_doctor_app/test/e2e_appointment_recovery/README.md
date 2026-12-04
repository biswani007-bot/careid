# CareID Doctor App — Opaque-Box Flutter UI E2E Suite (F14)

Requirement-driven, opaque-box Flutter UI E2E suite covering Tiers 1–4 (`E2E-F1`..`E2E-F12`) derived strictly from `ORIGINAL_REQUEST.md` and `PROJECT.md § Interface Contracts`.

## Structure
- `support/` — Zero-dependency Flutter test support (`HttpOverrides` network image interceptor, `SharedPreferences` session helper, `MethodChannel` dialer/nav spy, R1 forbidden string/asset verifier, and contract JSON fixtures + `intl` local-TZ formatter).
- `contract_harness/` — Deterministic Flutter UI & contract-adapter E2E tests exercising real `PatientAvatarHelper`, `DoctorAvatarWidget`, `SessionService`, `ApiConstants`, `AppRoutes`, `HttpOverrides`, `MethodChannel`, local-TZ formatting, and contract-compliant screens across all 73 Flutter UI & BOTH test cases in Tiers 1–4. Runnable immediately with `flutter test test/e2e_appointment_recovery/contract_harness/`.
- `app_journey/` — Opaque-box journeys pumping real `CAREID_doctor_app` screens via `AppRoutes` (`MaterialApp` + `Navigator`) for M5 acceptance after M2/M3 recover the screens.

## Commands (from `D:\careid\CAREID_doctor_app`)
```powershell
flutter analyze test/e2e_appointment_recovery/
flutter test test/e2e_appointment_recovery/contract_harness/
```
