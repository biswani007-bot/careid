# CareID Admin Web — Admin Profile Photo Persistence & Activity CSV Export Fix Report

**Date:** 2026-12-15  
**Environment:** Local Integration (`http://localhost:5174`, `http://localhost:3001/api/v1`, `careid_integration_db`, `careid-local-integration`)  
**Status:** **PASS** (Both Issue A and Issue B fixed, tested, built, deployed to `careid-integration-backend` and `careid-integration-admin-web`, and verified end-to-end in browser and PostgreSQL)

---

## 1. Executive Summary

- **Issue A (Admin Profile Photo Not Persisting) — PASS:** Implemented authenticated backend photo upload (`POST /api/v1/auth/me/photo`), magic-byte validation (JPEG, PNG, WebP, max 5MB), persistent disk storage in the Docker volume `/app/data/uploads/photos`, PostgreSQL `users.avatar_url` / `users.avatar_key` persistence, photo serving (`GET /api/v1/auth/photo/file/:filename`), and frontend `AuthContext` + `AdminProfileAvatar` + `AdminProfileInformation` synchronization. Verified persistence across hard refresh, page navigation, sign out/re-login, and `careid-integration-backend` container recreation.
- **Issue B (Activity Export Downloads JSON Instead of CSV) — PASS:** Replaced the JSON export in `AdminProfileInformation.tsx` (`handleExportActivity`) with an Excel-compatible UTF-8 BOM CSV export (`careid-admin-activity-YYYY-MM-DD.csv`) backed by `fetchLiveAuditLogs({ page: 1, limit: 50, userId: user?.id })`, with RFC 4180 quoting and spreadsheet formula-injection protection.

---

## 2. Root Cause of Both Issues

- **Issue A:**
  1. Frontend (`AdminProfileInformation.tsx`): `handleFileChange` read the selected file via `FileReader.readAsDataURL(file)` into local React state (`profile.avatarUrl`) without calling any backend API or updating `AuthContext`. Refreshing or navigating cleared it.
  2. Backend (`prisma/schema.prisma` & `modules/auth`): The `users` table had no `avatar_url` / `avatar_key` columns and the `auth` module had no endpoint to upload or serve an authenticated user's profile photo (`PatientProfile` and `DoctorProfile` had photo fields, whereas admin accounts only have a `User` row).
- **Issue B:**
  1. `AdminProfileInformation.tsx` (`handleExportActivity`) constructed a JSON payload and downloaded `careid-profile-audit-${Date.now()}.json` with `data:text/json`.
  2. During verification, `securityService.getAuditLogs` returned `{ data: [...], total, page, limit }` rather than a top-level array, so switching to `fetchLiveAuditLogs({ page: 1, limit: 50, userId: user?.id })` properly unwrapped `data.data` and scoped exported rows to the authenticated administrator's `userId`.

---

## 3. Files Modified

### Backend (`D:\careid\backend`)
- `prisma/schema.prisma` — added `avatarUrl` (`avatar_url`) and `avatarKey` (`avatar_key`) to `model User`.
- `src/modules/auth/domain/entities/auth.entity.ts` — added `avatarUrl` and `avatarKey` to `UserEntity`.
- `src/modules/auth/presentation/dto/user-me-response.dto.ts` — added `avatarUrl?: string` to `UserMeResponseDto`.
- `src/modules/auth/presentation/dto/password-login.dto.ts` — added `avatarUrl?: string` to `PasswordLoginUserDto`.
- `src/modules/auth/infrastructure/database/auth.repository.ts` — added `updateUserAvatar(userId, avatarUrl, avatarKey)`.
- `src/modules/auth/application/use-cases/auth.service.ts` — included `avatarUrl` in `passwordLogin` and `getMe`, added `detectImageExtension`, `uploadMyPhoto`, and `serveUserPhotoFile`.
- `src/modules/auth/presentation/controllers/auth.controller.ts` — added `@UseGuards(AuthGuard('jwt')) @Post('me/photo')` and `@Get('photo/file/:filename')`.

### Frontend (`D:\careid\Admin_web`)
- `src/services/apiClient.ts` — added `resolveApiAssetUrl(url)`.
- `src/services/authService.ts` — resolved `avatarUrl` on login/OTP verify/`verifyActiveSession` and added `uploadMyPhoto(file)`.
- `src/context/AuthContext.tsx` — added `updateUserAvatar(avatarUrl)` to update React state and browser session storage.
- `src/components/profile/AdminProfileInformation.tsx` — wired `handleFileChange` to `authService.uploadMyPhoto(file)` + `updateUserAvatar`, updated modal preview fallback, and replaced JSON export with `handleExportActivity` CSV export (`fetchLiveAuditLogs` + `escapeCsvCell` + UTF-8 BOM + CRLF).

---

## 4. Backend & Database Changes

- Non-destructive schema update executed on `careid_integration_db`:
  ```sql
  ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_url TEXT, ADD COLUMN IF NOT EXISTS avatar_key TEXT;
  ```
- Regenerated Prisma client (`npx prisma generate`).
- Endpoints added under `/api/v1/auth`:
  - `POST /api/v1/auth/me/photo` (JWT-authenticated, `multipart/form-data` field `file`, max 5MB, magic-byte validated for JPEG/PNG/WebP, uses `req.user.userId` exclusively).
  - `GET /api/v1/auth/photo/file/:filename` (strict regex `^admin-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$` and `path.resolve` containment check, `X-Content-Type-Options: nosniff`, immutable cache headers on unique filenames).

