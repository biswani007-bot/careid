# 10 — BACKEND API INTEGRATION & VERIFICATION MATRIX

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**BASE URL:** `http://localhost:3001/api/v1`

---

## 1. Verified Endpoints & HTTP Response Codes

| Method | Endpoint | Tested Parameters | Status | Verified Payload Elements |
|---|---|---|---|---|
| `GET` | `/doctors/patients` | `limit=50` | `200 OK` | 9 accessible human patient records |
| `GET` | `/doctors/patients/:id` | `id=3896bc97...` | `200 OK` | Name, allergies, chronic conditions, emergency contact |
| `GET` | `/doctors/patients/:id/vitals` | `id=3896bc97...` | `200 OK` | BP `122/78 mmHg`, pulse `68 bpm`, SpO2 `98%`, temp `36.6°C` |
| `GET` | `/doctors/patients/:id/prescriptions` | `id=3896bc97...` | `200 OK` | 47 active and past prescriptions with items |
| `GET` | `/patients/:id/insurance-cards` | `patientId=3896bc97...` | `200 OK` | 8 insurance policies (Aetna Health, BlueCross, etc.) |
| `GET` | `/doctors/patients/:id/medical-records`| `id=3896bc97...` | `200 OK` | 20 clinical notes, dental X-rays, tissue biopsies |
| `GET` | `/doctors/patients/:id/medical-records/timeline` | `id=3896bc97...` | `200 OK` | Longitudinal event feed sorted chronologically |
| `GET` | `/appointments` | authenticated | `200 OK` | 5 appointments scheduled for today |
