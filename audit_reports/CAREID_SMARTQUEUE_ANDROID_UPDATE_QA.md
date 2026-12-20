# CareID — SmartQueue Android Update QA

**Date:** `2026-12-20`  
**Device:** `0025565BN000479`

- **Doctor App (`com.careid.doctor`):** **`versionCode=2012`** (unchanged Dart source — reads authoritative `bookedCount`, `remainingCapacity`, and `status` directly from live backend APIs).
- **Patient App (`com.example.care_id_doctor_app`):** **`versionCode=12`** (unchanged Dart source — reads authoritative `bookedCount`, `remainingCapacity`, and `status` directly from live backend APIs).
- **No rebuild required** because the defect was 100% server-side in `appointment.service.ts`, `schedule.service.ts`, and `queue-engine.service.ts`. Both production apps remain installed and intact with preserved login sessions.
