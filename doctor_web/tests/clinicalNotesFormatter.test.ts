import test from 'node:test';
import assert from 'node:assert/strict';
import {
  parseClinicalNotes,
  formatClinicalNotesAsText,
  escapeHtml,
} from '../src/utils/clinicalNotesFormatter.ts';

test('parseClinicalNotes formats structured OCR JSON and hides technical metadata', () => {
  const raw = JSON.stringify({
    schemaVersion: 'careid.ocr.v1',
    source: 'PATIENT_OCR_CONFIRMED',
    verifiedByClinician: false,
    title: 'CHEST PA (1 VIEW)',
    documentType: 'Medical Report',
    documentDate: '2026-12-08',
    facilityName: 'METRO HEALTH MEDICAL CENTER',
    additionalFields: [
      { label: 'KV', value: '120' },
      { label: 'mAs', value: '3.2' },
    ],
    extractedFields: {
      KV: '120',
      Notice: 'DO NOT USE FOR DIAGNOSTIC PURPOSE',
    },
  });

  const parsed = parseClinicalNotes(raw);
  assert.equal(parsed.kind, 'structured');
  assert.equal(parsed.sourceLabel, 'Patient-Submitted Document (OCR Extracted)');

  const text = formatClinicalNotesAsText(raw) || '';
  assert.ok(!text.includes('schemaVersion'));
  assert.ok(!text.includes('verifiedByClinician'));
  assert.ok(text.includes('CHEST PA (1 VIEW)'));
  assert.ok(text.includes('KV: 120'));
  assert.ok(text.includes('mAs: 3.2'));
  assert.ok(text.includes('Notice: DO NOT USE FOR DIAGNOSTIC PURPOSE'));
});

test('parseClinicalNotes handles plain text and malformed JSON safely', () => {
  const plain = parseClinicalNotes('Patient stable. Follow up in 2 weeks. [OCR-VERIFIED:abc]');
  assert.equal(plain.kind, 'plain');
  assert.equal(plain.plainText, 'Patient stable. Follow up in 2 weeks.');

  const malformed = parseClinicalNotes('{"schemaVersion": "v1", broken json...');
  assert.equal(malformed.kind, 'plain');
  assert.ok(malformed.plainText?.includes('broken json'));

  const empty = parseClinicalNotes('   ');
  assert.equal(empty.kind, 'empty');
});

test('escapeHtml neutralizes script tags', () => {
  assert.equal(
    escapeHtml('<script>alert("xss")</script>'),
    '&lt;script&gt;alert(&quot;xss&quot;)&lt;/script&gt;'
  );
});
