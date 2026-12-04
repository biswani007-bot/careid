# CAREID-DOCTOR-REFERRAL-FLOW-008: Incoming Referrals Data Isolation & Web-Mobile Parity

## 1. Context & Clinical Requirement
- **Actor:** `Dr. doctor test` (`034f0173-0787-47fd-862a-faec568ab2aa`, Phone: `+918114552288`)
- **Web State:** `http://localhost:5173/referrals`
  - Outgoing: 3
  - Incoming: 0
  - Completed: 0
- **Requirement:**
  - Mobile Doctor App (`CAREID_doctor_app`) must match Web with 100% data fidelity.
  - When the logged-in doctor has 0 incoming referrals, Mobile must show:
    - Pending: 0
    - Accepted: 0
    - Completed: 0
    - Urgent: 0
    - Zero referral cards
    - Figma-standard empty state view

---

## 2. Backend Verification
- **Endpoint:** `GET /api/v1/referrals/my-incoming`
  - Response:
    ```json
    {
      "success": true,
      "data": [],
      "total": 0,
      "page": 1,
      "limit": 20
    }
    ```
- **Endpoint:** `GET /api/v1/referrals/my-outgoing`
  - Response:
    ```json
    {
      "success": true,
      "data": [
        {
          "id": "f80e79eb-1311-429b-b96c-3d6dab284030",
          "patientId": "060a4f5b-b956-4b8c-859a-1150c95022e0",
          "referringDoctorId": "034f0173-0787-47fd-862a-faec568ab2aa",
          "receivingDoctorId": "771bee09-3092-4599-9e76-fc31f97f7d05",
          "status": "SUBMITTED",
          "priority": "ROUTINE"
        },
        {
          "id": "e2ba34dc-7a2e-405e-85bb-41a4a4b94689",
          "status": "SUBMITTED",
          "priority": "URGENT"
        },
        {
          "id": "84725916-2fe2-4cb6-ba5e-2b1029194247",
          "status": "SUBMITTED",
          "priority": "ROUTINE"
        }
      ],
      "total": 3
    }
    ```

---

## 3. Mobile UI Verification on Redmi 8A
- **Outgoing Tab:**
  - PENDING: 3
  - ACCEPTED: 0
  - COMPLETED: 0
  - URGENT: 1
  - Displays Outgoing Referral Cards (`Biswa Patient`, etc.)
- **Incoming Tab:**
  - PENDING: 0
  - ACCEPTED: 0
  - COMPLETED: 0
  - URGENT: 0
  - Displays zero referral cards and the standard empty state.
  - Zero cross-tab contamination.
