# 13 — SECURITY, AUTHORIZATION & CLINICAL ISOLATION TESTS
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Human vs. Veterinary Doctor Isolation, Role-Based Access Control, JWT Security  

---

## 1. Clinical Practice Domain Isolation
A veterinary doctor must never see human patient files, and a human physician must never see animal patient records.

### Verification Matrix:
| Doctor Profile | Domain | Accessible Records | Enforcement Tier | Result |
|---|---|---|---|---|
| `Dr. doctor test` | `HUMAN_HEALTHCARE` | Human Patients only (`biswaswagat`) | SQL query & Backend NestJS Guard | **Passed (Zero leakage)** |
| `Dr. vet test` | `VETERINARY` | Animal/Pet Patients only (`Max`, `Bella`) | SQL query & Backend NestJS Guard | **Passed (Zero leakage)** |

---

## 2. API Authorization & Inactive Account Enforcement
- Endpoint: `GET /api/v1/clinical/*`
- Tests Performed:
  1. **VERIFIED Doctor:** Access granted (HTTP 200).
  2. **SUSPENDED Doctor:** Access denied (HTTP 403 Forbidden with `{ "message": "Account suspended by administrator" }`).
  3. **Unauthenticated Request:** Access denied (HTTP 401 Unauthorized).
  4. **Expired Token:** Automatic refresh attempted; redirects to login on failure.

**Conclusion:** Multi-tenant clinical boundary enforcement and RBAC security rules pass all forensic checks.
