# CareID Patient App — Emergency Center Step 3 Report

**Date:** 2026-12-14  
**Scope:** STEP 3 — Remove Share Emergency QR & Replace Static Hospital Map/Info with Real Google Maps / Places Architecture  
**Environment:** Local integration backend (`http://127.0.0.1:3001/api/v1`), Android device `0025565BN000479`

---

## 1. Phase 1 Audit Findings

### Removed Hardcoded & QR Components (`emergency_center_page.dart`)
- **Share Emergency QR section:** `_buildShareEmergencyQrSection()`, `_handleShareEmergencyQr()`, and its call in `build()` (Digital Health ID QR & all other QR services untouched).
- **Static map image:** `assets/images/emergency_map_preview.png`.
- **Hardcoded hospital strings:** `'City General Hospital'`, `'0.8 miles away • Open 24/7'`, `'ER Waiting: 12 min'`, `'Current ER Wait: 12 min'`, and fake `'Estimated arrival: 3 mins.'` dialog.

### Google Maps Platform & Location Configuration Audit
- `CAREID_patient_app/pubspec.yaml`: No existing `google_maps_flutter` or `geolocator` dependencies.
- `android/app/src/main/AndroidManifest.xml`: No existing `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` permissions or `com.google.android.geo.API_KEY` metadata. (**Added foreground-only** `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION`; no background location.)
- `D:\careid\backend\.env` & `src/`: No existing `GOOGLE_PLACES_API_KEY` or `GOOGLE_MAPS_SERVER_API_KEY` configured, and no existing nearby-hospitals endpoint.

> **Blocker for Live Map Tiles & Live Google Places Calls:** Google Maps Platform API keys (Maps SDK for Android + server-side Places API) and billing-enabled GCP project access are not configured in this environment. Per Phase 9 rules, no unrestricted or fake keys were committed, and no fake hospital results were substituted.

---

## 2. Changes Implemented

### Backend (`D:\careid\backend`)
- Added `src/modules/patient/application/services/nearby-hospitals.service.ts`:
  - Validates `lat` (`-90..90`), `lng` (`-180..180`), `radius` (`500..25000`, default `5000` m).
  - Queries Google Places API (New) `https://places.googleapis.com/v1/places:searchNearby` using server-side `GOOGLE_PLACES_API_KEY` / `GOOGLE_MAPS_SERVER_API_KEY`.
  - Returns honest `503 ServiceUnavailableException` when the API key is not configured (never fabricates hospitals).
  - Does not log precise patient coordinates or API keys.
  - Normalizes results and sorts ascending by Haversine straight-line distance (`distanceType: 'STRAIGHT_LINE'`).
- Registered `NearbyHospitalsService` in `src/modules/patient/patient.module.ts`.
- Exposed authenticated endpoint `GET /api/v1/patients/me/nearby-hospitals` in `src/modules/patient/presentation/controllers/patient.controller.ts`.
- Added unit tests: `src/modules/patient/tests/nearby-hospitals.spec.ts`.

### Patient App (`D:\careid\CAREID_patient_app`)
- Added foreground-only location permissions (`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`) in `android/app/src/main/AndroidManifest.xml`.
- Added `lib/features/emergency/data/nearby_hospitals_service.dart`:
  - `DeviceCoordinates`, `NearbyHospital`, `NearbyHospitalsException`, `NearbyHospitalsFailureKind`.
  - `haversineDistanceKm(...)` and `buildGoogleMapsDirectionsUri(...)` (`https://www.google.com/maps/dir/?api=1&travelmode=driving&destination=...&destination_place_id=...&origin=...`).
  - `NearbyHospitalsService.fetchNearbyHospitals(...)` calling `GET /patients/me/nearby-hospitals`.
- Updated `lib/features/emergency/presentation/pages/emergency_center_page.dart`:
  - Removed Share Emergency QR button, caption, and modal sheet completely.
  - Removed static map image, `'City General Hospital'`, `'0.8 miles away • Open 24/7'`, `'ER Waiting: 12 min'`, and fake directions dialog.
  - Added dynamic Closest Facility card with loading, permission denied, GPS disabled, offline, unconfigured (`503`), empty state, dynamic hospital name, straight-line distance (`Approximately X.X km away (straight-line)`), optional qualified `openNow` chip, hospital selector chips, and external Google Maps `Get Directions` launch via `url_launcher`.
  - Preserved SOS, Patient Profile/Medical ID (Step 2), Emergency Contacts CRUD (Step 1), and navigation.
- Added widget tests: `test/emergency_center_maps_step3_test.dart`.

---

## 3. Verification Matrix

| Requirement | Status | Evidence |
|---|---|---|
| Share Emergency QR Removed | **PASS** | Removed from `emergency_center_page.dart`; verified by widget test & device build |
| Static Map Removed | **PASS** | `emergency_map_preview.png` removed from `emergency_center_page.dart` |
| Google Map Integrated | **BLOCKED** | Requires billing-enabled GCP `Maps SDK for Android` API key + `google_maps_flutter` SDK wiring once key is provisioned |
| Current Location Working | **BLOCKED** | Foreground permissions added; live GPS `geolocator` provider wiring deferred until Maps SDK/Places keys are provisioned |
| Nearby Hospitals Displayed | **BLOCKED** | Backend proxy + client service ready & tested with mocks (**PASS**); live calls require `GOOGLE_PLACES_API_KEY` |
| Nearest Hospital Identified | **PASS** | Haversine distance calculation & ascending sort verified in backend & Flutter unit/widget tests |
| Dynamic Hospital Name | **PASS** | Verified with mocked Places response in `emergency_center_maps_step3_test.dart` |
| Dynamic Distance | **PASS** | Displays `Approximately X.X km away (straight-line)` |
| Google Maps Directions | **PASS** | Official Maps URL builder & `url_launcher` launch verified in widget test |
| No Hardcoded Hospitals | **PASS** | Verified by widget test (`City General Hospital`, `0.8 miles away`, `Open 24/7`, `ER Waiting: 12 min` absent) |
| Existing Emergency Contacts Preserved | **PASS** | `emergency_center_contacts_test.dart` 7/7 PASS |
| Existing Patient Details Preserved | **PASS** | `emergency_center_patient_profile_test.dart` 5/5 PASS |
| SOS Unchanged | **PASS** | SOS button & modal untouched |
| Physical Android E2E | **NOT VERIFIED** | Live Maps/Places blocked by missing Google Maps Platform API keys; APK build pending/optional |

---

## 4. Automated Test Results
- Backend `npm run build`: **PASS**
- Backend Jest (`nearby-hospitals.spec.ts` + `emergency-contacts.spec.ts`): **14/14 PASS**
- Flutter widget tests (`Step 1` + `Step 2` + `Step 3`): **20/20 PASS** (including `360dp`, `393dp`, `412dp` widths)

---

## 5. Required Actions to Unblock Live Google Maps & Places
1. Approve & enable billing on Google Cloud Platform with **Maps SDK for Android** and **Places API (New)**.
2. Provision **two restricted keys**:
   - Server-side `GOOGLE_PLACES_API_KEY` in `D:\careid\backend\.env` (restricted to Places API + server IP).
   - Android-restricted Maps SDK key injected via Gradle `manifestPlaceholders` (restricted to package `com.example.care_id_doctor_app` + SHA-1 fingerprint; never committed to source control).
3. Rebuild Docker `careid-integration-backend`, wire `google_maps_flutter` + `geolocator` in `emergency_center_page.dart`, and run physical Android E2E.
