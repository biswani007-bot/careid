# CareID — Smart Scheduling Notification Delivery & Device Token QA

**Date:** 2026-12-19  
**Environment:** Local Docker Integration (`careid-integration-backend` + `careid-integration-postgres`)  
**Production Status:** **HOLD — Not Deployed / Not Modified**

---

## 1. Architecture & Additive Migration

- **New Additive Migration:** `backend/prisma/migrations/20261219190000_add_device_tokens_and_queue_lease/migration.sql`
  - Added `device_tokens` table (`id`, `user_id`, `token` UNIQUE, `platform`, `is_active`, `last_seen_at`, `revoked_at`, `created_at`, `updated_at`, FK to `users` `ON DELETE CASCADE`, index `[user_id, is_active]`).
  - Added nullable lease columns `locked_at`, `locked_by` + index `[status, next_retry_at, locked_at]` on `notification_queues`.
  - Applied cleanly to local `careid_integration_db`; zero existing rows altered (`notification_queues=5,174`, `appointments=119`).
- **PostgreSQL-Backed `FcmService` (`src/modules/notifications/infrastructure/fcm.service.ts`):**
  - Replaced in-memory-only `Map` with Prisma `deviceToken` `upsert` / `findMany` / `updateMany`.
  - Safe in-memory fallback retained only for isolated unit tests without DB.
  - Invalid FCM tokens (`registration-token-not-registered`, `invalid-registration-token`) are automatically revoked (`isActive: false, revokedAt: now`).
  - Full device tokens are **never** logged.
- **JWT-Authenticated Controller (`src/modules/notifications/presentation/controllers/notification.controller.ts`):**
  - `POST /api/v1/notifications/device-token` derives `userId` strictly from verified JWT, accepts optional `platform` (`ANDROID`/`IOS`/`WEB`).
  - `DELETE /api/v1/notifications/device-token` soft-revokes only the caller's token.
- **Concurrency-Safe Background Worker (`src/modules/notifications/application/use-cases/notification-queue-worker.service.ts`):**
  - Claims due rows using PostgreSQL `SELECT ... FROM notification_queues nq INNER JOIN notifications n ... FOR UPDATE OF nq SKIP LOCKED`.
  - Immediately releases DB transaction **before** calling FCM over the network.
  - Lease expiry (`2 min`) recovers jobs stranded by crashed workers.
  - Bounded retries (`MAX_ATTEMPTS = 3`) with exponential backoff (`60s`, `300s`, `900s`).
  - Skips soft-deleted/invalidated reminders (`SKIPPED_INVALIDATED_OR_DELETED`) so obsolete ETA reminders are never delivered.
  - Respects `NotificationPreference` (`SKIPPED_CONSENT_DISABLED`).
  - Safety scope: claims ONLY `QUEUE_REMINDER:%` reminders with `next_retry_at IS NOT NULL`, leaving all **5,174** historical `QUEUED` rows untouched on startup.

---

## 2. Verification Matrix

| Layer | Test | Verdict | Evidence |
| --- | --- | --- | --- |
| Migration | Additive `20261219190000_add_device_tokens_and_queue_lease` | **PASS** | Applied cleanly; `appointments=119`, `notification_queues=5,174` preserved |
| Build & Types | `prisma generate`, `tsc --noEmit`, Docker `nest build` | **PASS** | All exit `0` |
| Unit Tests | `notification-queue-worker.spec.ts` | **PASS** | **`5/5`** (DB upsert/revoke, stale skip, consent skip, `DELIVERED`, retry/permanent fail) |
| Live Worker Boot | Container startup logs | **PASS** | `Firebase Admin SDK initialized for FCM.` + `NotificationQueueWorker started (worker-1-2p6byk, interval=30000ms).` |
| Historical Safety | Existing `5,174` `QUEUED` rows untouched | **PASS** | Count remained `5,174` before & after restart |
| Device Token Persistence | `POST /notifications/device-token` → `docker restart` → DB check → `DELETE` | **PASS** | `200` → persisted (`is_active=true`) across restart → revoked (`is_active=false, revoked_at IS NOT NULL`) → cleaned up |
| FCM Provider Acceptance & Device Shade Display | Live push to real device token | **NOT VERIFIED** | Intentionally did not send test pushes to real patients or unverified personal device tokens |
