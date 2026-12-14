export type VeterinaryVaccinationDueStatus = 'overdue' | 'due-today' | 'due-soon' | 'current' | 'unscheduled';

function calendarDay(value: string): number | undefined {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return undefined;
  const instant = new Date(`${value}T00:00:00Z`);
  if (!Number.isFinite(instant.getTime()) || instant.toISOString().slice(0, 10) !== value) {
    return undefined;
  }
  return instant.getTime() / 86_400_000;
}

export function getVeterinaryVaccinationDueStatus(
  dueDate: string | null | undefined,
  localToday: string,
): VeterinaryVaccinationDueStatus {
  const due = calendarDay(dueDate ?? '');
  const today = calendarDay(localToday);
  if (due === undefined || today === undefined) return 'unscheduled';

  const daysUntilDue = due - today;
  if (daysUntilDue < 0) return 'overdue';
  if (daysUntilDue === 0) return 'due-today';
  return daysUntilDue <= 30 ? 'due-soon' : 'current';
}

