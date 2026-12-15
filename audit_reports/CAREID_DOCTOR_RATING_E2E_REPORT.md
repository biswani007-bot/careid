# CareID — Doctor Rating E2E Report

**Date:** 2026-12-15  
**Device:** Physical Android `0025565BN000479` (`com.example.care_id_doctor_app`, built with `API_BASE_URL=http://127.0.0.1:3001/api/v1`)  
**Backend:** Local Docker integration stack (`careid-integration-backend`, `careid-integration-postgres`)  
**Scope:** Existing `Rate this doctor` section on Patient App `Doctor Profile` + minimal backend rating persistence.

---

### A. Root Cause
- **Frontend (`doctor_profile_page.dart`):** `int _userRating = 5;` hardcoded tha aur star tap karne par sirf local `setState()` hota tha — **koi `Submit Rating` button aur koi API call nahi thi**.
- **Backend:** `doctor_ratings` table, Prisma model, ya `GET/POST /api/v1/doctors/:id/ratings` endpoints pehle exist hi nahi karte the.

### B. Changes Made
**Backend (`D:\careid\backend`):**
- Additive migration [migration.sql](file:///d:/careid/backend/prisma/migrations/20261215120000_doctor_ratings/migration.sql): `doctor_ratings` table with `CHECK (rating >= 1 AND rating <= 5)`, `UNIQUE (doctor_profile_id, patient_profile_id)`, and FKs to `doctor_profiles` & `patient_profiles`.
- Updated `schema.prisma`, `doctor-rating.dto.ts`, `doctor.repository.interface.ts`, `doctor.repository.ts`, `doctor.service.ts`, and `doctor.controller.ts` to add:
  - `GET /api/v1/doctors/:id/ratings` (JWT required; returns `averageRating`, `totalRatings`, `myRating`)
  - `POST /api/v1/doctors/:id/ratings` (`@Roles('PATIENT')`; validates 1–5 integer, resolves patient exclusively from authenticated `req.user.userId`, upserts rating)

**Patient App (`D:\careid\CAREID_patient_app`):**
- Updated [doctor_profile_page.dart](file:///d:/careid/CAREID_patient_app/lib/features/appointments/presentation/pages/doctor_profile_page.dart):
  - Loads real saved rating & average from `GET /doctors/:id/ratings` (`_userRating` starts at `0` when unrated).
  - Added minimal **Submit Rating / Update Rating** button inside the existing card (disabled until 1–5 stars selected, loading spinner while submitting, duplicate-tap guard, clear success/error snackbar).
  - Added `+68px` bottom scroll padding (`bottom: 180` → `248`) so the button sits completely clear above the floating `Book an Appointment` bar.

### C. Backend Verification
Live script (`verify_doctor_rating.py`) — **ALL PASSED**:
- Unauthenticated `POST`: **HTTP `401`**
- Invalid rating `0` and `6`: **HTTP `400`**
- Missing doctor ID: **HTTP `404`**
- Submit 4 stars: **HTTP `200`**, `myRating=4`, `avg=4`, `total=1`
- Isolation check (`doc_a` vs `doc_b`): `doc_a_my=4`, `doc_b_my=None`
- Update to 5 stars (upsert, no duplicate row): `myRating=5`, `total=1`

### D. Android Manual Testing (`0025565BN000479`)
- Opened `Dr. Sarah Jenkins, MD` → scrolled to **Rate this doctor**.
- Selected **4 stars** → tapped **`Update Rating`** → received **`Rating submitted (4/5). Thank you for your feedback!`**.
- Verified PostgreSQL row: `Dr. Sarah Jenkins, MD | PT-1796362434908 | rating = 4 | 2026-12-15 06:38:50.142`.
- Reinstalled/restarted app → reopened `Dr. Sarah Jenkins, MD` → **`Your rating: 4/5`** and **`4.0 avg · 1`** loaded cleanly from backend, and **`Update Rating`** button is completely visible above `Book an Appointment`.
- Screenshots: `dr_rating_01_card_before.png`, `dr_rating_02_selected_4.png`, `dr_rating_03_submitted_4.png`, `dr_rating_05b_bottom.png`.

### E. Regression Testing
- Backend `npm run build`: **PASS**
- Flutter `test/patient_p1_fixes_test.dart`: **3/3 PASS**
- Physical Android in-place upgrade (`adb install -r`): **PASS** (session preserved)

### F. Final Status
**FIXED & VERIFIED**
