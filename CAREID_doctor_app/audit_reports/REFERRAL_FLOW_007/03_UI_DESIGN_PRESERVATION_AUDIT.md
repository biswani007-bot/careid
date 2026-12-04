# CAREID-DOCTOR-REFERRAL-FLOW-007: UI Design Preservation and Component Audit

**Task ID:** `CAREID-DOCTOR-REFERRAL-FLOW-007`  
**Execution Timestamp:** 2026-11-30T18:39:00+05:30  
**Strict Requirement:** Zero Design Changes — Exact Figma Node 10:3409 Preservation  

---

## 1. Design System & Figma Compliance

All visual styles, dimensions, colors, and typography from Figma Node `10:3409` were strictly maintained:

### 1.1 Color Tokens & Accents
- **Background Gradient:** `linear-gradient(104.39deg, #FFF7ED 0%, #F5F3FF 50%)`
- **Surface Cards:** `#FFFFFF` with `Border: 1px rgba(203,196,212,0.3)` and `border-radius: 20px`.
- **Primary Purple CTA:** `linear-gradient(#A44CFF, #5B14B8)` with rounded pill shape (`border-radius: 9999px`).
- **Secondary CTA:** `#FFFFFF` with `Border: 2px #CBC4D4` and purple text `#28006D`.
- **Active Teal Dot:** `#006971` with capsule background `#EDEEEF`.
- **Doctor Card Vertical Accent:** Left border `4px solid #006971`.
- **Stethoscope Badge:** Circle `48x48px` background `#76F1FF`, icon color `#006971`.

### 1.2 Urgency Selector Refinement
- **Routine Chip:**
  - Selected BG: `#76F1FF`
  - Selected Border: `#006971`
  - Selected Text/Icon: `#006D76`
  - Icon: `Icons.calendar_today_outlined`
- **Urgent Chip:**
  - Selected BG: `#FFDAD6`
  - Selected Border: `#BA1A1A`
  - Selected Text/Icon: `#BA1A1A`
  - Icon: `Icons.warning_amber_rounded`
- **Removed Element:** Only `Priority` chip removed; Routine and Urgent remain fully functional.

### 1.3 Bottom Navigation Shell
- Replaced custom 80px container with standardized `AppBottomNav(currentIndex: 0)`.
- Eliminates visual safe-area clipping while preserving the elevated center 64px QR scanner button.
- Floating plus button on Referral Hub positioned with clear margin (`bottom: 110, right: 20`).
