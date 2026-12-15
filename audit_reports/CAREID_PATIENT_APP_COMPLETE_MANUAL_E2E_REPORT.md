# CareID Patient App — Complete Manual Testing Report

**Date:** 2026-12-15  
**Device:** Physical Android `0025565BN000479` (`A001T`, `1080x2392`, density 420 / override 375)  
**Package:** `com.example.care_id_doctor_app` (`versionName=1.0.0`, `versionCode=1`)  
**Backend:** Local Docker integration API (`http://127.0.0.1:3001/api/v1` via `adb reverse tcp:3001 tcp:3001`, status `200 OK`)  
**Test Account:** Existing logged-in synthetic patient `testing` (`PT-1797256129611`, `+919876543210`)  
**Mode:** TESTING-ONLY (koi source code edit, DB reset, ya production change nahi kiya gaya; koi real emergency call nahi ki gayi)

---

## 1. Overall Result

CareID Patient App ka core navigation, live backend connection, Home dashboard, Personal Details, Doctors discovery/filtering, Family dashboard, Pet Records, Insurance empty state, Notifications, aur QR Sharing **theek se chal rahe hain** aur koi app crash nahi mila.

Lekin **kuch important real bugs mile hain** — sabse bade issues **fake/hardcoded clinical data** aur **wrong stock photo** se jude hain (jaise `Medical Information` screen par fake doctor `Dr. Julian Vance`, fake `Vaccination Status: Up-to-date`, aur `Record Details` ke top-right avatar par patient ki photo ke bajay usi doctor ki photo dikhna). Inhe fix kiye bina app production ke liye ready nahi hai.

---

## 2. Testing Summary

- **Total screen/page files discovered in code (`lib/`):** 96
- **Total screens manually visited on physical Android:** 14 (`Personal Details`, `Profile Settings Hub` top & bottom, `Medical Information`, `Home Dashboard` top & bottom, `Emergency Center` top & bottom, `Add Emergency Contact` modal, `Records Tab / Record Details`, `My Health Records`, `Medical Records`, `Find Doctors` all & Medical filter, `Notifications`, `Family Management`, `Pet Records`, `Insurance Dashboard`, `QR Sharing`)
- **Total evaluated checks:** 32
  - **Passed:** 17
  - **Failed (confirmed bugs):** 10
  - **Blocked:** 1 (Closest Facility live Google Maps — API keys missing)
  - **Not tested:** 4 (Fresh Signup/Logout/OTP re-login UI, full Health Onboarding edit/save roundtrip, real Appointment booking/reschedule/cancel, Camera/Gallery document upload & SOS countdown live run)

---

## 3. What Is Working Properly

1. **App Launch & Backend Connectivity:** App bina crash ke open hui aur saare 5 Docker containers (`backend`, `postgres`, `admin-web`, `doctor-web`, `clamav`) healthy hain. `logcat` mein koi Flutter crash/FATAL error nahi mila.
2. **Home Dashboard:** Patient ka real naam (`testing`), DOB (`14/12/2001`), Blood Group (`AB+`), Member Since (`Dec 2026`), aur top-right real profile photo sahi se dikh rahe hain. Saare Health Records aur Quick Actions cards accessible hain.
3. **Personal Details:** Real data (`testing`, `14/12/2001`, `Male`, `AB+`, `🇮🇳 +91 9876543210`, `test@gmail.com`, `testing, test, test`) aur country code helper text sahi load hua.
4. **PostgreSQL Data Persistence:** Database mein patient ka data (`AB_POSITIVE`, `MALE`, `2001-12-14`, `height_cm=167.6`, `weight_kg=75`, `has_photo=true`, `account_verification_status=VERIFIED`) sahi saved hai.
5. **Find Doctors & Medical Filter:** Live backend se `All Providers (10)` aur `Medical (5)` filter bilkul sahi kaam kar raha hai. Human doctors aur veterinary specialists (`Book Pet Appointment`) clearly alag hain. Fake ratings nahi hain (`Unrated | Rate in profile`).
6. **Emergency Center Empty State & Add Contact Form:** Hardcoded `Allergies / Organ Donor / Condition` aur `Share Emergency QR` hat chuke hain. `+ Add Emergency Contact` modal mein country code selector (`🇮🇳 +91`), relationship dropdown (`Spouse`), primary toggle, Cancel, aur Save buttons cleanly render ho rahe hain.
7. **Notifications, Family Management, Pet Records, Insurance, QR Sharing:** Sabhi screens clean empty states ya live data (`PT-1797256129611`, `Active & Encrypted`, `Expires: 15 Dec 2026`) ke saath bina error open hui.

