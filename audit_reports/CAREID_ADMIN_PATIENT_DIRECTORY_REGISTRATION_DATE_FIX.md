# CareID Admin Web — Patient Directory Registration Date Fix Report (Updated)

**Date:** 2026-12-14  
**Affected Patient:** `testing` (`PT-1797256129611`)  
**Environment:** Local Docker `careid-local-integration` (`http://127.0.0.1:3001/api/v1`, `http://localhost:5174`)

---

## 1. Why the Previous Fix Did Not Reflect
1. **Backend directory API omitted `patient_profiles.created_at`:** `GET /api/v1/admin/users` (`admin.repository.ts:151`) only selected `{ id, firstName, lastName }` on `patientProfile`. `patientProfileCreatedAt` was never returned, so the frontend silently fell back to `raw.createdAt` (`users.created_at` = `2026-11-26`).
2. **Stale Docker container serving port `5174`:** `http://localhost:5174` is served by the `careid-integration-admin-web` Docker nginx container (`127.0.0.1:5174->80/tcp`), **not** a local Vite dev server. Rebuilding on the host alone did not update the live container.

---

## 2. Fixes Applied

### Backend (`D:\careid\backend`)
- `src/modules/admin/infrastructure/database/admin.repository.ts`: Selected `createdAt: true` on `patientProfile` and returned `patientProfileCreatedAt: u.patientProfile?.createdAt || null`.
- `src/modules/admin/application/use-cases/admin.service.ts`: Exposed `patientProfileCreatedAt` as ISO string in `GET /api/v1/admin/users`.
- `src/modules/admin/domain/entities/admin.entity.ts`: Added optional `patientProfileCreatedAt?: Date | string | null;`.
- `src/modules/admin/presentation/dto/admin.dto.ts`: Added optional `patientProfileCreatedAt?: string;`.
- Built (`npm run build`), deployed compiled JS files into `careid-integration-backend`, and restarted the container.

### Admin Web (`D:\careid\Admin_web`)
- `src/services/patientService.ts` (`mapBackendPatientToItem`):
  ```ts
  const authoritativeCreatedAt =
    profileData?.createdAt ||
    profileData?.data?.createdAt ||
    raw.patientProfileCreatedAt ||
    '';
  ```
  Removed silent fallback to `users.created_at`. Missing dates display `'—'`.
- Rebuilt and restarted Docker container `careid-integration-admin-web` (`docker compose -f D:\careid\docker-compose.integration.yml up -d --build --no-deps admin-web`).

---

## 3. Verified Live Authenticated API Response (`PT-1797256129611`)
- **Directory (`GET /api/v1/admin/users`):**
  - `patientProfileId`: `7d996389-d842-4af7-ac87-ea9e8f18db43`
  - `createdAt` (user): `2026-11-26T03:18:56.912Z`
  - `patientProfileCreatedAt`: **`2026-12-14T13:48:49.622Z`** (`14 Dec 2026`)
- **Details (`GET /api/v1/admin/patients/7d996389-d842-4af7-ac87-ea9e8f18db43`):**
  - `patientNumber`: `PT-1797256129611`
  - `createdAt` (profile): **`2026-12-14T13:48:49.622Z`** (`14 Dec 2026`)

---

## 4. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Backend `npm run build` | **PASS** | Exited 0 |
| `careid-integration-backend` updated & restarted | **PASS** | Live API returns `patientProfileCreatedAt` |
| `careid-integration-admin-web` rebuilt & restarted | **PASS** | `tsc -b && vite build` passed in Docker build; container healthy |
| Live `GET /api/v1/admin/users` matches `GET /api/v1/admin/patients/:id` | **PASS** | Both return `2026-12-14T13:48:49.622Z` (`14 Dec 2026`) for `PT-1797256129611` |
| Silent fallback to `users.created_at` removed | **PASS** | Missing date displays `'—'` |
| Authenticated browser visual check (`http://localhost:5174/admin/patients`) | **NOT VERIFIED** | Browser subagent session requires Admin Portal sign-in; refresh your logged-in tab |
