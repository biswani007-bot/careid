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

describe('Tier 4 — Real-World Clinical Workflows (API E2E)', () => {
  const transport = new ApptE2eTransport();
  const adapter = new AppointmentApiAdapter(transport);
  const registry: SyntheticRegistry = createRegistry();

  let adminToken = '';
  let docA: DoctorSession;
  let docB: DoctorSession;
  let docC: DoctorSession;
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
      fullName: 'Dr. E2E Unrelated Peer',
      primarySpecialization: 'Orthopedics',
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
    });

    await assignDoctorToFacility(transport, adminToken, fac1.id, docA.doctorProfileId, 'PRIMARY');
    await assignDoctorToFacility(transport, adminToken, fac1.id, docB.doctorProfileId, 'PRIMARY');
    await provisionDoctorScheduleAndServices(transport, docA, fac1.id, fac1.timezone);
  });

  afterAll(async () => {
    await cleanupSyntheticRegistry(transport, adminToken, registry);
    await transport.close();
  });

  test('[T4-01] Direct self-booked consultation, vault sharing, emergency call contact & consent revocation', async () => {
    const p1: PatientSession = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Elena',
      lastName: 'Vance',
      knownAllergies: ['Latex'],
      emergencyContact: {
        name: 'Liam Vance',
        relationship: 'Brother',
        phone: '+12125550199',
      },
      withPhoto: true,
      photoFilename: 't4_01_elena.png',
    });

    const card = await transport.request<any>(
      'POST',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      {
        token: p1.accessToken,
        body: {
          providerName: 'Aetna E2E',
          policyNumber: 'POL-401001',
          status: 'ACTIVE',
        },
      },
    );
    expect(card.status).toBe(201);
    registry.insuranceCardIds.push({ id: card.data.id, token: p1.accessToken });

    const m1 = await transport.request<any>('POST', '/medical-records', {
      token: p1.accessToken,
      body: {
        title: 'T4-01 Echo Report',
        category: 'CLINICAL_NOTE',
        clinicalNotes: 'T4-01 Echo notes',
      },
    });
    const m2 = await transport.request<any>('POST', '/medical-records', {
      token: p1.accessToken,
      body: {
        title: 'T4-01 ECG Strip',
        category: 'CLINICAL_NOTE',
        clinicalNotes: 'T4-01 ECG notes',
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
        purpose: 'T4-01 workflow',
        authorizedDoctorId: docA.doctorProfileId,
        accessScope: 'ALL',
      },
    });
    expect(consent.status).toBe(201);
    registry.consentIds.push(consent.data.id);

    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        facilityRoomId: fac1.roomId,
        appointmentDate: '2027-03-01',
        startTime: '09:30',
        durationMinutes: 30,
        type: 'IN_PERSON',
        reason: 'Shortness of breath on exertion',
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detail1 = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detail1.status).toBe(200);
    expect(detail1.data.bookingSource).toBe('DIRECT');
    expect(detail1.data.referral).toBeNull();
    expect(detail1.data.facility?.name).toBe('E2E Metro Clinic');
    expect(detail1.data.facilityRoom?.roomNumber).toBe('Room E2E-204');
    expect(detail1.data.clinicalAlerts.map((a) => a.label)).toContain('Latex');
    expect(detail1.data.patient?.insuranceSummary?.providerName).toBe('Aetna E2E');
    expect(detail1.data.patient?.emergencyContact?.phone).toBe('+12125550199');
    expect(detail1.data.reasonForVisit).toBe('Shortness of breath on exertion');
    expect(detail1.data.preAuthorizedVaultRecords.sharedCount).toBe(2);

    const openM1 = await transport.request('GET', `/medical-records/${m1.data.id}`, {
      token: docA.accessToken,
    });
    expect(openM1.status).toBe(200);

    // P1 withdraws consent
    const withdraw = await transport.request(
      'POST',
      `/security/consents/${consent.data.id}/withdraw`,
      { token: p1.accessToken, body: {} },
    );
    expect(withdraw.status).toBe(200);

    const detailAfter = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detailAfter.data.preAuthorizedVaultRecords.sharedCount).toBe(0);
    expect(detailAfter.data.preAuthorizedVaultRecords.records).toEqual([]);

    const deniedM1 = await transport.request('GET', `/medical-records/${m1.data.id}`, {
      token: docA.accessToken,
    });
    expect(deniedM1.status).toBe(403);
  });

  test('[T4-02] Specialist referral intake, packet inspection, cancel with referral return & duplicate block', async () => {
    const p2 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Kiran',
      lastName: 'Patel',
      knownAllergies: [],
      emergencyContact: null,
      withPhoto: false,
    });

    const att = await transport.uploadAttachment(
      p2.accessToken,
      p2.patientProfileId,
      buildTestPdfBuffer('T4-02 Referral Packet'),
      't4_02_neuro_packet.pdf',
      'application/pdf',
    );
    expect(att.status).toBe(201);

    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p2.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Syncope workup',
        specialtyRequired: 'Cardiology',
        attachmentIds: [att.data.id],
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const book = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: p2.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: refRes.data.id,
        appointmentDate: '2027-03-02',
        startTime: '10:00',
        durationMinutes: 40,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detail.data.bookingSource).toBe('REFERRAL');
    expect(detail.data.referral?.referringDoctor?.fullName).toBe('Dr. E2E Referrer');
    expect(detail.data.referral?.attachments).toHaveLength(1);
    expect(detail.data.clinicalAlerts).toEqual([]);
    expect(detail.data.patient?.insuranceSummary).toBeNull();
    expect(detail.data.preAuthorizedVaultRecords.sharedCount).toBe(0);

    const cancelRes = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: 'Physician Availability / Emergency',
      remarks: 'Attending emergency ICU consult',
      returnReferral: true,
    });
    expect(cancelRes.status).toBe(200);
    expect(cancelRes.data.appointment.status).toBe('CANCELLED');
    expect(cancelRes.data.dispatchStatus?.patientNotified).toBe(true);
    expect(cancelRes.data.dispatchStatus?.referralReturned).toBe(true);

    const p2Notifs = await transport.request<any[]>('GET', '/notifications', {
      token: p2.accessToken,
    });
    expect(p2Notifs.status).toBe(200);
    expect(p2Notifs.data.length).toBeGreaterThan(0);

    const dupCancel = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: 'Duplicate attempt',
    });
    expect([400, 409]).toContain(dupCancel.status);
  });

  test('[T4-03] Teleconsultation reschedule & double-booking prevention', async () => {
    const p1 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Tele',
      lastName: 'Patient',
    });
    const p2 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Tele',
      lastName: 'Contender',
    });

    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        appointmentDate: '2027-03-03',
        startTime: '10:00',
        durationMinutes: 25,
        type: 'TELECONSULTATION',
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const sNew = await transport.request<any>('POST', '/schedules/me/slots', {
      token: docA.accessToken,
      body: {
        scheduleId: docA.scheduleId,
        slotDate: '2027-03-04',
        startTime: '14:00',
        endTime: '14:25',
        durationMinutes: 25,
        consultationServiceId: docA.videoServiceId,
      },
    });
    expect(sNew.status).toBe(201);

    const resched = await adapter.rescheduleAppointment(docA.accessToken, book.data.id, {
      appointmentDate: '2027-03-04',
      startTime: '14:00',
      endTime: '14:25',
      durationMinutes: 25,
      slotId: sNew.data.id,
      reason: 'Teleconsult slot adjustment',
    });
    expect(resched.status).toBe(200);
    expect(resched.data.isVirtual).toBe(true);

    // Second patient attempts to double-book S_NEW
    const doubleBook = await transport.request<any>('POST', '/appointments', {
      token: p2.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        appointmentDate: '2027-03-04',
        startTime: '14:00',
        durationMinutes: 25,
        slotId: sNew.data.id,
        type: 'TELECONSULTATION',
      },
    });
    expect([400, 409]).toContain(doubleBook.status);

    const notifs = await transport.request<any[]>('GET', '/notifications', {
      token: p1.accessToken,
    });
    expect(notifs.status).toBe(200);
    expect(notifs.data.length).toBeGreaterThan(0);
  });

  test('[T4-04] Multi-actor cross-tenant security & IDOR sweep (100% 403 cross-actor, 401 unauthenticated)', async () => {
    const p1 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Sec',
      lastName: 'Target',
      withPhoto: true,
      photoFilename: 't4_04_sec.png',
    });
    const p2 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Sec',
      lastName: 'Attacker',
    });

    const card = await transport.request<any>(
      'POST',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      {
        token: p1.accessToken,
        body: {
          providerName: 'GuardIns',
          policyNumber: 'POL-777888',
          status: 'ACTIVE',
        },
      },
    );
    expect(card.status).toBe(201);
    registry.insuranceCardIds.push({ id: card.data.id, token: p1.accessToken });

    const rec = await transport.request<any>('POST', '/medical-records', {
      token: p1.accessToken,
      body: {
        title: 'T4-04 Confidential',
        category: 'GENERAL_MEDICAL',
        clinicalNotes: 'T4-04 confidential notes',
      },
    });
    expect(rec.status).toBe(201);
    registry.recordIds.push({ id: rec.data.id, token: p1.accessToken });

    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Protected referral',
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: refRes.data.id,
        appointmentDate: '2027-03-05',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    const a1Id = String(book.data.id);
    registry.appointmentIds.push(a1Id);

    const a1Detail = await adapter.getAppointmentById(docA.accessToken, a1Id);
    const photoUrl = a1Detail.data.patient!.photoUrl!;

    const crossDoctorProbes = await Promise.all([
      adapter.getAppointmentById(docC.accessToken, a1Id),
      adapter.cancelAppointment(docC.accessToken, a1Id, { cancellationReason: 'IDOR' }),
      adapter.rescheduleAppointment(docC.accessToken, a1Id, {
        appointmentDate: '2027-03-06',
        startTime: '10:00',
      }),
      transport.request('GET', `/appointments/${a1Id}/readiness`, { token: docC.accessToken }),
      transport.request('GET', `/appointments/${a1Id}/cath-lab-checklist`, { token: docC.accessToken }),
      transport.request('GET', `/patients/${p1.patientProfileId}/insurance-cards`, { token: docC.accessToken }),
      transport.request('GET', photoUrl, { token: docC.accessToken }),
      transport.request('PATCH', `/doctors/patients/${p1.patientProfileId}/clinical-alerts`, {
        token: docC.accessToken,
        body: { knownAllergies: ['Fake'] },
      }),
      transport.request('GET', `/medical-records/${rec.data.id}`, { token: docC.accessToken }),
      transport.request('GET', `/referrals/${refRes.data.id}`, { token: docC.accessToken }),
      transport.request('PUT', `/referrals/${refRes.data.id}/status`, {
        token: docC.accessToken,
        body: { status: 'COMPLETED' },
      }),
      transport.request('GET', `/referrals/${refRes.data.id}/notes`, { token: docC.accessToken }),
      transport.request('GET', `/referrals/${refRes.data.id}/attachments`, { token: docC.accessToken }),
      transport.request('GET', `/referrals/${refRes.data.id}/history`, { token: docC.accessToken }),
    ]);

    for (const probe of crossDoctorProbes) {
      expect(probe.status).toBe(403);
    }

    const crossPatientProbes = await Promise.all([
      adapter.getAppointmentById(p2.accessToken, a1Id),
      transport.request('GET', `/medical-records/${rec.data.id}`, { token: p2.accessToken }),
      transport.request('GET', `/patients/${p1.patientProfileId}/insurance-cards`, { token: p2.accessToken }),
    ]);
    for (const probe of crossPatientProbes) {
      expect(probe.status).toBe(403);
    }

    const unauthProbes = await Promise.all([
      transport.request('GET', `/appointments/${a1Id}`),
      transport.request('GET', `/medical-records/${rec.data.id}`),
      transport.request('GET', `/referrals/${refRes.data.id}`),
    ]);
    for (const probe of unauthProbes) {
      expect(probe.status).toBe(401);
    }

    // Confirm zero mutations occurred
    const checkIntact = await adapter.getAppointmentById(docA.accessToken, a1Id);
    expect(checkIntact.data.status).toBe('SCHEDULED');
  });

  test('[T4-05] Legacy appointment & missing referringDoctor metadata resilience', async () => {
    const pLeg = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Legacy',
      lastName: 'Patient',
      knownAllergies: [],
      emergencyContact: null,
      withPhoto: false,
    });

    const leg = await provisionSyntheticLegacyAppointment(transport, registry, {
      patientProfileId: pLeg.patientProfileId,
      doctorProfileId: docA.doctorProfileId,
      appointmentDate: '2027-03-10',
      startTime: '09:00',
      endTime: '09:15',
      durationMinutes: 15,
    });
    const legId = leg.id;

    let noDocRefId = '';
    if (transport.isContractMode) {
      const noDoc = await transport.contractSeedReferralWithoutDoctor({
        patientId: pLeg.patientProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Legacy external transfer',
      });
      noDocRefId = noDoc.id;
    } else {
      const created = await transport.request<any>('POST', '/referrals', {
        token: adminToken,
        body: {
          patientId: pLeg.patientProfileId,
          receivingDoctorId: docA.doctorProfileId,
          receivingFacilityId: fac1.id,
          reasonForReferral: 'Legacy external transfer',
        },
      });
      expect(created.status).toBe(201);
      noDocRefId = created.data.id;
    }
    registry.referralIds.push(noDocRefId);

    const legDetail = await adapter.getAppointmentById(docA.accessToken, legId);
    expect(legDetail.status).toBe(200);
    expect(legDetail.data.bookingSource).toBe('LEGACY_UNKNOWN');
    expect(legDetail.data.referral).toBeNull();
    expect(legDetail.data.facility).toBeNull();
    expect(legDetail.data.clinicalAlerts).toEqual([]);
    expect(legDetail.data.preAuthorizedVaultRecords.sharedCount).toBe(0);

    const bookNoDoc = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: pLeg.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: noDocRefId,
        appointmentDate: '2027-03-11',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(bookNoDoc.status).toBe(201);
    registry.appointmentIds.push(bookNoDoc.data.id);

    const noDocDetail = await adapter.getAppointmentById(docA.accessToken, bookNoDoc.data.id);
    expect(noDocDetail.status).toBe(200);
    expect(noDocDetail.data.bookingSource).toBe('REFERRAL');
    expect(noDocDetail.data.referral?.referringDoctor).toBeNull();
  });
});
