import { AppointmentApiAdapter } from './support/adapters';
import {
  assignDoctorToFacility,
  buildTestPdfBuffer,
  cleanupSyntheticRegistry,
  createRegistry,
  DoctorSession,
  FacilityFixture,
  PatientSession,
  provisionDoctorScheduleAndServices,
  provisionSyntheticDoctor,
  provisionSyntheticFacilityAndRoom,
  provisionSyntheticPatient,
  SyntheticRegistry,
} from './support/fixtures';
import { ApptE2eTransport } from './support/transport';

describe('Tier 3 — Cross-Feature Pairwise Interactions (API E2E)', () => {
  const transport = new ApptE2eTransport();
  const adapter = new AppointmentApiAdapter(transport);
  const registry: SyntheticRegistry = createRegistry();

  let adminToken = '';
  let docA: DoctorSession;
  let docB: DoctorSession;
  let docC: DoctorSession;
  let p1: PatientSession;
  let p2: PatientSession;
  let fac1: FacilityFixture;

  beforeAll(async () => {
    await transport.init();
    await transport.resetRateLimits();
    adminToken = await transport.getAdminAccessToken();

    docA = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. E2E T3 Attending',
      primarySpecialization: 'Cardiology',
    });
    docB = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. E2E Referrer',
      primarySpecialization: 'Neurology',
    });
    docC = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. E2E T3 Unlinked',
      primarySpecialization: 'Dermatology',
    });

    p1 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Elena',
      lastName: 'Vance',
      knownAllergies: ['Latex'],
      emergencyContact: {
        name: 'Liam Vance',
        relationship: 'Brother',
        phone: '+12125550199',
      },
      withPhoto: true,
      photoFilename: 't3_p1.png',
    });

    p2 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Kiran',
      lastName: 'Patel',
      knownAllergies: ['Shellfish'],
      emergencyContact: null,
      withPhoto: false,
    });

    fac1 = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'E2E T3 Clinic',
      timezone: 'America/New_York',
      roomNumber: 'Room T3-301',
    });

    await assignDoctorToFacility(transport, adminToken, fac1.id, docA.doctorProfileId, 'PRIMARY');
    await assignDoctorToFacility(transport, adminToken, fac1.id, docB.doctorProfileId, 'PRIMARY');
    await provisionDoctorScheduleAndServices(transport, docA, fac1.id, fac1.timezone);
  });

  afterAll(async () => {
    await cleanupSyntheticRegistry(transport, adminToken, registry);
    await transport.close();
  });

  test('[T3-01] E2E-F1 x E2E-F10: Direct booking blocks referral return while Referred booking returns referral on cancel', async () => {
    const directRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-01',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(directRes.status).toBe(201);
    registry.appointmentIds.push(directRes.data.id);

    const cancelDirect = await adapter.cancelAppointment(docA.accessToken, directRes.data.id, {
      cancellationReason: 'Cancel direct',
      returnReferral: true,
    });
    if (cancelDirect.status === 200) {
      expect(cancelDirect.data.dispatchStatus?.referralReturned).toBe(false);
    } else {
      expect(cancelDirect.status).toBe(400);
    }

    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Return referral interaction test',
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const refBook = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: p1.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: refRes.data.id,
        appointmentDate: '2027-02-01',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(refBook.status).toBe(201);
    registry.appointmentIds.push(refBook.data.id);

    const cancelRef = await adapter.cancelAppointment(docA.accessToken, refBook.data.id, {
      cancellationReason: 'Returning referral',
      returnReferral: true,
    });
    expect(cancelRef.status).toBe(200);
    expect(cancelRef.data.dispatchStatus?.referralReturned).toBe(true);
    expect(cancelRef.data.dispatchStatus?.returnedReferralId).toBe(refRes.data.id);

    const refAfter = await transport.request<any>('GET', `/referrals/${refRes.data.id}`, {
      token: docB.accessToken,
    });
    expect(refAfter.data.returnedAt).toBeTruthy();
  });

  test('[T3-02] E2E-F2 x E2E-F10: Referred appointment with referringDoctor=null safely skips referral return on cancel', async () => {
    let refId = '';
    if (transport.isContractMode) {
      const seeded = await transport.contractSeedReferralWithoutDoctor({
        patientId: p1.patientProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Missing referring doctor',
      });
      refId = seeded.id;
    } else {
      const created = await transport.request<any>('POST', '/referrals', {
        token: adminToken,
        body: {
          patientId: p1.patientProfileId,
          receivingDoctorId: docA.doctorProfileId,
          receivingFacilityId: fac1.id,
          reasonForReferral: 'Missing referring doctor',
        },
      });
      expect(created.status).toBe(201);
      refId = created.data.id;
    }
    registry.referralIds.push(refId);

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: p1.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: refId,
        appointmentDate: '2027-02-02',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const cancelRes = await adapter.cancelAppointment(docA.accessToken, bookRes.data.id, {
      cancellationReason: 'Doctor unavailable',
      returnReferral: true,
    });
    if (cancelRes.status === 200) {
      expect(cancelRes.data.dispatchStatus?.referralReturned).toBe(false);
    } else {
      expect(cancelRes.status).toBe(400);
      const fallbackCancel = await adapter.cancelAppointment(docA.accessToken, bookRes.data.id, {
        cancellationReason: 'Doctor unavailable',
        returnReferral: false,
      });
      expect(fallbackCancel.status).toBe(200);
      expect(fallbackCancel.data.dispatchStatus?.referralReturned).toBe(false);
    }
    expect(cancelRes.rawText).not.toContain('Dr. Sarah Jenkins');
  });

  test('[T3-04] E2E-F5 x E2E-F6: Patient photo/initials and clinical alerts remain strictly isolated between P1 and P2', async () => {
    const b1 = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-03',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    const b2 = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-03',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(b1.status).toBe(201);
    expect(b2.status).toBe(201);
    registry.appointmentIds.push(b1.data.id, b2.data.id);

    const d1 = await adapter.getAppointmentById(docA.accessToken, b1.data.id);
    const d2 = await adapter.getAppointmentById(docA.accessToken, b2.data.id);

    expect(d1.data.patient?.photoUrl).toBe(p1.photoUrl);
    expect(d1.data.patient?.photoUrl).toContain(p1.patientProfileId);
    expect(d1.data.clinicalAlerts.map((a) => a.label)).toEqual(['Latex']);

    expect(d2.data.patient?.photoUrl).toBeNull();
    expect(d2.data.clinicalAlerts.map((a) => a.label)).toEqual(['Shellfish']);
  });

  test('[T3-06] E2E-F8 x E2E-F12: Grant consent -> Doctor A reads 2 records -> Doctor C blocked 403 -> Withdraw -> Doctor A blocked 403', async () => {
    const pSec = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Maya',
      lastName: 'Lin',
      withPhoto: true,
      photoFilename: 't3_06_maya.png',
    });

    const m1 = await transport.request<any>('POST', '/medical-records', {
      token: pSec.accessToken,
      body: {
        title: 'T3-06 Echo',
        category: 'CLINICAL_NOTE',
        clinicalNotes: 'T3-06 Echo notes',
      },
    });
    const m2 = await transport.request<any>('POST', '/medical-records', {
      token: pSec.accessToken,
      body: {
        title: 'T3-06 ECG',
        category: 'CLINICAL_NOTE',
        clinicalNotes: 'T3-06 ECG notes',
      },
    });
    expect(m1.status).toBe(201);
    expect(m2.status).toBe(201);
    registry.recordIds.push(
      { id: m1.data.id, token: pSec.accessToken },
      { id: m2.data.id, token: pSec.accessToken },
    );

    const consent = await transport.request<any>('POST', '/security/consents', {
      token: pSec.accessToken,
      body: {
        patientId: pSec.patientProfileId,
        consentType: 'DATA_SHARING',
        purpose: 'T3-06 pair test',
        authorizedDoctorId: docA.doctorProfileId,
        accessScope: 'ALL',
      },
    });
    expect(consent.status).toBe(201);
    registry.consentIds.push(consent.data.id);

    const book = await transport.request<any>('POST', '/appointments', {
      token: pSec.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-04',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    // Step 1: Doctor A reads appointment (sharedCount=2) and record (200)
    const before = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(before.data.preAuthorizedVaultRecords.sharedCount).toBe(2);
    const docARec = await transport.request('GET', `/medical-records/${m1.data.id}`, {
      token: docA.accessToken,
    });
    expect(docARec.status).toBe(200);

    // Step 2: Doctor C tries record, insurance, photo -> all 403
    const cRec = await transport.request('GET', `/medical-records/${m1.data.id}`, {
      token: docC.accessToken,
    });
    const cIns = await transport.request(
      'GET',
      `/patients/${pSec.patientProfileId}/insurance-cards`,
      { token: docC.accessToken },
    );
    const cPhoto = await transport.request('GET', before.data.patient!.photoUrl!, {
      token: docC.accessToken,
    });
    expect(cRec.status).toBe(403);
    expect(cIns.status).toBe(403);
    expect(cPhoto.status).toBe(403);

    // Step 3: P1 withdraws consent -> 200
    const withdraw = await transport.request(
      'POST',
      `/security/consents/${consent.data.id}/withdraw`,
      { token: pSec.accessToken, body: {} },
    );
    expect(withdraw.status).toBe(200);

    // Step 4: Doctor A immediately loses vault access
    const after = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(after.data.preAuthorizedVaultRecords.sharedCount).toBe(0);
    expect(after.data.preAuthorizedVaultRecords.records).toEqual([]);
    const afterRec = await transport.request('GET', `/medical-records/${m1.data.id}`, {
      token: docA.accessToken,
    });
    expect(afterRec.status).toBe(403);
  });

  test('[T3-09] E2E-F6 x E2E-F8: Patient with Latex alert and 0 shared vault records renders alerts without fabricating vault records', async () => {
    const pMix = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Mix',
      lastName: 'Patient',
      knownAllergies: ['Latex'],
    });
    const book = await transport.request<any>('POST', '/appointments', {
      token: pMix.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-05',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detail.data.clinicalAlerts.map((a) => a.label)).toContain('Latex');
    expect(detail.data.preAuthorizedVaultRecords.sharedCount).toBe(0);
    expect(detail.data.preAuthorizedVaultRecords.records).toEqual([]);
  });

  test('[T3-11] E2E-F3 x E2E-F11: Rescheduled 40-min NY slot updates UTC timestamps and blocks overlap', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-06',
        startTime: '10:00',
        durationMinutes: 40,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const resched = await adapter.rescheduleAppointment(docA.accessToken, book.data.id, {
      appointmentDate: '2027-02-06',
      startTime: '15:00',
      endTime: '15:40',
      durationMinutes: 40,
    });
    expect(resched.status).toBe(200);
    expect(resched.data.durationMinutes).toBe(40);
    expect(resched.data.timezone).toBe('America/New_York');
    expect(resched.data.startAtUtc).toBe('2027-02-06T20:00:00.000Z');

    const conflict = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-06',
        startTime: '15:15',
        durationMinutes: 30,
      },
    });
    expect([400, 409]).toContain(conflict.status);
  });

  test('[T3-12] E2E-F2 x E2E-F8: Referral attachment accessible while vault consent remains 0 (no scope bleed)', async () => {
    const pIso = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Iso',
      lastName: 'Scope',
    });
    const att = await transport.uploadAttachment(
      pIso.accessToken,
      pIso.patientProfileId,
      buildTestPdfBuffer('Referral Only PDF'),
      'att_ref.pdf',
      'application/pdf',
    );
    expect(att.status).toBe(201);

    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: pIso.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Referral scope isolation',
        attachmentIds: [att.data.id],
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const book = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: pIso.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: refRes.data.id,
        appointmentDate: '2027-02-07',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(
      (detail.data.referral?.attachments ?? []).some((a) =>
        String(a.originalName ?? a.fileName ?? '').includes('att_ref.pdf'),
      ),
    ).toBe(true);
    expect(detail.data.preAuthorizedVaultRecords.sharedCount).toBe(0);

    const refAtts = await transport.request<any[]>(
      'GET',
      `/referrals/${refRes.data.id}/attachments`,
      { token: docA.accessToken },
    );
    expect(refAtts.status).toBe(200);
    expect(refAtts.data).toHaveLength(1);
  });

  test('[T3-14] E2E-F7 x E2E-F12: Authorized Doctor A sees P1 insurance & emergency contact while Doctor C gets 403', async () => {
    const pIns = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Ins',
      lastName: 'Auth',
      emergencyContact: { name: 'EC One', relationship: 'Parent', phone: '+12125550155' },
    });
    const cardRes = await transport.request<any>(
      'POST',
      `/patients/${pIns.patientProfileId}/insurance-cards`,
      {
        token: pIns.accessToken,
        body: {
          providerName: 'United E2E',
          policyNumber: 'POL-334455',
          status: 'ACTIVE',
        },
      },
    );
    expect(cardRes.status).toBe(201);
    registry.insuranceCardIds.push({ id: cardRes.data.id, token: pIns.accessToken });

    const book = await transport.request<any>('POST', '/appointments', {
      token: pIns.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-02-08',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detailA = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detailA.status).toBe(200);
    expect(detailA.data.patient?.insuranceSummary?.providerName).toBe('United E2E');
    expect(detailA.data.patient?.emergencyContact?.name).toBe('EC One');

    const cardsA = await transport.request(
      'GET',
      `/patients/${pIns.patientProfileId}/insurance-cards`,
      { token: docA.accessToken },
    );
    expect(cardsA.status).toBe(200);

    const cardsC = await transport.request(
      'GET',
      `/patients/${pIns.patientProfileId}/insurance-cards`,
      { token: docC.accessToken },
    );
    const cardDirectC = await transport.request('GET', `/insurance-cards/${cardRes.data.id}`, {
      token: docC.accessToken,
    });
    expect(cardsC.status).toBe(403);
    expect(cardDirectC.status).toBe(403);
  });
});
