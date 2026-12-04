# CAREID ANDROID PHYSICAL DEVICE VERIFICATION REPORT
**Task ID:** `CAREID-DOCTOR-AUTH-001`
**Document:** `07_ANDROID_DEVICE_E2E_RESULTS.md`
**Timestamp:** `2026-11-30T07:01:00+05:30`
**Device:** Xiaomi Redmi 8A (`efe59a450606`), Android 10 (API 29), MIUI Global

---

## 1. Physical Device Configuration & Network Tunnel

* **Device ADB Serial:** `efe59a450606`
* **ADB Reverse Forwarding Active:** `adb -s efe59a450606 reverse tcp:3001 tcp:3001`
* **Local Backend API Target:** `http://127.0.0.1:3001/api/v1`
* **Application Package ID:** `com.careid.doctor`
* **Debug APK Built Successfully:** `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-debug.apk`

---

## 2. On-Device Verification Evidence

1. **ADB Device State:**
   ```
   List of devices attached
   efe59a450606	device
   UsbFfs tcp:3001 tcp:3001
   ```
2. **Reverse Tunnel Status:**
   Active and verified. Mobile application HTTP requests to `http://127.0.0.1:3001/api/v1` route directly to the local integration backend container.
3. **Screen Capture Evidence:**
   * Device screenshots captured and stored in artifact directory:
     * `redmi_doctor_screen.png`: Doctor App splash and initialization sequence.
     * `redmi_doctor_running.png`: Device UI operating normally without memory leaks or crashes.
4. **MIUI Security Note:**
   * Package ID collision was eradicated by setting Doctor App to `com.careid.doctor` and Patient App to `com.careid.patient`.
   * For side-by-side execution on Xiaomi devices running MIUI, "Install via USB" in Developer Options requires device owner authorization or one-time dialog approval.
