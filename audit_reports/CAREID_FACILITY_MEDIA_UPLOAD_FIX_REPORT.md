# CareID — Facility Media Upload & Hardcoded Images Fix Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174` / API `http://localhost:3001/api/v1`)  
**Affected Page:** `/admin/facilities/6d4e8663-24c6-4e65-b32c-4543811e61a9/edit`  
**Status:** **FIXED & VERIFIED LIVE**

---

## 1. Root Cause Analysis

1. **Dead `Upload Media` button (`BUG 1`):** `AdminEditFacility.tsx:1070` only executed `showToast('Media attachment uploader opened.')` — there was no `<input type="file" />`, no ref, and no backend upload endpoint.
2. **Hardcoded placeholder images (`BUG 2`):** `Main Ingress Pavilion`, `Cath Lab Room 3A`, and `Emergency Ambulance Bay` were static ES-imported JPEGs (`facility-ingress.jpg`, `facility-cath-lab.jpg`, `facility-ambulance-bay.jpg`) rendered unconditionally for every facility.

---

## 2. Implementation (Zero Schema Migration, Reuses Existing Upload Volume)

### Backend (`facility.controller.ts` & `facility.service.ts`)
- **`GET /api/v1/facilities/:id/media`** (authenticated) — returns uploaded campus imagery metadata for that facility only (no internal paths exposed).
- **`POST /api/v1/facilities/:id/media`** (`@Roles('ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN')`, `FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1 } })`) — validates facility existence, MIME type (`image/jpeg`, `image/png`, `image/webp`), non-empty buffer, and 5 MB limit; stores under `data/uploads/facilities/fac-<id>-<ts>-<rand>.<ext>` with an atomic per-facility JSON manifest (`manifest-<id>.json`).
- **`GET /api/v1/facilities/:id/media/:mediaId`** (authenticated) — strictly checks `facilityId` ownership before streaming image bytes with `Content-Type` and `Cache-Control: private, max-age=300`.
- *Note:* Existing `medical_attachments` table requires `patient_profile_id NOT NULL`, so we intentionally did **not** pollute clinical attachments with fake patient IDs.

### Frontend (`AdminEditFacility.tsx`)
- Removed all 3 hardcoded static JPEG imports and JSX cards.
- Wired hidden `<input type="file" data-testid="facility-media-file-input" accept="image/jpeg,image/png,image/webp" />` to the existing **Upload Media** button.
- Added client-side MIME + 5 MB validation, safe cancel handling, and authenticated Blob ObjectURL image preview with cleanup on unmount.
- Displays clean empty state (`"No campus imagery uploaded yet."`) when a facility has no uploaded media.

---

## 3. Files Modified

- `D:\careid\backend\src\modules\facility\presentation\controllers\facility.controller.ts`
- `D:\careid\backend\src\modules\facility\application\use-cases\facility.service.ts`
- `D:\careid\Admin_web\src\components\facilities\AdminEditFacility.tsx`

---

## 4. Build & Live Browser Verification (`1280 × 800`)

- **Docker rebuild (`--no-deps backend admin-web`):** **PASS** (both healthy; PostgreSQL and volumes untouched).
- **Hardcoded placeholders removed:** **PASS** — `Main Ingress Pavilion`, `Cath Lab Room 3A`, and `Emergency Ambulance Bay` absent; empty state rendered initially.
- **Upload (`qa_facility_photo.png`):** **PASS** — `POST /api/v1/facilities/6d4e8663-24c6-4e65-b32c-4543811e61a9/media` → **`201 Created`**, `GET .../media/c3b0fb08-...` → **`200 OK`**, image rendered visibly (`615.3 × 128.4 px`).
- **Reload persistence:** **PASS** — after hard reload, `GET .../media` → **`200 OK`** and image remained rendered.
- **Facility isolation (`Metro General Hospital` — `a689df60-...`):** **PASS** — `qa_facility_photo.png` absent; clean empty state displayed.
- **Console errors / failed authenticated requests / page overflow:** **`0` / `0` / `0`**.
- **Host-verified screenshot:** `browser_evidence/083b5468-fd2b-4424-8f72-4b939c1fd02b/final_step_40.png`

---

## 5. Safety & Preservation

- Database schema, existing patient/clinical records, OTP `123456`, doctor/patient verification workflows, and existing UI/UX layout remain untouched.
