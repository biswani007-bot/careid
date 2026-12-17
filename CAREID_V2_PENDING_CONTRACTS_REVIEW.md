# CareID V2 — pending clinical and messaging contracts (review only)

This document is a proposal, not an applied schema or deployment. Existing data must not be reclassified or changed. Validate against the local integration database metadata before generating a migration.

## Patient-confirmed OCR

The existing `OCRJob` and `OCRVerification` represent extraction and staff review; the upload into `MedicalRecord` is a separate request. Add a durable acceptance association linking one authenticated submitter, OCR job, exact subject, saved record, and original attachment/version. Record the confirmed structured values and acceptance time separately from the original `ExtractedField` values. Use an account-scoped idempotency key with a fingerprint of the confirmed values and subject. Reject conflicts and unauthorized/revoked access. A retry may return the same existing association only when all immutable context matches. The save and acceptance transition must be transactional; no clinician verification or new consent is inferred. Pending or failed scans remain blocked from original-byte retrieval independently of acceptance. Historical jobs remain unchanged and must not be assumed accepted.

## Device registration / FCM

The active schema reviewed here has no durable device-token registry. Propose a new independent registration table with user ID restrictive FK, opaque installation identifier, platform, encrypted push token, token fingerprint for uniqueness, timestamps, revocation timestamp, and last delivery outcome. Registration and revocation must derive the account from CareID JWT, never a supplied user ID. Limit token visibility to the delivery worker; never log token or credential bytes. Logout revokes the authenticated installation registration. Use a secure dedicated read-only Firebase credential mount; do not change Wallet or login. Deliver only generic notifications and recheck authorization when opened. Do not send to a token whose account association is obsolete; handle invalid-token errors and bounded retries. No real delivery until an authorized synthetic installation is available.

## Clinical chat

The existing `Conversation` has `patientProfileId` and `doctorId` but no family-member or subject-type field. Its membership check alone is insufficient for clinical consent. Propose additive nullable ownership columns and an explicitly reviewed subject-scope state; new conversations require a verified SELF or exact FAMILY_MEMBER subject, verified provider relationship and consent. A historical conversation remains unscoped until separately reviewed; never infer SELF or rewrite historical messages. For new family conversations use a protective relation to the exact family member and validate account membership. Restrict deletion/reassignment and make ownership immutable. Each read, send, subscription, read receipt and unread count must revalidate subject access; revocation must disconnect subscriptions. No attachment support until exact attachment authorization is integrated. Use existing `DirectMessage` history, not a competing store. JWT-authenticated WebSocket events are delivery notifications, not a substitute for authorized persisted history; reconnection fetches paginated history. Generic FCM alert contains no message content. Test SELF/A/B isolation, invalid membership, consent withdrawal, reconnect, duplicate delivery and concurrent sends.

## Separate approval gate

Review exact additive Prisma/SQL diffs, restrictive FK behavior, existing row counts and ownership evidence, backup and isolated dry-run plan before any migration. No data changes, schema deployment, database reset, credentials rotation, or physical installation are authorized by this document.
