# FAMILY-PROFILE-01 — Phase A schema review (not deployed)

## Verified baseline

`FamilyMember` in `backend/prisma/schema.prisma` and the local `family_members` database table have no photo/avatar/image columns. Family APIs support create, list, get, patch and archive; `FamilyService` resolves the authenticated patient profile and compares `member.patientProfileId` against it. The family response DTO does not include a photo. `PatientProfile` has `photoUrl` and `photoKey`, and `PatientService.uploadPhoto` uses a 5 MiB limit, the existing image signature validator, generated filenames, existing local uploads storage and optional B2. Those refs are specific to the primary patient and cannot safely represent family photos.

## Smallest additive persistence design

Add one internal nullable `photoKey` column on `FamilyMember`, mapped to `photo_key`. No separate URL column is needed: API derives an authenticated, member-scoped URL from the presence of the key. Historical members remain null and use the neutral avatar. No backfill or clinical attachment changes. The separate SQL proposal is not in the active migration tree.

## Proposed API (not implemented)

- Existing `POST /api/v1/family/members` creates member; response `photoUrl: null` initially. `GET /family/members`, `GET /family/members/:id` return `photoUrl: string | null`; existing PATCH stays unchanged.
- `PUT /api/v1/family/members/:id/photo` multipart `file`: add/replace JPG (`image/jpeg`), PNG (`image/png`), WebP (`image/webp`), limit 5 MiB using existing patient photo policy. Validate file content and canonical MIME consistently. No external/client-supplied storage path or URL.
- `GET /api/v1/family/members/:id/photo`: authenticated owner-only retrieval; resolve exact non-archived family member and its persisted key, no account-holder fallback. Return original image bytes and canonical content type, private no-store. Use a separate family photo storage namespace within existing uploads volume, not `MedicalAttachment`, supporting documents, or clinical records.
- `DELETE /api/v1/family/members/:id/photo`: owner-only; set key to null and return updated member response. Never delete an unrelated file. On archived member, deny photo access; preserve history and defer retention policy changes.
- For replacement, write unique new file, atomically compare-and-swap the prior key against exact member/account in DB, then clean the previous generated object. If save fails, clean only the newly created object; preserve previous key and photo. Concurrent replacements must not delete another request's active photo. For removal, clear key conditionally before cleanup. Report partial upload failure separately from member creation; never create a duplicate member on photo retry.
- HTTP 400 for invalid/missing file, 413 for size limit, 401 for unauthenticated, 403 or existing consistent member access error for cross-account, 404 for missing member/photo, 409 for concurrent metadata change, 5xx for storage errors (sanitized). Antigravity should not wire these proposed endpoints until source implementation and runtime evidence exist.

## Verification and approval

After design approval, add Prisma field and reviewed migration, validate schema without DB writes, implement service/repository/controller/DTO and focused tests (no-photo, formats, malformed/oversize, exact ID, cross-account denial, replace/remove, failed replacement, no SELF fallback, unchanged supporting documents). Then request separate approval before executing migration, preserving uploads and DB. Record actual integration evidence and exact photo API contract before Flutter handoff. No schema or runtime changes are authorized by this artifact.
