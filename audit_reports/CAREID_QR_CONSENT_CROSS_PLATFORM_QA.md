# CareID — QR Consent Cross-Platform QA

**Date:** `2026-12-20`

| Check | Status | Evidence |
|---|---|---|
| DB QR columns on `patient_profiles` | **PRODUCTION VERIFIED** | `qr_sharing_enabled`, `qr_shared_fields`, `qr_preferences_updated_at` confirmed |
| Server-side allowlist (`qr-identity.service.ts`) | **IMPLEMENTED / UNIT TESTED** | `normalizeSharedFields` & `qrSharingEnabled` enforced in `getMyPreferences`, `updateMyPreferences`, `resolvePublicQr` |
| `qr-public-web.spec.ts`, `qr.service.spec.ts`, `pet-qr.spec.ts` | **UNIT TESTED (PASS)** | All passed |
| `qr-identity.spec.ts` | **FAIL (pre-existing mock)** | Mock token format mismatch in legacy test fixture |
| Live two-device camera QR scan | **NOT VERIFIED** | Requires interactive physical QR scan |
