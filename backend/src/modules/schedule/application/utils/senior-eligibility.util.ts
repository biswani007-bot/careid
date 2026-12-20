/**
 * Deterministic, timezone-aware age & senior-priority eligibility helpers.
 * Pure functions: zero database calls, zero AI/Gemini calls, zero PHI logging.
 */

export const DEFAULT_SENIOR_AGE_THRESHOLD = 60;

export interface CalendarDateParts {
  year: number;
  month: number; // 1..12
  day: number; // 1..31
}

const ISO_DATE_ONLY_RE = /^(\d{4})-(\d{2})-(\d{2})$/;

function isValidCalendarDate(year: number, month: number, day: number): boolean {
  if (!Number.isInteger(year) || !Number.isInteger(month) || !Number.isInteger(day)) {
    return false;
  }
  if (year < 1850 || year > 2200 || month < 1 || month > 12 || day < 1 || day > 31) {
    return false;
  }
  const check = new Date(Date.UTC(year, month - 1, day));
  return (
    check.getUTCFullYear() === year &&
    check.getUTCMonth() + 1 === month &&
    check.getUTCDate() === day
  );
}

/**
 * Extracts a calendar date (YYYY-MM-DD) in the requested IANA timezone.
 * Falls back safely to UTC when the timezone identifier is absent or invalid.
 */
export function extractCalendarDateParts(
  input: Date | string | null | undefined,
  timeZone?: string,
  preferUtcDateOnly = false,
): CalendarDateParts | null {
  if (input === null || input === undefined) return null;

  if (typeof input === 'string') {
    const trimmed = input.trim();
    if (!trimmed) return null;
    const match = ISO_DATE_ONLY_RE.exec(trimmed);
    if (match) {
      const year = Number(match[1]);
      const month = Number(match[2]);
      const day = Number(match[3]);
      return isValidCalendarDate(year, month, day) ? { year, month, day } : null;
    }
    const parsed = new Date(trimmed);
    if (Number.isNaN(parsed.getTime())) return null;
    return extractCalendarDateParts(parsed, timeZone, preferUtcDateOnly);
  }

  if (!(input instanceof Date) || Number.isNaN(input.getTime())) {
    return null;
  }

  // Date-only columns stored in PostgreSQL DATE/TIMESTAMP at UTC midnight
  // (e.g., 1966-05-12T00:00:00.000Z) should preserve their calendar date
  // instead of shifting backward to the prior evening in negative UTC offsets.
  if (
    preferUtcDateOnly ||
    (input.getUTCHours() === 0 &&
      input.getUTCMinutes() === 0 &&
      input.getUTCSeconds() === 0 &&
      input.getUTCMilliseconds() === 0)
  ) {
    const year = input.getUTCFullYear();
    const month = input.getUTCMonth() + 1;
    const day = input.getUTCDate();
    return isValidCalendarDate(year, month, day) ? { year, month, day } : null;
  }

  const safeTz = (timeZone || 'UTC').trim() || 'UTC';
  try {
    const dtf = new Intl.DateTimeFormat('en-US', {
      timeZone: safeTz,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    });
    const parts = dtf.formatToParts(input);
    const map: Record<string, number> = {};
    for (const part of parts) {
      if (part.type !== 'literal') {
        map[part.type] = Number(part.value);
      }
    }
    const year = map.year;
    const month = map.month;
    const day = map.day;
    return isValidCalendarDate(year, month, day) ? { year, month, day } : null;
  } catch {
    const year = input.getUTCFullYear();
    const month = input.getUTCMonth() + 1;
    const day = input.getUTCDate();
    return isValidCalendarDate(year, month, day) ? { year, month, day } : null;
  }
}

/**
 * Computes completed years of age on the facility-local calendar date of the
 * scheduled consultation. Returns null for missing, invalid, or future DOBs.
 *
 * Leap-year birthdays (Feb 29): in non-leap years, the anniversary is reached
 * on March 1 (so on Feb 28 the completed age has not yet incremented).
 */
export function calculateCompletedAgeOnDate(
  dob: Date | string | null | undefined,
  consultationDate: Date | string | null | undefined,
  timeZone?: string,
): number | null {
  const dobParts = extractCalendarDateParts(dob, 'UTC', true);
  const consultParts = extractCalendarDateParts(consultationDate, timeZone, false);
  if (!dobParts || !consultParts) return null;

  if (
    dobParts.year > consultParts.year ||
    (dobParts.year === consultParts.year && dobParts.month > consultParts.month) ||
    (dobParts.year === consultParts.year &&
      dobParts.month === consultParts.month &&
      dobParts.day > consultParts.day)
  ) {
    return null;
  }

  let age = consultParts.year - dobParts.year;
  const beforeBirthday =
    consultParts.month < dobParts.month ||
    (consultParts.month === dobParts.month && consultParts.day < dobParts.day);
  if (beforeBirthday) {
    age -= 1;
  }
  return age >= 0 ? age : null;
}

/**
 * Deterministic senior eligibility predicate.
 * Never infers eligibility from missing/invalid DOBs or client flags.
 */
export function isSeniorEligibleOnDate(
  dob: Date | string | null | undefined,
  consultationDate: Date | string | null | undefined,
  timeZone?: string,
  threshold = DEFAULT_SENIOR_AGE_THRESHOLD,
): boolean {
  const age = calculateCompletedAgeOnDate(dob, consultationDate, timeZone);
  if (age === null) return false;
  return age >= threshold;
}
