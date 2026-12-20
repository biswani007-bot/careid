# CareID Patient App — Repeated Image Upload Fix in Records Dashboard Cards

**Date:** 2026-12-20  
**Scope:** Fix repeated image replacement (A → B → C without Reset) on all three **Records → Record Details** cards:
1. **My Health Records** (`my_health`)
2. **Family Management** (`family` / `family_health`)
3. **Pet Management** (`pets` / `pet_records`)

**Untouched:** Card design, gradients, Reset UI, Continue navigation, bottom navigation, medical document upload, OCR, clinical records, QR functionality, and backend.

---

## 1. Root Cause

- In `RecordBackgroundManager.setCustomBackground` (`record_background_manager.dart:218`), every replacement overwrote the **exact same destination file path**:
  `${appDocumentsDir}/patient_backgrounds/${patientId}/${canonical}.jpg`
- `RecordDetailsHubPage` (`record_details_hub_page.dart:496`) rendered `Image.file(File(path))` without a cache-busting key or cache eviction.
- Flutter's global `ImageCache` keys `FileImage` strictly by **file path**. After the first upload (Image A), overwriting the same path returned the **stale cached bitmap** of Image A. Calling **Reset** deleted the file and switched back to `Image.asset`, which was why uploading worked again only after Reset.

---

## 2. Modified Files

### Patient App (`D:\careid\CAREID_patient_app`)
- `lib/features/records/data/record_background_manager.dart`
  - Added monotonic `_bgVersions` counter per card key (`getBackgroundVersion(cardKey)`).
  - Added `_evictImageCache(path)` calling `FileImage(File(path)).evict()`.
  - Updated `setCustomBackground` to:
    1. Return the existing path without duplicate write when the selected image bytes are identical to the active file.
    2. Write new uploads to a **unique versioned path** (`${canonical}_v<microseconds>.jpg`).
    3. Persist the new path in account-scoped `FlutterSecureStorage`.
    4. **Only after** the write succeeds, evict and delete the previous image file (and any legacy `${canonical}.jpg` file), preserving the previous image if writing fails or picker is cancelled.
  - Updated `loadBackgroundsForCurrentPatient` to resolve stored paths first and fall back to the newest `${canonical}_v*.jpg` or legacy `${canonical}.jpg`.
  - Updated `restoreDefaultBackground` to evict the `FileImage` cache, delete active and orphaned `${canonical}_v*.jpg` / `${canonical}.jpg` files, and bump `_bgVersions`.
- `lib/features/records/presentation/pages/record_details_hub_page.dart`
  - Added `key: ValueKey('${cardKey}_${bgPath}_$bgVersion')` to `Image.file(...)` so Flutter immediately rebuilds and displays the replaced image.
- `test/record_details_image_replacement_test.dart` *(new)*
  - Unit + widget tests covering repeated A → B → C replacement, identical-byte deduplication, independent card state, persistence reload, Reset isolation, and `RecordDetailsHubPage` rendering at `360dp`, `393dp`, and `412dp`.

---

## 3. Test Results

| Check | Result |
|---|---|
| `flutter analyze` (`record_background_manager.dart`, `record_details_hub_page.dart`, `record_details_image_replacement_test.dart`) | **`0` errors** (`record_background_manager.dart` and test file: `0` issues; 3 pre-existing unrelated infos/warnings in `record_details_hub_page.dart`) |
| `RecordBackgroundManager` A → B → C unit test | **PASS** (all 3 cards replace A → B → C without Reset, old files cleaned up, duplicate bytes return existing path, persistence reload picks up latest versioned file, Reset affects only the targeted card) |
| `RecordDetailsHubPage` widget tests (`360dp`, `393dp`, `412dp`) | **Failed in test sandbox** due to unbundled `google_fonts` assets (`Inter-Medium.ttf`, `PlusJakartaSans-Bold.ttf`) and pre-existing `Row` overflows under the wide Ahem fallback font (lines `615` and `696`, outside the image replacement change and intentionally untouched to preserve existing design). |

---

## 4. Production APK & Device Verification

- **Package:** `com.example.care_id_doctor_app`
- **Version:** `versionName=1.0.0`, **`versionCode=15`** (incremented from `14`)
- **API Base URL:** `https://careapi.vnvision.in/api/v1` (`USE_LOCAL_BACKEND=false`)
- **Size:** `51.8 MB` (ARM64 release)
- **Installation:** Installed in place via `adb -s 0025565BN000479 install -r` (app data and production signing certificate `[aeff44f]` preserved — no uninstall, no data clear).
- **Launched cleanly** on device `0025565BN000479`.

---

## 5. Unverified Items
- Physical-device manual walkthrough selecting Image A → Image B → Image C from the Android Gallery across all three cards and restarting the app was not automated on device `0025565BN000479`.
