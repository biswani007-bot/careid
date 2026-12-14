# CareID Veterinary Portal Phase 5–7 — Antigravity handoff

**Full-scope release verdict — NOT READY.** Independent acceptance is pending. The two source changes in Phase 7 are limited to Doctor Web. Release gates include the six outstanding clinical contracts, five existing authentication/configuration test failures, the pet-data retention risk, and a physical Android browser run.

## Source and deployment scope

| File | Change |
|---|---|
| doctor_web/src/pages/veterinary/VeterinaryDashboardPage.tsx | Show the API total for Pet Patients, label encounter and immunization metrics when they cover only the first 100 animals, show unavailable state on load error, and make metric cards keyboard-accessible links. |
| doctor_web/src/pages/pets/VeterinaryPetPage.tsx | Apply the existing header search query to the animal directory, preserve Enter-to-search, ignore obsolete results, and provide directory retry. |
| audit_reports/CAREID_VETERINARY_PHASE5_7_ANTIGRAVITY_HANDOFF.md | Verification instructions and release gates. |

No backend API additions, no Prisma changes, and no migration. Roll back the two reviewed Doctor Web changes or redeploy the prior reviewed Web artifact. No database rollback is needed. Enable only the existing veterinary routes and use the project's approved identities and access policies.

## Clinical contract gates

| Workflow | Status | Decision and owner | Option for review and impact |
|---|---|---|---|
| Consultation finalization | BLOCKED — CONTRACT APPROVAL REQUIRED | Veterinary clinical and safety owners approve exact animal, appointment and veterinarian linkage, required documentation, amendment and audit policy. | Add an animal-specific encounter link and audited transition only after approval. PetClinicalRecord has no appointment/final status, and human start/complete is rejected for a pet appointment. The Vault would display state and authorized actions. |
| Prescriptions | BLOCKED — CONTRACT APPROVAL REQUIRED | Veterinary clinical, legal and privacy owners approve scope of prescribing, registration and authority, medication validation, controlled items, signing and guardian visibility. | Separate animal/encounter-bound storage and issuance API. Existing human Prescription is not animal-owned. The current veterinary prescription route is informational only. |
| Lab reports | BLOCKED — CONTRACT APPROVAL REQUIRED | Veterinary clinical and privacy owners approve structured report ownership, per-record consent/recipient, revocation and original-file access. | Animal metadata can be considered separately from original-file sharing. Maintain the existing owner boundary and file scanning; a visit alone does not grant original access. |
| Follow-ups and reminders | BLOCKED — CONTRACT APPROVAL REQUIRED | Veterinary clinical, privacy and notifications owners approve linkage, lifecycle, recipient, consent, trigger, delivery, retries and deduplication. | Reuse the pet appointment UI only after scope is defined. The reminder configuration currently belongs to human vaccination or prescription records. Recorded pet due dates still display. |
| Referrals | BLOCKED — CONTRACT APPROVAL REQUIRED | Veterinary clinical, privacy and legal owners approve sender/receiver eligibility, exact-animal lifecycle and separately scoped record sharing. | Animal-specific referral model and APIs after approval. Receipt of a referral provides no blanket medical-record authorization. |
| Medical certificates | BLOCKED — CONTRACT APPROVAL REQUIRED | Veterinary clinical and legal owners approve templates, authority, signing, verification, amendment and revocation. | Implement a separate animal certificate workflow only after approvals. Existing immunisation certificate issuance is human-profile scoped. |

## Isolated environment and fixture

Use PostgreSQL 16 in a disposable database. This run used careid_vet_phase7 on a loopback-only PostgreSQL container. Restore reviewed schema only, without data or a copied migration ledger. Populate individual fictional fixtures. Keep secrets in process environment or protected local configuration. Verify the database name before allowing writes. Set VITE_API_BASE_URL explicitly to the isolated API before starting or building Doctor Web because the client has a default public URL. Run Web and API on loopback. Check readiness, browser network origins and the strict PostgreSQL persistence configuration. This rehearsal loaded a schema snapshot and did not certify the clean Prisma migration chain.

Fixtures should include two verified veterinarians with disjoint animal access, an inactive veterinarian, a pending veterinarian with an appointment, an expired veterinarian, a human clinician, a guardian with an authorized animal and an unauthorized sibling, at least 21 authorized guardians, and more than 100 authorized animals. Use fictional signed-in accounts and no recorded credentials in test output. Seed a protected owner original, date-only vaccination fixtures, a legacy generic clinician name, future appointments, and a booked slot. Do not use existing clinical rows.

