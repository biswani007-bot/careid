# CAREID-DOCTOR-REFERRAL-CONSISTENCY-006: Mobile Referral Count Results

**Target File:** `D:\careid\CAREID_doctor_app\audit_reports\REFERRAL_CONSISTENCY_006\07_MOBILE_REFERRAL_COUNT_RESULTS.md`  
**Execution Timestamp:** 2026-11-30T17:17:30+05:30  
**Application:** Doctor Flutter App (`com.careid.doctor` on Xiaomi Redmi 8A `efe59a450606`)  

---

## 1. Context and Problem Statement

On the Doctor Mobile App:
1. **Home Dashboard Screen:** The `REVIEW REFERRALS` quick action card displayed **`9`** (the facility-wide total in the database) or stale mock data.
2. **Referral Hub Screen:** The KPI summary cards displayed:
   - Outgoing Pending: **`4`** (due to double-counting self-referral `REF-00007`)
   - Outgoing Accepted: **`0`**
   - Outgoing Completed: **`0`**
   - Urgent Attention: **`2`** (due to double-counting self-referral `REF-00007`)

---

## 2. Root Cause in Flutter Mobile

### 2.1 Home Dashboard `REVIEW REFERRALS`
In `CAREID_doctor_app/lib/features/dashboard/doctor_dashboard_screen.dart`:
`_referralsCount` was retrieved by calling `_apiServices.getReferrals()`, which fetched `/referrals/dashboard/stats`, returning `totalReferrals: 9`.
Furthermore, even when attempting local summation, combining `outgoing.length` (3) and `incoming.length` (1) without ID deduplication produced `4` instead of `3`.

### 2.2 Referral Hub Summary Cards
In `CAREID_doctor_app/lib/features/referrals/referral_dashboard_screen.dart`:
The stats computation aggregated incoming and outgoing lists into a single flat array without deduplicating by ID:
```dart
// BEFORE:
final allItems = [..._outgoingReferrals, ..._incomingReferrals];
// REF-00007 existed in BOTH lists, so allItems contained 4 items!
```

---

## 3. Targeted Remediation

### 3.1 Home Dashboard Deduplication
In `CAREID_doctor_app/lib/features/dashboard/doctor_dashboard_screen.dart`:
```dart
final outgoing = await _apiServices.getOutgoingReferrals();
final incoming = await _apiServices.getIncomingReferrals();
final Map<String, dynamic> uniqueMap = {};
for (final r in outgoing) {
  uniqueMap[r.id] = r;
}
for (final r in incoming) {
  uniqueMap[r.id] = r;
}
setState(() {
  _referralsCount = uniqueMap.length; // Exactly 3!
});
```

### 3.2 Referral Hub Deduplication
In `CAREID_doctor_app/lib/features/referrals/referral_dashboard_screen.dart`:
```dart
final Map<String, ReferralModel> uniqueMap = {};
for (final r in _outgoingReferrals) {
  uniqueMap[r.id] = r;
}
for (final r in _incomingReferrals) {
  uniqueMap[r.id] = r;
}
final allItems = uniqueMap.values.toList();

final pendingCount = allItems.where((r) => r.status.toUpperCase() == 'SUBMITTED' || r.status.toUpperCase() == 'PENDING').length;
final acceptedCount = allItems.where((r) => r.status.toUpperCase() == 'ACCEPTED' || r.status.toUpperCase() == 'IN_REVIEW').length;
final completedCount = allItems.where((r) => r.status.toUpperCase() == 'COMPLETED').length;
final urgentCount = allItems.where((r) => r.urgency.toUpperCase() == 'URGENT').length;
```

---

## 4. Physical Android Device Evidence (Redmi 8A)

1. **Home Dashboard Screen:**
   - Captured screenshot: `redmi_dash_dedup_live.png`
   - Verified metric on `REVIEW REFERRALS` card: **`3`**
2. **Referral Hub Screen:**
   - Captured screenshot: `redmi_screen_006_referrals.png`
   - Verified summary card metrics:
     - Outgoing Pending: **`3`**
     - Outgoing Accepted: **`0`**
     - Outgoing Completed: **`0`**
     - Urgent Attention: **`1`**

Both screens on physical hardware now strictly reflect authentic database values.
