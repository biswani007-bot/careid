# aaPanel release build report

**BLOCKED — review artifact. No aaPanel deployment performed.**

## Verification evidence

| Check | Result |
|---|---|
| Source provenance | Working-tree copy of allowlisted paths from backend at base Git revision e3796b671f1143e4091a2c760bec8c14c6ee1db4. Includes existing workspace edits to eight application source files in Admin, Auth, Doctor and Pet. The archive manifest records actual payload hashes. |
| npm, Prisma and NestJS | PASS on Windows. Locked install succeeded; Node 22.23.5 ran Prisma Client generation and schema validation with Prisma 7.10.1 and the existing Nest build. Compiled entry point was dist/src/main.js. Linux-native dependencies are installed by the server. |
| Focused Jest run | FAIL overall. 66 passed and 4 failed across 4 suites. Health, CORS and PetService passed. Four environment cases in security-regression.spec.ts lacked current required QR settings and failed validation at QR_TOKEN_PEPPER. Those assertions were not rewritten. |
| Loopback startup | PASS for process startup and HTTP routing only. The equivalent of `node --env-file=/etc/careid-demo/backend.env dist/src/main.js` used a private temporary env-file path on Windows. Production-style configuration bound to 127.0.0.1:7986. Both /api/v1/health and /api/v1/ready returned HTTP 200. This test used the partial disposable schema; prescription reminder startup logged the missing prescriptions.family_member_id column. The readiness endpoint checks SELECT 1, which cannot detect migration completeness. |
| Prisma migration rehearsal | BLOCKED. Native PostgreSQL 16.16, isolated local cluster on loopback port 47986, fresh careid_aapanel_rehearsal database. Prisma found 30 migrations; 9 succeeded, migration 10 failed, and 20 later migrations were not reached. |
| Linux and aaPanel | NOT VERIFIED. Linux build/runtime, target PostgreSQL version, Nginx syntax on target, SSL, aaPanel runtime behavior, scanner freshness and configured integrations were not tested. Bash syntax passed for all three shell scripts. The package does not require Docker or Git. |
| ZIP exclusions | Explicit file selection excludes dependencies, compiled Windows files, seed and test fixtures, exports, secrets files, git metadata, uploads, scratch and logs. Reviewed text patterns found no recognizable private keys or common API credential tokens in the packaged files. Existing application defaults remain in source with the hosted fixed-OTP flag off. |
| External integrations and clinical workflows | NOT VERIFIED. The startup check used an inert worker URL and did not use any real SMS, Wallet, Firebase, B2, Gemini, or clinical record data. |

## Migration diagnosis

Prisma `migrate deploy` returned P3018 / PostgreSQL 42703 at [20261124140000_dynamic_clinical_practice_types](backend/prisma/migrations/20261124140000_dynamic_clinical_practice_types/migration.sql), line 46. It attempts to create a foreign key on `doctor_profiles.clinical_practice_type` before the column exists in the empty-database chain. Review the other dependent foreign key in the same migration as part of correcting ordering. Do not apply an isolated workaround to the target.

The prior read-only local integration catalog audit found that RX-10 had an unfinished ledger entry while its tables existed. Direct Reports, medical-record pet ownership, insurance member name, and financing agreement objects existed without matching successful ledger rows. The device-token table was absent. Those observations establish drift only. The clean rehearsal stopped before RX-10, so later migration behavior and equivalence were not verified. The existing ledger, runtime database and migrations remain unchanged. Review the exact prior migration requirements, build a corrective release migration plan with schema comparison, and repeat from an empty PostgreSQL instance before approval.

## Other go-live blockers

- Hosted fixed OTP is disabled. Current test OTP eligibility extends past an exact list of demo identities. Require a separately approved server-side fix and an auth regression run before enabling it. Use an approved OTP provider for eventual hosted real-OTP testing.
- Existing veterinarian access paths require an exact-pet authorization correction or an approved server-side exclusion before internet exposure. This also applies to the potential parent-pet record and attachment authorization gap. Preserve existing ClamAV gating and consent.
- Approve and rehearse a clean first-admin and demo bootstrap with fictional data. The archive excludes previous local test-account seeds.
- Validate the Linux build, private persistent storage, scanner, and service dependencies on the actual hosting stack before changing the release status.
