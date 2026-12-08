import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  buildRecordViewerRoute,
  getSafeReturnTo,
  resolveSubjectFromSearchParams,
} from '../src/utils/clinicalSubject.ts';

test('buildRecordViewerRoute routes clinical, prescription, lab, and imaging records to registered viewers', () => {
  const returnTo = '/treatment-offers/offer-123/clearance';

  const clinicalUrl = buildRecordViewerRoute(
    {
      id: 'rec-clinical-1',
      title: 'MyOPD Prescription',
      encounters: [{ encounterType: 'CLINICAL_REPORT' }],
      attachments: [{ category: 'GENERAL_MEDICAL_REPORT' }],
    },
    { patientId: 'pat-1' },
    returnTo
  );
  assert.ok(clinicalUrl.startsWith('/records/rec-clinical-1?'));
  assert.ok(clinicalUrl.includes('patientId=pat-1'));
  assert.ok(clinicalUrl.includes(`returnTo=${encodeURIComponent(returnTo)}`));

  const prescriptionUrl = buildRecordViewerRoute(
    {
      id: 'rec-rx-1',
      title: 'SAMPLE PRESCRIPTION',
      encounters: [{ encounterType: 'CONSULTATION' }],
      attachments: [{ category: 'PRESCRIPTION' }],
    },
    { patientId: 'pat-1' },
    returnTo
  );
  assert.ok(prescriptionUrl.startsWith('/records/rec-rx-1?'));

  const labUrl = buildRecordViewerRoute(
    {
      id: 'rec-lab-1',
      title: 'CAREID SYNTHETIC LAB REPORT',
      encounters: [{ encounterType: 'LAB_REPORT' }],
      attachments: [{ category: 'LAB_RESULT' }],
    },
    { patientId: 'pat-1' },
    returnTo
  );
  assert.ok(labUrl.startsWith('/records/labs/rec-lab-1?'));
  assert.ok(labUrl.includes('patientId=pat-1'));

  const imagingUrl = buildRecordViewerRoute(
    {
      id: 'rec-img-1',
      title: 'Normal frontal chest x-ray',
      encounters: [{ encounterType: 'IMAGING_RECORD' }],
      attachments: [{ category: 'RADIOLOGY' }],
    },
    { patientId: 'pat-1' },
    returnTo
  );
  assert.ok(imagingUrl.startsWith('/records/imaging/rec-img-1?'));
  assert.ok(imagingUrl.includes('patientId=pat-1'));
});

test('getSafeReturnTo accepts relative paths and rejects open redirects', () => {
  assert.equal(
    getSafeReturnTo(new URLSearchParams('returnTo=%2Ftreatment-offers%2F123%2Fclearance')),
    '/treatment-offers/123/clearance'
  );
  assert.equal(getSafeReturnTo(new URLSearchParams('returnTo=//evil.com/phish')), null);
  assert.equal(getSafeReturnTo(new URLSearchParams('returnTo=https://evil.com')), null);
  assert.equal(getSafeReturnTo(new URLSearchParams('')), null);
});

test('resolveSubjectFromSearchParams rejects mismatched familyMemberId overrides', () => {
  const mismatch = resolveSubjectFromSearchParams(
    new URLSearchParams('patientId=guardian-1&familyMemberId=fm-other'),
    { familyMemberId: 'fm-expected' }
  );
  assert.equal(mismatch.profileLookupId, undefined);
});
