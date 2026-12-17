const fs = require('fs');
const path = require('path');
const http = require('http');

const BASE_URL = 'http://localhost:3001/api/v1';

function request(options, body = null) {
  return new Promise((resolve, reject) => {
    const req = http.request(options, (res) => {
      let data = '';
      res.on('data', (chunk) => (data += chunk));
      res.on('end', () => {
        try {
          const parsed = JSON.parse(data);
          resolve({ status: res.statusCode, headers: res.headers, data: parsed });
        } catch (e) {
          resolve({ status: res.statusCode, headers: res.headers, data });
        }
      });
    });

    req.on('error', reject);

    if (body) {
      req.write(body);
    }
    req.end();
  });
}

function jsonReq(method, pathStr, bodyObj = null, token = null) {
  const url = new URL(BASE_URL + pathStr);
  const headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };
  if (token) {
    headers['Authorization'] = `Bearer ${token}`;
  }

  const bodyStr = bodyObj ? JSON.stringify(bodyObj) : null;
  if (bodyStr) {
    headers['Content-Length'] = Buffer.byteLength(bodyStr);
  }

  const options = {
    hostname: url.hostname,
    port: url.port,
    path: url.pathname + url.search,
    method: method,
    headers: headers,
  };

  return request(options, bodyStr);
}

function multipartReq(method, pathStr, fields, filePath, token = null) {
  const url = new URL(BASE_URL + pathStr);
  const boundary = '----CareIDFormBoundary' + Date.now();
  const fileBuffer = fs.readFileSync(filePath);
  const filename = path.basename(filePath);

  const parts = [];

  for (const [key, value] of Object.entries(fields)) {
    parts.push(Buffer.from(
      `--${boundary}\r\nContent-Disposition: form-data; name="${key}"\r\n\r\n${value}\r\n`
    ));
  }

  const fileHeader = Buffer.from(
    `--${boundary}\r\nContent-Disposition: form-data; name="file"; filename="${filename}"\r\nContent-Type: image/png\r\n\r\n`
  );
  const fileFooter = Buffer.from(`\r\n--${boundary}--\r\n`);

  const payload = Buffer.concat([...parts, fileHeader, fileBuffer, fileFooter]);

  const headers = {
    'Content-Type': `multipart/form-data; boundary=${boundary}`,
    'Content-Length': payload.length,
    'Accept': 'application/json',
  };
  if (token) {
    headers['Authorization'] = `Bearer ${token}`;
  }

  const options = {
    hostname: url.hostname,
    port: url.port,
    path: url.pathname + url.search,
    method: method,
    headers: headers,
  };

  return request(options, payload);
}

