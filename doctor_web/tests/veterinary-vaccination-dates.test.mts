import assert from 'node:assert/strict';
import test from 'node:test';
import { getVeterinaryVaccinationDueStatus } from '../src/utils/veterinaryVaccinationDates.ts';

test('classifies the stored calendar date against the local day', () => {
  const today = '2030-03-10';
  assert.equal(getVeterinaryVaccinationDueStatus('2030-03-09', today), 'overdue');
  assert.equal(getVeterinaryVaccinationDueStatus('2030-03-10', today), 'due-today');
  assert.equal(getVeterinaryVaccinationDueStatus('2030-03-11', today), 'due-soon');
  assert.equal(getVeterinaryVaccinationDueStatus('2030-04-09', today), 'due-soon');
  assert.equal(getVeterinaryVaccinationDueStatus('2030-04-10', today), 'current');
});

test('a missing or malformed stored date does not assert current coverage or a due status', () => {
  for (const invalid of [undefined, null, '', '2030-02-30', '2030-03-10T12:00:00Z', '03/10/2030']) {
    assert.equal(getVeterinaryVaccinationDueStatus(invalid, '2030-03-10'), 'unscheduled');
  }
});

