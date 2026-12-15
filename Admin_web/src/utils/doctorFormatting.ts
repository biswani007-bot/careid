/**
 * Formats a doctor or veterinarian display name with a single "Dr." prefix,
 * stripping any existing duplicate or inconsistent "Dr." / "DR." prefixes.
 */
export function formatDoctorTitle(rawName?: string | null): string {
  if (!rawName || typeof rawName !== 'string') return '';
  const cleaned = rawName.trim().replace(/^(?:\s*dr\.?\s+)+/i, '').trim();
  if (!cleaned) return '';
  return `Dr. ${cleaned}`;
}
