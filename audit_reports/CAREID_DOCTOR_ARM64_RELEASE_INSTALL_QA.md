# CareID Doctor App — Optimized ARM64 Release APK Installation & Runtime QA Report

**Date:** 2026-12-17  
**Device Serial:** `0025565BN000479` (`A001T`, `arm64-v8a`, Android `16`)  
**Package ID:** `com.careid.doctor`  
**Production API:** `https://careapi.vnvision.in/api/v1`

---

## 1. APK & Signing Verification

- **APK:** `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk`
- **Size:** `33,866,089` bytes (`32.30 MiB`)
- **SHA-256:** `3efb23e9da626cb132cb7cd4804411fde2074a129f1cc2570720c0e21d2dff95` (exact match)
- **Signing Certificate (`apksigner verify --print-certs`):**
  - `CN=CareID Doctor, OU=Mobile, O=CareID, L=Bengaluru, ST=KA, C=IN`
  - Cert SHA-256: `e70d81149dd8dd0a18febb381a3f0624135c7152f77d47773a89ce1d5d130dc2`

---

## 2. Uninstall & Installation

1. Verified existing `com.careid.doctor` was debug-signed (`signatures:[cdd9f0c5]`).
2. `adb -s 0025565BN000479 uninstall com.careid.doctor` → **Success** (only `com.careid.doctor` uninstalled).
3. `adb -s 0025565BN000479 install "D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk"` → **Success**.
4. Verified installed package: `versionCode=2001`, `versionName=1.0.0`, `signatures:[47bf44d9]`.

---

## 3. Launch, Production API & Brevo Email OTP UI Verification

- Removed `adb reverse` (`adb reverse --remove-all`) to ensure direct HTTPS traffic to `https://careapi.vnvision.in/api/v1`.
- **Launch & Welcome:** Launched cleanly with zero crashes or R8/ProGuard errors (`doctor_arm64_launch.png`).
- **Doctor Login:** Verified CareID logo, Mobile OTP input, and **Login with Email** button (`doctor_arm64_login.png`).
- **Email OTP Interface:** Tapped **Login with Email** → verified **Registered Clinical Email Address** (`doctor@hospital.org`), **Send OTP** button, and **Login with Mobile Number** toggle (`doctor_arm64_email_login.png`).
- **Live Production API Request & OTP Screen:** Entered disposable `unknown.doctor.test@example.com` and tapped **Send OTP** → production backend accepted the request (`POST /api/v1/auth/doctor/email-otp/request`) and navigated to the 6-digit OTP verification screen (`doctor_arm64_otp_screen.png`) with zero `AndroidRuntime` or `flutter` errors in `logcat`.

---

## 4. Remaining Limitations

- End-to-end authenticated navigation into protected Doctor Dashboard / Appointments / Medical Records / Prescriptions screens on the physical device was not executed because no real doctor inbox OTP was submitted during automated QA.
