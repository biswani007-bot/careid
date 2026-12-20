# CareID — Admin Web Production QA

**Date:** `2026-12-20`  
**Production URL:** `https://careidadmin.vnvision.in/`  
**Deployment Root:** `/www/wwwroot/careidadmin.vnvision.in`  
**API Configuration:** `VITE_API_BASE_URL=https://careapi.vnvision.in`  
**Bundle:** `assets/index-BUxH-F8D.js` (`4,522.20 kB`), `assets/index-Cba2DEQE.css` (`824.24 kB`)  
**Backup:** `/www/wwwroot/careid/backups/admin_web_pre_20261219_235701.tar.gz` (`16M`)

| Check | Status | Evidence |
|---|---|---|
| Local `tsc -b && vite build` | **PASS** | `2.00s`, 0 errors |
| Production deploy (`.htaccess`/`.user.ini` preserved) | **PASS** | Atomic `assets/` + `index.html` swap |
| HTTP `200` on document & assets | **PASS** | Verified in live browser (`index-BUxH-F8D.js`, `index-Cba2DEQE.css`, logo, fonts all `200`) |
| Login UI renders cleanly | **PASS** | `CareID Admin Portal — Secure Login` (`Email & Password` + `Mobile Number & OTP` tabs) |
| Browser console errors | **PASS** | Zero fatal console errors |
| Authenticated admin dashboard session | **NOT_TESTED** | No credentials submitted during live smoke check |
