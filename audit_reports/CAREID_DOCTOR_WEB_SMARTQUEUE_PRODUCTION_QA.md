# CareID — Doctor Web SmartQueue Production QA Report

**Date:** `2026-12-20`  
**Deployment Timestamp:** `2026-12-20T00:32+05:30`  
**Production URL:** `https://careiddoc.vnvision.in` (`/live-queue`)  
**Production Root:** `/www/wwwroot/careiddoc.vnvision.in`  
**Bundle Identifier:** `assets/index-BjauzQlp.js` (`2,096.90 kB`), `assets/index-BPU7Htv9.css` (`133.69 kB`)  
**Backup Location:** `/www/wwwroot/careid/backups/doctor_web_pre_smartqueue_20261220_003158.tar.gz` (`6.9M`, SHA-256 `02e1f64f6870f7c478e1d639eb9fa11926581d9ffbac47e7846dc04cffd6e254`)

| Check | Status | Evidence |
|---|---|---|
| Local `tsc -b && vite build` | **PASS** | `10.10s`, 0 errors (`VITE_API_BASE_URL=https://careapi.vnvision.in`) |
| Production backup & SHA-256 | **PASS** | `6.9M` tarball saved cleanly |
| Deploy (`.htaccess`/`.user.ini` preserved) | **PASS** | `assets/` & `index.html` updated cleanly |
| `https://careiddoc.vnvision.in/` | **PASS** | `HTTP 200`, `index-BjauzQlp.js` confirmed |
| `https://careiddoc.vnvision.in/live-queue` | **PASS** | `HTTP 200` (SPA route served cleanly; redirects unauthenticated users to login) |
| Authenticated Live Queue workflow (real doctor OTP login) | **NOT_TESTED** | No credentials submitted during live smoke check; no real patient appointments mutated |
