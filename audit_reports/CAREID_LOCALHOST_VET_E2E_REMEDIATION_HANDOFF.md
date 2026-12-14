# CareID localhost veterinary E2E remediation handoff

## Status

Full Patient App → Doctor Web flow remains blocked. The Patient App logout and stale-session fixes were tested on the device, and an existing fictional patient completed normal OTP against the running local backend. Doctor Web was rebuilt and recreated. The running backend image predates the Pet Owners and Veterinary Appointments endpoints. This task recreated only Doctor Web.

## P0 — Patient App and local authentication

The stale-session deadlock was refresh → clear session → await device-token DELETE → DELETE 401 → join the same pending refresh. The session manager now uses a single cleanup operation, skips remote cleanup for invalid refresh credentials, bounds manual device-token cleanup, and deletes only session keys. FCM device-token revocation uses the initiating access token and does not attempt refresh. Rejected refresh responses cannot clear a newer session. App routing returns to Login when the active session is cleared. The logout dialog dismisses first. Transient network/server responses continue preserving the session.

The fixed staging OTP was inapplicable to the reported patient because that identity is outside TEST_PHONE_NUMBERS. The active local SMS test inbox returned the normal generated challenge code for the existing approved fictional patient. Verification and /patients/me/full both returned HTTP 200 on Android. Neither the server OTP policy nor its allowlist changed.

A separate existing debug shortcut could sign in as a default account when the biometric button was clicked after logout. The latest source removes that shortcut and requires phone/OTP first for signed-out users. The latest APK builds. The prior remediation APK was installed with adb install -r and physically exercised; the follow-up APK with the shortcut removal was kept for independent retest when the device is available for exclusive use. No app data was cleared. Logs verified 127.0.0.1:3001/api/v1.

## P1–P2 — Pets and booking

The existing paths are POST /pets, GET /pets, authenticated veterinarian discovery, and POST /appointments with the selected guardian-owned petId, verified veterinarian, selected appointment slot and service context. Patient history uses GET /appointments. The Flutter Pet Registration and recipient selection screens already implement this contract. The current service now explicitly rejects new veterinary bookings for inactive or expired clinicians before slot reservation, using the same clinician eligibility standard as the existing exact-animal access checks. Source and focused tests only. The current running backend was not replaced.

The Android sign-in state changed outside the scripted sequence during the test. A new animal and appointment were not created under an uncertain session. Pet creation, restart persistence, discovery UI, appointment submission/history and encounter creation were not tested in this run.

## P3 — Doctor Web and backend versions

Compose project careid-local-integration uses docker-compose.integration.yml and docker-compose.clamav.review.yml. Only doctor-web was rebuilt and recreated with --no-deps --no-build. Prior image rollback tag is careid-local-integration-doctor-web:pre-vet-e2e-20261212 (sha256:2120aa247999cd5e7dbe10028fad0ea1f2dd795a4652bda10065b8ae77c0cf8e). Running Web image is sha256:efcc0645cc0218537f86903ce12dcb20b7852311c5befc51cc2a6e9994eab77a. The bundle includes /veterinary/owners. Chrome tested the Dashboard, Vault, Owners and Appointments routes, Owners retry and mobile drawer Escape against actual localhost services.

The vet directory returned 200 with a normally authenticated veterinarian. GET /doctors/pets/owners and GET /doctors/pets/appointments returned 404 with that same session; the deployed controller omits both handlers. Current backend source includes them. Keep the running backend intact until a backend-only recreation is approved. Use the same two Compose files and project name, retain the old backend image, verify its startup command and effective configuration, and build/recreate only backend with --no-deps. Keep PostgreSQL and ClamAV in place. Verify readiness and the two routes before creating any booking. No migration is needed for these endpoints or the booking guard.

## P4 — Admin safety-hold categories

The reported authenticated 500 did not appear in the available sanitized backend logs. The unauthenticated probe returned 401. The local database contains the category and zero items, and source listCategories can initialize default items during a GET. That observation is insufficient to establish the failure cause. Retest with an authorized local administrator and capture a redacted server error and Prisma code. Leave safety policy and permissions intact. The database had five active, verified veterinary profiles with no expired registration at the time of inspection.

## P5–P7 — Evidence and retest

Local database careid_integration_db / public. Before and after domain counts matched: 872 users, 689 patient profiles, 82 doctor profiles, 13 pets, 107 appointments, 1 pet clinical record, 32 vaccinations. Normal authentication may create operational OTP/session/audit rows. Clinical domain rows were neither inserted directly nor deleted. Only Doctor Web was recreated.

Run the tested local steps with exclusive use of Android 0025565BN000479.

1. Install the latest localhost debug APK with adb install -r to retain data. Use USB reverse port 3001 and confirm the effective API URL. Open the app, sign out if needed and use the approved existing fictional patient. Request the OTP in the device UI and use the fresh code from the enabled local inbox. Confirm the specific fictional profile before any write and restart the app to verify session restoration.
2. Open Pets, add a uniquely labeled fictional pet, reopen details and restart. Assert the new row has the exact authenticated guardian. Do not insert the pet directly in SQL.
3. Find a verified available veterinarian, select the new pet, choose an existing slot, book once, and open history. Assert exact pet, booking profile, clinician and one successful slot reservation. Test rejected wrong-guardian and wrong-vet reads.
4. After the approved backend-only update, open the same appointment through Doctor Web, follow its animal chart link and enter one fictional encounter with the authorized veterinarian. Assert the exact animal, authenticated clinician ID and one persisted encounter. Verify Patient App still shows the booking.
5. Restore any test-created USB reverse mapping if the next tester no longer needs it. Do not clear data or reset volumes.

Doctor App inspection only. Its veterinary route and bottom-nav switch exist. PetRecordsScreen still resolves MockData.patients. Live support depends on authenticated directory, exact chart, assigned appointment and encounter APIs, plus veterinary list/chart/encounter screens and contract tests. Doctor App received no changes.


## Changed files and completed checks

Patient App paths under CAREID_patient_app:
- lib/core/network/api_client.dart
- lib/core/services/fcm_service.dart
- lib/core/session/session_manager.dart
- lib/features/auth/data/auth_service.dart
- lib/features/auth/presentation/pages/login_page.dart
- lib/features/auth/presentation/pages/splash_page.dart
- lib/features/profile/presentation/pages/profile_settings_hub_page.dart
- lib/main.dart
- test/session_persistence_test.dart

Backend paths under backend:
- src/modules/appointment/application/use-cases/appointment.service.ts
- src/modules/appointment/tests/appointment-consultation-booking.spec.ts

Backend build and changed-file ESLint passed. Focused Jest passed 65 tests across six suites. Flutter passed 30 focused tests and built the latest localhost debug APK. Scoped Flutter analysis found 34 warnings or informational findings and zero errors, including existing unused fields/imports, deprecated UI APIs and async context diagnostics. Doctor Web type-check, 20 frontend tests, Docker build and live browser smoke passed. Doctor Web deployment reused existing source. No endpoint or schema was added during this remediation.

After approval, the backend-only commands are:

    docker compose -p careid-local-integration -f docker-compose.integration.yml -f docker-compose.clamav.review.yml build backend
    docker compose -p careid-local-integration -f docker-compose.integration.yml -f docker-compose.clamav.review.yml up -d --no-deps --no-build backend

Before execution, verify the current image is tagged for rollback and the effective startup does not run migrations or seeds. After execution, compare the PostgreSQL service identity and verify the backend health, readiness, ClamAV connectivity, authenticated veterinary routes and booking rejection before doing the independent E2E.
