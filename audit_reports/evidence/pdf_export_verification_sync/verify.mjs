import fs from 'fs';
const base = 'http://127.0.0.1:3001/api/v1';

let r = await fetch(base + '/auth/otp/request', {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify({ phone: '+16505557863' }),
});
let req = await r.json();
let cid = req.data?.challengeId || req.challengeId;
r = await fetch(base + '/auth/otp/verify', {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify({ challengeId: cid, otpCode: '123456' }),
});
let ver = await r.json();
const ptToken = ver.accessToken || ver.data?.accessToken || ver.data?.tokens?.accessToken;

const rPdf = await fetch(base + '/patients/me/export', {
  headers: { Authorization: 'Bearer ' + ptToken },
});
const buf = Buffer.from(await rPdf.arrayBuffer());
const txt = buf.toString('latin1');
fs.writeFileSync('D:/careid/audit_reports/evidence/pdf_export_verification_sync/PT1796362434908_export.pdf', buf);

const sec3Start = txt.indexOf('3. Medical Records');
const sec4Start = txt.indexOf('4. Prescriptions');
const sec3 = sec3Start >= 0 && sec4Start > sec3Start ? txt.slice(sec3Start, sec4Start) : '';

console.log('PT-1796362434908 PDF:', rPdf.status, 'bytes:', buf.length, 'isPdf:', buf.slice(0, 5).toString() === '%PDF-');
console.log('Human section excludes Northside Vet:', !sec3.includes('Northside Veterinary'));
console.log('Human section excludes Summit Vet:', !sec3.includes('SUMMIT VETERINARY') && !sec3.includes('Summit Veterinary'));
console.log('No raw JSON {" in PDF:', !txt.includes('{"'));
console.log('No unsupported ISO 27799 / HIPAA footer:', !txt.includes('ISO 27799'));
console.log('Insurance section count:', (txt.match(/5\. Insurance Information \((\d+)\)/) || [])[1]);

let rDoc = await fetch(base + '/auth/password/login', {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify({ email: 'sarah.jenkins@careid.com', password: 'Password123!' }),
});
const docVer = await rDoc.json();
const docToken = docVer.accessToken || docVer.data?.accessToken || docVer.data?.tokens?.accessToken;
console.log('Doctor login:', rDoc.status, !!docToken);
if (docToken) {
  const rPts = await fetch(base + '/doctors/patients?search=PT-1796362434908', {
    headers: { Authorization: 'Bearer ' + docToken },
  });
  const ptsJson = await rPts.json();
  const ptItem = (ptsJson.data?.items || ptsJson.items || ptsJson.data || [])[0];
  console.log('GET /doctors/patients PT-1796362434908 accountVerificationStatus:', ptItem?.accountVerificationStatus);
  const rProf = await fetch(base + '/doctors/patients/aa2ede22-e198-4283-aa73-dbdfc3e01429', {
    headers: { Authorization: 'Bearer ' + docToken },
  });
  const profJson = await rProf.json();
  const profData = profJson.data || profJson;
  console.log('GET /doctors/patients/:id accountVerificationStatus:', profData?.accountVerificationStatus);
}
