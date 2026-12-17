# CareID stability sprint — 2026-12-05 baseline

Local integration only. Existing changes preserved. No deployment or clinical-record changes are implied by this report.

## Baseline

- Git: 393 status entries at initial check; 149 tracked files in the diff. Five repositories are dirty; do not reset or overwrite them.
- Local backend 3001, Doctor Web 5173, Admin Web 5174: HTTP 200 on initial check. PostgreSQL and ClamAV healthy.
- Database: 23 applied migrations, zero incomplete migrations. Three local migration directories not recorded as applied: RX-10 procedure consent, direct report uploads, device tokens. This is migration-history evidence, not proof the tables are absent; reconcile schema metadata before any migration approval.
- Android: no device listed by adb at sprint preflight. Device results are not verified.

| Workflow | Baseline | Evidence/next verification |
|---|---|---|
| Family supporting document picker | NOT VERIFIED | Reported device crash; prevent concurrent picker launches and check length before reading. Widget regression is not device evidence. |
| OCR image/PDF extraction | NOT VERIFIED this sprint | Prior authenticated synthetic extraction passed; repeat if relevant runtime changes occur. |
| OCR review and reopen | NOT VERIFIED | Verify UI edits and persisted values; acceptance remains a separate proposed contract. |
| Admin confidence | NOT VERIFIED | Source maps zero/unavailable to label; verify running build. |
| Prescription draft and exact subject | NOT VERIFIED | Confirm synthetic draft ID and ownership, no issuance on incomplete screening. |
| Consultation finalization/completion | NOT VERIFIED | Verify exact documented encounter, appointment state, unchanged draft. |
| Original document preview/download | NOT VERIFIED | Verify genuine CLEAN original and bytes; do not replace missing originals. |
| Veterinary dashboard/pet appointment | NOT VERIFIED | Verify authorized synthetic vet path and human/vet isolation. |

No new services, integrations, dependencies, migrations, or schema changes are proposed as part of the picker correction.

## Verification-gap follow-up — 2026-12-05

| Check | Result | Evidence |
|---|---|---|
| Backend build | PASS | Prior `npm run build` process completed with exit code 0. |
| Doctor Web and Admin Web builds | PASS | Both production builds completed in the preceding sprint round. |
| Family form test | PASS | Old expectations did not match the HEAD form contract; corrected test checks Full Name, Relationship, Date of Birth, SSN (Last 4), Medical Notes and Emergency Contact. 1/1 passed. |
| Supporting PDF/image selection, replacement, removal | PASS (widget) | 1/1 focused test passed; no native picker claim. |
| Supporting document ownership | FAIL (prior source), PASS (corrected source test) | Prior review page uploaded before member creation without familyMemberId, defaulting to SELF. Fixed creation-first sequence. Tests confirm exact returned ID and FAMILY_MEMBER multipart fields and no upload when response lacks ID; 2/2 passed. |
| Supporting document ownership in deployed database | NOT VERIFIED | No new device upload or historical-data modification performed. |
| Native Add Family Member PDF/JPG/PNG → Continue | NOT VERIFIED | ADB device list empty; no rebuild or install. |
| Veterinary dashboard | PASS (browser) | Prior sprint browser OTP login, `/doctors/me` and `/doctors/pets/directory` HTTP 200; dashboard and pet directory loaded without registry error. Pet appointment routing remains NOT VERIFIED. |
| Other device-dependent P0 workflows | NOT VERIFIED | Must be verified on the connected device. |

No migration applied. Regression Recovery Batch 01 not started. Existing working tree preserved. The family document correction does not reassign existing records. If upload fails after member creation, the UI reports partial success and does not retry as SELF.
