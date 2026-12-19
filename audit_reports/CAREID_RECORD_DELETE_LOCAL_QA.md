# CareID — Record Delete Functionality Local QA Report

**Date:** 2026-12-17  
**Environment:** LOCAL ONLY (`http://localhost:3001/api/v1`, `careid_integration_db`)  
**Device:** `0025565BN000479` (`A001T`)

---

## 1. Modified Files

### Backend (`D:\careid\backend`)
- `src/modules/medical-record/application/use-cases/medical-record.service.ts`: Hardened `softDeleteRecord(userId, recordId)` to reject archived records (`status === 'ARCHIVED'`) and doctor-authored / clinically verified records (`isVerified === true || sourceType === 'Prescribed by Doctor'`) with `ForbiddenException`, while preserving patient ownership checks, soft deletion, and `SOFT_DELETED` audit logging.
- `src/modules/medical-record/tests/medical-record.service.spec.ts`: Added 5 unit tests for `softDeleteRecord` (authorized patient-uploaded deletion + audit log, 404 nonexistent record, 403 cross-patient rejection, 403 doctor-authored/verified rejection, 403 archived rejection).

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/features/records/presentation/widgets/record_delete_helper.dart` (new): Shared `RecordCardDeleteButton` widget and `confirmAndDeleteRecord()` dialog (`Delete Record?` / `Are you sure you want to delete this record? This action cannot be undone.` / `Cancel` / `Delete`, loading indicator, duplicate-submit guard, success/error `SnackBar`).
- `lib/features/records/presentation/pages/medical_records_page.dart`: Added top-right delete icon, confirmation flow, in-flight guard, and list refresh after deletion.
- `lib/features/records/presentation/pages/vision_records_page.dart`: Added top-right delete icon, confirmation flow, in-flight guard, and list refresh after deletion.
- `lib/features/records/presentation/pages/dental_records_page.dart`: Added top-right delete icon, confirmation flow, in-flight guard, and list refresh after deletion.
- `test/record_delete_ui_test.dart` (new): Widget + responsive tests covering Cancel, Confirm + loading + duplicate-tap prevention, Error handling, and `360dp`/`393dp`/`412dp` header layout without overflow.

---

## 2. Verification Results

| Check | Result | Details |
|---|---|---|
| Backend Jest (`medical-record.controller.spec.ts` + `medical-record.service.spec.ts`) | **34/35 passed** | All 5 new `softDeleteRecord` tests passed; 1 pre-existing unrelated `M1` test (`PET` category missing `petId`) failed. |
| Local integration backend (`careid-integration-backend`) | **PASS** | Rebuilt and restarted cleanly on `http://localhost:3001/api/v1`. |
| Flutter `flutter analyze --no-fatal-infos --no-fatal-warnings` (5 modified/new files) | **PASS** | 0 errors (17 pre-existing info/warning diagnostics). |
| Flutter `flutter test test/record_delete_ui_test.dart` | **PASS** | 4/4 tests passed (`Cancel`, `Confirm + loading + no duplicate call`, `Error snackbar`, `360/393/412dp` no overflow). |
| `flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true` | **PASS** | Built `build/app/outputs/flutter-apk/app-debug.apk`. |
| Device Install (`0025565BN000479`, `adb install -r`) | **PASS** | Installed cleanly without uninstalling or clearing app data; `adb reverse tcp:3001 tcp:3001` active. |
| Device Login Attempt (`blastergaming9348@gmail.com`) | **BLOCKED (Brevo IP Whitelist)** | Local `POST /api/v1/auth/email-otp/request` returned `503: Unable to deliver verification email at this time` because Brevo's Authorised IPs whitelist only authorises the production VPS IP (`161.97.89.183`), blocking local PC outbound Brevo requests. |

---

## 3. Remaining Blocker for Device UI Screenshots

- To complete interactive login with `blastergaming9348@gmail.com` on the local backend (`http://localhost:3001/api/v1`), either add your current local public IP in Brevo (`https://app.brevo.com/security/authorised_ips`) or enable local test OTP (`ENABLE_TEST_OTP=true`) in your local Docker environment.
