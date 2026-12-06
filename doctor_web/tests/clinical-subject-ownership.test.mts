import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildMedicalRecordsUrl, filterRecordsByClinicalSubject, normalizeClinicalSubject, resolveProfileRoute, resolveSubjectFromSearchParams } from '../src/utils/clinicalSubject.ts';

test('appointment family subject never becomes guardian SELF', () => {
  assert.equal(normalizeClinicalSubject({ recipientType: 'FAMILY_MEMBER', patientProfileId: 'guardian' }), null);
  assert.equal(normalizeClinicalSubject({ recipientType: 'SELF', patientProfileId: 'guardian', familyMemberId: 'a' }), null);
  const scope = resolveSubjectFromSearchParams(new URLSearchParams('patientId=guardian&recipientType=FAMILY_MEMBER&appointmentId=visit'));
  assert.equal(scope.profileLookupId, undefined);
  assert.equal(scope.patientProfileId, '');
});

test('family route retains visit context and rejects contradictory member selection', () => {
  const route = resolveProfileRoute('guardian', 'a', undefined, { appointmentId: 'visit', encounterId: 'enc' });
  const scope = resolveSubjectFromSearchParams(new URLSearchParams(route.split('?')[1]), { familyMemberId: 'a' });
  assert.equal(scope.profileLookupId, 'family:a');
  assert.equal(scope.bookingAccountId, 'guardian');
  assert.equal(scope.appointmentId, 'visit');
  assert.equal(scope.encounterId, 'enc');
  assert.equal(resolveSubjectFromSearchParams(new URLSearchParams('familyMemberId=b'), { familyMemberId: 'a' }).profileLookupId, undefined);
});

test('family record filtering never stamps missing ownership or includes other subjects', () => {
  const records = [{ id: 'self', familyMemberId: null }, { id: 'a', familyMemberId: 'a' }, { id: 'b', familyMemberId: 'b' }, { id: 'unknown' }];
  assert.deepEqual(filterRecordsByClinicalSubject(records, { activePatientId: 'guardian', activeFamilyMemberId: 'a', scopedToDedicatedFamilyEndpoint: true }).map(r => r.id), ['a']);
  const url = new URL(buildMedicalRecordsUrl('guardian', { familyMemberId: 'a' }), 'http://localhost');
  assert.equal(url.pathname, '/api/v1/doctors/patients/guardian/medical-records');
  assert.equal(url.searchParams.get('recipientType'), 'FAMILY_MEMBER');
  assert.equal(url.searchParams.get('familyMemberId'), 'a');
});