## Existing backend routes to retest

| API path, relative to /api/v1 | Expected behavior |
|---|---|
| GET /doctors/pets and /doctors/pets/directory | Assigned verified veterinarian receives authorized animal rows and total. Anonymous requests are 401. |
| GET /doctors/pets/owners | Authorized guardian groups only. With 23 guardians, expect 20 then 3, no duplicates, and the unauthorized sibling absent. |
| GET /doctors/pets/:id and GET/POST /doctors/pets/:id/records | Authorized chart and documentation. Two quick submits result in one POST and one row with exact animal and veterinarian, verified display name, entered numeric vitals and timestamp. Blank diagnosis or supplied clinician identity fields return 400. |
| GET/POST /doctors/pets/:id/vaccinations | Stored due dates and one write for double submission. Different animal or unauthorized vet is denied. |
| GET /doctors/pets/appointments | Assigned visits only; verify date filters, status and chart links. |
| PUT/PATCH /appointments/:id/reschedule and /appointments/:id/cancel | Existing status and slot rules; wrong clinician or wrong linked guardian cannot change the visit. One audit row per successful transition. In a disposable database, reject the audit insert via a test-only trigger and verify appointment and slot rollback. |
| POST /appointments/:id/start-visit and /appointments/:id/complete-consultation | Pet appointment cannot use the human consultation workflow. Test both veterinary and dual-role users where applicable. |
| GET /records/:id, GET /records/:id/attachments, GET /attachments/:id/download-url, GET /attachments/file/:file | Assigned vet still receives 403 for the protected guardian original through the current human record/file path. Verify only the exact guardian can read eligible owner records. |
| Human prescription, referral, laboratory and certificate routes | Try veterinary roles and an animal subject against the human endpoints. Expect rejection for the tested invalid requests and no persistence. Animal-specific prescription, referral and certificate endpoints are absent. Missing routes are not positive proof of a new feature. |

## Doctor Web and Android

At 1440, 1280, 1024, 768 and 390 px, verify no horizontal scrolling on dashboard, Vault, Pet Owners and Appointments. Tab to each dashboard metric and activate with Enter. With the large cohort, compare the Pet Patients card to the directory API total and verify the scope labels on the other metrics. Simulate a directory request error, check the unavailable state, then use Sync or Retry. Use the header search to verify an empty result and an exact animal result. Verify Escape closes the mobile drawer and restores focus. Reopen the saved chart and check clinician name, vitals, vaccination states and historical name preservation. Repeat Pet Owners Next, Previous and chart navigation.

ADB detected Android 0025565BN000479. The execution environment rejected the command to set up USB forwarding and open Chrome, so physical browser testing is pending. An authorized tester can use an approved USB reverse connection to forward the isolated Web and API loopback ports to the same device ports. Open the isolated /auth/login page in Android Chrome, use a fictional approved login, and exercise dashboard, drawer, chart, guardians, encounter and vaccination writes and appointments. Confirm the browser calls only the isolated API. Remove only the reverse mappings created for this run afterwards. No APK is required.

## Release findings and cleanup

- Backend build and Doctor Web build and TypeScript pass. Frontend passed 20 tests. Chromium verified the five requested widths, normal email/password sign-in, 104 authorized animals, 23 guardians paginated 20 + 3, keyboard card navigation, header search, directory retry and dashboard Sync recovery. The broad Jest run passed 388 tests and failed five unchanged auth tests in two suites. A separate clinical-subject scope suite passed all 8 tests. Four environment fixtures omit QR_TOKEN_PEPPER, and one fixture assumes a fixed staging OTP. Resolve the fixtures against the current approved auth contract before release; retain the existing controls.
- PostgreSQL has existing ON DELETE CASCADE constraints from pets to medical_records, pet_clinical_records and pet_vaccinations. The pet delete service hard-deletes. The appointment FK uses SET NULL. Resolve retention and archival policy before a full release. Verification inspected these constraints without issuing destructive clinical operations.
- In the disposable database, compare encounter and vaccine counts, exact actor, subject and timestamps, historical rows and rollback effects. Retain only sanitized assertions. Stop the isolated Web/API when finished, remove only the test-created USB mappings, and dispose of the isolated fixture environment under the normal test cleanup policy. Keep shared databases and volumes intact.
