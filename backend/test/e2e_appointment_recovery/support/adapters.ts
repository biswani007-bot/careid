import { ApptE2eTransport, HttpResponse } from './transport';

export interface NormalizedAppointmentPayload {
  id: string;
  appointmentNumber: string;
  status: string;
  appointmentType: string;
  appointmentDate: string;
  startTime: string;
  endTime: string | null;
  startAtUtc: string | null;
  endAtUtc: string | null;
  timezone: string;
  durationMinutes: number | null;
  reasonForVisit: string | null;
  notes: string | null;
  bookedServiceName: string | null;
  cancellationReason: string | null;
  cancelledAt: string | null;
  bookingSource: string;
  referral: {
    id: string;
    referralNumber: string;
    status: string;
    urgency: string | null;
    reasonForReferral: string | null;
    specialtyRequired: string | null;
    createdAt: string;
    returnedAt: string | null;
    returnReason: string | null;
    referringDoctor: {
      id: string;
      fullName: string;
      primarySpecialization: string | null;
    } | null;
    attachments: Array<{
      id: string;
      fileName: string;
      originalName?: string | null;
      fileType?: string | null;
      mimeType?: string | null;
    }>;
  } | null;
  facility: {
    id: string;
    name: string;
    streetAddress: string | null;
    city: string | null;
    state: string | null;
    postalCode: string | null;
    country: string | null;
    phone: string | null;
    timezone: string | null;
  } | null;
  facilityRoom: {
    id: string;
    roomNumber: string;
    floor: string | null;
    wing: string | null;
    roomType: string | null;
  } | null;
  isVirtual: boolean;
  patient: {
    id: string;
    userId: string;
    mrn: string | null;
    firstName: string | null;
    lastName: string | null;
    fullName: string | null;
    dateOfBirth: string | null;
    age: number | null;
    gender: string | null;
    bloodGroup: string | null;
    photoUrl: string | null;
    emergencyContact: {
      name: string;
      relationship: string | null;
      phone: string | null;
    } | null;
    insuranceSummary: {
      hasActiveInsurance: boolean;
      providerName: string | null;
      policyNumberMasked: string | null;
      verificationStatus: string | null;
    } | null;
  } | null;
  clinicalAlerts: Array<{
    category: string;
    severity: string;
    label: string;
    source: string;
  }>;
  preAuthorizedVaultRecords: {
    authorized: boolean;
    sharedCount: number;
    records: Array<{
      id: string;
      title: string;
      recordType: string;
      recordedAt: string;
      summary: string | null;
      attachmentCount: number;
    }>;
  };
}

/**
 * Abstracts minor route & envelope variances across M1 recovery revisions
 * (e.g., `/appointments/my/doctor` vs `/appointments/doctor/my-appointments`).
 */
export class AppointmentApiAdapter {
  private resolvedDoctorListPath: string | null = null;

  constructor(private readonly transport: ApptE2eTransport) {}

  async getDoctorAppointments(
    doctorToken: string,
    query: { page?: number; limit?: number; status?: string } = {},
  ): Promise<HttpResponse<{ items: NormalizedAppointmentPayload[]; total?: number; meta?: any }>> {
    const qs = new URLSearchParams();
    if (query.page !== undefined) qs.set('page', String(query.page));
    if (query.limit !== undefined) qs.set('limit', String(query.limit));
    if (query.status !== undefined) qs.set('status', query.status);
    const suffix = qs.toString() ? `?${qs.toString()}` : '';

    const candidatePaths = this.resolvedDoctorListPath
      ? [this.resolvedDoctorListPath]
      : ['/appointments/my/doctor', '/appointments/doctor/my-appointments'];

    let lastRes: HttpResponse<any> | null = null;
    for (const base of candidatePaths) {
      const res = await this.transport.request<any>('GET', `${base}${suffix}`, {
        token: doctorToken,
      });
      lastRes = res;
      if (res.status !== 404) {
        this.resolvedDoctorListPath = base;
        break;
      }
    }

    const res = lastRes!;
    const rawData = res.data;
    const rawList: any[] = Array.isArray(rawData)
      ? rawData
      : Array.isArray(rawData?.items)
        ? rawData.items
        : Array.isArray(rawData?.appointments)
          ? rawData.appointments
          : Array.isArray(rawData?.data)
            ? rawData.data
            : [];

    return {
      ...res,
      data: {
        items: rawList.map((item) => this.normalizeAppointment(item)),
        total: rawData?.total ?? rawData?.meta?.total ?? rawList.length,
        meta: rawData?.meta,
      },
    };
  }

