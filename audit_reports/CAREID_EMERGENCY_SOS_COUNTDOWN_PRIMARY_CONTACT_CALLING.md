# CareID Patient App — Emergency SOS Countdown & Primary Contact Dialer Implementation

**Date:** 2026-12-14  
**Scope:** Emergency Center SOS 3-second countdown → Cancel → System dialer handoff to saved Primary Emergency Contact (`tel:` URI via `url_launcher`).  
**Environment:** Local backend (`http://127.0.0.1:3001/api/v1`), Android device `0025565BN000479`

---

## 1. Phase 1 Audit — Previous SOS Behavior
- Previously, `_handleSosTap()` opened `_SosAlertBottomSheet` with a **hardcoded 10-second countdown**, misleading copy (`"Alerting emergency contacts and dispatching medical ID and live location..."`), **no** primary contact lookup, **no** phone validation, **no** duplicate-tap guard, **no** app-background cancellation, and **no** dialer handoff at countdown completion.
- Reused existing backend endpoint `GET /api/v1/patients/me/emergency-contacts` (returns `id`, `name`, `phone`, `relationship`, `isPrimary`). Zero backend or database changes needed.
- Reused existing `url_launcher` package and existing `tel:` `<queries>` intent in `AndroidManifest.xml`. Did **not** request `CALL_PHONE` permission — uses safe system-dialer handoff so the user completes the call via the OS Call button.

---

## 2. New SOS Workflow & State Management
```text
IDLE → FETCHING_PRIMARY_CONTACT → COUNTDOWN (3 → 2 → 1) → OPENING_DIALER → DIALER_OPENED / FAILED
```
- **Auth & Fresh Fetch:** Checks `SessionManager.instance.accessToken`, fetches latest contacts from `GET /api/v1/patients/me/emergency-contacts` (never relies solely on stale cache), and selects `isPrimary == true`.
- **Missing Primary Contact:** Does not start countdown; shows clear message with `Contacts` action that scrolls to the Emergency Contacts section.
- **Phone Validation:** Preserves international `+` E.164 format and rejects malformed numbers before starting countdown.
- **Duplicate Protection:** `_isSosFlowActive` guard prevents rapid taps from opening duplicate dialogs, firing duplicate API calls, or dispatching duplicate dialer launches.
- **Countdown UI:** Existing CareID bottom sheet style displaying `Emergency SOS`, `Calling Emergency Contact`, `Contact: <name>`, `Number: <phone>`, `3 → 2 → 1`, `Calling in X seconds`, and prominent `CANCEL` button.
- **Cancel & Lifecycle Safety:** Pressing `CANCEL` immediately stops the timer and closes the sheet without launching the dialer. App backgrounding (`paused`/`inactive`/`hidden`/`detached`) via `WidgetsBindingObserver` automatically cancels the pending countdown without initiating a dialer launch.
- **Honest Dialer Handoff:** On reaching `0`, launches `Uri(scheme: 'tel', path: dialablePhone)` via `url_launcher` (injectable `sosDialerLauncher` for testing). When launched, displays `"Dialer opened. Tap Call on your phone to connect."` (does **not** claim a call connected). On failure, displays error with contact number retained and a `Retry` button.

---

## 3. Files Modified / Added
- **Modified:** `D:\careid\CAREID_patient_app\lib\features\emergency\presentation\pages\emergency_center_page.dart`
- **Added:** `D:\careid\CAREID_patient_app\test\emergency_center_sos_test.dart`
- **Backend / Database:** Unchanged.
- **Preserved untouched:** Medical ID card, Patient Profile picture/details, Emergency Contacts CRUD & Country Code Selector, Closest Facility / map implementation, Bottom Navigation.

---

## 4. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Previous SOS replaced with dynamic primary contact lookup | **PASS** | `emergency_center_sos_test.dart` |
| No hardcoded phone number used | **PASS** | Uses `GET /api/v1/patients/me/emergency-contacts` (`isPrimary == true`) |
| 3 → 2 → 1 countdown timing | **PASS** | `emergency_center_sos_test.dart` |
| `CANCEL` stops countdown & prevents dialer launch | **PASS** | `emergency_center_sos_test.dart` |
| Countdown completion calls dialer exactly once | **PASS** | `launched` length 1, `tel:+919876543210` |
| Duplicate rapid SOS taps guarded | **PASS** | `_isSosFlowActive` guard in `_handleSosTap` |
| Missing primary contact handled | **PASS** | Does not start countdown; shows `Contacts` scroll action |
| Invalid phone number handled | **PASS** | Rejected without countdown |
| Backend failure handled | **PASS** | Shows error snackbar without countdown |
| Dialer launch failure + `Retry` | **PASS** | Shows error, retains number, `Retry` succeeds |
| App backgrounding cancels countdown | **PASS** | `launchCount == 0`, sheet dismissed on resume |
| `flutter analyze` | **PASS** | `No issues found!` |
| All Emergency Center widget tests (Steps 1–4 + Country Code + SOS) | **PASS** | **33/33 PASS** (`10` SOS + `10` Contacts + `5` Profile + `8` Step 3) |
| Responsive widths (`360dp`, `393dp`, `412dp`) | **PASS** | Zero overflow |
| Physical Android APK build & install (`adb install -r`) | **PASS** | `Success` on `0025565BN000479` (app data preserved) |
| Physical Android live SOS tap & Cancel check | **NOT VERIFIED** | Real phone calls intentionally not placed |

---

## 5. Limitations
- Uses system dialer handoff (`tel:` via `url_launcher`), not direct silent calling (`CALL_PHONE`), per implementation constraint.
- Does not claim a call is connected; user taps Call in the Android dialer.
- Does not send SMS, transmit medical records, transmit GPS location, or dispatch emergency services.
