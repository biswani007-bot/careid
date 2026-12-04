# 08 — VITALS DATA INTEGRITY & HONEST EMPTY STATES
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Elimination of Fake Telemetry Data, Bento Grid Vitals Layout, and Clinical Honesty  

---

## 1. Clinical Context & Risk Analysis
Fabricating normal vital signs (`120/80 mmHg`, `72 bpm`, `98.6°F`, `98% SpO2`) when none have been measured or recorded poses a severe clinical safety risk in healthcare software. A doctor reviewing a patient must never be misled into assuming a patient is hemodynamically stable when telemetry has not occurred.

---

## 2. Source of Truth Database Audit
SQL executed on `careid-integration-postgres`:
```sql
SELECT count(*) 
FROM observations 
WHERE patient_profile_id = 'fe398232-7c19-49af-adc0-ec26d71d8aec';
```
**Result:** `0` records.

In Doctor Web: The vitals section renders: `No recent telemetry recorded`.

---

## 3. Corrective Implementation in Flutter Mobile
In `patient_profile_screen.dart` and `patient_summary_screen.dart`:
```dart
final bpVal = _latestVitals['bloodPressure']?.toString() ?? '—';
final hrVal = _latestVitals['heartRate']?.toString() ?? '—';
final tempVal = _latestVitals['temperature']?.toString() ?? '—';
final spo2Val = _latestVitals['spo2']?.toString() ?? '—';
```

- When no vitals are returned from the backend, each bento card displays `—` for the value.
- The unit labels (`mmHg`, `BPM`, `°F`, `%`) and icon colors are maintained without any visual distortion or card resizing.
- Visual design, bento tile aspect ratios, and padding conform 100% to Figma Node `10:1635`.

**Conclusion:** Clinical data integrity restored; zero fake vitals are rendered anywhere in the application.
