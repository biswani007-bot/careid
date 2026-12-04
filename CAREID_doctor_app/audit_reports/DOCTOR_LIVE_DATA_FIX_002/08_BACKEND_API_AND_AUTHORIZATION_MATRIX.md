# 08. BACKEND API INTEGRATION & AUTHORIZATION MATRIX

**Task ID:** `CAREID-DOCTOR-LIVE-DATA-002`  
**API Base URL:** `http://localhost:3001/api/v1`  
**Database:** PostgreSQL `careid_integration_db` (Port 5433)

---

## 1. Complete Doctor API Verification Matrix

| Endpoint | HTTP Method | Expected Role | Dr. Sarah Jenkins (Human) | Dr. Biswann Prhan (Vet) | Dr. Synthetic 2254 (Suspended) | Unauthenticated |
|---|---|---|---|---|---|---|
| `/auth/otp/request` | `POST` | Public | HTTP 201 | HTTP 201 | HTTP 403 (Suspended) | HTTP 201 |
| `/auth/otp/verify` | `POST` | Public | HTTP 200 (JWT Issued) | HTTP 200 (JWT Issued) | HTTP 403 (Account Blocked) | HTTP 400 (Bad OTP) |
| `/doctors/me` | `GET` | `DOCTOR`, `VETERINARIAN` | HTTP 200 (`HUMAN_HEALTHCARE`) | HTTP 200 (`VETERINARY_MEDICINE`) | HTTP 401 / 403 | HTTP 401 Unauthorized |
| `/appointments/doctor/my-appointments` | `GET` | `DOCTOR`, `VETERINARIAN` | HTTP 200 (4 appts) | HTTP 200 (2 pet appts) | HTTP 403 | HTTP 401 Unauthorized |
| `/doctors/patients` | `GET` | `DOCTOR` (`HUMAN_HEALTHCARE`) | HTTP 200 (5 patients) | **HTTP 403 Forbidden** | HTTP 403 | HTTP 401 Unauthorized |
| `/pets` | `GET` | `VETERINARIAN`, `ADMIN` | **HTTP 403 Forbidden** | HTTP 200 (3 pets) | HTTP 403 | HTTP 401 Unauthorized |
| `/referrals/dashboard/stats` | `GET` | `DOCTOR`, `VETERINARIAN` | HTTP 200 (9 referrals) | HTTP 200 | HTTP 403 | HTTP 401 Unauthorized |
| `/notifications` | `GET` | Authenticated | HTTP 200 (0 unread) | HTTP 200 | HTTP 403 | HTTP 401 Unauthorized |
| `/ocr/dashboard` | `GET` | `DOCTOR`, `ADMIN` | HTTP 200 (20 pending review) | HTTP 200 | HTTP 403 | HTTP 401 Unauthorized |
| `/prescriptions` | `GET` | `DOCTOR`, `VETERINARIAN` | HTTP 200 (50 records) | HTTP 200 | HTTP 403 | HTTP 401 Unauthorized |

---

## 2. Authorization Security Notes

1. **Role Scope Guards:** NestJS `RolesGuard` strictly inspects `req.user.roles`. Doctors attempting to access admin-only or cross-practice endpoints are rejected with standard HTTP 403 Forbidden payloads.
2. **Account Status Verification:** Suspended doctors (`DoctorVerificationStatus.SUSPENDED`) cannot authenticate, cannot obtain refreshed tokens, and existing sessions are immediately revoked upon status check.
3. **No Authentication Bypass:** Production build settings strictly enforce valid JWT authorization on all `/api/v1/doctors/*` endpoints.
