import { ForbiddenException } from '@nestjs/common';

export const FACILITY_MODULE_KEYS = [
  'DASHBOARD',
  'PATIENTS',
  'PATIENT_DETAILS',
  'HEALTH_RECORDS',
  'CONSULTATIONS',
  'PRESCRIPTIONS',
  'DOCTOR_MANAGEMENT',
  'APPOINTMENTS',
  'FACILITY_MANAGEMENT',
  'OFFICE_CHAT',
  'OPENDENTAL',
  'SUPPORT',
  'PROFILE',
] as const;

export type FacilityModuleKey = (typeof FACILITY_MODULE_KEYS)[number];

export const FACILITY_MODULES_META: ReadonlyArray<{
  key: FacilityModuleKey;
  label: string;
}> = [
  { key: 'DASHBOARD', label: 'Dashboard' },
  { key: 'PATIENTS', label: 'Patients' },
  { key: 'PATIENT_DETAILS', label: 'Patient Details' },
  { key: 'HEALTH_RECORDS', label: 'Health Records' },
  { key: 'CONSULTATIONS', label: 'Consultations' },
  { key: 'PRESCRIPTIONS', label: 'Prescriptions' },
  { key: 'DOCTOR_MANAGEMENT', label: 'Doctor Management' },
  { key: 'APPOINTMENTS', label: 'Appointments' },
  { key: 'FACILITY_MANAGEMENT', label: 'Facility Management' },
  { key: 'OFFICE_CHAT', label: 'Office Chat' },
  { key: 'OPENDENTAL', label: 'OpenDental' },
  { key: 'SUPPORT', label: 'Support' },
  { key: 'PROFILE', label: 'Profile' },
];

const VALID_MODULE_KEY_SET = new Set<string>(FACILITY_MODULE_KEYS);

export function normalizeRoleCode(name: string): string {
  return String(name || '')
    .trim()
    .toUpperCase()
    .replace(/[^A-Z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 80);
}

export function normalizeFacilityPermissions(raw: unknown): FacilityModuleKey[] {
  if (!Array.isArray(raw)) return [];
  const allowed = new Set<FacilityModuleKey>();
  for (const item of raw) {
    if (typeof item === 'string') {
      const upper = item.trim().toUpperCase();
      if (VALID_MODULE_KEY_SET.has(upper)) {
        allowed.add(upper as FacilityModuleKey);
      }
    }
  }
  return FACILITY_MODULE_KEYS.filter((k) => allowed.has(k));
}

export function effectiveFacilityPermissions(
  facilityRole: string,
  rawPermissions: unknown,
): FacilityModuleKey[] {
  if (facilityRole === 'MAIN_FACILITY_ADMIN') {
    return [...FACILITY_MODULE_KEYS];
  }
  return normalizeFacilityPermissions(rawPermissions);
}

export function assertFacilityModuleAccess(
  facilityRole: string,
  permissions: FacilityModuleKey[],
  required: FacilityModuleKey | FacilityModuleKey[],
): void {
  if (facilityRole === 'MAIN_FACILITY_ADMIN') return;
  const requiredList = Array.isArray(required) ? required : [required];
  const hasAny = requiredList.some((k) => permissions.includes(k));
  if (!hasAny) {
    throw new ForbiddenException(
      'You do not have permission to access this module.',
    );
  }
}