---

## 4. Bugs Found

### Bug #1 — Medical Information par fake hardcoded doctor (`Dr. Julian Vance`) dikh raha hai
- **Screen:** Profile → Health Profiles (`Medical Information`)
- **Problem:** Is brand-new test patient ka koi physician assign nahi hai, phir bhi `PRIMARY PHYSICIAN: Dr. Julian Vance | Endocrinology Specialist` dikh raha hai.
- **How to reproduce:** Profile tab → `Health Profiles` tap karo → neeche scroll karo.
- **Expected:** Empty state (`No primary physician assigned`) ya backend se actual linked doctor.
- **Actual:** Hardcoded `Dr. Julian Vance` stock photo aur call/chat icons ke saath.
- **Priority:** **P1 — High**
- **Evidence:** `07b_health_profiles.png`
- **Reproducibility:** 100%

### Bug #2 — Medical Information par fake `VACCINATION STATUS: Up-to-date | Verified Digital Record`
- **Screen:** Profile → Health Profiles (`Medical Information`)
- **Problem:** Patient ke 0 records aur 0 vaccinations hain, phir bhi app `Up-to-date` aur `Verified Digital Record` badge dikha rahi hai.
- **How to reproduce:** Profile tab → `Health Profiles`.
- **Expected:** `No vaccination records yet` ya empty state.
- **Actual:** Hardcoded `Up-to-date` + `Verified Digital Record`.
- **Priority:** **P1 — High** (Clinical misinformation)
- **Evidence:** `07b_health_profiles.png`
- **Reproducibility:** 100%

### Bug #3 — Records screen par patient ki photo ki jagah doctor ki stock photo dikh rahi hai
- **Screen:** Records tab (`Record Details`)
- **Problem:** Top-right profile avatar mein patient ki real photo ke bajay `Dr. Julian Vance` ki white-coat stock photo aa rahi hai.
- **How to reproduce:** Bottom bar → `Records` tap karo → top-right avatar dekho.
- **Expected:** Logged-in patient ki actual profile photo (jaise Home aur Emergency Center par).
- **Actual:** Stock doctor photo.
- **Priority:** **P1 — High** (Wrong identity photo)
- **Evidence:** `05_records_tab.png`
- **Reproducibility:** 100%

### Bug #4 — Saved onboarding health fields (`Height`, `Weight`, etc.) Medical Information par nahi dikh rahe
- **Screen:** Profile → Health Profiles (`Medical Information`)
- **Problem:** DB mein `height_cm = 167.6` aur `weight_kg = 75` saved hain, par `Medical Information` screen par Height, Weight, Current Medications, Previous Surgeries, Family Health History nahi dikh rahe.
- **Expected:** DB mein saved saare onboarding health fields dynamic display hone chahiye.
- **Actual:** Sirf Known Allergies, fake Vaccination Status, Medical Conditions, fake Physician, aur Insurance Summary.
- **Priority:** **P2 — Medium**
- **Evidence:** `07b_health_profiles.png` + PostgreSQL query
- **Reproducibility:** 100%

### Bug #5 — Hardcoded fake timestamp `Last updated: Today, 10:45 AM`
- **Screen:** Profile → Health Profiles (`Medical Information`)
- **Problem:** Phone par time 2:39 AM tha, phir bhi `Today, 10:45 AM` dikh raha tha.
- **Priority:** **P2 — Medium**
- **Evidence:** `07b_health_profiles.png`
- **Reproducibility:** 100%

