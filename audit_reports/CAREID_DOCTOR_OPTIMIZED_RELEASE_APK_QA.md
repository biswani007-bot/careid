# CareID Doctor App — Optimized Production Release APK QA Report

**Date:** 2026-12-17  
**Project:** `D:\careid\CAREID_doctor_app`  
**Package ID:** `com.careid.doctor`  
**Version:** `1.0.0+1` (`versionName: 1.0.0`, `versionCode: 1`)  
**Flutter Version:** `3.47.2` (Dart `3.13.2`)  
**Production API:** `https://careapi.vnvision.in/api/v1`

---

## 1. Production API & Build Configuration

- Verified `lib/core/constants/api_constants.dart`: `hostedBackendUrl = 'https://careapi.vnvision.in/api/v1'`, selected automatically in release builds with `--dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true`.
- Doctor Email OTP endpoints configured: `/auth/doctor/email-otp/request`, `/auth/doctor/email-otp/verify`, `/auth/doctor/email-otp/resend`.
- No localhost URLs, staging URLs, test OTP bypasses, or bundled credentials.

---

## 2. Optimizations Applied

1. **Unused Asset Cleanup (`assets/images/`):** Removed 106 unreferenced files (`19.37 MB` — primarily historical QA screenshots and unused legacy stock avatars with zero references in `lib/`, `test/`, or `android/`), leaving 18 active image/SVG assets.
2. **R8 Code & Resource Shrinking (`android/app/build.gradle.kts`, `android/app/proguard-rules.pro`):**
   - Enabled `isMinifyEnabled = true` and `isShrinkResources = true` for `release` buildType.
   - Added `proguard-rules.pro` preserving Flutter, Firebase, MLKit/Mobile Scanner, Printing/Pdfium, and `-dontwarn com.google.android.play.core.**`.
3. **Flutter Release Flags:** Built with `--release --tree-shake-icons` (reduced `MaterialIcons-Regular.otf` by `97.9%` to `34,500` bytes) and `--split-per-abi`.

---

## 3. APK Size Comparison (Baseline: `106,752,116` bytes / `101.81 MiB`)

| APK | Bytes | Size (MiB) | Reduction vs Baseline | Purpose |
|---|---:|---:|---:|---|
| Previous Release (Baseline) | 106,752,116 | 101.81 MiB | — | Unoptimized universal baseline |
| `CareID_Doctor_Universal_Release.apk` | 86,640,070 | 82.63 MiB | **18.8%** | General distribution (all ABIs) |
| `CareID_Doctor_ARM64_Release.apk` | 33,866,089 | 32.30 MiB | **68.3%** | Modern ARM64 devices (incl. `0025565BN000479`) |
| `CareID_Doctor_ARMv7_Release.apk` | 29,965,275 | 28.58 MiB | **71.9%** | Legacy 32-bit ARM devices |
| `CareID_Doctor_x86_64_Release.apk` | 36,471,140 | 34.78 MiB | **65.8%** | x86_64 devices/emulators |

---

## 4. Release Signing & Deliverables (`D:\careid\release_builds\doctor_app\`)

All 4 APKs verified via `apksigner verify --print-certs`:
- **Signer DN:** `CN=CareID Doctor, OU=Mobile, O=CareID, L=Bengaluru, ST=KA, C=IN`
- **Cert SHA-256:** `e70d81149dd8dd0a18febb381a3f0624135c7152f77d47773a89ce1d5d130dc2`

| Deliverable File | SHA-256 Checksum |
|---|---|
| `D:\careid\release_builds\doctor_app\CareID_Doctor_Universal_Release.apk` | `2f87d4ad970b0115f7eec6817cfce03eec89b265a091bfbf5852678b64097113` |
| `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk` | `3efb23e9da626cb132cb7cd4804411fde2074a129f1cc2570720c0e21d2dff95` |
| `D:\careid\release_builds\doctor_app\CareID_Doctor_ARMv7_Release.apk` | `f5c2a5e089276e9da323fb39539296eda9bda7937392cf793a87024cfa938950` |
| `D:\careid\release_builds\doctor_app\CareID_Doctor_x86_64_Release.apk` | `b6c905890e293796c881dea55a82ee5c04a8a5b469eaa2262441599a90960685` |

---

## 5. Device Compatibility & Automated Checks

- **Connected Device (`0025565BN000479`):** `ro.product.cpu.abilist = arm64-v8a` → compatible APK is `CareID_Doctor_ARM64_Release.apk` (32.30 MiB).
- **Existing Installation Status:** `com.careid.doctor` on `0025565BN000479` remains debug-signed (`CN=Android Debug`, `signatures:[cdd9f0c5]`), so release-signed APKs were **not** installed to preserve existing app data.
- **`flutter analyze --no-fatal-infos --no-fatal-warnings`:** **0 errors** (37 pre-existing info/warning diagnostics).
- **`flutter test`:** `450` passed, `46` pre-existing failures (tests expecting live HTTP/mocked `HttpClient` in `TestWidgetsFlutterBinding`; core `widget_test.dart` passed).
