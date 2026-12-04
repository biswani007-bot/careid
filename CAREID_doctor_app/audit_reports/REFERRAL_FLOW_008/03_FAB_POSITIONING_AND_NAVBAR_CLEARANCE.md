# CAREID-DOCTOR-REFERRAL-FLOW-008: FAB Positioning & Navbar Clearance Audit

## 1. Physical Device Metric Specifications
- **Device:** Xiaomi Redmi 8A (`efe59a450606`)
- **Resolution:** 720 x 1520 px (approx 320 dpi / 2.0 pixel ratio)
- **Bottom Inset:** `0.0` (hardware/gesture navigation)

---

## 2. Floating Action Button (FAB) Architecture
- **Figma Node:** `10:3269`
- **Component File:** `D:\careid\CAREID_doctor_app\lib\features\referrals\referral_dashboard_screen.dart`
- **Floating Bottom Nav Height:** `82.0 px`
- **Bottom Nav Shell Bottom Margin:** `24.0 px` (when bottomInset == 0)
- **Top of Floating Navbar Shell:** `106.0 px` from screen bottom
- **Center Floating QR Dome Elevation:** extends `24.0 px` above the navbar shell (`130.0 px` from screen bottom)

---

## 3. Dynamic Position Formula
```dart
Positioned(
  bottom: MediaQuery.of(context).padding.bottom > 0
      ? MediaQuery.of(context).padding.bottom + 82 + 36
      : 130.0,
  right: 24,
  child: _buildFloatingActionButton(context),
)
```

---

## 4. Visual Verification Result
- On Redmi 8A physical hardware:
  - The circular `+` button is elevated to `bottom: 130.0`.
  - The bottom edge of the FAB is positioned cleanly above the top border of the floating navbar shell with 24px of clear whitespace.
  - Zero overlapping, zero clipping, 100% circular outline and shadow visible.
  - Tappable with generous hit-testing margin.