---

## 5. Storage Persistence Details

- Uploaded admin photos are written to `path.join(process.cwd(), 'data', 'uploads', 'photos')`, which maps to `/app/data/uploads/photos` inside `careid-integration-backend`.
- `docker-compose.integration.yml` mounts the persistent named Docker volume `careid_integration_uploads:/app/data/uploads`.
- Previous `admin-*` photo files for the same user are cleaned up only after the new `users.avatar_url` / `users.avatar_key` database update succeeds; if the database update fails, the newly written file is unlinked.

---

## 6. Before / After Behavior

| Issue | Before | After |
|---|---|---|
| **Issue A (Profile Photo)** | Selected image stored only as a Data URL in local component state; lost on page refresh and not shown in header. | Uploaded via `POST /api/v1/auth/me/photo`, persisted in `users.avatar_url` + Docker volume, synced across hero & shared header avatars, survives refresh, re-login, and container recreation. |
| **Issue B (Activity Export)** | Clicking **Activity Export** downloaded `careid-profile-audit-*.json`. | Clicking **Activity Export** downloads `careid-admin-activity-YYYY-MM-DD.csv` (UTF-8 BOM, CRLF, formula-safe CSV) with real scoped audit rows. |

---

## 7. Upload API & Account Isolation Verification

- Browser upload of `test-admin-avatar.png` triggered `POST http://localhost:3001/api/v1/auth/me/photo` -> **HTTP 200** returning `/api/v1/auth/photo/file/admin-bbd2fede-a078-4ff0-a7ee-e7a4ec044461-1797354985429-de45fbce.png`.
- PostgreSQL verification:
  `SELECT id, email, avatar_url IS NOT NULL AS has_avatar FROM users WHERE email IN ('superadmin@careid.test') OR avatar_url IS NOT NULL;`
  returned **1 row** (`bbd2fede-a078-4ff0-a7ee-e7a4ec044461 | superadmin@careid.test | t`), confirming other accounts remain isolated with `avatar_url IS NULL`.

---

## 8. Refresh, Navigation, and Re-Login Verification

- Hard-refresh (`reload`) on `/admin/profile`: persisted photo rendered (`120x120` hero, `28x28` header, HTTP 200).
- Navigated to `/admin/dashboard` and back to `/admin/profile`: Dashboard header avatar (`36x36`) and Profile avatars rendered the same persisted photo (HTTP 200).
- Signed out via UI **Sign Out** and signed back in as `superadmin@careid.test`: persisted photo rendered immediately on `/admin/profile` (HTTP 200).

---

## 9. Docker Persistence Verification

- Force-recreated backend container without touching volumes:
  `docker compose -f D:\careid\docker-compose.integration.yml up -d --force-recreate --no-deps backend`
- Reloaded `http://localhost:5174/admin/profile`: the previously uploaded photo (`admin-bbd2fede-a078-4ff0-a7ee-e7a4ec044461-1797354985429-de45fbce.png`) continued serving with **HTTP 200** and rendered cleanly in both hero and header avatars.

---

## 10. CSV File Validation

- Downloaded filename: `careid-admin-activity-2026-12-15.csv` (8,189 bytes, `text/csv`).
- Exact header row: `Date & Time,Event ID,Action,Activity,Administrator,Role,IP Address`
- Verified **50** real audit rows (51 lines total) for `superadmin@careid.test` (e.g., `SESSIONS_VIEW`, `ME_PROFILE_VIEW`).
- Verified valid CSV structure, UTF-8 BOM + CRLF Excel compatibility, **not JSON**, and **no passwords, tokens, OTPs, or secrets**.

---

## 11. Lint, Build, and Automated Test Results

- Backend (`D:\careid\backend`):
  - `npm run build` (`nest build`): **PASS** (0 errors).
  - `npx jest src/modules/auth/tests/auth.service.spec.ts src/modules/auth/tests/auth.controller.spec.ts`: **PASS** (2/2 suites, 61/61 tests passed).
- Frontend (`D:\careid\Admin_web`):
  - `npm run lint` (`oxlint`): **0 errors** (410 pre-existing warnings).
  - `npm run build` (`tsc -b && vite build`): **PASS** (0 errors).

---

## 12. Browser Verification & Responsive Results

- Verified at `1920x1080`, `1280x800`, and `393x852` on `http://localhost:5174/admin/profile`:
  - Persisted photo visible (`28x28` header, `120x120` hero), live `Session Duration` updating, `CareID > Settings > Admin Profile` breadcrumb intact, **0 console errors**, **0 HTTP 4xx/5xx responses**.
  - Regression checks for PDF bugs #24–#29 remain passing.
  - Latest browser evidence screenshot: `C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/browser_evidence/f1be3e64-37a5-4f94-bb57-c82164f0d808/final_step_38.png`.

---

## 13. Remaining Limitations

- Pre-existing mobile header pill clipping at `393px` width on `/admin/profile` (email text in the top-right pill clips slightly at the right viewport edge while the avatar remains visible); left untouched to stay within task scope.
- Only one active admin account (`superadmin@careid.test`) was exercised interactively in the browser; account isolation for other accounts was verified via PostgreSQL query (`avatar_url IS NULL` for all other users).