  async getAppointmentById(
    token: string,
    appointmentId: string,
  ): Promise<HttpResponse<NormalizedAppointmentPayload>> {
    const res = await this.transport.request<any>('GET', `/appointments/${appointmentId}`, {
      token,
    });
    return {
      ...res,
      data:
        res.status >= 200 && res.status < 300 && res.data && typeof res.data === 'object'
          ? this.normalizeAppointment(res.data)
          : (res.data as NormalizedAppointmentPayload),
    };
  }

  async cancelAppointment(
    token: string,
    appointmentId: string,
    payload: Record<string, unknown>,
  ): Promise<
    HttpResponse<{
      appointment: NormalizedAppointmentPayload;
      dispatchStatus?: {
        appointmentCancelled: boolean;
        slotReleased: boolean;
        patientNotified: boolean;
        referralReturned: boolean;
        returnedReferralId?: string;
        notificationsSent: string[];
      };
    }>
  > {
    const res = await this.transport.request<any>('PUT', `/appointments/${appointmentId}/cancel`, {
      token,
      body: payload,
    });
    if (res.status >= 200 && res.status < 300 && res.data) {
      const apptObj = res.data.appointment ?? res.data;
      return {
        ...res,
        data: {
          appointment: this.normalizeAppointment(apptObj),
          dispatchStatus: res.data.dispatchStatus,
        },
      };
    }
    return res;
  }

  async rescheduleAppointment(
    token: string,
    appointmentId: string,
    payload: {
      appointmentDate?: string;
      newDate?: string;
      startTime?: string;
      newStartTime?: string;
      endTime?: string;
      newEndTime?: string;
      slotId?: string;
      durationMinutes?: number;
      reason?: string;
    },
  ): Promise<HttpResponse<NormalizedAppointmentPayload>> {
    const body: Record<string, unknown> = {
      appointmentDate: payload.appointmentDate ?? payload.newDate,
      startTime: payload.startTime ?? payload.newStartTime,
    };
    if (payload.endTime ?? payload.newEndTime) {
      body.endTime = payload.endTime ?? payload.newEndTime;
    }
    if (payload.slotId) body.slotId = payload.slotId;
    if (payload.durationMinutes !== undefined) body.durationMinutes = payload.durationMinutes;
    if (payload.reason !== undefined) body.reason = payload.reason;

    let res = await this.transport.request<any>(
      'PUT',
      `/appointments/${appointmentId}/reschedule`,
      { token, body },
    );

    // Fallback if live endpoint strictly accepts newDate/newStartTime instead of appointmentDate/startTime
    if (res.status === 400 && payload.newDate && payload.newStartTime) {
      const altBody: Record<string, unknown> = {
        newDate: payload.newDate,
        newStartTime: payload.newStartTime,
        ...(payload.newEndTime ? { newEndTime: payload.newEndTime } : {}),
        ...(payload.slotId ? { slotId: payload.slotId } : {}),
        ...(payload.durationMinutes !== undefined ? { durationMinutes: payload.durationMinutes } : {}),
        ...(payload.reason !== undefined ? { reason: payload.reason } : {}),
      };
      const retry = await this.transport.request<any>(
        'PUT',
        `/appointments/${appointmentId}/reschedule`,
        { token, body: altBody },
      );
      if (retry.status < 400) {
        res = retry;
      }
    }

    return {
      ...res,
      data:
        res.status >= 200 && res.status < 300 && res.data
          ? this.normalizeAppointment(res.data.appointment ?? res.data)
          : (res.data as NormalizedAppointmentPayload),
    };
  }

