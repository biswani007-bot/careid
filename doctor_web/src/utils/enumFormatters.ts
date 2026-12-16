/**
 * Shared human-readable formatters for CareID internal enum values.
 * Keeps underlying API/database enum values untouched while presenting clean UI labels.
 */

const BLOOD_GROUP_MAP: Record<string, string> = {
  O_POSITIVE: 'O+',
  O_NEGATIVE: 'O-',
  A_POSITIVE: 'A+',
  A_NEGATIVE: 'A-',
  B_POSITIVE: 'B+',
  B_NEGATIVE: 'B-',
  AB_POSITIVE: 'AB+',
  AB_NEGATIVE: 'AB-',
  'O+': 'O+',
  'O-': 'O-',
  'A+': 'A+',
  'A-': 'A-',
  'B+': 'B+',
  'B-': 'B-',
  'AB+': 'AB+',
  'AB-': 'AB-',
};

const GENDER_MAP: Record<string, string> = {
  MALE: 'Male',
  FEMALE: 'Female',
  OTHER: 'Other',
  NON_BINARY: 'Non-Binary',
  PREFER_NOT_TO_SAY: 'Prefer not to say',
  UNKNOWN: 'Unknown',
};

const PAYMENT_PREFERENCE_MAP: Record<string, string> = {
  FULL_PAYMENT: 'Full Payment',
  FINANCING: 'Financing',
  CASH: 'Cash',
  INSURANCE: 'Insurance',
  INSTALLMENT: 'Installment',
};

function humanizeFallback(raw: string): string {
  return raw
    .trim()
    .replace(/[_-]+/g, ' ')
    .replace(/\s+/g, ' ')
    .toLowerCase()
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

export function formatBloodGroup(value?: unknown, fallback = 'Not specified'): string {
  if (typeof value !== 'string' || !value.trim()) return fallback;
  const key = value.trim().toUpperCase();
  if (BLOOD_GROUP_MAP[key]) return BLOOD_GROUP_MAP[key];
  return humanizeFallback(value);
}

export function formatGender(value?: unknown, fallback = 'Not specified'): string {
  if (typeof value !== 'string' || !value.trim()) return fallback;
  const key = value.trim().toUpperCase();
  if (GENDER_MAP[key]) return GENDER_MAP[key];
  return humanizeFallback(value);
}

export function formatPaymentPreference(value?: unknown, fallback = 'Not specified'): string {
  if (typeof value !== 'string' || !value.trim()) return fallback;
  const key = value.trim().toUpperCase();
  if (PAYMENT_PREFERENCE_MAP[key]) return PAYMENT_PREFERENCE_MAP[key];
  return humanizeFallback(value);
}
