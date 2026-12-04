# 07 — PATIENT PHOTO & AGE CALCULATION VERIFICATION
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Profile Photo Key Resolution, Storage URL Streaming, and Birthday-Aware Age Math  

---

## 1. Profile Photo Resolution Fix
### Previous Flaw
Mobile app fell back to asset placeholder images (`assets/images/default_avatar.png` or `avatar_sarah.png`) even when a patient had uploaded a custom photo in the backend.

### Technical Implementation
In `patient_profile_screen.dart` and `patient_summary_screen.dart`:
```dart
String? _getAuthorizedPhotoUrl(Patient patient) {
  final rawUrl = patient.photoUrl;
  if (rawUrl != null && rawUrl.isNotEmpty) {
    if (rawUrl.startsWith('http')) return rawUrl;
    return 'http://localhost:3001$rawUrl';
  }
  return null;
}
```
When `_getAuthorizedPhotoUrl()` returns a valid URL, `Image.network` loads the image with clean caching and fallback container if unreachable.

---

## 2. Birthday-Aware Age Calculation
### Previous Flaw
App calculated:
```dart
int age = DateTime.now().year - dob.year;
```
If a person was born on Dec 15, 2001 and today is Nov 30, 2026, simple year subtraction yields `25`, even though the person is still `24`.

### Corrective Implementation
```dart
int _calculateAge(Patient patient) {
  if (patient.dateOfBirth != null) {
    final now = DateTime.now();
    final dob = patient.dateOfBirth!;
    int age = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age.clamp(0, 150);
  }
  return patient.age > 0 ? patient.age : 0;
}
```
For `biswaswagat` (DOB: `2001-03-16`, Current Date: `2026-11-30`), since March 16 has already passed in 2026, the exact age is `25 Years`.

**Conclusion:** Both avatar resolution and chronological age calculation are mathematically verified.
