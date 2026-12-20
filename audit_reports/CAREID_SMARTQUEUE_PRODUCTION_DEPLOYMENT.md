# CareID — SmartQueue Capacity Production Deployment

**Date:** `2026-12-20`  
**VPS:** `161.97.89.183`

## Backups Created
- DB: `/www/wwwroot/careid/backups/careid_prod_pre_capacity_fix_20261220_010410.dump` (`6.0M`)
- Backend: `/www/wwwroot/careid/backups/careid_backend_pre_capacity_fix_20261220_010410.tar.gz` (`2.5M`)
- Doctor Web: `/www/wwwroot/careid/backups/doctor_web_pre_smartqueue_20261220_010437.tar.gz` (`6.9M`, SHA-256 `fa175f2f9f3dcabb4ad799ac5806ff1d467f33e96f60d7ce65bafcc05cb0944b`)

## Post-Reconcile Production DB State
- `9a489d95-04cb-4dbf-9d1d-6929819a52dd` (`2026-12-21`, `10:00–12:00`, `CONSULTATION_WINDOW`):
  - `status`: **`AVAILABLE`** (was `BOOKED`)
  - `max_capacity`: **`10`**
  - `booked_count`: **`1`** (was `0`)
  - `remaining`: **`9`**
- Linked appointment `ad7dd2cd-7e21-43d9-9033-d4cefba031ff`: `status=SCHEDULED`, **`queue_number=1`**, **`current_position=1`** (was `NULL`, `NULL`).

## Health Checks
- `https://careapi.vnvision.in/api/v1/health` → **HTTP `200`** (PM2 `careid-backend` `online`, `unstable restarts: 0`)
- `https://careiddoc.vnvision.in/` → **HTTP `200`** (`assets/index-BN4q9V1L.js`)
- `https://careidadmin.vnvision.in/` → **HTTP `200`** (unchanged)
