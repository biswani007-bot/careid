# CAREID DOCTOR AUTHENTICATION API CONTRACT MATRIX
**Task ID:** `CAREID-DOCTOR-AUTH-001`
**Document:** `03_AUTH_API_CONTRACT_MATRIX.md`
**Timestamp:** `2026-11-30T06:59:00+05:30`

---

## 1. Authentication Endpoints Specification

### 1. Request OTP Challenge
* **Endpoint:** `POST /api/v1/auth/otp/request`
* **Access:** Public
* **Request Payload:**
  ```json
  {
    "phone": "+16505550003",
    "role": "DOCTOR"
  }
  ```
* **Success Response (HTTP 200):**
  ```json
  {
    "success": true,
    "statusCode": 200,
    "message": "Operation executed successfully",
    "data": {
      "challengeId": "400309f6-3237-4bb6-9a6a-6fda49819990",
      "message": "OTP sent successfully to registered phone number"
    },
    "meta": { "timestamp": "2026-11-30T01:26:51.103Z" }
  }
  ```
* **Failure Responses:**
  * `401 Unauthorized`: Account inactive, suspended, or not found.
  * `403 Forbidden`: Account does not have an active doctor profile (`DOCTOR` role).

---

### 2. Verify OTP Challenge
* **Endpoint:** `POST /api/v1/auth/otp/verify`
* **Access:** Public
* **Request Payload:**
  ```json
  {
    "challengeId": "400309f6-3237-4bb6-9a6a-6fda49819990",
    "otpCode": "123456"
  }
  ```
* **Success Response (HTTP 200):**
  ```json
  {
    "success": true,
    "statusCode": 200,
    "message": "Operation executed successfully",
    "data": {
      "accessToken": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
      "refreshToken": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
      "user": {
        "id": "e4f8d91a-b61e-4509-906b-4f5e7c8b4b1a",
        "phone": "+16505550003",
        "status": "ACTIVE",
        "roles": ["DOCTOR"]
      },
      "doctorProfile": {
        "id": "771bee09-3092-4599-9e76-fc31f97f7d05",
        "fullName": "Dr. Sarah Jenkins, MD",
        "primarySpecialization": "Cardiology",
        "verificationStatus": "VERIFIED",
        "licenseNumber": "LIC-MD-2026-9081"
      }
    }
  }
  ```

---

### 3. Fetch Doctor Profile
* **Endpoint:** `GET /api/v1/doctors/me`
* **Access:** Bearer JWT (`Authorization: Bearer <accessToken>`)
* **Success Response (HTTP 200):**
  ```json
  {
    "success": true,
    "statusCode": 200,
    "data": {
      "id": "771bee09-3092-4599-9e76-fc31f97f7d05",
      "userId": "e4f8d91a-b61e-4509-906b-4f5e7c8b4b1a",
      "fullName": "Dr. Sarah Jenkins, MD",
      "primarySpecialization": "Cardiology",
      "licenseNumber": "LIC-MD-2026-9081",
      "verificationStatus": "VERIFIED",
      "department": "Cardiovascular Sciences",
      "consultationFee": 150.00
    }
  }
  ```
