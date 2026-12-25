# CareID Doctor App — Splash Screen Redesign Report

**Date:** 2026-12-20  
**Priority:** P1 — Splash Screen UI Update  
**Project:** `D:\careid\CAREID_doctor_app`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Android Device:** `0025565BN000479` (`A001T`, `arm64-v8a`)

---

## 1. Source Images & Processed Assets

| Role | Source File (`pics/`) | Processed Asset (`assets/images/`) | Dimensions |
|---|---|---|---|
| CareID Logo (Transparent PNG) | `83912851-d8e5-4d0c-8d29-8b6e37ce8e0e.jpg` | `splash_careid_logo_transparent.png` | `1230 × 1013` RGBA |
| Doctor Portrait | `cb06cf08-fd9c-48c9-a83f-b0963af18903.jpg` | `splash_doctor_portrait.jpg` | `1122 × 1402` RGB |

### Transparency Processing
- Performed **edge-only BFS flood-fill** from all 4 image edges (`brightness >= 232`, `spread <= 24`), removing `1,076,115 / 1,572,864` external white background pixels.
- Applied 2px anti-aliased edge feathering on boundary pixels adjacent to the removed background to eliminate white halos.
- **All internal white elements** (medical cross, tooth, eye, paw, family, calendar, lock, fingerprint inside `D`, folder interior, and bottom tagline pill text) remained **100% opaque white**.
- Visually verified by compositing onto a light-blue test backdrop (`#E2EEFC`) — zero halos observed.
- `pubspec.yaml` already declares `assets/images/`, so both assets are automatically bundled.

---

## 2. Modified Files

- `D:\careid\CAREID_doctor_app\assets\images\splash_careid_logo_transparent.png` (new)
- `D:\careid\CAREID_doctor_app\assets\images\splash_doctor_portrait.jpg` (new)
- `D:\careid\CAREID_doctor_app\lib\features\auth\splash_screen.dart` (updated)
- `D:\careid\CAREID_doctor_app\test\splash_screen_test.dart` (new)

---

## 3. Responsive Implementation

- Clean vertical gradient background: `#FFFFFF` → `#EEF5FF` → `#F3F0FF` with dark status-bar icons.
- Wrapped in `SafeArea` + `FadeTransition` + `LayoutBuilder`:
  - **Upper section (`Expanded`):** Transparent CareID logo in `AspectRatio(1230/1013)`, `BoxFit.contain`, centered, `maxWidth` clamped `(240, 380)`.
  - **Middle section (`Expanded`):** Doctor portrait in `AspectRatio(1122/1402)`, rounded card (`24px` radius, white border, subtle purple shadow), `BoxFit.cover` with `alignment: Alignment.topCenter` so the doctor's face is never cropped or stretched.
  - **Lower section:** Existing interactive **Swipe to start** slider preserved verbatim.
- Adapts padding/gaps for compact heights (`availHeight < 680`).
- **Native splash:** `android/app/src/main/res/drawable/launch_background.xml` is already `@android:color/white`, matching the top of the new gradient with no stale splash image flashing before Flutter. App launcher icons were left untouched.
- **Navigation & session restoration:** Unchanged — `SessionService().isLoggedIn()` auto-advances to `AppRoutes.dashboard` immediately; logged-out users swipe/tap to `AppRoutes.start`.

---

## 4. Test Results

| Check | Result |
|---|---|
| `flutter analyze lib/features/auth/splash_screen.dart` | **No issues found!** |
| `flutter test test/splash_screen_test.dart` (`360×800`, `393×852`, `412×915`, `360×640` compact, tap navigation) | **PASS (5/5)** |

---

## 5. Build & Installation

- **Package:** `com.careid.doctor`
- **Output:** `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk` (`42.7 MB`)
- **Installed Version:** **`versionCode=2020`**, `versionName=1.0.0`, signature `[47bf44d9]` preserved
- **Status:** **INSTALLED & VERIFIED** in place on `0025565BN000479` via `adb install -r`

---

## 6. Known Limitations

- The authenticated Doctor App auto-advances past the splash screen immediately when a session is active, so live-device screenshot capture of the static splash state may transition instantly to the dashboard.
