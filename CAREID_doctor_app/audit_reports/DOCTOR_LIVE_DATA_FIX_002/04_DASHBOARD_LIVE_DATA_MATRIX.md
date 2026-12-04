# 04. DOCTOR DASHBOARD LIVE DATA MATRIX & METRICS REPORT

**Task ID:** `CAREID-DOCTOR-LIVE-DATA-002`  
**Screen:** `DoctorDashboardScreen`  
**File Path:** `D:\careid\CAREID_doctor_app\lib\features\dashboard\doctor_dashboard_screen.dart`  
**Integration API:** `http://localhost:3001/api/v1`

---

## 1. Executive Overview

The CareID Doctor App Dashboard contains three primary metric cards, greeting identity chips, and unread notification alerts. In previous iterations, static constants (`12`, `3`, `1`) were displayed when backend connectivity returned zero or empty sets. 

The dashboard has now been wired directly to authoritative PostgreSQL-backed NestJS endpoints with dynamic real-time aggregation.

---

## 2. Dashboard Metrics Data Mapping Matrix

| Metric UI Element | Figma Node | Underlying Backend Endpoint | PostgreSQL Table / Source | Live Data Behavior |
|---|---|---|---|---|
| **Doctor Greeting** | `10:360` | `GET /api/v1/doctors/me` | `doctor_profiles.full_name` | Displays authenticated doctor's genuine name (e.g. `Dr. Sarah Jenkins`). |
| **Specialization & Facility** | `10:363` | `GET /api/v1/doctors/me` | `doctor_profiles.primary_specialization`, `facilities.name` | Displays `Cardiology • CareID Medical Center`. |
| **Notification Bell Badge** | `10:358` | `GET /api/v1/notifications?limit=20` | `notifications` | Shows red indicator dot only when `unread > 0`. |
| **Today's Patients** | `10:366` | `GET /api/v1/appointments/doctor/my-appointments` | `appointments` | Counts real appointments scheduled for the current clinical date. |
| **Review Referrals** | `10:375` | `GET /api/v1/referrals/dashboard/stats` | `referrals` (`pending_triage_count`) | Shows live count of incoming clinical referrals requiring doctor action. |
| **Critical Alerts** | `10:384` | `GET /api/v1/notifications?limit=20` | `notifications` (`CRITICAL` / `ALERT` type) | Displays count of urgent triage alerts. |

---

## 3. Live Values Verified via Test Doctor Session (`+16505550003`)

```json
{
  "doctor": {
    "fullName": "Dr. Sarah Jenkins, MD",
    "primarySpecialization": "Cardiology",
    "clinicalPracticeType": "HUMAN_HEALTHCARE",
    "verificationStatus": "VERIFIED"
  },
  "dashboardStats": {
    "todayPatientsCount": 4,
    "reviewReferralsCount": 9,
    "criticalAlertsCount": 0,
    "unreadNotificationsCount": 0
  }
}
```

### Verification Against Empty / Zero States
When an account has zero appointments, referrals, or critical alerts, the dashboard truthfully renders `0` with standard empty state placeholders rather than falling back to fake numbers.