  normalizeAppointment(raw: any): NormalizedAppointmentPayload {
    const patientRaw = raw.patient ?? raw.patientProfile ?? null;
    const appointmentType = String(raw.appointmentType ?? raw.type ?? 'IN_PERSON');
    const isVirtual =
      typeof raw.isVirtual === 'boolean'
        ? raw.isVirtual
        : appointmentType === 'VIDEO' || appointmentType === 'TELECONSULTATION';

    const alertsRaw = Array.isArray(raw.clinicalAlerts) ? raw.clinicalAlerts : [];
    const vaultRaw = raw.preAuthorizedVaultRecords ?? raw.vaultRecords ?? null;

    return {
      id: String(raw.id ?? ''),
      appointmentNumber: String(raw.appointmentNumber ?? raw.id ?? ''),
      status: String(raw.status ?? ''),
      appointmentType,
      appointmentDate: String(raw.appointmentDate ?? '').slice(0, 10),
      startTime: String(raw.startTime ?? ''),
      endTime: raw.endTime ?? null,
      startAtUtc: raw.startAtUtc ?? null,
      endAtUtc: raw.endAtUtc ?? null,
      timezone: String(raw.timezone ?? 'UTC'),
      durationMinutes:
        typeof raw.durationMinutes === 'number' ? raw.durationMinutes : null,
      reasonForVisit:
        raw.reasonForVisit !== undefined ? raw.reasonForVisit : (raw.reason ?? null),
      notes: raw.notes ?? null,
      bookedServiceName:
        raw.bookedServiceName ?? raw.consultationService?.name ?? null,
      cancellationReason: raw.cancellationReason ?? null,
      cancelledAt: raw.cancelledAt ?? null,
      bookingSource: String(raw.bookingSource ?? 'LEGACY_UNKNOWN'),
      referral: raw.referral
        ? {
            id: String(raw.referral.id),
            referralNumber: String(raw.referral.referralNumber ?? ''),
            status: String(raw.referral.status ?? ''),
            urgency: raw.referral.urgency ?? null,
            reasonForReferral: raw.referral.reasonForReferral ?? null,
            specialtyRequired: raw.referral.specialtyRequired ?? null,
            createdAt: String(raw.referral.createdAt ?? ''),
            returnedAt: raw.referral.returnedAt ?? null,
            returnReason: raw.referral.returnReason ?? null,
            referringDoctor: raw.referral.referringDoctor
              ? {
                  id: String(raw.referral.referringDoctor.id),
                  fullName: String(raw.referral.referringDoctor.fullName),
                  primarySpecialization:
                    raw.referral.referringDoctor.primarySpecialization ?? null,
                }
              : null,
            attachments: Array.isArray(raw.referral.attachments)
              ? raw.referral.attachments
              : [],
          }
        : null,
      facility: raw.facility
        ? {
            id: String(raw.facility.id),
            name: String(raw.facility.name),
            streetAddress: raw.facility.streetAddress ?? raw.facility.address ?? null,
            city: raw.facility.city ?? null,
            state: raw.facility.state ?? null,
            postalCode: raw.facility.postalCode ?? raw.facility.pinCode ?? null,
            country: raw.facility.country ?? null,
            phone: raw.facility.phone ?? null,
            timezone: raw.facility.timezone ?? null,
          }
        : null,
      facilityRoom: raw.facilityRoom
        ? {
            id: String(raw.facilityRoom.id),
            roomNumber: String(raw.facilityRoom.roomNumber),
            floor: raw.facilityRoom.floor ?? null,
            wing: raw.facilityRoom.wing ?? null,
            roomType: raw.facilityRoom.roomType ?? raw.facilityRoom.roomCategory ?? null,
          }
        : null,
      isVirtual,
      patient: patientRaw
        ? {
            id: String(patientRaw.id ?? ''),
            userId: String(patientRaw.userId ?? patientRaw.user?.id ?? ''),
            mrn: patientRaw.mrn ?? patientRaw.careId ?? patientRaw.patientNumber ?? null,
            firstName: patientRaw.firstName ?? null,
            lastName: patientRaw.lastName ?? null,
            fullName:
              patientRaw.fullName ??
              ([patientRaw.firstName, patientRaw.lastName].filter(Boolean).join(' ').trim() ||
                null),
            dateOfBirth: patientRaw.dateOfBirth ?? null,
            age: typeof patientRaw.age === 'number' ? patientRaw.age : null,
            gender: patientRaw.gender ?? null,
            bloodGroup: patientRaw.bloodGroup ?? null,
            photoUrl: patientRaw.photoUrl ?? null,
            emergencyContact: patientRaw.emergencyContact ?? null,
            insuranceSummary: patientRaw.insuranceSummary ?? null,
          }
        : null,
      clinicalAlerts: alertsRaw,
      preAuthorizedVaultRecords: vaultRaw
        ? {
            authorized: Boolean(vaultRaw.authorized),
            sharedCount: Number(vaultRaw.sharedCount ?? 0),
            records: Array.isArray(vaultRaw.records)
              ? vaultRaw.records.map((r: any) => ({
                  id: String(r.id ?? ''),
                  title: String(r.title ?? ''),
                  recordType: String(r.recordType ?? r.category ?? 'GENERAL_MEDICAL'),
                  recordedAt: String(r.recordedAt ?? r.createdAt ?? ''),
                  summary: r.summary ?? r.clinicalNotes ?? r.chiefComplaint ?? null,
                  attachmentCount:
                    typeof r.attachmentCount === 'number'
                      ? r.attachmentCount
                      : Array.isArray(r.attachments)
                        ? r.attachments.length
                        : 0,
                }))
              : [],
          }
        : {
            authorized: false,
            sharedCount: 0,
            records: [],
          },
    };
  }
}
