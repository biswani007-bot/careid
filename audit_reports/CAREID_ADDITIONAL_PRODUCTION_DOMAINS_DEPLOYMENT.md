# CareID — Additional Production Domains Deployment Report

**Date:** 2026-12-23  
**Server:** `161.97.89.183` (aaPanel — live webserver on ports `80`/`443` is **Apache 2.4.62**, mirrored in aaPanel Nginx vhosts)  
**Backend API (unchanged):** `https://careapi.vnvision.in/api/v1`

---

## 1. Domain Mapping & DNS Status

| Application | Existing Domain | Additional Domain | DNS Resolution | Shared Document Root |
|---|---|---|---|---|
| **Admin Web** | `careidadmin.vnvision.in` | `admin.mycareid.com` | `CNAME mycareid.com` → `A 161.97.89.183` (OK) | `/www/wwwroot/careidadmin.vnvision.in` |
| **Doctor Web** | `careiddoc.vnvision.in` | `doctor.mycareid.com` | `CNAME mycareid.com` → `A 161.97.89.183` (OK) | `/www/wwwroot/careiddoc.vnvision.in` |

No DNS changes are required. Both new domains resolve directly to `161.97.89.183`.

---

## 2. Root Cause Found During Inspection

- aaPanel had created a single combined vhost (`admin.mycareid.com.conf`) with `ServerAlias admin.mycareid.com doctor.mycareid.com` pointing to the empty placeholder directory `/www/wwwroot/admin.mycareid.com` and missing an HTTP→HTTPS redirect.
- Backend `CORS_ALLOWED_ORIGINS` only allowed `careapi.vnvision.in`, `careidadmin.vnvision.in`, and `careiddoc.vnvision.in`.
- **Important discovery:** Apache (`httpd` `/www/server/apache/bin/apachectl`), not Nginx, owns ports `80`/`443` on this VPS and serves SPA routes via `.htaccess`.

---

## 3. SSL Certificate & Renewal Status

- **Certificate:** `/www/server/panel/vhost/cert/admin.mycareid.com/fullchain.pem` & `privkey.pem`
- **Issuer:** Let's Encrypt (`CN = YR1`)
- **Validity:** `Dec 23 05:42:07 2026 GMT` – `Mar 23 05:42:06 2027 GMT`
- **SANs:** `DNS:admin.mycareid.com`, `DNS:doctor.mycareid.com`
- **Renewal:** Managed by aaPanel's Let's Encrypt renewal for the `admin.mycareid.com` site (which covers both SANs); `/etc/cron.d/certbot` is also present. Note that no separate `crontab -l` entries for `root` were found.

---

## 4. Live Verification Results

### HTTPS Root & SPA Routes
| URL | HTTP Status |
|---|---|
| `https://careidadmin.vnvision.in/` | **200** |
| `https://careidadmin.vnvision.in/auth/login` | **200** |
| `https://admin.mycareid.com/` | **200** |
| `https://admin.mycareid.com/auth/login` | **200** |
| `https://careiddoc.vnvision.in/` | **200** |
| `https://careiddoc.vnvision.in/login` | **200** |
| `https://doctor.mycareid.com/` | **200** |
| `https://doctor.mycareid.com/login` | **200** |
| `https://careapi.vnvision.in/api/v1/health` | **200** |

### HTTP → HTTPS Redirects (Host Preserved)
| Request | Result |
|---|---|
| `http://careidadmin.vnvision.in/auth/login` | `301` → `https://careidadmin.vnvision.in/auth/login` |
| `http://admin.mycareid.com/auth/login` | `301` → `https://admin.mycareid.com/auth/login` |
| `http://careiddoc.vnvision.in/login` | `301` → `https://careiddoc.vnvision.in/login` |
| `http://doctor.mycareid.com/login` | `301` → `https://doctor.mycareid.com/login` |

