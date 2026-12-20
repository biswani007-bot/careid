# CareID — Doctor Web Production QA

**Date:** `2026-12-20`  
**Production URL:** `https://careiddoc.vnvision.in/` (routes to `/auth/login`)  
**Deployment Root:** `/www/wwwroot/careiddoc.vnvision.in`  
**API Configuration:** `VITE_API_BASE_URL=https://careapi.vnvision.in`  
**Bundle:** `assets/index-MpVbMgS7.js` (`2,079.95 kB`), `assets/index-C3thx7gy.css` (`132.59 kB`)  
**Backup:** `/www/wwwroot/careid/backups/doctor_web_pre_20261219_235701.tar.gz` (`6.9M`)

| Check | Status | Evidence |
|---|---|---|
| Local `tsc -b && vite build` | **PASS** | `9.38s`, 0 errors (includes cancelled-slot cleanup & `CONSULTATION_WINDOW` UI) |
| Production deploy (`.htaccess`/`.user.ini` preserved) | **PASS** | Atomic `assets/` + `index.html` swap |
| HTTP `200` on document & assets | **PASS** | Verified in live browser (`index-MpVbMgS7.js`, `index-C3thx7gy.css`, logos, fonts all `200`) |
| Login UI renders cleanly | **PASS** | `Doctor-Web Portal | CareID` (`Welcome Back`, Mobile + Email OTP options) |
| Browser console errors | **PASS** | Zero fatal console errors |
| Authenticated doctor dashboard/schedule session | **NOT_TESTED** | No credentials submitted during live smoke check |
