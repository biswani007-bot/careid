# CareID Patient App — Bottom Navigation Highlight Fix QA Report

**Date:** 2026-12-17  
**Scope:** CareID Patient Flutter App (`D:\careid\CAREID_patient_app`) only (Backend untouched)  
**Physical Device Tested:** `0025565BN000479` (`A001T`)

---

## 1. Root Cause Analysis

`CareIDBottomNavBar` (`lib/core/widgets/care_id_bottom_nav_bar.dart`) accepts a `currentIndex` parameter (`0` = Home, `1` = Records, `2` = Doctor, `3` = Profile).  
All three steps of the Add Family Member flow previously hardcoded `currentIndex: 2` (`Doctor`):

1. `lib/features/family/presentation/pages/add_family_member_form_page.dart` (`AddFamilyMemberFormPage`)
2. `lib/features/family/presentation/pages/add_family_member_access_page.dart` (`AddFamilyMemberAccessPage`)
3. `lib/features/family/presentation/pages/add_family_member_review_page.dart` (`AddFamilyMemberReviewPage`)

When opened from `HomePage` Quick Actions (`Add Family Member`), no origin tab context was passed, so the bottom navigation switched its active highlight to **Doctor** (`2`) instead of keeping **Home** (`0`) active.

---

## 2. Implemented Changes

- **`lib/features/home/presentation/pages/home_page.dart`**:
  - Updated `_onQuickActionTapped` for `'Add Family Member'` to pass `arguments: const {'originTabIndex': 0}` when pushing `AppRoutes.addFamilyMemberForm`.
- **`lib/features/family/presentation/pages/add_family_member_form_page.dart`**:
  - Read `originTabIndex` from route `ModalRoute.of(context)?.settings.arguments` (defaulting to `2` when opened from Family Management / Doctor tab).
  - Passed `CareIDBottomNavBar(currentIndex: originTabIndex)` and forwarded `'originTabIndex': originTabIndex` to `AppRoutes.addFamilyMemberAccess`.
  - Wrapped the `'Personal Details'` progress header label in `Expanded` with `TextOverflow.ellipsis` to prevent horizontal `Row` overflow on narrow/fallback font metrics (`360dp`).
- **`lib/features/family/presentation/pages/add_family_member_access_page.dart`**:
  - Read `originTabIndex` from `passedData['originTabIndex']` (default `2`), passed `CareIDBottomNavBar(currentIndex: originTabIndex)`, and forwarded `'originTabIndex'` to `AppRoutes.addFamilyMemberReview`.
  - Wrapped `'Access & Permissions'` in `Expanded` with `TextOverflow.ellipsis` to prevent horizontal `Row` overflow at `360dp`.
- **`lib/features/family/presentation/pages/add_family_member_review_page.dart`**:
  - Passed `CareIDBottomNavBar(currentIndex: data['originTabIndex'] is int ? data['originTabIndex'] as int : 2)`.
- **`test/family_navigation_tab_highlight_test.dart`**:
  - Added widget + responsive tests covering `360dp`, `393dp`, `412dp` widths, default Doctor tab (`2`), and Step 2/Step 3 preservation of `originTabIndex: 0`.

---

## 3. Verification Results

| Check | Result | Details |
|---|---|---|
| `flutter analyze --no-fatal-infos --no-fatal-warnings` (5 modified/new files) | **PASS** | 0 errors (10 pre-existing `info`/`warning` diagnostics) |
| `flutter test test/family_navigation_tab_highlight_test.dart` | **PASS** | 3/3 tests passed (`360dp`, `393dp`, `412dp`, default index `2`, Step 2/Step 3 propagation) |
| `flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true` | **PASS** | Built `build\app\outputs\flutter-apk\app-debug.apk` |
| Physical Device `0025565BN000479`: `Home → Quick Actions → Add Family Member` | **PASS** | `Add Family Member` (`Personal Details`, `Step 1 of 3`) opened with **Home** tab highlighted (`nav_add_family_from_home.png`) and Back returned to Home (`nav_back_to_home.png`) |

### Evidence Screenshots
- `D:\careid\audit_reports\nav_home_scrolled.png` — Home Dashboard Quick Actions (`Home` highlighted)
- `D:\careid\audit_reports\nav_add_family_from_home.png` — Add Family Member opened from Home (`Home` remains highlighted; `Doctor` not highlighted)
- `D:\careid\audit_reports\nav_back_to_home.png` — Back navigation returns to Home Dashboard
