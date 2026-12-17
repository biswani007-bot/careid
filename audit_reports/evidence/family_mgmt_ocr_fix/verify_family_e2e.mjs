import fs from 'fs';
const base = 'http://127.0.0.1:3001/api/v1';

function buildPdf(lines) {
  const stream = 'BT\n/F1 12 Tf\n50 740 Td\n16 TL\n' +
    lines.map((l) => '(' + l.replace(/[()\\]/g, (m) => '\\' + m) + ') Tj T*').join('\n') +
    '\nET\n';
  const objs = [
    '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
    '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
    '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n',
    '4 0 obj\n<< /Length ' + Buffer.byteLength(stream) + ' >>\nstream\n' + stream + 'endstream\nendobj\n',
    '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
  ];
  let pdf = '%PDF-1.4\n';
  const offsets = [0];
  for (const o of objs) {
    offsets.push(Buffer.byteLength(pdf));
    pdf += o;
  }
  const xref = Buffer.byteLength(pdf);
  pdf += 'xref\n0 ' + (objs.length + 1) + '\n0000000000 65535 f \n';
  for (let i = 1; i <= objs.length; i++) {
    pdf += String(offsets[i]).padStart(10, '0') + ' 00000 n \n';
  }
  pdf += 'trailer\n<< /Size ' + (objs.length + 1) + ' /Root 1 0 R >>\nstartxref\n' + xref + '\n%%EOF\n';
  return Buffer.from(pdf, 'latin1');
}

async function createPatient(first, last) {
  const ts = Date.now() + Math.floor(Math.random() * 1000);
  const phone = '+1555' + String(ts).slice(-7);
  let r = await fetch(base + '/auth/otp/request', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ phone }),
  });
  let req = await r.json();
  let cid = req.data?.challengeId || req.challengeId;
  r = await fetch(base + '/auth/otp/verify', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ challengeId: cid, otpCode: '123456' }),
  });
  let ver = await r.json();
  const token = ver.accessToken || ver.data?.accessToken || ver.data?.tokens?.accessToken;
  await fetch(base + '/patients/register', {
    method: 'POST',
    headers: { 'content-type': 'application/json', Authorization: 'Bearer ' + token },
    body: JSON.stringify({ firstName: first, lastName: last, dateOfBirth: '1985-04-10', gender: 'FEMALE', email: 'fam.' + ts + '@careid.test' }),
  });
  return token;
}

const tokenA = await createPatient('Guardian', 'Alpha');
const tokenB = await createPatient('Other', 'Beta');

async function addMember(token, fullName, dob, phoneSuffix) {
  const r = await fetch(base + '/family/members', {
    method: 'POST',
    headers: { 'content-type': 'application/json', Authorization: 'Bearer ' + token },
    body: JSON.stringify({ fullName, relationship: 'Son', relationshipType: 'CHILD', phone: '+1650555' + phoneSuffix, isDependent: true, notes: 'DOB: ' + dob }),
  });
  const j = await r.json();
  return j.id || j.data?.id;
}

const leoId = await addMember(tokenA, 'Leo Alpha', '2018-05-12', '9901');
const mayaId = await addMember(tokenA, 'Maya Alpha', '2019-07-22', '9902');
const zoeId = await addMember(tokenA, 'Zoe Alpha', '2020-01-15', '9903');

const matchingPdf = buildPdf([
  'GOVERNMENT BIRTH CERTIFICATE',
  'Identity Document',
  'Full Name: Leo Alpha',
  'Date of Birth: 2018-05-12',
  'Certificate Number: BC-2018-9941',
  'Parent Name: Guardian Alpha',
]);
fs.writeFileSync('D:/careid/audit_reports/evidence/family_mgmt_ocr_fix/Leo_Birth_Certificate.pdf', matchingPdf);

const fd1 = new FormData();
fd1.append('file', new Blob([matchingPdf], { type: 'application/pdf' }), 'Leo_Birth_Certificate.pdf');
const r1 = await fetch(base + '/ocr/family-members/' + leoId + '/supporting-document', {
  method: 'POST',
  headers: { Authorization: 'Bearer ' + tokenA },
  body: fd1,
});
const j1 = await r1.json();
console.log('Case 1 (Matching PDF):', r1.status, JSON.stringify(j1.data));

// Duplicate upload check
const fd1Dup = new FormData();
fd1Dup.append('file', new Blob([matchingPdf], { type: 'application/pdf' }), 'Leo_Birth_Certificate.pdf');
const r1Dup = await fetch(base + '/ocr/family-members/' + leoId + '/supporting-document', {
  method: 'POST',
  headers: { Authorization: 'Bearer ' + tokenA },
  body: fd1Dup,
});
const j1Dup = await r1Dup.json();
console.log('Duplicate Upload Check:', r1Dup.status, 'deduplicated:', j1Dup.data?.deduplicated, 'sameJob:', j1Dup.data?.ocrJobId === j1.data?.ocrJobId);

// Case 2: Identity mismatch PDF
const mismatchPdf = buildPdf([
  'PASSPORT IDENTITY DOCUMENT',
  'Full Name: Completely Different Person',
  'Date of Birth: 2014-01-01',
  'Passport Number: P-991122',
]);
const fd2 = new FormData();
fd2.append('file', new Blob([mismatchPdf], { type: 'application/pdf' }), 'Mismatch_Doc.pdf');
const r2 = await fetch(base + '/ocr/family-members/' + mayaId + '/supporting-document', {
  method: 'POST',
  headers: { Authorization: 'Bearer ' + tokenA },
  body: fd2,
});
const j2 = await r2.json();
console.log('Case 2 (Mismatch PDF):', r2.status, 'status:', j2.data?.status, 'autoApproved:', j2.data?.autoApproved, 'reasons:', j2.data?.blockedReasons);

// Case 3: Low confidence / blank PNG
const blankPng = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=', 'base64');
const fd3 = new FormData();
fd3.append('file', new Blob([blankPng], { type: 'image/png' }), 'blank.png');
const r3 = await fetch(base + '/ocr/family-members/' + zoeId + '/supporting-document', {
  method: 'POST',
  headers: { Authorization: 'Bearer ' + tokenA },
  body: fd3,
});
const j3 = await r3.json();
console.log('Case 3 (Low Confidence / Blank):', r3.status, 'status:', j3.data?.status, 'autoApproved:', j3.data?.autoApproved, 'reasons:', j3.data?.blockedReasons);

// Case E: Cross-family authorization isolation (Patient B accessing Leo)
const fdB = new FormData();
fdB.append('file', new Blob([blankPng], { type: 'image/png' }), 'hack.png');
const rB_upload = await fetch(base + '/ocr/family-members/' + leoId + '/supporting-document', {
  method: 'POST',
  headers: { Authorization: 'Bearer ' + tokenB },
  body: fdB,
});
const rB_job = await fetch(base + '/ocr/jobs/' + j1.data?.ocrJobId, {
  headers: { Authorization: 'Bearer ' + tokenB },
});
const rB_att = await fetch(base + '/attachments/' + j1.data?.medicalAttachmentId + '/download-url', {
  headers: { Authorization: 'Bearer ' + tokenB },
});
console.log('Cross-Family Isolation (Patient B): upload=' + rB_upload.status + ', ocrJob=' + rB_job.status + ', attachment=' + rB_att.status);
