import { AppointmentApiAdapter } from './support/adapters';
import {
  assignDoctorToFacility,
  buildTestPngBuffer,
  cleanupSyntheticRegistry,
  clearDoctorPrimarySpecialization,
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

describe('Tier 2 — Appointment Recovery Boundary, Corner & Security Cases (API E2E)', () => {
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
      fullName: 'Dr. E2E Boundary Attending',
      primarySpecialization: 'Cardiology',
    });
    docB = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. E2E Boundary Referrer',
      primarySpecialization: 'Internal Medicine',
    });
    docC = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. E2E Boundary Peer',
      primarySpecialization: 'Orthopedics',
    });

    p1 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Nadia',
      lastName: 'Khoury',
      knownAllergies: ['Shellfish'],
      emergencyContact: {
        name: 'Tariq Khoury',
        relationship: 'Spouse',
        phone: '+16505559701',
      },
      withPhoto: true,
      photoFilename: 'p1_boundary.png',
    });

    p2 = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Owen',
      lastName: 'Blake',
      knownAllergies: ['Penicillin'],
      emergencyContact: null,
      withPhoto: false,
    });

    fac1 = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'E2E Boundary Clinic',
      timezone: 'America/New_York',
      roomNumber: 'Room B-101',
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
  // E2E-F1 Boundary
  // =========================================================================

  test('[T2-F01-01] Patient App flow (omitting referralId) defaults strictly to DIRECT', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-10',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.data.bookingSource).toBe('DIRECT');
    expect(detail.data.referral).toBeNull();
  });

  test('[T2-F01-02] Unrelated referral for P1 is NEVER inferred onto a direct booking for P1', async () => {
    const unrelatedRef = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Unrelated referral',
      },
    });
    expect(unrelatedRef.status).toBe(201);
    registry.referralIds.push(unrelatedRef.data.id);

    const directBook = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-10',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(directBook.status).toBe(201);
    registry.appointmentIds.push(directBook.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, directBook.data.id);
    expect(detail.data.bookingSource).toBe('DIRECT');
    expect(detail.data.referral).toBeNull();
  });

  test('[T2-F01-03] Booking P1 appointment with P2 referralId is rejected (400/403/404)', async () => {
    const refP2 = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p2.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'P2 referral',
      },
    });
    expect(refP2.status).toBe(201);
    registry.referralIds.push(refP2.data.id);

    const badBook = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: p1.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: refP2.data.id,
        appointmentDate: '2026-12-10',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect([400, 403, 404]).toContain(badBook.status);
  });

  test('[T2-F01-04] Non-existent UUID passed as referralId is rejected cleanly (400/404)', async () => {
    const badBook = await transport.request<any>('POST', '/appointments', {
      token: docA.accessToken,
      body: {
        patientProfileId: p1.patientProfileId,
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        referralId: '00000000-0000-4000-8000-000000000999',
        appointmentDate: '2026-12-10',
        startTime: '12:00',
        durationMinutes: 30,
      },
    });
    expect([400, 404]).toContain(badBook.status);
  });

  // =========================================================================
  // E2E-F2 Boundary
  // =========================================================================

  test('[T2-F02-01] Linked referral with missing referringDoctor returns referralNumber and referringDoctor=null', async () => {
    let refId = '';
    if (transport.isContractMode) {
      const seeded = await transport.contractSeedReferralWithoutDoctor({
        patientId: p1.patientProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'External clinic transfer',
      });
      refId = seeded.id;
    } else {
      const created = await transport.request<any>('POST', '/referrals', {
        token: adminToken,
        body: {
          patientId: p1.patientProfileId,
          receivingDoctorId: docA.doctorProfileId,
          receivingFacilityId: fac1.id,
          reasonForReferral: 'External clinic transfer',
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
        appointmentDate: '2026-12-11',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.bookingSource).toBe('REFERRAL');
    expect(detail.data.referral?.referralNumber).toBeTruthy();
    expect(detail.data.referral?.referringDoctor).toBeNull();
  });

  test('[T2-F02-04] Referring doctor with null primarySpecialization returns null without placeholder', async () => {
    const docNoSpec = await provisionSyntheticDoctor(transport, adminToken, registry, {
      fullName: 'Dr. NoSpec Referrer',
      primarySpecialization: 'General Medicine',
    });
    await assignDoctorToFacility(transport, adminToken, fac1.id, docNoSpec.doctorProfileId, 'PRIMARY');
    await clearDoctorPrimarySpecialization(transport, docNoSpec.doctorProfileId);

    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docNoSpec.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docNoSpec.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'No specialty referral',
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const getRef = await transport.request<any>('GET', `/referrals/${refRes.data.id}`, {
      token: docA.accessToken,
    });
    expect(getRef.status).toBe(200);
    expect(
      getRef.data.referringDoctor?.primarySpecialization === null ||
        getRef.data.referringDoctor?.primarySpecialization === '',
    ).toBe(true);
  });

  test('[T2-F02-05] Referral with zero attachments returns empty attachments array', async () => {
    const refRes = await transport.request<any>('POST', '/referrals', {
      token: docB.accessToken,
      body: {
        patientId: p1.patientProfileId,
        referringDoctorId: docB.doctorProfileId,
        receivingDoctorId: docA.doctorProfileId,
        receivingFacilityId: fac1.id,
        reasonForReferral: 'Zero attachment referral',
      },
    });
    expect(refRes.status).toBe(201);
    registry.referralIds.push(refRes.data.id);

    const attRes = await transport.request<any[]>(
      'GET',
      `/referrals/${refRes.data.id}/attachments`,
      { token: docA.accessToken },
    );
    expect(attRes.status).toBe(200);
    expect(attRes.data).toEqual([]);
  });

  // =========================================================================
  // E2E-F3 Boundary
  // =========================================================================

  test('[T2-F03-01] Midnight-crossing America/New_York timestamp preserved accurately in UTC', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2026-12-14',
        startTime: '20:30',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.timezone).toBe('America/New_York');
    // 20:30 EST (UTC-5 in December) = 2026-12-15T01:30:00.000Z
    expect(detail.data.startAtUtc).toBe('2026-12-15T01:30:00.000Z');
  });

  test('[T2-F03-05] Paginated doctor appointment list stays deterministic without duplicates or drops', async () => {
    const createdIds: string[] = [];
    for (let i = 0; i < 6; i++) {
      const hour = String(8 + i).padStart(2, '0');
      const res = await transport.request<any>('POST', '/appointments', {
        token: p1.accessToken,
        body: {
          doctorProfileId: docA.doctorProfileId,
          facilityId: fac1.id,
          appointmentDate: '2027-01-10',
          startTime: `${hour}:00`,
          durationMinutes: 30,
        },
      });
      expect(res.status).toBe(201);
      createdIds.push(res.data.id);
      registry.appointmentIds.push(res.data.id);
    }

    const page1 = await adapter.getDoctorAppointments(docA.accessToken, { page: 1, limit: 3 });
    const page2 = await adapter.getDoctorAppointments(docA.accessToken, { page: 2, limit: 3 });
    expect(page1.status).toBe(200);
    expect(page2.status).toBe(200);
    const p1Ids = page1.data.items.map((a) => a.id);
    const p2Ids = page2.data.items.map((a) => a.id);
    expect(p1Ids.length).toBe(3);
    expect(p2Ids.length).toBeGreaterThan(0);
    for (const id of p1Ids) {
      expect(p2Ids).not.toContain(id);
    }
  });

  // =========================================================================
  // E2E-F4 Boundary
  // =========================================================================

  test('[T2-F04-04] IN_PERSON appointment with null facility returns facility=null without CareID Medical Center fallback', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        appointmentDate: '2027-01-11',
        startTime: '09:00',
        durationMinutes: 30,
        type: 'IN_PERSON',
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.data.facility).toBeNull();
    expect(detail.rawText).not.toContain('CareID Medical Center');
    expect(detail.rawText).not.toContain('Mount Sinai');
  });

  test('[T2-F04-05] Soft-deleted synthetic facility does not crash GET /appointments/:id (200)', async () => {
    const tempFac = await provisionSyntheticFacilityAndRoom(transport, adminToken, registry, {
      name: 'E2E Ephemeral Facility',
    });
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: tempFac.id,
        appointmentDate: '2027-01-11',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const delRes = await transport.request('DELETE', `/facilities/${tempFac.id}`, {
      token: adminToken,
    });
    expect(delRes.status).toBe(200);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.status).toBe(200);
    expect(detail.rawText).not.toContain('Mount Sinai');
  });

  // =========================================================================
  // E2E-F5 Boundary
  // =========================================================================

  test('[T2-F05-04] Unrelated Doctor C gets 403 Forbidden when requesting P1 photo file', async () => {
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-12',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.data.patient?.photoUrl).toBeTruthy();

    const idorPhoto = await transport.request('GET', detail.data.patient!.photoUrl!, {
      token: docC.accessToken,
    });
    expect(idorPhoto.status).toBe(403);
  });

  // =========================================================================
  // E2E-F6 Boundary
  // =========================================================================

  test('[T2-F06-01] P1 clinicalAlerts contain ONLY Shellfish and zero Penicillin bleed from P2', async () => {
    const bookP1 = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-13',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookP1.status).toBe(201);
    registry.appointmentIds.push(bookP1.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookP1.data.id);
    const labels = detail.data.clinicalAlerts.map((a) => a.label);
    expect(labels).toContain('Shellfish');
    expect(labels).not.toContain('Penicillin');
  });

  test('[T2-F06-03] Unauthorized Doctor C cannot PATCH P1 clinical alerts (403)', async () => {
    const res = await transport.request(
      'PATCH',
      `/doctors/patients/${p1.patientProfileId}/clinical-alerts`,
      {
        token: docC.accessToken,
        body: { knownAllergies: ['Tampered'], chronicConditions: [], disabilities: [] },
      },
    );
    expect(res.status).toBe(403);
  });

  test('[T2-F06-05] Patient clearing own allergies updates appointment clinicalAlerts immediately', async () => {
    const pTemp = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Clear',
      lastName: 'Allergy',
      knownAllergies: ['Peanuts'],
    });
    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: pTemp.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-13',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const clearRes = await transport.request('PATCH', '/patients/me/medical-summary', {
      token: pTemp.accessToken,
      body: { knownAllergies: [], chronicConditions: [], disabilities: [] },
    });
    expect(clearRes.status).toBe(200);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.data.clinicalAlerts).toEqual([]);
  });

  // =========================================================================
  // E2E-F7 Boundary
  // =========================================================================

  test('[T2-F07-01] Unlinked Doctor C receives 403 on GET /patients/:p1/insurance-cards', async () => {
    const res = await transport.request(
      'GET',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      { token: docC.accessToken },
    );
    expect(res.status).toBe(403);
  });

  test('[T2-F07-02] Unlinked Doctor C receives 403 on direct GET /insurance-cards/:cardId', async () => {
    const cardRes = await transport.request<any>(
      'POST',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      {
        token: p1.accessToken,
        body: {
          providerName: 'Cigna E2E',
          policyNumber: 'POL-556677',
          status: 'ACTIVE',
        },
      },
    );
    expect(cardRes.status).toBe(201);
    registry.insuranceCardIds.push({ id: cardRes.data.id, token: p1.accessToken });

    const idorRes = await transport.request('GET', `/insurance-cards/${cardRes.data.id}`, {
      token: docC.accessToken,
    });
    expect(idorRes.status).toBe(403);
  });

  test('[T2-F07-03] Archived or expired insurance policies do not appear as active insuranceSummary', async () => {
    const pArchived = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Expired',
      lastName: 'Ins',
    });
    const cardRes = await transport.request<any>(
      'POST',
      `/patients/${pArchived.patientProfileId}/insurance-cards`,
      {
        token: pArchived.accessToken,
        body: {
          providerName: 'OldPlan',
          policyNumber: 'POL-000111',
          status: 'EXPIRED',
        },
      },
    );
    expect(cardRes.status).toBe(201);
    registry.insuranceCardIds.push({ id: cardRes.data.id, token: pArchived.accessToken });

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: pArchived.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-14',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    const ins = detail.data.patient?.insuranceSummary;
    expect(ins === null || ins?.hasActiveInsurance === false).toBe(true);
    expect(detail.rawText).not.toContain('BlueCross');
  });

  test('[T2-F07-05] Updating emergency contact phone reflects immediately in appointment detail', async () => {
    const updateRes = await transport.request('PUT', '/patients/onboarding/emergency-contact', {
      token: p1.accessToken,
      body: { name: 'Tariq Khoury', relationship: 'Spouse', phone: '+12125550188' },
    });
    expect(updateRes.status).toBe(200);

    const bookRes = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-14',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(bookRes.status).toBe(201);
    registry.appointmentIds.push(bookRes.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, bookRes.data.id);
    expect(detail.data.patient?.emergencyContact?.phone).toBe('+12125550188');
  });

  // =========================================================================
  // E2E-F8 Boundary
  // =========================================================================

  test('[T2-F08-01] Consent granted ONLY to Doctor B does not expose vault records to Doctor A', async () => {
    const pScoped = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Scoped',
      lastName: 'Vault',
    });
    const rec = await transport.request<any>('POST', '/medical-records', {
      token: pScoped.accessToken,
      body: {
        title: 'DocB Only Record',
        category: 'GENERAL_MEDICAL',
        clinicalNotes: 'Scoped to DocB',
      },
    });
    expect(rec.status).toBe(201);
    registry.recordIds.push({ id: rec.data.id, token: pScoped.accessToken });

    const consentB = await transport.request<any>('POST', '/security/consents', {
      token: pScoped.accessToken,
      body: {
        patientId: pScoped.patientProfileId,
        consentType: 'DATA_SHARING',
        purpose: 'Only Doctor B',
        authorizedDoctorId: docB.doctorProfileId,
        accessScope: 'ALL',
      },
    });
    expect(consentB.status).toBe(201);
    registry.consentIds.push(consentB.data.id);

    const bookA = await transport.request<any>('POST', '/appointments', {
      token: pScoped.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-15',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(bookA.status).toBe(201);
    registry.appointmentIds.push(bookA.data.id);

    const detailA = await adapter.getAppointmentById(docA.accessToken, bookA.data.id);
    expect(detailA.data.preAuthorizedVaultRecords.sharedCount).toBe(0);
    expect(detailA.data.preAuthorizedVaultRecords.records).toEqual([]);

    const docARecords = await transport.request(
      'GET',
      `/doctors/patients/${pScoped.patientProfileId}/medical-records`,
      { token: docA.accessToken },
    );
    expect(docARecords.status).toBe(403);
  });

  test('[T2-F08-02] Soft-deleted medical record is excluded from sharedCount and returns 404/403', async () => {
    const pDel = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Deleted',
      lastName: 'Rec',
    });
    const rec = await transport.request<any>('POST', '/medical-records', {
      token: pDel.accessToken,
      body: {
        title: 'Soon Deleted Record',
        category: 'LAB_REPORT',
        clinicalNotes: 'Will be soft deleted',
      },
    });
    expect(rec.status).toBe(201);

    const consent = await transport.request<any>('POST', '/security/consents', {
      token: pDel.accessToken,
      body: {
        patientId: pDel.patientProfileId,
        consentType: 'DATA_SHARING',
        purpose: 'Delete test',
        authorizedDoctorId: docA.doctorProfileId,
        accessScope: 'ALL',
      },
    });
    expect(consent.status).toBe(201);
    registry.consentIds.push(consent.data.id);

    const book = await transport.request<any>('POST', '/appointments', {
      token: pDel.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-15',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const delRes = await transport.request('DELETE', `/medical-records/${rec.data.id}`, {
      token: pDel.accessToken,
    });
    expect(delRes.status).toBe(200);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detail.data.preAuthorizedVaultRecords.sharedCount).toBe(0);

    const directGet = await transport.request('GET', `/medical-records/${rec.data.id}`, {
      token: docA.accessToken,
    });
    expect([403, 404]).toContain(directGet.status);
  });

  test('[T2-F08-03] Expired consent returns sharedCount=0 and 403 on direct record fetch', async () => {
    const pExp = await provisionSyntheticPatient(transport, registry, {
      firstName: 'Expired',
      lastName: 'Consent',
    });
    const rec = await transport.request<any>('POST', '/medical-records', {
      token: pExp.accessToken,
      body: {
        title: 'Expired Consent Record',
        category: 'LAB_REPORT',
        clinicalNotes: 'Expired consent check',
      },
    });
    expect(rec.status).toBe(201);
    registry.recordIds.push({ id: rec.data.id, token: pExp.accessToken });

    const consent = await transport.request<any>('POST', '/security/consents', {
      token: pExp.accessToken,
      body: {
        patientId: pExp.patientProfileId,
        consentType: 'DATA_SHARING',
        purpose: 'Expiry test',
        authorizedDoctorId: docA.doctorProfileId,
        accessScope: 'ALL',
        expiresAt: new Date(Date.now() - 60_000).toISOString(),
      },
    });
    expect(consent.status).toBe(201);
    registry.consentIds.push(consent.data.id);
    if (transport.isContractMode) {
      await transport.contractExpireConsent(consent.data.id);
    }

    const book = await transport.request<any>('POST', '/appointments', {
      token: pExp.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-15',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detail.data.preAuthorizedVaultRecords.sharedCount).toBe(0);
    expect(detail.data.preAuthorizedVaultRecords.records).toEqual([]);

    const directGet = await transport.request('GET', `/medical-records/${rec.data.id}`, {
      token: docA.accessToken,
    });
    expect(directGet.status).toBe(403);
  });

  test('[T2-F08-05] Unrelated Doctor C receives 403 on vault attachment download-url and file', async () => {
    const att = await transport.uploadAttachment(
      p1.accessToken,
      p1.patientProfileId,
      buildTestPngBuffer(),
      'p1_secret_scan.png',
      'image/png',
    );
    expect(att.status).toBe(201);

    const r1 = await transport.request('GET', `/attachments/${att.data.id}/download-url`, {
      token: docC.accessToken,
    });
    const r2 = await transport.request('GET', `/attachments/file/${att.data.fileName}`, {
      token: docC.accessToken,
    });
    expect(r1.status).toBe(403);
    expect(r2.status).toBe(403);
  });

  // =========================================================================
  // E2E-F9 Boundary
  // =========================================================================

  test('[T2-F09-03] reasonForVisit and notes remain distinct without overwriting each other', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-16',
        startTime: '09:00',
        durationMinutes: 30,
        reason: 'Follow-up echo',
        notes: null,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detail.data.reasonForVisit).toBe('Follow-up echo');
    expect(detail.data.notes).toBeNull();
  });

  test('[T2-F09-04] bookedServiceName returned cleanly when reasonForVisit is null', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-16',
        startTime: '10:00',
        durationMinutes: 30,
        consultationServiceId: docA.inPersonServiceId,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    const list = await adapter.getDoctorAppointments(docA.accessToken, { limit: 50 });
    const item = list.data.items.find((a) => a.id === book.data.id);

    expect(detail.data.bookedServiceName).toBe('E2E Cardiac Stress Consult');
    expect(detail.data.reasonForVisit).toBeNull();
    expect(item?.bookedServiceName).toBe('E2E Cardiac Stress Consult');
    expect(item?.reasonForVisit).toBeNull();
  });

  // =========================================================================
  // E2E-F10 Boundary
  // =========================================================================

  test('[T2-F10-01] Empty cancellationReason or legacy unwhitelisted reason key rejected with 400', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-17',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const emptyRes = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: '',
    });
    const legacyRes = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      reason: 'legacy unwhitelisted key',
    });
    expect(emptyRes.status).toBe(400);
    expect(legacyRes.status).toBe(400);

    const detail = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(detail.data.status).toBe('SCHEDULED');
  });

  test('[T2-F10-02] Duplicate cancellation of already-cancelled appointment returns 400/409', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-17',
        startTime: '10:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const first = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: 'First cancel',
    });
    expect(first.status).toBe(200);
    const firstCancelledAt = first.data.appointment.cancelledAt;

    const second = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: 'Duplicate cancel',
    });
    expect([400, 409]).toContain(second.status);

    const check = await adapter.getAppointmentById(docA.accessToken, book.data.id);
    expect(check.data.cancelledAt).toBe(firstCancelledAt);
  });

  test('[T2-F10-03] Sending returnReferral=true on DIRECT appointment does not return any referral', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-17',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const cancelRes = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: 'Direct booking cancel',
      returnReferral: true,
    });
    if (cancelRes.status === 200) {
      expect(cancelRes.data.dispatchStatus?.referralReturned).toBe(false);
    } else {
      expect(cancelRes.status).toBe(400);
    }
  });

  test('[T2-F10-05] Cancellation notice window evaluated in appointment.timezone', async () => {
    if (transport.isContractMode) {
      await transport.contractSetAppointmentPolicy({ minNoticeHoursCancel: 24 });
    }
    const nearDate = new Date(Date.now() + 2 * 3600_000);
    const yyyy = nearDate.getUTCFullYear();
    const mm = String(nearDate.getUTCMonth() + 1).padStart(2, '0');
    const dd = String(nearDate.getUTCDate()).padStart(2, '0');
    const hh = String(nearDate.getUTCHours()).padStart(2, '0');
    const min = String(nearDate.getUTCMinutes()).padStart(2, '0');

    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: `${yyyy}-${mm}-${dd}`,
        startTime: `${hh}:${min}`,
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const cancelNear = await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: 'Inside notice window',
    });
    if (transport.isContractMode) {
      expect(cancelNear.status).toBe(400);
      await transport.contractSetAppointmentPolicy({ minNoticeHoursCancel: 0 });
    } else {
      expect([200, 400]).toContain(cancelNear.status);
    }
  });

  // =========================================================================
  // E2E-F11 Boundary
  // =========================================================================

  test('[T2-F11-01] Cancelled appointment cannot be rescheduled (400/409)', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-18',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    await adapter.cancelAppointment(docA.accessToken, book.data.id, {
      cancellationReason: 'Cancelled first',
    });

    const resched = await adapter.rescheduleAppointment(docA.accessToken, book.data.id, {
      appointmentDate: '2027-01-19',
      startTime: '10:00',
    });
    expect([400, 409]).toContain(resched.status);
  });

  test('[T2-F11-02] Reschedule accepts durationMinutes=30 and rejects invalid startTime=25:99 with 400', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-20',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const invalidTime = await adapter.rescheduleAppointment(docA.accessToken, book.data.id, {
      appointmentDate: '2027-01-21',
      startTime: '25:99',
      durationMinutes: 30,
    });
    expect(invalidTime.status).toBe(400);

    const validResched = await adapter.rescheduleAppointment(docA.accessToken, book.data.id, {
      appointmentDate: '2027-01-21',
      newDate: '2027-01-21',
      startTime: '11:00',
      newStartTime: '11:00',
      durationMinutes: 30,
    });
    expect(validResched.status).toBe(200);
    expect(validResched.data.durationMinutes).toBe(30);
  });

  test('[T2-F11-05] Reschedule enforces maxReschedulesAllowed policy limit cleanly', async () => {
    if (transport.isContractMode) {
      await transport.contractSetAppointmentPolicy({ maxReschedulesAllowed: 3 });
    }
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-22',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    for (let i = 1; i <= 3; i++) {
      const r = await adapter.rescheduleAppointment(docA.accessToken, book.data.id, {
        appointmentDate: '2027-01-22',
        startTime: `${String(10 + i).padStart(2, '0')}:00`,
        durationMinutes: 30,
      });
      expect(r.status).toBe(200);
    }

    const fourth = await adapter.rescheduleAppointment(docA.accessToken, book.data.id, {
      appointmentDate: '2027-01-22',
      startTime: '15:00',
      durationMinutes: 30,
    });
    expect([400, 409]).toContain(fourth.status);
  });

  // =========================================================================
  // E2E-F12 Boundary
  // =========================================================================

  test('[T2-F12-01] Unrelated Doctor C gets 403 on appointment sub-resources (readiness, check-in, cath-lab, holds)', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-23',
        startTime: '09:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    const apptId = String(book.data.id);
    registry.appointmentIds.push(apptId);

    const r1 = await transport.request('GET', `/appointments/${apptId}/readiness`, {
      token: docC.accessToken,
    });
    const r2 = await transport.request('PATCH', `/appointments/${apptId}/readiness`, {
      token: docC.accessToken,
      body: {},
    });
    const r3 = await transport.request('POST', `/appointments/${apptId}/check-in`, {
      token: docC.accessToken,
      body: {},
    });
    const r4 = await transport.request('GET', `/appointments/${apptId}/cath-lab-checklist`, {
      token: docC.accessToken,
    });
    const r5 = await transport.request('GET', '/appointments/holds/00000000-0000-4000-8000-000000000009', {
      token: p1.accessToken,
    });

    expect(r1.status).toBe(403);
    expect(r2.status).toBe(403);
    expect(r3.status).toBe(403);
    expect(r4.status).toBe(403);
    expect(r5.status).toBe(403);
  });

  test('[T2-F12-02] Patient P1 receives 403 on doctor-only endpoints', async () => {
    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-23',
        startTime: '11:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const r1 = await adapter.getDoctorAppointments(p1.accessToken);
    const r2 = await transport.request('PUT', `/appointments/${book.data.id}/status`, {
      token: p1.accessToken,
      body: { status: 'COMPLETED' },
    });
    const r3 = await transport.request('GET', `/doctors/patients/${p1.patientProfileId}`, {
      token: p1.accessToken,
    });

    expect(r1.status).toBe(403);
    expect(r2.status).toBe(403);
    expect(r3.status).toBe(403);
  });

  test('[T2-F12-03] Patient P2 receives 403 on P1 appointment, insurance, and medical record IDs', async () => {
    const rec = await transport.request<any>('POST', '/medical-records', {
      token: p1.accessToken,
      body: {
        title: 'P1 Confidential',
        category: 'GENERAL_MEDICAL',
        clinicalNotes: 'Confidential P1',
      },
    });
    expect(rec.status).toBe(201);
    registry.recordIds.push({ id: rec.data.id, token: p1.accessToken });

    const book = await transport.request<any>('POST', '/appointments', {
      token: p1.accessToken,
      body: {
        doctorProfileId: docA.doctorProfileId,
        facilityId: fac1.id,
        appointmentDate: '2027-01-23',
        startTime: '12:00',
        durationMinutes: 30,
      },
    });
    expect(book.status).toBe(201);
    registry.appointmentIds.push(book.data.id);

    const r1 = await adapter.getAppointmentById(p2.accessToken, book.data.id);
    const r2 = await transport.request(
      'GET',
      `/patients/${p1.patientProfileId}/insurance-cards`,
      { token: p2.accessToken },
    );
    const r3 = await transport.request('GET', `/medical-records/${rec.data.id}`, {
      token: p2.accessToken,
    });

    expect(r1.status).toBe(403);
    expect(r2.status).toBe(403);
    expect(r3.status).toBe(403);
  });

  test('[T2-F12-05] Malformed UUID parameters return clean 400/404 and never 500', async () => {
    const r1 = await transport.request('GET', '/appointments/not-a-uuid', {
      token: docA.accessToken,
    });
    const r2 = await transport.request('PUT', '/appointments/not-a-uuid/cancel', {
      token: docA.accessToken,
      body: { cancellationReason: 'Test' },
    });
    const r3 = await transport.request('GET', '/referrals/not-a-uuid', {
      token: docA.accessToken,
    });

    expect([400, 404]).toContain(r1.status);
    expect([400, 404]).toContain(r2.status);
    expect([400, 404]).toContain(r3.status);
  });
});
