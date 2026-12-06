import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { isIssuedPrescriptionStatus, prescriptionStatusLabel } from '../src/utils/prescriptionLifecycle.ts';

test('draft label and issued-only action gate', () => {
  assert.equal(prescriptionStatusLabel('DRAFT'), 'Draft — Unissued');
  assert.equal(isIssuedPrescriptionStatus('DRAFT'), false);
});
test('active and verified state is recognized', () => {
  for (const status of ['ACTIVE', 'VERIFIED']) assert.equal(isIssuedPrescriptionStatus(status), true);
});
test('discontinued and unknown states fail closed', () => {
  assert.equal(prescriptionStatusLabel('DISCONTINUED'), 'Discontinued');
  for (const status of ['DISCONTINUED', 'UPLOADED', 'FINAL', 'UNKNOWN', undefined]) assert.equal(isIssuedPrescriptionStatus(status), false);
  assert.equal(prescriptionStatusLabel('UNKNOWN'), 'Status not confirmed');
});
test('historical rows retain persisted visit context in both mapping branches', () => {
  const source = readFileSync(new URL('../src/pages/records/PrescriptionsPage.tsx', import.meta.url), 'utf8');
  assert.equal((source.match(/appointmentId: rx\.appointmentId \?\? null/g) ?? []).length, 2);
  assert.equal((source.match(/encounterId: rx\.encounterId \?\? null/g) ?? []).length, 2);
  assert.doesNotMatch(source, /(?:appointmentId: rx\.appointmentId\s*\|\||encounterId: rx\.encounterId\s*\|\|)/);
});
