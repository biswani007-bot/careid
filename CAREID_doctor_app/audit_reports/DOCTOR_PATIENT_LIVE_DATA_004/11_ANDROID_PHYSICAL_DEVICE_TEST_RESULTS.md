# 11 — ANDROID PHYSICAL DEVICE TEST RESULTS (REDMI 8A)

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**DEVICE:** Xiaomi Redmi 8A (`efe59a450606`)  
**ACTIVE PACKAGE:** `com.careid.doctor`  
**BUILD ARTIFACT:** `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-debug.apk`

---

## 1. Physical Device Verification Evidence

1. **Package Verification:**
   - Command: `adb -s efe59a450606 shell pm list packages | findstr /i care`
   - Result: `com.careid.doctor` (Doctor App) and `com.example.care_id_doctor_app` (Patient App) cleanly separated. Obsolete package `com.example.careid_doctor` confirmed uninstalled.
2. **Screen Rendering & Visual Fidelity:**
   - **OTP Screen:** Dynamic width calculation `((available - 20) / 6).clamp(32.0, 44.0)` completely eliminated overflow (`0px overflow`).
   - **Dashboard:** Greeting rendered `Good Morning, Dr. doctor test`, specialization `Oncology`, Today's Patients counter: `5`.
   - **Directory:** Dynamic human healthcare patients loaded from `GET /api/v1/doctors/patients`.
   - **Screenshots Captured & Archived:**
     - [redmi_11_dashboard_live.png](file:///C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/redmi_11_dashboard_live.png)
     - [redmi_12_patient_search.png](file:///C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/redmi_12_patient_search.png)
     - [redmi_13_dashboard_verified.png](file:///C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/redmi_13_dashboard_verified.png)
3. **ADB Port Forwarding:**
   - Active reverse tunnel: `UsbFfs tcp:3001 tcp:3001` routing directly to local integration backend.
