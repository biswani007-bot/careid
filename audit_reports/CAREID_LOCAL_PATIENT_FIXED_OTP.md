# CareID isolated Patient App OTP testing

This profile uses the documented fixed development OTP 123456 for fictional Patient App registration and login. The backend still creates an expiring, attempt-limited challenge and verifies its stored hash. The standard API uses random codes. Existing staging and production settings cannot turn on the local profile.

## Prepare a disposable backend

Use a dedicated, freshly provisioned PostgreSQL database named careid_local_auth_otp. Load only the reviewed CareID schema and required reference data, including the PATIENT role. Verify the database identity before testing. Keep the integration database and its existing accounts out of this profile. The developer rehearsal used PostgreSQL 16 on loopback port 47989 and a separate API on port 47993. The regular integration API on port 3001 was not replaced.

In a dedicated development shell, configure the backend:

    NODE_ENV=development
    APP_ENV=development
    DEPLOYMENT_ENV=development
    HOST=127.0.0.1
    PORT=47993
    GLOBAL_PREFIX=api
    DATABASE_URL=postgresql://<disposable-db-user>@127.0.0.1:<local-pg-port>/careid_local_auth_otp?schema=public
    LOCAL_PATIENT_FIXED_OTP=true
    SMS_PROVIDER=console
    ENABLE_LOCAL_SMS_INBOX=false
    ENABLE_TEST_OTP=false
    ENABLE_DEMO_TESTING=false
    DEMO_AUTH_ENABLED=false

Set the database credential, JWT secret and required application settings privately for this isolated backend. Generate a fresh 32-byte random key and store its hex representation in LOCAL_PATIENT_OTP_KEY in the launch process. Never use a shared or production credential. Run npm run build and npm run start:prod from backend in that shell. The start script runs the compiled backend without changing the development environment.

The backend refuses to start this profile with a non-development environment, a public bind, an external or differently named database, an enabled SMS inbox, broad demo auth or a missing private key. Auth requests must arrive directly on loopback, present the per-run key and use the loopback Host. Forwarding headers and remote sockets are rejected. Use SSH and public reverse proxies only for other workflows.

## Run the Patient App

Create a private, untracked JSON file outside the repository. Set API_BASE_URL to http://127.0.0.1:47993/api/v1 and CAREID_LOCAL_PATIENT_OTP_KEY to the matching per-run key. Build with flutter build apk --debug --dart-define-from-file=<private-path>. The Flutter client sends the key only from a debug build with an explicit loopback HTTP API. Never distribute that APK. Remove its private config after use.

With exclusive access to the authorized device, add USB reverse for tcp:47993. Use a dedicated test device or preserve any unrelated Android app session before changing the backend target. Use a new reserved fictional number such as +1 202-555-0173. Register the patient and verify the OTP, then sign in again as the same patient. Confirm the persisted profile ID, restart the app, sign out and sign back in. In the disposable backend, a shortened access-token TTL can be used to exercise refresh. Remove only the reverse mapping created for this run.

## Developer verification

The isolated API accepted a new fictional registration, persisted the supplied profile name under a new profile ID and returned that same profile after a fresh OTP login. An expired access token returned 401, the valid refresh restored access, logout revoked the refresh token, and a subsequent OTP login succeeded. Invalid OTP, challenge replay, missing key, proxy headers, non-loopback Host and non-fictional number requests were denied. The production and staging rehearsals refused local profile startup and rejected the fixed code with the old test and demo flags enabled.

The physical Android workflow was not performed during this change. The existing integration backend, its users and shared PostgreSQL data were left in place.
