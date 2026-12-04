# CAREID-DOCTOR-REFERRAL-CONSISTENCY-006: Redmi 8A Screenshots Evidence

**Target File:** `D:\careid\CAREID_doctor_app\audit_reports\REFERRAL_CONSISTENCY_006\11_REDMI_8A_SCREENSHOTS_EVIDENCE.md`  
**Execution Timestamp:** 2026-11-30T17:19:30+05:30  
**Device:** Xiaomi Redmi 8A (`efe59a450606`) running Android 10  
**Installed Application:** `com.careid.doctor` (v1.0.0+1)  

---

## 1. Evidence Artifact Index

All screenshots were captured live via `adb -s efe59a450606 exec-out screencap -p` from the running application on the physical handset:

| Artifact Name | Local File Path | Screen / Verification Subject |
|---|---|---|
| **`redmi_dash_dedup_live.png`** | `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\redmi_dash_dedup_live.png` | Home Dashboard — `REVIEW REFERRALS` Card displaying **3** |
| **`redmi_screen_006_referrals.png`** | `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\redmi_screen_006_referrals.png` | Referral Hub — Patient name **Biswa Patient**, ID **PT-CAREID-2026-0004**, Counts **3**, **0**, **0**, **1** |
| **`redmi_screen_referrals_live2.png`** | `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\redmi_screen_referrals_live2.png` | Referral Card Scrolled View |
| **`redmi_dash_dedup.png`** | `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\redmi_dash_dedup.png` | Pre-verification transition check on Home Screen |

---

## 2. Forensic Screenshot Analysis

### 2.1 Artifact: `redmi_dash_dedup_live.png`
- **Location:** Home Dashboard Quick Actions.
- **Visual Evidence:**
  - Card Title: `REVIEW REFERRALS`
  - Displayed Metric: **`3`**
  - Verification: Previous runs displayed `9` (facility total) or `4` (un-deduplicated sum). The live screen demonstrates the deduplicated count of 3 active referrals belonging to `Dr. doctor test`.

### 2.2 Artifact: `redmi_screen_006_referrals.png`
- **Location:** Referral Hub Screen.
- **Visual Evidence:**
  - Metric Card 1: `OUTGOING PENDING` = **`3`**
  - Metric Card 2: `OUTGOING ACCEPTED` = **`0`**
  - Metric Card 3: `OUTGOING COMPLETED` = **`0`**
  - Metric Card 4: `URGENT ATTENTION` = **`1`**
  - Referral Card Patient Name: **`Biswa Patient`** (Replaced placeholder `Patient #3896bc97`)
  - Referral Card Patient ID: **`ID: PT-CAREID-2026-0004`** (Replaced truncated UUID)
  - Urgency Badge: Red badge labeled **`Urgent`**
  - Date Stamp: Formatted timestamp matching PostgreSQL submission time.

---

## 3. Hardware Environmental Integrity

- **ADB Reverse Socket:** `tcp:3001` -> `tcp:3001` active and responsive.
- **Backend Communication:** Verified live round-trip HTTP requests to NestJS server via logcat.
- **FPS / Rendering:** Smooth scroll performance, no dropped frames, no layout overflow warnings reported in Flutter runtime logs.