### Bug #6 — Hardcoded `Last Sync: 12m ago` Records screens par
- **Screen:** `My Health Records` & `Medical Records`
- **Problem:** Dono screens par `0 Total Records` hone ke bawajood `Last Sync: 12m ago` hardcoded lag raha hai.
- **Priority:** **P2 — Medium**
- **Evidence:** `05b_my_health_records.png`, `05c_medical_records.png`
- **Reproducibility:** 100%

### Bug #7 — Wrong app version & environment `v3.4.2 (Production)`
- **Screen:** Profile Settings Hub (bottom)
- **Problem:** Installed APK `1.0.0` hai aur local integration backend par chal raha hai, par UI par `Version: v3.4.2 (Production)` likha hai.
- **Priority:** **P2 — Medium**
- **Evidence:** `02b_profile_hub_bottom.png` + `dumpsys package`
- **Reproducibility:** 100%

### Bug #8 — Misleading badges (`Family Vault Active` & `HIPAA Compliant`) on My & Pet Records
- **Screen:** Records tab (`Record Details`)
- **Problem:** Teeno cards (`My Health Records`, `Family Health Records`, `Pet Records`) par `Family Vault Active` aur `HIPAA Compliant` badge laga hai — Pet Records par bhi!
- **Priority:** **P2 — Medium**
- **Evidence:** `05_records_tab.png`
- **Reproducibility:** 100%

### Bug #9 — Emergency Center: rotated & oversized profile photo + duplicate `+ +` button text + repeated technical API-key error
- **Screen:** Emergency Center
- **Problem:**
  1. Patient ki photo 90° ghoomi hui aur bahut badi dikh rahi hai (~half screen).
  2. Purple button par `+ + Add Emergency Contact` (icon + text dono mein `+`) aa raha hai.
  3. Closest Facility card mein raw technical message (`GOOGLE_PLACES_API_KEY`) do baar repeat ho raha hai.
- **Priority:** **P3 — Low**
- **Evidence:** `04_emergency_top.png`, `04b_emergency_mid.png`
- **Reproducibility:** 100%

### Bug #10 — Technical text `Stored in PostgreSQL DB` & 3 duplicate Add Pet buttons
- **Screen:** Pet Records
- **Problem:** Regular patient ko internal database ka naam (`Stored in PostgreSQL DB`) dikhaya ja raha hai, aur ek hi screen par `Add Pet`, `Register Companion Animal`, `Register Pet` teen buttons ek saath hain.
- **Priority:** **P3 — Low**
- **Evidence:** `10_pet_records.png`
- **Reproducibility:** 100%

---

## 5. Features That Could Not Be Tested

1. **Closest Facility live Google Maps (`BLOCKED`):** Google Maps Android SDK key aur backend `GOOGLE_PLACES_API_KEY` local environment mein configured nahi hain.
2. **Fresh Signup / Logout / OTP Re-login UI (`NOT TESTED`):** Existing logged-in session ko preserve karne ke liye is session mein app log out nahi ki gayi. (Note: Backend OTP auto-verification API live verify ho chuki hai.)
3. **Full Health Onboarding edit/save roundtrip (`NOT TESTED`):** Existing test patient data ko bina badle sirf DB read verification ki gayi.
4. **Live Appointment Booking / Reschedule / Cancel & Camera/Gallery Document Upload (`NOT TESTED`):** Time aur non-destructive safety limits ke kaaran in interactive write flows ko run nahi kiya gaya.
5. **SOS 3-second Countdown & Dialer Handoff (`NOT TESTED`):** No real emergency calls rule ke kaaran live dialer trigger nahi kiya gaya; Add Emergency Contact modal UI verify hua.

---

## 6. UI/UX Problems

