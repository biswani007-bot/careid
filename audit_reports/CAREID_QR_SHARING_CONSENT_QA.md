# CareID — QR Sharing Consent QA Report

**Date:** `2026-12-20`

| Check | Status | Evidence |
|---|---|---|
| Production DB QR columns present | **PASS** | `qr_sharing_enabled`, `qr_shared_fields`, `qr_preferences_updated_at` confirmed on `patient_profiles` |
| Backend server-side allowlist | **PASS** | `qr-identity.service.ts` enforces `qrSharingEnabled` & `normalizeSharedFields` inside `getMyPreferences`, `updateMyPreferences`, and `resolvePublicQr` |
| `qr-public-web.spec.ts`, `qr.service.spec.ts`, `pet-qr.spec.ts` | **PASS** | All passed in Jest run |
| `qr-identity.spec.ts` | **FAIL (pre-existing)** | Pre-existing mock token mismatch in test file (0 backend files modified in this turn) |
| Live physical QR scan test | **NOT_TESTED** | Requires interactive two-device/camera scan |