### Identical App Verification (`index.html` SHA-256)
- `careidadmin.vnvision.in` & `admin.mycareid.com`: **`CFBF43A7E3AD4B01`** (identical)
- `careiddoc.vnvision.in` & `doctor.mycareid.com`: **`773ABE47087F6F53`** (identical)

### Backend CORS Preflight (`OPTIONS /api/v1/health`)
- `https://careidadmin.vnvision.in` → `Access-Control-Allow-Origin: https://careidadmin.vnvision.in`
- `https://admin.mycareid.com` → `Access-Control-Allow-Origin: https://admin.mycareid.com`
- `https://careiddoc.vnvision.in` → `Access-Control-Allow-Origin: https://careiddoc.vnvision.in`
- `https://doctor.mycareid.com` → `Access-Control-Allow-Origin: https://doctor.mycareid.com`
- `https://evil.example.com` → rejected (header omitted)

### Hardcoded Domain References
- No hardcoded `careidadmin.vnvision.in` / `careiddoc.vnvision.in` routing references found in `Admin_web/src` or `doctor_web/src`.
- Only the email logo URL in `backend/src/modules/auth/infrastructure/services/brevo-email.service.ts` references the existing domain (kept intact intentionally).

---

## 5. Modified Configuration Files

- **Apache (live on ports 80/443):**
  - Updated `/www/server/panel/vhost/apache/admin.mycareid.com.conf` (`admin.mycareid.com` → `/www/wwwroot/careidadmin.vnvision.in`, HTTP→HTTPS redirect preserving `%{HTTP_HOST}`)
  - Created `/www/server/panel/vhost/apache/doctor.mycareid.com.conf` (`doctor.mycareid.com` → `/www/wwwroot/careiddoc.vnvision.in`, HTTP→HTTPS redirect preserving `%{HTTP_HOST}`)
  - Existing `careidadmin.vnvision.in.conf` and `careiddoc.vnvision.in.conf` were **not modified**.
- **Nginx (mirrored for aaPanel consistency):**
  - Updated `/www/server/panel/vhost/nginx/admin.mycareid.com.conf`
  - Created `/www/server/panel/vhost/nginx/doctor.mycareid.com.conf`
- **Backend CORS:**
  - Updated `CORS_ALLOWED_ORIGINS` in `/www/wwwroot/careid/backend/.env` to include `https://admin.mycareid.com,https://doctor.mycareid.com` (no other env keys or secrets modified).
  - Reloaded `careid-backend` via `pm2 reload careid-backend --update-env` (PID `257909`, `online`).
- **Validation & Reload:** `/www/server/apache/bin/apachectl -t` → `Syntax OK`; reloaded with `/www/server/apache/bin/apachectl graceful`.

---

## 6. Backup Location & Rollback Procedure

**Backup directory:** `/www/wwwroot/careid/backups/mycareid_domains_pre_20261223_121751`
- `apache_admin.mycareid.com.conf`
- `apache_careidadmin.vnvision.in.conf`
- `apache_careiddoc.vnvision.in.conf`
- `nginx_admin.mycareid.com.conf`
- `backend.env`

**Rollback steps:**
```bash
BKP=/www/wwwroot/careid/backups/mycareid_domains_pre_20261223_121751
cp -p "$BKP/apache_admin.mycareid.com.conf" /www/server/panel/vhost/apache/admin.mycareid.com.conf
rm -f /www/server/panel/vhost/apache/doctor.mycareid.com.conf
cp -p "$BKP/nginx_admin.mycareid.com.conf" /www/server/panel/vhost/nginx/admin.mycareid.com.conf
rm -f /www/server/panel/vhost/nginx/doctor.mycareid.com.conf
cp -p "$BKP/backend.env" /www/wwwroot/careid/backend/.env
/www/server/apache/bin/apachectl -t && /www/server/apache/bin/apachectl graceful
pm2 reload careid-backend --update-env
```
