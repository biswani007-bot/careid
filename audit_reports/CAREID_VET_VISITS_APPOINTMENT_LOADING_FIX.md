# CareID — Veterinary Doctor Visits Appointment Loading Fix

**Date:** 2026-12-14  
**Device:** Physical Android `0025565BN000479` (`adb reverse tcp:3001 tcp:3001`)  
**Environment:** Local Docker integration stack (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`)  
**Authenticated Veterinarian:** Dr. Biswann Prhan (`+918114794703`, `VETERINARIAN`)

## 1. Confirmed Root Cause

In [api_constants.dart](file:///D:/careid/CAREID_doctor_app/lib/core/constants/api_constants.dart#L32-L40), `ApiConstants.baseUrl` intentionally guards release builds against accidentally using a local URL unless `USE_LOCAL_BACKEND=true` is explicitly passed:

```dart
if (kReleaseMode && !_explicitLocal) {
  if (parsed == null || parsed.scheme.toLowerCase() != 'https' || _isLocalHostUri(parsed)) {
    return hostedBackendUrl;
  }
  return custom;
}
```

The previous release APK build command passed `--dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1` **without** `--dart-define=USE_LOCAL_BACKEND=true`. As a result:
- In release mode, `ApiConstants.baseUrl` silently redirected all requests to `https://careapi.vnvision.in/api/v1` instead of `http://127.0.0.1:3001/api/v1`.
- Zero requests from the newly installed release APK reached `careid-integration-backend` when tapping **Visits**.
- `DoctorDashboardScreen` showed `PET APPOINTMENTS: 0` (its `.catchError((_) {})` swallowed the failure).
- `AppointmentsOverviewScreen` showed `"Unable to load veterinary appointments."` (its `catch (e)` swallowed the failure).

No backend bug, model parsing bug, or UI bug existed.

## 2. Minimal Fix Applied

- **No production application code was modified.** The release safety guard in `api_constants.dart` was preserved intact.
- Rebuilt the Doctor App release APK for the local integration environment with the required explicit flag:
  ```powershell
  flutter build apk --release --dart-define=USE_LOCAL_BACKEND=true --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1
  ```
- Installed on `0025565BN000479` via `adb -s 0025565BN000479 install -r` (preserving app data).
- Added offline regression widget test: [vet_appointments_loading_test.dart](file:///D:/careid/CAREID_doctor_app/test/vet_appointments_loading_test.dart).

## 3. API Verification (Before / After)

| Check | Result |
| --- | --- |
| `GET /api/v1/doctors/pets/appointments?page=1&limit=50` (Dr. Biswann Prhan) | **HTTP 200** — 4 appointments returned (`Luna Vet E2E` on `2026-12-14 09:00–09:30`, `Test` on `2026-12-02`, two `Rrrr` on `2026-11-30`) |
| `GET /api/v1/doctors/pets/appointments?page=1&limit=50` (Human Doctor `+16505550003`) | **HTTP 403** (`An active, verified veterinary profile is required`) |
| Before fix (APK without `USE_LOCAL_BACKEND=true`) | Requests silently routed to `https://careapi.vnvision.in/api/v1` → `PET APPOINTMENTS: 0`, Visits showed `"Unable to load veterinary appointments."` |
| After fix (APK with `USE_LOCAL_BACKEND=true`) | Requests reach `http://127.0.0.1:3001/api/v1` (`200 OK` in `careid-integration-backend` logs) → `PET APPOINTMENTS: 4`, Visits loads `Luna Vet E2E (DOG)` |

## 4. Test Results

- Backend `npx jest src/modules/pet/tests/veterinary-appointments.spec.ts --runInBand`: **PASS (3/3)**
- Flutter `flutter test test/vet_appointments_loading_test.dart test/veterinary_isolation_test.dart test/responsive_layout_test.dart`: **PASS (22/22)**
- Release APK build (`USE_LOCAL_BACKEND=true` + `API_BASE_URL=http://127.0.0.1:3001/api/v1`): **PASS** (`101.4MB`)

## 5. Physical Android Verification (`0025565BN000479`)

- Installed via `adb -s 0025565BN000479 install -r`: **Success**
- Initial expired token properly returned `401` from local backend and redirected to Doctor Login.
- After signing in as Dr. Biswann Prhan (`+91 8114794703`):
  - **Home screen** ([vet_home_200.png](file:///C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/scratch/vet_home_200.png)): Displays `PET APPOINTMENTS: 4`, `PET PATIENTS: 3`, and bottom navigation **Home | Patients | Scan QR | Visits | Profile**.
  - **Visits screen** ([vet_visits_200.png](file:///C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/scratch/vet_visits_200.png)): Displays `Pet Appointments`, `Upcoming: 1`, `Luna Vet E2E (DOG)` (`#PET-04DE`, `SCHEDULED`, `2026-12-14 • 09:00–09:30`, `Guardian: PhaseThreeA Synthetic54928981`, `Reason: test`), and `Today's Caseload: 1 scheduled visit`. No error banner.

## 6. Verdict

**PASS** — Veterinary Doctor App Visits now loads real appointments from the local integration backend on physical Android device `0025565BN000479`. Human doctor workflows, backend code, and the release HTTPS guard remain completely unchanged.
