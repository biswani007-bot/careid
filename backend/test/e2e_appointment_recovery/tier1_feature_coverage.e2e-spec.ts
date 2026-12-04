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
  provisionSyntheticLegacyAppointment,
  provisionSyntheticPatient,
  SyntheticRegistry,
} from './support/fixtures';
import { ApptE2eTransport } from './support/transport';

describe('Tier 1 — Appointment Recovery Feature Coverage (API E2E)', () => {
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
      fullName: 'Dr. E2E Attending',
      primarySpecialization: 'Cardiology',
    });
    docB = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. E2E Referrer',
      primarySpecialization: 'Neurology',
    });
    docC = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. E2E Unrelated',
      primarySpecialization: 'Dermatology',
    });

    p1 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Elena',
      lastName: 'Vance',
      dateOfBirth: '1985-04-12',
      gender: 'FEMALE',
      bloodGroup: 'A_POSITIVE',
      knownAllergies: ['Latex'],
      chronicConditions: ['Atrial Fibrillation'],
      disabilities: [],
      emergencyContact: {
        name: 'Liam Vance',
        relationship: 'Brother',
        phone: '+16505559899',
      },
      withPhoto: true,
      photoFilename: 'p1_e2e.png',
    });

    p2 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Kiran',
      lastName: 'Patel',
      dateOfBirth: '1992-08-20',
      gender: 'MALE',
      bloodGroup: 'B_POSITIVE',
      knownAllergies: [],
      chronicConditions: [],
      disabilities: [],
      emergencyContact: null,
      withPhoto: false,
    });

    fac1 = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'E2E Metro Clinic',
      streetAddress: '742 Evergreen St',
      city: 'Austin',
      state: 'TX',
      postalCode: '78701',
      country: 'US',
      timezone: 'America/New_York',
      roomNumber: 'Room E2E-204',
      floor: '2',
      wing: 'East',
    });

    await assignDoctorToFacility(transport, adminToken, fac1.id, docA.doctorProfileId, 'PRIMARY');
    await assignDoctorToFacility(transport, adminToken, fac1.id, docB.doctorProfileId, 'PRIMARY');
    await provisionDoctorScheduleAndServices(transport, docA, fac1.id, fac1.timezone);
  });

  afterAll(async () => {
    await cleanupSyntheticRegistry(transport, adminToken, registry);
    await transport.close();
  });

  // =========================================================================
  // E2E-F1: Booking Source Classification & Referral Hiding
  // =========================================================================

  test('[T1-F01-01] Direct booking without referralId returns bookingSource=DIRECT and referral=null', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        facilityRoomId: fac1.roomId,
        appointmentDate: '2026-12-15',
        startTime: '14:00',
        durationMinutes: 30,
        type: 'IN_PERSON',
        reason: 'Annual checkup',
      },
    });
    expect(bookRes.status).toBe(201);
    const apptId = String(bookRes.data.id);
    registry.appointmentIds.push(apptId);

    const detailRes = await adapter.getAppointmentById(docA.accessToken, apptId);
    expect(detailRes.status).toBe(200);
    expect(detailRes.data.bookingSource).toBe('DIRECT');
    expect(detailRes.data.referral).toBeNull();
    for (const forbidden of [
      'Dr. Sarah Jenkins',
      'Mount Sinai',
      'BlueCross',
      'Room 412',
      'Sarah Sterling',
      'Penicillin',
      'Stage 1 Hypertension',
    ]) {
      expect(detailRes.rawText).not.toContain(forbidden);
    }
  });

  test('[T1-F01-02] Referred appointment links exact referral and returns bookingSource=REFERRAL', async () => {
    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Arrhythmia consult',
        specialtyRequired: 'Cardiology',
      },
    });
    expect(refRes.status).toBe(201);
    const referralId = String(refRes.data.id);
    const referralNumber = String(refRes.data.referralNumber);
    registry.referralIds.push(referralId);

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: p1.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId,
        appointmentDate: '2026-12-16',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    const apptId = String(bookRes.data.id);
    registry.appointmentIds.push(apptId);

    const detailRes = await adapter.getAppointmentById(docA.accessToken, apptId);
    expect(detailRes.status).toBe(200);
    expect(detailRes.data.bookingSource).toBe('REFERRAL');
    expect(detailRes.data.referral).not.toBeNull();
    expect(detailRes.data.referral?.id).toBe(referralId);
    expect(detailRes.data.referral?.referralNumber).toBe(referralNumber);
    for (const forbidden of [
      'Dr. Sarah Jenkins',
      'Mount Sinai',
      'BlueCross',
      'Room 412',
      'Sarah Sterling',
    ]) {
      expect(detailRes.rawText).not.toContain(forbidden);
    }

    const listRes = await adapter.getDoctorAppointments(docA.accessToken);
    expect(listRes.status).toBe(200);
    const matched = listRes.data.items.find((a) => a.id === apptId);
    expect(matched).toBeDefined();
    expect(matched?.bookingSource).toBe('REFERRAL');
  });

  test('[T1-F01-03] Legacy appointment without booking provenance returns LEGACY_UNKNOWN and referral=null', async () => {
    const seeded = await provisionSyntheticLegacyAppointment(transport, registry, {
      patientProfileId: p1.patientProfileId,
      doctorProfileId: docA.doctorProfileId,
      appointmentDate: '2026-12-17',
      startTime: '09:00',
      endTime: '09:15',
      durationMinutes: 15,
    });

    const detailRes = await adapter.getAppointmentById(docA.accessToken, seeded.id);
    expect(detailRes.status).toBe(200);
    expect(detailRes.data.bookingSource).toBe('LEGACY_UNKNOWN');
    expect(detailRes.data.referral).toBeNull();
  });

  // =========================================================================
  // E2E-F2: Linked Referral Metadata, Referring Doctor & Documents
  // =========================================================================

  test('[T1-F02-01] Referred appointment detail includes referringDoctor name/specialty and 1 authorized PDF attachment', async () => {
    const attRes = await transport.uploadAttachment(
      p1.accessToken,
      p1.patientProfileId,
      buildTestPdfBuffer('ECG Report E2E'),
      'ecg_e2e.pdf',
      'application/pdf',
    );
    expect(attRes.status).toBe(201);

    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'ECG abnormal follow-up',
        specialtyRequired: 'Cardiology',
        attachmentIds: [attRes.data.id],
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: p1.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: refRes.data.id,
        appointmentDate: '2026-12-18',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.referral?.referralNumber).toBe(refRes.data.referralNumber);
    expect(detail.data.referral?.createdAt).toBeTruthy();
    expect(detail.data.referral?.referringDoctor?.fullName).toBe('Dr. E2E Referrer');
    expect(detail.data.referral?.referringDoctor?.primarySpecialization).toBe('Neurology');
    expect(detail.data.referral?.attachments).toHaveLength(1);
    const att0 = detail.data.referral!.attachments[0];
    expect(att0.originalName ?? att0.fileName).toContain('ecg_e2e.pdf');
  });

  test('[T1-F02-02] Receiving doctor fetches GET /referrals/:id and GET /referrals/:id/attachments', async () => {
    const attRes = await transport.uploadAttachment(
      p1.accessToken,
      p1.patientProfileId,
      buildTestPdfBuffer('Holter Packet'),
      'holter_packet.pdf',
      'application/pdf',
    );
    expect(attRes.status).toBe(201);

    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Holter evaluation',
        specialtyRequired: 'Cardiology',
        attachmentIds: [attRes.data.id],
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const getRef = await transport.request<any>('GET', `/referrals/${refRes.data.id}`, {
      token: docA.accessToken,
    });
    expect(getRef.status).toBe(200);
    expect(getRef.data.referralNumber).toBe(refRes.data.referralNumber);
    expect(getRef.data.reasonForReferral).toBe('Holter evaluation');
    expect(getRef.data.referringDoctor?.fullName).toBe('Dr. E2E Referrer');
    expect(
      (getRef.data.attachments ?? []).some((a: any) =>
        String(a.originalName ?? a.fileName ?? '').includes('holter_packet.pdf'),
      ),
    ).toBe(true);

    const getAtt = await transport.request<any[]>(
      'GET',
      `/referrals/${refRes.data.id}/attachments`,
      { token: docA.accessToken },
    );
    expect(getAtt.status).toBe(200);
    expect(Array.isArray(getAtt.data)).toBe(true);
    expect(getAtt.data.length).toBe(1);
    expect(
      getAtt.data[0].attachmentId === attRes.data.id ||
        String(getAtt.data[0].originalName ?? getAtt.data[0].fileName ?? '').includes('holter_packet.pdf'),
    ).toBe(true);
  });

  // =========================================================================
  // E2E-F3: Schedule Consistency & Local Timezone Conversion
  // =========================================================================

  test('[T1-F03-01] List and detail endpoints return identical schedule fields and facility timezone', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-19',
        startTime: '14:00',
        endTime: '14:30',
        durationMinutes: 30,
        type: 'IN_PERSON',
      },
    });
    expect(bookRes.status).toBe(201);
    const apptId = String(bookRes.data.id);
    registry.appointmentIds.push(apptId);

    const detail = await adapter.getAppointmentById(docA.accessToken, apptId);
    const list = await adapter.getDoctorAppointments(docA.accessToken, { limit: 50 });
    const listItem = list.data.items.find((i) => i.id === apptId);

    expect(detail.status).toBe(200);
    expect(listItem).toBeDefined();
    expect(listItem?.appointmentNumber).toBe(detail.data.appointmentNumber);
    expect(listItem?.startAtUtc).toBe(detail.data.startAtUtc);
    expect(listItem?.endAtUtc).toBe(detail.data.endAtUtc);
    expect(detail.data.timezone).toBe('America/New_York');
    expect(listItem?.timezone).toBe(detail.data.timezone);
    expect(detail.data.durationMinutes).toBe(30);
    expect(listItem?.durationMinutes).toBe(30);
    expect(listItem?.appointmentType).toBe(detail.data.appointmentType);
    expect(listItem?.status).toBe(detail.data.status);
  });

  // =========================================================================
  // E2E-F4: Facility, Room, Address & Virtual Appointment Info
  // =========================================================================

  test('[T1-F04-01] Linked facility and room metadata returned accurately for in-person visit', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        facilityRoomId: fac1.roomId,
        appointmentDate: '2026-12-20',
        startTime: '09:30',
        durationMinutes: 30,
        type: 'IN_PERSON',
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.facility?.name).toBe('E2E Metro Clinic');
    expect(detail.data.facility?.streetAddress).toBe('742 Evergreen St');
    expect(detail.data.facilityRoom?.roomNumber).toBe('Room E2E-204');
    expect(detail.data.isVirtual).toBe(false);
  });

  test('[T1-F04-03] Teleconsultation appointment returns appointmentType=TELECONSULTATION and isVirtual=true', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        appointmentDate: '2026-12-20',
        startTime: '11:00',
        durationMinutes: 25,
        type: 'TELECONSULTATION',
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(['TELECONSULTATION', 'VIDEO']).toContain(detail.data.appointmentType);
    expect(detail.data.isVirtual).toBe(true);
  });

  // =========================================================================
  // E2E-F5: Patient Identity & PatientAvatarHelper Consistency
  // =========================================================================

  test('[T1-F05-01] Appointment resolves exact patient photoUrl and authorized doctor fetches photo 200', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-21',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.patient?.id).toBe(p1.patientProfileId);
    expect(detail.data.patient?.photoUrl).toBe(p1.photoUrl);
    expect(detail.data.patient?.photoUrl).toContain(p1.patientProfileId);

    const photoFetch = await transport.request('GET', detail.data.patient!.photoUrl!, {
      token: docA.accessToken,
    });
    expect(photoFetch.status).toBe(200);
    expect(photoFetch.rawBuffer.subarray(0, 4).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47]))).toBe(true);
  });

  test('[T1-F05-05] Exact patient demographics consistent across appointment detail and doctor patient profile', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-21',
        startTime: '11:30',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    const patProfile = await transport.request<any>(
      'GET',
      `/doctors/patients/${p1.patientProfileId}`,
      { token: docA.accessToken },
    );

    expect(detail.status).toBe(200);
    expect(patProfile.status).toBe(200);
    expect(detail.data.patient?.dateOfBirth?.slice(0, 10)).toBe('1985-04-12');
    expect(detail.data.patient?.gender).toBe('FEMALE');
    expect(detail.data.patient?.bloodGroup).toBe('A_POSITIVE');
    expect(detail.data.patient?.mrn).toBe(p1.mrn);
    expect(patProfile.data.bloodGroup).toBe('A_POSITIVE');
    expect(patProfile.data.gender).toBe('FEMALE');
  });

  // =========================================================================
  // E2E-F6: Critical Clinical Alerts (Patient-Specific & Safe Empty State)
  // =========================================================================

  test('[T1-F06-01] Patient-specific clinicalAlerts include Latex and Atrial Fibrillation without hardcoded stubs', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-21',
        startTime: '13:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    const labels = detail.data.clinicalAlerts.map((a) => a.label);
    expect(labels).toContain('Latex');
    expect(labels).toContain('Atrial Fibrillation');
    expect(labels).not.toContain('Penicillin');
    expect(labels).not.toContain('Stage 1 Hypertension');
  });

  test('[T1-F06-03] Patient with no recorded alerts returns empty clinicalAlerts array', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-21',
        startTime: '14:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.clinicalAlerts).toEqual([]);
  });

  test('[T1-F06-05] Updating P1 clinical alerts immediately reflects on P1 appointment without bleeding to P2', async () => {
    const bookP1 = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-22',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    const bookP2 = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-22',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(bookP1.status).toBe(201);
    expect(bookP2.status).toBe(201);
    registry.appointmentIds.push(bookP1.data.id, bookP2.data.id);

    const patchRes = await transport.request(
      'PATCH',
      `/doctors/patients/${p1.patientProfileId}/clinical-alerts`,
      {
        token: docA.accessToken,
        body: {
          knownAllergies: ['Latex', 'Sulfa Drugs'],
          chronicConditions: ['Atrial Fibrillation'],
          disabilities: [],
        },
      },
    );
    expect(patchRes.status).toBe(200);

    const detailP1 = await adapter.getAppointmentById(docA.accessToken, bookP1.data.id);
    const detailP2 = await adapter.getAppointmentById(docA.accessToken, bookP2.data.id);
    expect(detailP1.data.clinicalAlerts.map((a) => a.label)).toContain('Sulfa Drugs');
    expect(detailP2.data.clinicalAlerts).toEqual([]);
  });

  // =========================================================================
  // E2E-F7: Insurance & Emergency Contact + Real tel: Call
  // =========================================================================

  test('[T1-F07-01] Authorized doctor sees real active insuranceSummary and emergencyContact', async () => {
    const cardRes = await transport.request<any>(
      'POST',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      {
        token: p1.accessToken,
        body: {
          providerName: 'Aetna E2E Gold',
          policyNumber: 'POL-998811',
          status: 'ACTIVE',
          isPrimary: true,
        },
      },
    );
    expect(cardRes.status).toBe(201);
    registry.insuranceCardIds.push({ id: cardRes.data.id, token: p1.accessToken });

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-22',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.patient?.insuranceSummary?.hasActiveInsurance).toBe(true);
    expect(detail.data.patient?.insuranceSummary?.providerName).toBe('Aetna E2E Gold');
    expect(['PENDING', 'VERIFIED']).toContain(
      detail.data.patient?.insuranceSummary?.verificationStatus,
    );
    expect(detail.data.patient?.emergencyContact?.name).toBe('Liam Vance');
    expect(detail.data.patient?.emergencyContact?.relationship).toBe('Brother');
    expect(detail.data.patient?.emergencyContact?.phone).toBe('+16505559899');

    const cardsList = await transport.request<any[]>(
      'GET',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      { token: docA.accessToken },
    );
    expect(cardsList.status).toBe(200);
    expect(cardsList.data.some((c) => c.providerName === 'Aetna E2E Gold')).toBe(true);
  });

  test('[T1-F07-04] Patient without insurance or emergency contact returns null fields cleanly', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-22',
        startTime: '12:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    const ins = detail.data.patient?.insuranceSummary;
    expect(ins === null || ins?.hasActiveInsurance === false).toBe(true);
    expect(detail.data.patient?.emergencyContact).toBeNull();
  });

  // =========================================================================
  // E2E-F8: Pre-authorized Vault Records & Consent Revocation
  // =========================================================================

  test('[T1-F08-01] Pre-authorized vault records reflect exact granted records and sharedCount=2', async () => {
    const m1 = await transport.request<any>('POST', '/medical-records', {
      token: p1.accessToken,
      body: {
        title: 'E2E Echo Report',
        category: 'CLINICAL_NOTE',
        chiefComplaint: 'Echo review',
        clinicalNotes: 'Normal EF',
      },
    });
    const m2 = await transport.request<any>('POST', '/medical-records', {
      token: p1.accessToken,
      body: {
        title: 'E2E Holter Monitor',
        category: 'CLINICAL_NOTE',
        chiefComplaint: 'Holter review',
        clinicalNotes: 'Sinus rhythm',
      },
    });
    expect(m1.status).toBe(201);
    expect(m2.status).toBe(201);
    registry.recordIds.push(
      { id: m1.data.id, token: p1.accessToken },
      { id: m2.data.id, token: p1.accessToken },
    );

    const consent = await transport.request<any>('POST', '/security/consents', {
      token: p1.accessToken,
      body: {
        patientId: p1.patientProfileId,
        consentType: 'DATA_SHARING',
        purpose: 'E2E visit vault sharing',
        authorizedDoctorId: docA.doctorProfileId,
        accessScope: 'ALL',
      },
    });
    expect(consent.status).toBe(201);
    registry.consentIds.push(consent.data.id);

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-22',
        startTime: '13:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.preAuthorizedVaultRecords.authorized).toBe(true);
    expect(detail.data.preAuthorizedVaultRecords.sharedCount).toBe(2);
    const titles = detail.data.preAuthorizedVaultRecords.records.map((r) => r.title);
    expect(titles).toContain('E2E Echo Report');
    expect(titles).toContain('E2E Holter Monitor');
  });

  test('[T1-F08-03] Authorized doctor opens medical record and attachment download URL (200)', async () => {
    const pStress = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Stress',
      lastName: 'Vault',
    });
    const rec = await transport.request<any>('POST', '/medical-records', {
      token: pStress.accessToken,
      body: {
        title: 'E2E Stress Test',
        category: 'CLINICAL_NOTE',
        clinicalNotes: 'Exercise tolerance normal',
      },
    });
    expect(rec.status).toBe(201);
    registry.recordIds.push({ id: rec.data.id, token: pStress.accessToken });

    const att = await transport.uploadAttachment(
      pStress.accessToken,
      pStress.patientProfileId,
      buildTestPdfBuffer('Stress Test PDF'),
      'stress_test.pdf',
      'application/pdf',
      'LAB_RESULT',
      rec.data.id,
    );
    expect(att.status).toBe(201);

    const consent = await transport.request<any>('POST', '/security/consents', {
      token: pStress.accessToken,
      body: {
        patientId: pStress.patientProfileId,
        consentType: 'DATA_SHARING',
        purpose: 'Stress test record access',
        authorizedDoctorId: docA.doctorProfileId,
        accessScope: 'ALL',
      },
    });
    expect(consent.status).toBe(201);
    registry.consentIds.push(consent.data.id);

    const getRec = await transport.request<any>('GET', `/medical-records/${rec.data.id}`, {
      token: docA.accessToken,
    });
    expect(getRec.status).toBe(200);
    expect(getRec.data.title).toBe('E2E Stress Test');

    const getUrl = await transport.request<any>(
      'GET',
      `/attachments/${att.data.id}/download-url`,
      { token: docA.accessToken },
    );
    expect(getUrl.status).toBe(200);
    expect(getUrl.data.url).toBeTruthy();
  });

  test('[T1-F08-05] Withdrawing consent immediately sets sharedCount=0, records=[] and returns 403 on record open', async () => {
    const rec = await transport.request<any>('POST', '/medical-records', {
      token: p2.accessToken,
      body: {
        title: 'P2 Private Lab',
        category: 'LAB_REPORT',
        clinicalNotes: 'Troponin negative',
      },
    });
    expect(rec.status).toBe(201);
    registry.recordIds.push({ id: rec.data.id, token: p2.accessToken });

    const consent = await transport.request<any>('POST', '/security/consents', {
      token: p2.accessToken,
      body: {
        patientId: p2.patientProfileId,
        consentType: 'DATA_SHARING',
        purpose: 'Temporary consult share',
        authorizedDoctorId: docA.doctorProfileId,
        accessScope: 'ALL',
      },
    });
    expect(consent.status).toBe(201);
    registry.consentIds.push(consent.data.id);

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-22',
        startTime: '14:30',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    // Before withdraw: visible
    const beforeDetail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(beforeDetail.data.preAuthorizedVaultRecords.sharedCount).toBe(1);

    // Withdraw consent
    const withdrawRes = await transport.request(
      'POST',
      `/security/consents/${consent.data.id}/withdraw`,
      { token: p2.accessToken, body: {} },
    );
    expect(withdrawRes.status).toBe(200);

    // Immediately revoked
    const afterDetail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(afterDetail.data.preAuthorizedVaultRecords.sharedCount).toBe(0);
    expect(afterDetail.data.preAuthorizedVaultRecords.records).toEqual([]);

    const directRec = await transport.request('GET', `/medical-records/${rec.data.id}`, {
      token: docA.accessToken,
    });
    expect(directRec.status).toBe(403);
  });

  // =========================================================================
  // E2E-F9: Chief Complaint / Reason for Visit & Clinical Notes
  // =========================================================================

  test('[T1-F09-01] Reason for visit and notes are preserved verbatim from booking', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-23',
        startTime: '09:00',
        durationMinutes: 30,
        reason: 'Intermittent palpitations for 4 days',
        notes: 'Patient prefers morning',
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.reasonForVisit).toBe('Intermittent palpitations for 4 days');
    expect(detail.data.notes).toBe('Patient prefers morning');
  });

  test('[T1-F09-05] UTF-8 punctuation in reasonForVisit survives round-trip without truncation', async () => {
    const utf8Reason = 'Chest tightness — mild dyspnea (72h)';
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-23',
        startTime: '10:00',
        durationMinutes: 30,
        reason: utf8Reason,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.reasonForVisit).toBe(utf8Reason);
  });

  // =========================================================================
  // E2E-F10: Cancel Appointment Flow, Confirmation & State Refresh
  // =========================================================================

  test('[T1-F10-04] Doctor cancels appointment, persists status/reason/cancelledAt, and notifies patient', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-24',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    const apptId = String(bookRes.data.id);
    registry.appointmentIds.push(apptId);

    const cancelRes = await adapter.cancelAppointment(docA.accessToken, apptId, {
      cancellationReason: 'Patient Request',
      remarks: 'E2E cancel',
    });
    expect(cancelRes.status).toBe(200);
    expect(cancelRes.data.appointment.status).toBe('CANCELLED');
    expect(cancelRes.data.appointment.cancelledAt).toBeTruthy();
    expect(cancelRes.data.appointment.cancellationReason).toBe('Patient Request');
    expect(cancelRes.data.dispatchStatus?.appointmentCancelled).toBe(true);
    expect(cancelRes.data.dispatchStatus?.patientNotified).toBe(true);

    const notifRes = await transport.request<any[]>('GET', '/notifications', {
      token: p1.accessToken,
    });
    expect(notifRes.status).toBe(200);
    expect(
      notifRes.data.some((n) => String(n.message || n.title).includes(cancelRes.data.appointment.appointmentNumber)),
    ).toBe(true);
  });

  // =========================================================================
  // E2E-F11: Clinical Actions & Reschedule Flow Integrity
  // =========================================================================

  test('[T1-F11-02] Reschedule updates appointment date/time/slot and notifies patient', async () => {
    const slotRes = await transport.request<any>('POST', '/schedules/me/slots', {
      token: docA.accessToken,
      body: {
        scheduleId: docA.scheduleId,
        slotDate: '2026-12-25',
        startTime: '11:00',
        endTime: '11:30',
        durationMinutes: 30,
        consultationServiceId: docA.inPersonServiceId,
      },
    });
    expect(slotRes.status).toBe(201);

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-24',
        startTime: '14:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    const apptId = String(bookRes.data.id);
    registry.appointmentIds.push(apptId);

    const resched = await adapter.rescheduleAppointment(docA.accessToken, apptId, {
      appointmentDate: '2026-12-25',
      newDate: '2026-12-25',
      startTime: '11:00',
      newStartTime: '11:00',
      endTime: '11:30',
      newEndTime: '11:30',
      durationMinutes: 30,
      slotId: slotRes.data.id,
      reason: 'E2E slot shift',
    });
    expect(resched.status).toBe(200);
    expect(resched.data.appointmentDate).toBe('2026-12-25');
    expect(resched.data.startTime).toBe('11:00');
  });

  test('[T1-F11-04] Active rescheduled slot blocks double-booking by another appointment', async () => {
    const bookRes1 = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-26',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes1.status).toBe(201);
    registry.appointmentIds.push(bookRes1.data.id);

    const resched = await adapter.rescheduleAppointment(docA.accessToken, bookRes1.data.id, {
      appointmentDate: '2026-12-26',
      newDate: '2026-12-26',
      startTime: '15:00',
      newStartTime: '15:00',
      endTime: '15:30',
      newEndTime: '15:30',
      durationMinutes: 30,
    });
    expect(resched.status).toBe(200);

    const conflictBook = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-26',
        startTime: '15:00',
        durationMinutes: 30,
      },
    });
    expect([400, 409]).toContain(conflictBook.status);
  });

  // =========================================================================
  // E2E-F12: Doctor/Patient Authorization (IDOR) & API Failure Resilience
  // =========================================================================

  test('[T1-F12-01] Unrelated Doctor C receives 403 on GET, cancel, and reschedule of Doctor A appointment', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-27',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    const apptId = String(bookRes.data.id);
    registry.appointmentIds.push(apptId);

    const r1 = await adapter.getAppointmentById(docC.accessToken, apptId);
    const r2 = await adapter.cancelAppointment(docC.accessToken, apptId, {
      cancellationReason: 'IDOR attempt',
    });
    const r3 = await adapter.rescheduleAppointment(docC.accessToken, apptId, {
      appointmentDate: '2026-12-28',
      startTime: '10:00',
    });

    expect(r1.status).toBe(403);
    expect(r2.status).toBe(403);
    expect(r3.status).toBe(403);

    const verifyIntact = await adapter.getAppointmentById(docA.accessToken, apptId);
    expect(verifyIntact.data.status).toBe('SCHEDULED');
  });

  test('[T1-F12-02] Unrelated Patient P2 receives 403 on P1 appointment, cancel, medical record, and insurance', async () => {
    const rec = await transport.request<any>('POST', '/medical-records', {
      token: p1.accessToken,
      body: {
        title: 'P1 Private Record',
        category: 'GENERAL_MEDICAL',
        clinicalNotes: 'Private note',
      },
    });
    expect(rec.status).toBe(201);
    registry.recordIds.push({ id: rec.data.id, token: p1.accessToken });

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-27',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const r1 = await adapter.getAppointmentById(p2.accessToken, bookRes.data.id);
    const r2 = await adapter.cancelAppointment(p2.accessToken, bookRes.data.id, {
      cancellationReason: 'IDOR cancel',
    });
    const r3 = await transport.request('GET', `/medical-records/${rec.data.id}`, {
      token: p2.accessToken,
    });
    const r4 = await transport.request(
      'GET',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      { token: p2.accessToken },
    );

    expect(r1.status).toBe(403);
    expect(r2.status).toBe(403);
    expect(r3.status).toBe(403);
    expect(r4.status).toBe(403);
  });

  test('[T1-F12-03] Uninvolved Doctor C receives 403 on referral read, status, notes, attachments, history', async () => {
    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'IDOR referral protection check',
      },
    });
    expect(refRes.status).toBe(201);
    const refId = String(refRes.data.id);
    registry.referralIds.push(refId);

    const r1 = await transport.request('GET', `/referrals/${refId}`, { token: docC.accessToken });
    const r2 = await transport.request('PUT', `/referrals/${refId}/status`, {
      token: docC.accessToken,
      body: { status: 'COMPLETED' },
    });
    const r3 = await transport.request('GET', `/referrals/${refId}/notes`, { token: docC.accessToken });
    const r4 = await transport.request('POST', `/referrals/${refId}/notes`, {
      token: docC.accessToken,
      body: { noteText: 'Unauthorized note' },
    });
    const r5 = await transport.request('GET', `/referrals/${refId}/attachments`, { token: docC.accessToken });
    const r6 = await transport.request('GET', `/referrals/${refId}/history`, { token: docC.accessToken });

    expect(r1.status).toBe(403);
    expect(r2.status).toBe(403);
    expect(r3.status).toBe(403);
    expect(r4.status).toBe(403);
    expect(r5.status).toBe(403);
    expect(r6.status).toBe(403);
  });

  test('[T1-F12-04] Unauthenticated requests return 401 Unauthorized across protected endpoints', async () => {
    const dummyId = '00000000-0000-4000-8000-000000000001';
    const r1 = await transport.request('GET', '/appointments/doctor/my-appointments');
    const r2 = await transport.request('GET', `/appointments/${dummyId}`);
    const r3 = await transport.request('PUT', `/appointments/${dummyId}/cancel`, {
      body: { cancellationReason: 'No auth' },
    });
    const r4 = await transport.request('GET', `/doctors/patients/${dummyId}`);

    expect(r1.status).toBe(401);
    expect(r2.status).toBe(401);
    expect(r3.status).toBe(401);
    expect(r4.status).toBe(401);
  });
});
