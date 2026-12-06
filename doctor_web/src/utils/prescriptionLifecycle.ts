export function isIssuedPrescriptionStatus(status: string | null | undefined): boolean {
  return status === 'ACTIVE' || status === 'VERIFIED';
}

export function prescriptionStatusLabel(status: string | null | undefined): string {
  if (isIssuedPrescriptionStatus(status)) return 'Active';
  if (status === 'DRAFT') return 'Draft — Unissued';
  if (status === 'DISCONTINUED') return 'Discontinued';
  if (status === 'COMPLETED' || status === 'Completed') return 'Completed';
  return 'Status not confirmed';
}