- **Floating Scan QR button overlap:** Profile Settings Hub ko scroll karte waqt center purple QR button `Use FaceID or Fingerprint` text ke upar aata hai (`02_profile_hub.png`).
- **Records summary card right edge clipping:** Profile Hub par `Records | 0` card right margin se halka crop dikh raha hai (`02_profile_hub.png`, `07_profile_hub_top.png`).
- **Emergency Center Medical ID layout:** Patient ki photo bahut badi hone se `testing / DOB / Blood Group` scroll ke neeche chala jaata hai.
- **Profile Hub photo rotation:** Uploaded photo EXIF orientation ke bina 90° ghoomi hui hai (`07_profile_hub_top.png`).
- **Bottom bar active tab:** Emergency Center kholne par bhi `Home` tab highlighted rehta hai.

---

## 7. Backend and Data Problems

- Backend health, auth/DB consistency, Doctor listing (`All Providers: 10`, `Medical: 5`), QR token status, aur `PT-1797256129611` profile data bilkul sahi sync ho rahe hain.
- Problem backend mein kam aur **frontend hardcoded placeholder values** mein zyada hai (`Dr. Julian Vance`, `Up-to-date`, `Today, 10:45 AM`, `12m ago`, `v3.4.2 (Production)`).

---

## 8. Top 10 Bugs to Fix First

1. **Bug #2 (P1):** `Medical Information` se fake `VACCINATION STATUS: Up-to-date | Verified Digital Record` hatao.
2. **Bug #1 (P1):** `Medical Information` se fake `Dr. Julian Vance` hatao.
3. **Bug #3 (P1):** `Record Details` ke top-right avatar ko patient ki actual photo (`CareIDAvatarImage`) se connect karo.
4. **Bug #4 (P2):** `Medical Information` par DB se saved `Height`, `Weight`, `Medications`, `Surgeries`, `Family History` dikhao.
5. **Bug #5 (P2):** Fake `Today, 10:45 AM` timestamp ko real `updatedAt` se replace karo.
6. **Bug #6 (P2):** Fake `Last Sync: 12m ago` ko real sync time se replace karo.
7. **Bug #7 (P2):** Hardcoded `v3.4.2 (Production)` ko actual package version + environment se dikhao.
8. **Bug #8 (P2):** `My Health Records` aur `Pet Records` se galat `Family Vault Active` / `HIPAA Compliant` badges hatao.
9. **Bug #9 (P3):** Emergency Center photo height/rotation, `+ +` button text, aur duplicate `GOOGLE_PLACES_API_KEY` error message fix karo.
10. **Bug #10 (P3):** Pet Records se `Stored in PostgreSQL DB` hatao aur duplicate Add Pet buttons clean karo.

---

## 9. Final Verdict

- **Is signup working?** `NOT TESTED` (UI logout nahi kiya; backend OTP auto-verify API `PASS` thi).
- **Is login working?** `PASS` (existing session active & live API calls `200 OK`).
- **Is onboarding working?** Partial — DB persistence confirmed (`height_cm`, `weight_kg`, `blood_group`, `has_photo`), full UI roundtrip `NOT TESTED`.
- **Is patient data saving correctly?** `PASS` (PostgreSQL aur Personal Details/Home match karte hain).
- **Is the profile working?** Partial (`Personal Details` PASS; `Profile Hub` version wrong; `Medical Information` par fake data).
- **Are medical records working?** Partial (screens & empty states open cleanly; top-right avatar wrong + hardcoded `Last Sync` + wrong badges).
- **Is the Emergency Center working?** Partial (dynamic ID + clean Add Contact modal PASS; photo rotation/`+ +`/error text P3 bugs; Maps `BLOCKED` pending API keys).
- **Are all accessible screens functional?** 14 core screens visited; 82 remaining/nested screens (booking wizard, OCR upload, family forms, financing) not manually visited in this pass.
- **Is the app ready for further testing?** **Haan** — core flow stable hai aur crash nahi ho raha.
- **Is it ready for production?** **Nahi** — P1 fake clinical data (`Dr. Julian Vance`, fake `Vaccination Up-to-date`), wrong avatar, aur remaining untested write flows ke kaaran abhi production-ready nahi hai.
