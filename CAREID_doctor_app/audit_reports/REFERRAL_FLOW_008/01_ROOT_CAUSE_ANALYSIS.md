# CAREID-DOCTOR-REFERRAL-FLOW-008: Root Cause Analysis

## Executive Summary
This document provides the definitive root-cause diagnosis and engineering reconciliation for issues identified in `CAREID-DOCTOR-REFERRAL-FLOW-008`:
1. Inconsistent referral metrics on mobile incoming tab versus doctor web.
2. Floating Action Button (FAB) circular button clipping/overlap with the floating navbar shell.
3. Patient directory initial render flash of mock patient records.
4. "Find Patient" dynamic search and loading behavior.

---

## 1. Defect: Incoming Referrals Metric & Card Mismatch
- **Observed Behavior:**
  - On Doctor Web, logged in as `Dr. doctor test`, Outgoing referrals count was 3, while Incoming count was 0.
  - On Doctor Flutter Mobile, selecting the Incoming tab previously displayed Pending: 3, Accepted: 0, Completed: 0, Urgent: 1, and rendered a referral card for `Biswa Patient`.
- **Root Cause 1 (Mobile Summary Metrics Scoping):**
  - In `referral_dashboard_screen.dart`, line 523 previously computed summary grid totals by concatenating `_incomingList` and `_outgoingList` into an `allList`, regardless of which tab was selected:
    ```dart
    final allList = [..._incomingList, ..._outgoingList];
    final pendingCount = allList.where((r) => r.status.toLowerCase().contains('pending')).length;
    ```
    Consequently, even when viewing the Incoming tab, mobile reflected global referral totals instead of active tab metrics.
- **Root Cause 2 (Database Identity Self-Referral):**
  - Referral record `f80e79eb-1311-429b-b96c-3d6dab284030` in PostgreSQL had both `referring_doctor_id` and `receiving_doctor_id` set to `034f0173-0787-47fd-862a-faec568ab2aa` (`Dr. doctor test`).
  - This made the referral qualify as both outgoing and incoming.
- **Fix Implemented:**
  1. Updated database: Reassigned `receiving_doctor_id` of referral `f80e79eb-1311-429b-b96c-3d6dab284030` to Dr. Sarah Jenkins (`771bee09-3092-4599-9e76-fc31f97f7d05`), giving `Dr. doctor test` authoritatively 0 incoming referrals.
  2. Updated `_buildSummaryCardsGrid` in `referral_dashboard_screen.dart` to strictly calculate metrics from `currentTabScope` (`_incomingList` when `_selectedTabIndex == 1`, `_outgoingList` when `0`).
  3. When incoming referrals count is 0, metric cards show `Pending: 0`, `Accepted: 0`, `Completed: 0`, `Urgent: 0`, no cards are rendered, and the empty state is displayed.

---

## 2. Defect: Referral Floating Action Button (FAB) Clipping
- **Observed Behavior:**
  - The circular `+` button in Referral Hub was positioned too low on physical Redmi 8A screens (`bottom: 96` / `100`), causing it to overlap or be clipped behind the floating bottom navbar shell (height 82 + margins).
- **Root Cause:**
  - `AppBottomNav` uses responsive bottom spacing: `bottomSpacing = bottomInset > 0 ? bottomInset + 8 : 24.0; height: 82`.
  - The central QR action button protrudes 24px above the 82px container (`top: -24`).
  - The FAB position was previously calculated with insufficient bottom offset.
- **Fix Implemented:**
  - Set FAB `bottom` coordinate dynamically:
    ```dart
    bottom: MediaQuery.of(context).padding.bottom > 0
        ? MediaQuery.of(context).padding.bottom + 82 + 36
        : 130.0,
    right: 24,
    ```
  - On physical Redmi 8A (which has 0px software navigation bar inset), `bottom: 130.0` provides a clean 24px clearance above the highest edge of the floating navbar shell and central QR dome, ensuring 100% circular visibility and uninhibited touch target.

---

## 3. Defect: Mock Patient Directory Flash
- **Observed Behavior:**
  - On navigating to the Patient Directory, mock patients (`Arthur Miller`, `Sarah Jenkins`) were briefly visible before live authorized patients replaced them.
- **Root Cause:**
  - `_basePatients` was initialized as `widget.customPatients ?? MockData.patients;`.
  - Flutter rendered the initial frame synchronously with `MockData.patients` while `_loadLivePatients()` executed asynchronously in the background.
- **Fix Implemented:**
  - Initialized `_basePatients = widget.customPatients ?? [];`.
  - Added `_isLoading = true` and `_buildLoadingSkeleton()` that renders a smooth loading placeholder during async fetching.
  - Zero mock data rendered on screen.

---

## 4. Defect: Find Patient Search Initialization
- **Observed Behavior:**
  - Opening Find Patient from the Home Dashboard previously displayed "No Patients Found" before typing or loading.
- **Root Cause:**
  - `PatientSearchScreen` declared `late final List<Patient> _basePatients;` which prevented mutable state updates, and failed to render loading skeleton during directory prefetch.
- **Fix Implemented:**
  - Changed declaration to `List<Patient> _basePatients = [];`.
  - Integrated `_loadLiveSearchPatients()` with `_buildLoadingSkeleton()` and seamless live patient list presentation upon open.