async function run() {
  console.log('=== STARTING CAREID E2E VERIFICATION ===');
  
  const testPhone = '+447700900888';
  console.log(`\n[STEP 1] Testing OTP Request with international UK country code: ${testPhone}`);
  
  // 1. Request OTP for Patient
  let otpRes = await jsonReq('POST', '/auth/otp/request', {
    phone: testPhone,
    role: 'PATIENT',
  });
  console.log('OTP Request Response:', otpRes.status, JSON.stringify(otpRes.data));
  if (otpRes.status !== 200 || !otpRes.data.data?.challengeId) {
    throw new Error('Failed to request OTP: ' + JSON.stringify(otpRes.data));
  }
  const challengeId = otpRes.data.data.challengeId;

  // 2. Verify with fixed test OTP 123456
  console.log(`\n[STEP 2] Verifying OTP with fixed test code 123456...`);
  const verifyRes = await jsonReq('POST', '/auth/otp/verify', {
    challengeId: challengeId,
    otpCode: '123456',
    phone: testPhone,
    role: 'PATIENT',
  });
  console.log('OTP Verify Response:', verifyRes.status, JSON.stringify(verifyRes.data));
  if (verifyRes.status !== 200 || !verifyRes.data.data?.accessToken) {
    throw new Error('Failed to verify OTP: ' + JSON.stringify(verifyRes.data));
  }
  const patientToken = verifyRes.data.data.accessToken;
  const userId = verifyRes.data.data.user.id;
  console.log('✓ Acquired Patient JWT token. User ID:', userId);

  // 3. Demographics Onboarding
  console.log(`\n[STEP 3] Onboarding Demographics...`);
  const demoRes = await jsonReq('POST', '/patients/onboarding/demographics', {
    firstName: 'Arthur',
    lastName: 'Dent',
    gender: 'Male',
    dateOfBirth: '1980-05-15',
    bloodGroup: 'O+',
  }, patientToken);
  console.log('Demographics Response:', demoRes.status, JSON.stringify(demoRes.data));

  // Basic info patch
  console.log(`\n[STEP 3b] Patching Basic Info...`);
  const basicRes = await jsonReq('PATCH', '/patients/me/basic', {
    firstName: 'Arthur',
    lastName: 'Dent',
    gender: 'MALE',
    bloodGroup: 'O+',
    dateOfBirth: '1980-05-15',
  }, patientToken);
  console.log('Basic Info Patch Response:', basicRes.status, JSON.stringify(basicRes.data));

  // Update contact info
  console.log(`\n[STEP 3c] Updating Contact details...`);
  const contactRes = await jsonReq('PATCH', '/patients/me/contact', {
    email: 'arthur.dent@careid.test',
  }, patientToken);
  console.log('Contact Update Response:', contactRes.status, JSON.stringify(contactRes.data));

  // 4. Emergency Contact
  console.log(`\n[STEP 4] Submitting Emergency Contact...`);
  const emergencyRes = await jsonReq('POST', '/patients/onboarding/emergency-contact', {
    name: 'Trillian Astra',
    relationship: 'Spouse',
    phone: '+447700900999',
  }, patientToken);
  console.log('Emergency Contact Response:', emergencyRes.status, JSON.stringify(emergencyRes.data));

  // 5. Onboarding Step 4: Insurance
  console.log(`\n[STEP 5] Submitting Insurance Details...`);
  const insuranceRes = await jsonReq('POST', '/patients/onboarding/insurance', {
    providerName: 'Bupa UK',
    policyNumber: 'BUPA-884219',
    expiryDate: '2028-12-31',
  }, patientToken);
  console.log('Insurance Response:', insuranceRes.status, JSON.stringify(insuranceRes.data));

  // 6. Health Card Initialization
  console.log(`\n[STEP 6] Initializing Digital Health Card...`);
  const healthCardRes = await jsonReq('POST', '/patients/onboarding/health-card', {}, patientToken);
  console.log('Health Card Response:', healthCardRes.status, JSON.stringify(healthCardRes.data));

  // 7. Onboarding Step 3: Medical Summary (Health Info)
  console.log(`\n[STEP 7] Submitting Health Info (Medical Summary)...`);
  const medicalRes = await jsonReq('PATCH', '/patients/me/medical-summary', {
    bloodGroup: 'O+',
    knownAllergies: ['Penicillin'],
    chronicConditions: ['Asthma'],
  }, patientToken);
  console.log('Medical Summary Response:', medicalRes.status, JSON.stringify(medicalRes.data));

  // 8. Complete Onboarding
  console.log(`\n[STEP 8] Completing Onboarding...`);
  const completeRes = await jsonReq('POST', '/patients/onboarding/complete', {}, patientToken);
  console.log('Complete Onboarding Response:', completeRes.status, JSON.stringify(completeRes.data));

  // 9. Verify CareID and Profile Data
  console.log(`\n[STEP 9] Inspecting Patient Profile and Generated CareID...`);
  const profileRes = await jsonReq('GET', '/patients/me/full', null, patientToken);
  console.log('Full Profile Response:', profileRes.status, JSON.stringify(profileRes.data));
  const patientProfile = profileRes.data.data;
  const careId = patientProfile.patientNumber || patientProfile.careId || patientProfile.id;
  console.log('✓ Unique Patient ID / CareID:', careId);

  // 10. Upload Profile Photo
  console.log(`\n[STEP 10] Uploading Patient Profile Photo...`);
  const avatarPath = 'D:\\careid\\test_avatar.png';
  const photoUploadRes = await multipartReq('POST', '/patients/me/photo', {}, avatarPath, patientToken);
  console.log('Photo Upload Response:', photoUploadRes.status, JSON.stringify(photoUploadRes.data));
  if (photoUploadRes.status !== 200) {
    throw new Error('Photo upload failed: ' + JSON.stringify(photoUploadRes.data));
  }

  // Check updated photoUrl in profile
  const postPhotoProfileRes = await jsonReq('GET', '/patients/me/full', null, patientToken);
  const photoUrl = postPhotoProfileRes.data.data?.photoUrl;
  console.log('✓ Persisted Profile Photo URL:', photoUrl);

  // 11. Admin Web Synchronization Check
  console.log(`\n[STEP 11] Checking Admin Web Synchronization...`);
  // Authenticate Admin
  const adminOtpReq = await jsonReq('POST', '/auth/otp/request', {
    phone: '+16505550001',
    role: 'SUPER_ADMIN',
  });
  const adminVerifyRes = await jsonReq('POST', '/auth/otp/verify', {
    challengeId: adminOtpReq.data.data.challengeId,
    otpCode: '123456',
    phone: '+16505550001',
    role: 'SUPER_ADMIN',
  });
  const adminToken = adminVerifyRes.data.data.accessToken;
  console.log('✓ Acquired SuperAdmin JWT token.');

  // Check Admin Users List
  const adminUsersRes = await jsonReq('GET', '/admin/users?limit=50', null, adminToken);
  const rawUsers = adminUsersRes.data.data?.data || adminUsersRes.data.data?.users || adminUsersRes.data.data || [];
  const usersList = Array.isArray(rawUsers) ? rawUsers : [];
  const foundUser = usersList.find(u => u.phone === testPhone || u.email === 'arthur.dent@careid.test');
  console.log('Admin Users check for ' + testPhone + ':', foundUser ? `FOUND (id: ${foundUser.id}, role: ${foundUser.roles || foundUser.role})` : 'NOT FOUND');
  if (!foundUser) throw new Error('User not found in Admin Users list');

  // Check Admin Patients List
  const adminPatientsRes = await jsonReq('GET', '/admin/patients?limit=50', null, adminToken);
  const rawPatients = adminPatientsRes.data.data?.data || adminPatientsRes.data.data?.patients || adminPatientsRes.data.data || [];
  const patientsList = Array.isArray(rawPatients) ? rawPatients : [];
  const foundPatient = patientsList.find(p => p.userId === userId || p.phone === testPhone || p.firstName === 'Arthur');
  console.log('Admin Patients check for Arthur Dent:', foundPatient ? `FOUND (patientNumber: ${foundPatient.patientNumber}, name: ${foundPatient.firstName} ${foundPatient.lastName}, photoUrl: ${foundPatient.photoUrl})` : 'NOT FOUND');
  if (!foundPatient) throw new Error('Patient not found in Admin Patients list');

  // 12. Logout & Re-login with exact same country code & mobile number
  console.log(`\n[STEP 12] Testing Re-Login with exact same phone ${testPhone} and OTP 123456...`);
  const reloginOtpReq = await jsonReq('POST', '/auth/otp/request', {
    phone: testPhone,
    role: 'PATIENT',
  });
  const reloginVerifyRes = await jsonReq('POST', '/auth/otp/verify', {
    challengeId: reloginOtpReq.data.data.challengeId,
    otpCode: '123456',
    phone: testPhone,
    role: 'PATIENT',
  });
  console.log('Re-login Verify Response:', reloginVerifyRes.status);
  const reToken = reloginVerifyRes.data.data.accessToken;
  const reUserId = reloginVerifyRes.data.data.user.id;
  console.log('Re-login User ID:', reUserId, '(Matches original userId:', reUserId === userId, ')');
  if (reUserId !== userId) throw new Error('Re-login returned different user ID!');

  const reProfileRes = await jsonReq('GET', '/patients/me/full', null, reToken);
  const reProfile = reProfileRes.data.data;
  console.log('Re-login Profile Patient Number:', reProfile.patientNumber, '(Matches original CareID:', reProfile.patientNumber === careId, ')');
  console.log('Re-login Profile Name:', `${reProfile.firstName} ${reProfile.lastName}`);
  console.log('Re-login Profile Blood Group:', reProfile.bloodGroup);
  console.log('Re-login Profile Status:', reProfile.status);
  console.log('Re-login Profile Photo URL:', reProfile.photoUrl);

  if (reProfile.patientNumber !== careId) throw new Error('Re-login returned different CareID!');
  if (reProfile.photoUrl !== photoUrl) throw new Error('Re-login profile photo does not match!');
  if (reProfile.firstName !== 'Arthur' || reProfile.lastName !== 'Dent') throw new Error('Re-login profile name does not match!');

  console.log('\n======================================================');
  console.log('✅ ALL E2E VERIFICATION STEPS COMPLETED AND PROVEN!');
  console.log('======================================================');
}

run().catch((err) => {
  console.error('\n❌ E2E VERIFICATION FAILED:', err);
  process.exit(1);
});
