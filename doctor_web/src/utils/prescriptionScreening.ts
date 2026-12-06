export interface ScreeningSubject {
  bookingAccountId: string;
  recipientType: 'SELF' | 'FAMILY_MEMBER';
  familyMemberId: string | null;
  clinicalSubjectId: string;
}

export function validateScreeningSubject(subject: ScreeningSubject): void {
  const { bookingAccountId, recipientType, familyMemberId, clinicalSubjectId } = subject;
  if (!bookingAccountId || !clinicalSubjectId ||
      (recipientType === 'FAMILY_MEMBER' ? !familyMemberId || familyMemberId === bookingAccountId || clinicalSubjectId !== familyMemberId : familyMemberId !== null || clinicalSubjectId !== bookingAccountId)) {
    throw new Error('The selected clinical subject could not be verified.');
  }
}

export function requireCompletedScreening(subject: ScreeningSubject, result: unknown): void {
  validateScreeningSubject(subject);
  if (!result || typeof result !== 'object') throw new Error('Interaction screening is unavailable.');
  const r = result as Record<string, unknown>;
  if (r.patientProfileId !== subject.bookingAccountId || r.recipientType !== subject.recipientType ||
      r.familyMemberId !== subject.familyMemberId || r.clinicalSubjectId !== subject.clinicalSubjectId) {
    throw new Error('Interaction screening returned a different clinical subject.');
  }
  if (r.screeningStatus !== 'COMPLETE' || !Array.isArray(r.missingData) || r.missingData.length ||
      !Array.isArray(r.interactions) || !Array.isArray(r.allergyAlerts) || !Array.isArray(r.duplicateTherapyAlerts)) {
    throw new Error('Interaction screening is incomplete or unavailable. Prescription not issued.');
  }
  // No override or acknowledgement contract is exposed by RX-09. Do not clear unresolved alerts.
  if (r.hasConflict !== false || r.severity !== 'NONE' || r.interactions.length || r.allergyAlerts.length || r.duplicateTherapyAlerts.length) {
    throw new Error('Interaction or allergy findings require clinical review. Prescription not issued.');
  }
}
