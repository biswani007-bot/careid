# CareID — Admin Web Pet Vault & Sidebar Label Fix QA Report

**Date:** 2026-12-19  
**Admin Web:** `D:\careid\Admin_web`  
**Production Admin Web:** `https://careidadmin.vnvision.in` (`/www/wwwroot/careidadmin.vnvision.in`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Status:** **IMPLEMENTED, BUILT, DEPLOYED & VERIFIED**

---

## 1. Root Cause of Guardian / Owner UUID Display

- The backend (`PetRepository.findPets` → `mapPrismaPet` → `PetService.mapPetToDto`) **already** included `owner: { include: { patientProfile: true } }` and populated `ownerName` from `[firstName, lastName].filter(Boolean).join(' ')`.
- However, `Admin_web/src/services/petService.ts` (`PetRecord`) did not declare `ownerName`, and `Admin_web/src/components/pets/AdminPetDirectory.tsx` hardcoded the column heading `Guardian / Owner ID` and rendered `pet.ownerUserId.slice(0, 12)...` instead of `pet.ownerName`.
- **No backend changes were required.**

---

## 2. Files Modified (`D:\careid\Admin_web`)

1. `src/services/petService.ts`
   - Added `ownerName?: string | null;` to the `PetRecord` interface.
2. `src/components/pets/AdminPetDirectory.tsx`
   - **Change 1:** Replaced `<th>Guardian / Owner ID</th>` with `<th>Guardian / Owner</th>` and rendered `pet.ownerName?.trim() || 'Unknown Owner'` in clean body typography (`text-[13px] font-medium text-slate-700 whitespace-nowrap`) while preserving the `User` icon.
   - **Change 2:** Removed the `<th>Microchip ID</th>` header and its corresponding `<td>` cells from the Pet Vault table. Database microchip data, backend microchip logic, search, species filter, modals, and View/Edit/Delete actions remain intact.
   - Resulting table columns: `Companion Animal`, `Guardian / Owner`, `Age / Gender`, `Weight`, `Vaccinations`, `Vet Appointments`, `Actions`.
3. `src/components/common/AdminSidebar.tsx`
   - **Change 3:** Renamed the visible sidebar menu label from `CMS Content` to `Website Content`, preserving the `FileText` icon, `/admin/cms` route, permissions, active-state highlighting, and collapsed/expanded behavior.

---

## 3. Verification Results

### Frontend Lint, Typecheck & Build (`D:\careid\Admin_web`)
- `npm run lint` (`oxlint`): **0 errors** (117 pre-existing warnings)
- `npm run build` (`tsc -b && vite build`): **Succeeded in 2.44s** (`dist/assets/index-nSdxNw20.js`, `dist/assets/index-lE2h1xGF.css`)

### Production Deployment (`161.97.89.183`)
- **Backup created & verified:** `/root/careid_backups/careidadmin_20261219_114826.tar.gz` (`15M`, `gzip -t` passed)
- **Deployed to:** `/www/wwwroot/careidadmin.vnvision.in` (preserving `.htaccess`, `.user.ini`, `.well-known`, `api/`, `attachments/`)
- **Live Checks:**
  - `GET https://careidadmin.vnvision.in/` → **HTTP 200** (serving `/assets/index-nSdxNw20.js`)
  - `GET https://careapi.vnvision.in/api/v1/health` → **HTTP 200**
  - Bundle verification on `assets/index-nSdxNw20.js`:
    - `Website Content`: **present**
    - `Unknown Owner`: **present**
    - `Guardian / Owner ID`: **absent**

---

## 4. Remaining Notes

- Authenticated visual screenshots of the live Pet Vault and Website Content screens were not captured automatically because the Admin portal requires interactive admin sign-in (and the local Puppeteer mock script timed out waiting on `AuthContext` validation for the mock JWT).
- All code changes, typechecks, lint, production build, and live deployed bundle strings are verified.
