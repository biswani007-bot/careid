# CareID Veterinary Phase 4 — Antigravity handoff

Independent E2E acceptance is pending. Run the updated backend and Doctor Web against a disposable local PostgreSQL copy. Use fictional data, unique labels and the browser's local calendar date. Prepare two active, verified vets, an inactive or unverified vet, a human doctor, and a guardian with two authorized animals and one unauthorized sibling. Add a protected owner-uploaded original, future test appointments and booking slots, and vaccination due dates for yesterday, today, inside and outside the existing 30-day window, and absent.

| Scenario | Steps and expected results |
|---|---|
| Pet Owners | Open /veterinary/owners and exercise pagination, failure and retry, and keyboard chart navigation. GET /api/v1/doctors/pets/owners groups authorized animals under one guardian and exposes no unauthorized sibling. |
| Encounter documentation | Open /veterinary/pets?petId=<animal>&tab=encounters. Enter diagnosis, notes, treatment plan and recorded vitals. Throttle the network and submit twice. POST /api/v1/doctors/pets/<animal>/records succeeds once. History after reload and the database show one row with the correct animal, veterinarian, values and timestamp. |
| Negative authorization | Blank diagnosis returns 400. An unassigned veterinarian, an inactive veterinarian and a human-only doctor receive 403 for a clinical write. Check that rejected writes create zero records. An authorized vet cannot use a same-guardian relationship to access an unauthorized sibling or download the protected owner original. |
| Vaccinations | Open the dashboard and the animal's Vaccinations tab. Check overdue, due today, due soon and missing-date labels. Submit a fictional vaccination twice while the first request is pending. POST /api/v1/doctors/pets/<animal>/vaccinations succeeds once. Reload and confirm one row in PostgreSQL. |
| Phase 2 appointments | At /veterinary/appointments, reschedule and cancel separate fixture appointments using PUT and PATCH on /api/v1/appointments/<id>/reschedule and /api/v1/appointments/<id>/cancel. An assigned veterinarian succeeds within existing rules. An unassigned vet receives 403. Assert correct slot and appointment state and one audit row per successful transition. |
| Rollback | In the disposable database, use a test trigger to reject the appointment reschedule audit insert. Confirm the request fails and leaves the original appointment, booked slot and audit count intact. |
| Responsive | At 1440, 1280, 1024, 768 and 390 px, check Dashboard, Vault and Pet Owners for overflow. Test keyboard chart links and mobile drawer dismissal and focus restoration with Escape. |

## Outstanding approvals

- Consultation finalization requires an explicit animal, appointment and assigned-vet binding, required documentation, audit and amendment rules.
- Prescriptions require an animal-specific model and approved medication validation, draft, signing, amendment, controlled-medication and guardian visibility rules.
- Lab reports require animal-specific metadata and explicit record-level sharing with consent, revocation and protected-file controls.
- Follow-ups require animal/encounter linkage, status transitions, audit, and an approved recipient, trigger, consent, delivery and deduplication policy for reminders.
- Referrals require an animal-specific lifecycle, sender and recipient authorization and separately scoped sharing.
- Medical certificates require approved templates, signing authority, issuance audit, amendment and revocation.

## Developer evidence

Backend build and changed-file lint passed. Jest passed 57 tests in six suites. Doctor Web type checks passed. Changed-file lint reported zero errors and one existing loadPets dependency warning. Verified live against isolated PostgreSQL 16 with fictional data. Both writes persisted exactly once, the encounter retained its animal, actor and timestamp, and appointment rollback preserved the original state. No endpoint, schema or migration changes are required.