# 10. PHYSICAL ANDROID DEVICE TEST RESULTS & ARTIFACTS

**Task ID:** `CAREID-DOCTOR-LIVE-DATA-002`  
**Device:** Xiaomi Redmi 8A (`efe59a450606`)  
**OS Version:** Android 10 (MIUI 12.5)  
**Screen Dimensions:** 720 x 1520 px (320 dpi, 360 x 760 dp logical viewport)  
**Package ID:** `com.example.careid_doctor`

---

## 1. Physical Device Verification Summary

| Test Area | Description | Expected Result | Device Result | Screenshot Evidence | Status |
|---|---|---|---|---|---|
| **OTP Verification Screen** | Responsive 6-digit input on 360dp width screen | No RenderFlex overflow; all 6 boxes visible | Perfectly fitted, uniform 6dp spacing | `redmi_doctor_otp_rendered.png` | PASS |
| **Access Verified Screen** | Dynamic identity greeting | Shows authenticated doctor name | Shows authenticated doctor title & name | Verified | PASS |
| **Doctor Dashboard** | Live stats, quick actions, Live Queue | Real counts (4 appts, 9 referrals, 0 critical) | Accurately rendered | `redmi_doctor_dashboard_rendered.png` | PASS |
| **Patient Directory** | Role-based patient list | Human doctor sees human patients; Vet sees pets | Verified per doctor role | `redmi_doctor_directory_rendered2.png` | PASS |
| **App Co-existence** | Co-existence with Patient App | Both apps installed simultaneously without collisions | `com.example.care_id_doctor_app` (Patient) and `com.example.careid_doctor` (Doctor) coexist | Verified via `pm list packages` | PASS |

---

## 2. Screenshot Artifact Manifest

All screenshot artifacts are saved in the project artifact directory:

1. **`redmi_doctor_screen_clean.png`** (150,973 bytes)  
   Clean device screen capture verifying initial launch state.
2. **`redmi_doctor_otp_rendered.png`** (168,330 bytes)  
   Direct screenshot on Redmi 8A proving elimination of the `RIGHT OVERFLOWED BY 16 PIXELS` error. All 6 boxes render inside the elevated card.
3. **`redmi_doctor_dashboard_rendered.png`** (193,732 bytes)  
   Live Doctor Dashboard showing live greeting, dynamic stats cards, and Live Queue on physical hardware.
4. **`redmi_doctor_directory_rendered2.png`** (945,447 bytes)  
   Full Patient Directory screen rendering clinical cards on Redmi 8A.
