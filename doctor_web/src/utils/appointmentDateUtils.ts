/**
 * Formats a Date into the local calendar date (`YYYY-MM-DD`) without UTC rollover.
 */
export function formatLocalCalendarDate(date: Date = new Date()): string {
  const year = String(date.getFullYear()).padStart(4, '0');
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

/**
 * Eligible daily appointments exclude CANCELLED and NO_SHOW.
 */
export function isEligibleDailyAppointmentStatus(status?: string | null): boolean {
  const upper = (status || '').trim().toUpperCase();
  return upper !== 'CANCELLED' && upper !== 'NO_SHOW';
}

/**
 * Remaining daily appointments exclude COMPLETED, CANCELLED, and NO_SHOW.
 */
export function isRemainingDailyAppointmentStatus(status?: string | null): boolean {
  const upper = (status || '').trim().toUpperCase();
  return upper !== 'COMPLETED' && upper !== 'CANCELLED' && upper !== 'NO_SHOW';
}
