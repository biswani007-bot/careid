# 11 — INSURANCE CARD & ATTACHMENT PREVIEW VERIFICATION
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Insurance Card Preview, Policy Attribution, and Modal Zoom Interaction  

---

## 1. Database Insurance Record
```sql
SELECT id, provider_name, policy_number, status, card_front_url 
FROM patient_insurance 
WHERE patient_profile_id = 'fe398232-7c19-49af-adc0-ec26d71d8aec';
```
**Record Details:**
- `provider_name`: `MEDICARE`
- `policy_number`: `123-45-6789-A`
- `status`: `ACTIVE`
- `card_front_url`: `uploads/insurance/att-fe398232-7c19-49af-adc0-ec26d71d8aec-1795962454214-scaled_image_picker1156555191838634123.jpg`

---

## 2. Flutter UI Integration & Physical Device Verification
- In `patient_profile_screen.dart` (`redmi_screen_user_7.png`):
  - Heading: `Insurance`
  - Top Action: `[Eye Icon] View Card`
  - Provider: `MEDICARE`
  - Policy: `Policy: #123-45-6789-A`
  - Badge: `[Checkmark Icon] ACTIVE`
- Tap Interaction:
  - Tapping the Insurance Card triggers `_showInsuranceCardModal(context, cardFrontUrl)`:
    - Launches a full-screen or dialog zoomable view using `InteractiveViewer`.
    - Handles loading progress indicators and error fallbacks.

**Conclusion:** Insurance policy metadata and physical card image previews are integrated with verified live records.
