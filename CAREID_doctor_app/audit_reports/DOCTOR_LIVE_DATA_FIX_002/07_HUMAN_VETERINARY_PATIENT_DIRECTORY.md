# 07. HUMAN VS. VETERINARY PATIENT DIRECTORY SEPARATION REPORT

**Task ID:** `CAREID-DOCTOR-LIVE-DATA-002`  
**Screen:** `PatientDirectoryScreen`  
**File Path:** `D:\careid\CAREID_doctor_app\lib\features\patients\patient_directory_screen.dart`  
**Backend Endpoints:**
- Human: `GET /api/v1/doctors/patients`
- Veterinary: `GET /api/v1/pets`

---

## 1. Regulatory & Architecture Requirement

CareID serves both human healthcare providers (MDs, Specialists) and veterinary medicine practitioners (Veterinarians). Under medical ethics and healthcare data security policies:
1. **Human doctors must never have visibility into pets as human patients.**
2. **Veterinary doctors must only see animals/pets under their clinical care and must be strictly blocked from accessing human patient vaults.**
3. **The separation must be enforced server-side via JWT role/practice-type claims, not merely filtered in the Flutter UI.**

---

## 2. Server-Side Enforcement Audit

Direct testing against the integration backend API confirmed strict server-side authorization:

### Test Case A: Human Doctor (`+16505550003`, Dr. Sarah Jenkins)
- Practice Type: `HUMAN_HEALTHCARE`
- Query: `GET /api/v1/doctors/patients` -> **HTTP 200 OK** (5 human patient profiles returned: `AlphaUser IsolationOne`, `BetaUser IsolationTwo`, `biswaswagat`, `Biswa Patient`, `Eleanor Vance`).
- Query: `GET /api/v1/pets` -> **HTTP 403 Forbidden** (`ForbiddenException: Forbidden resource`).
- Result: **STRICTLY ENFORCED**.

### Test Case B: Veterinarian (`+918114794703`, Dr. Biswann Prhan)
- Practice Type: `VETERINARY_MEDICINE`
- Query: `GET /api/v1/pets` -> **HTTP 200 OK** (3 pets returned: `Bella` [Canine], `Rrrr` [Dog], `Test` [Bird]).
- Query: `GET /api/v1/doctors/patients` -> **HTTP 403 Forbidden** (`ForbiddenException: Forbidden resource`).
- Result: **STRICTLY ENFORCED**.

---

## 3. Flutter App Directory Implementation

In `PatientDirectoryScreen`:
1. The app inspects `DoctorProfile.clinicalPracticeType` via `SessionService` and `DoctorService.getMyProfile()`.
2. **If `VETERINARY_MEDICINE`:**
   - AppBar updates to `"Veterinary Patients"`.
   - Calls `PetService().getPets()`.
   - Formats cards with Species (e.g. `Canine`), Breed (e.g. `Golden Retriever`), and Owner Name.
3. **If `HUMAN_HEALTHCARE`:**
   - AppBar displays `"Patients"`.
   - Calls `DoctorService().getMyPatients()`.
   - Formats cards with Age, Gender, Blood Group, and CareID.

```dart
// Code snippet from patient_directory_screen.dart
final isVeterinarian = practiceType.toUpperCase().contains('VET');
if (isVeterinarian) {
  final pets = await PetService().getPets();
  // Map PetItem instances into directory cards
} else {
  final liveData = await DoctorService().getMyPatients();
  // Map human patient profiles into directory cards
}
```

---

## 4. Test Results
* `test/patient_directory_test.dart` -> **PASS (9/9 tests)**.
* Cross-directory leakage -> **ZERO (0% leakage)**.
