import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  isIssuedPrescriptionStatus,
  prescriptionStatusLabel,
} from '../src/utils/prescriptionLifecycle.ts';
import {
  requireCompletedScreening,
  validateScreeningSubject,
} from '../src/utils/prescriptionScreening.ts';

const root = path.resolve(import.meta.dirname, '..');

test('W1: Dashboard View Full Calendar navigates to /treatment-offers and supports appointment date search/navigation', () => {
  const dashSrc = fs.readFileSync(path.join(root, 'src/pages/DashboardPage.tsx'), 'utf8');
  assert.match(dashSrc, /onClick=\{\(\) => navigate\('\/treatment-offers'\)\}/);
  assert.doesNotMatch(dashSrc, /onClick=\{\(\) => navigate\('\/dashboard'\)\}[\s\S]{0,120}View Full Calendar/);

  const offersSrc = fs.readFileSync(
    path.join(root, 'src/pages/treatment-offers/TreatmentOffersDashboardPage.tsx'),
    'utf8'
  );
  assert.match(offersSrc, /c\.appointmentDate/);
  assert.match(offersSrc, /navigate\(`\/appointments\/\$\{encodeURIComponent\(item\.appointmentId\)\}`\)/);
});

test('W2: PatientProfilePage applies prescriptionLifecycle rules and hides PDF for DRAFT/UNKNOWN', () => {
  assert.equal(isIssuedPrescriptionStatus('ACTIVE'), true);
  assert.equal(isIssuedPrescriptionStatus('DRAFT'), false);
  assert.equal(isIssuedPrescriptionStatus('UNKNOWN'), false);
  assert.equal(prescriptionStatusLabel('DRAFT'), 'Draft — Unissued');
  assert.equal(prescriptionStatusLabel('UNKNOWN'), 'Status not confirmed');

  const profileSrc = fs.readFileSync(
    path.join(root, 'src/pages/patients/PatientProfilePage.tsx'),
    'utf8'
  );
  assert.match(profileSrc, /from '@\/utils\/prescriptionLifecycle'/);
  assert.match(profileSrc, /isIssuedPrescriptionStatus\(rx\.status\)/);
  assert.match(profileSrc, /prescriptionStatusLabel\(rx\.status\)/);
  assert.match(profileSrc, /\{isIssued && \(\s*<div className="flex items-center gap-2/);
});

test('W3: NewMedicationOrderModal exposes pre-submit RX-09 screening, Save Draft, and blocks unscreened issuance', () => {
  const modalSrc = fs.readFileSync(
    path.join(root, 'src/components/shared/NewMedicationOrderModal.tsx'),
    'utf8'
  );
  assert.match(modalSrc, /data-testid="rx09-screening-panel"/);
  assert.match(modalSrc, /Run Safety Screening/);
  assert.match(modalSrc, /Save Draft/);
  assert.match(modalSrc, /Safety Screening Incomplete — Issuance Blocked/);
  assert.match(modalSrc, /!isCurrentScreeningApproved/);

  const selfSubject = {
    bookingAccountId: 'aa2ede22-e198-4283-aa73-dbdfc3e01429',
    recipientType: 'SELF' as const,
    familyMemberId: null,
    clinicalSubjectId: 'aa2ede22-e198-4283-aa73-dbdfc3e01429',
  };
  validateScreeningSubject(selfSubject);
  assert.throws(() =>
    requireCompletedScreening(selfSubject, {
      patientProfileId: selfSubject.bookingAccountId,
      recipientType: 'SELF',
      familyMemberId: null,
      clinicalSubjectId: selfSubject.clinicalSubjectId,
      screeningStatus: 'INCOMPLETE',
      missingData: ['MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED'],
      hasConflict: false,
      severity: 'NONE',
      interactions: [],
      allergyAlerts: [],
      duplicateTherapyAlerts: [],
    })
  );
});

test('W4: Doctor Web skips admin-only master data for DOCTOR and prefixes family: for familyMemberId lookups', () => {
  const dynSrc = fs.readFileSync(
    path.join(root, 'src/services/dynamicConsultationService.ts'),
    'utf8'
  );
  assert.match(dynSrc, /role !== 'ADMIN' && role !== 'SUPER_ADMIN'/);

  const patSrc = fs.readFileSync(
    path.join(root, 'src/services/patientService.ts'),
    'utf8'
  );
  assert.match(patSrc, /`family:\$\{item\.familyMemberId \|\| item\.id\}`/);
});
