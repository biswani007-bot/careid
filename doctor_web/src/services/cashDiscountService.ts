import { apiClient } from './apiClient';

export interface CashDiscountRequestItem {
  id: string;
  requestNumber: string;
  status: string;
  paymentPreference: 'FULL_PAYMENT' | 'FINANCING';
  referencePrice: number;
  currency: string;
  approvedDiscountPercent?: number | null;
  approvedDiscountAmount?: number | null;
  finalPayableAmount?: number | null;
  counterOfferDiscountPercent?: number | null;
  counterOfferDiscountAmount?: number | null;
  counterOfferFinalAmount?: number | null;
  counterOfferNotes?: string | null;
  patientNotes?: string | null;
  doctorNotes?: string | null;
  rejectionReason?: string | null;
  createdAt: string;
  patient?: { id: string; fullName: string; phoneNumber?: string; email?: string } | null;
  facility?: { id: string; name: string; city?: string; state?: string } | null;
  procedure?: { id: string; code: string; name: string; category?: string } | null;
  doctor?: { id: string; fullName: string; primarySpecialization?: string } | null;
  financingPackage?: {
    id: string;
    name: string;
    provider: string;
    apr: number;
    tenureMonths?: number[];
  } | null;
  facilityPolicy?: {
    supervisorApprovalRequiredThresholdPercent?: number;
    maxDiscountCeilingPercent?: number;
  };
  auditTrail?: Array<{
    action: string;
    actorRole: string;
    timestamp: string;
    details: string;
  }>;
}

function unwrap<T>(res: any): T {
  if (res?.data?.data !== undefined) return res.data.data as T;
  return res?.data as T;
}

export const cashDiscountService = {
  async listDoctorRequests(status?: string): Promise<CashDiscountRequestItem[]> {
    const query =
      status && status !== 'ALL' ? `?status=${encodeURIComponent(status)}` : '';
    const res = await apiClient.get(`/api/v1/doctors/cash-discount-requests${query}`);
    const data = unwrap<CashDiscountRequestItem[]>(res);
    return Array.isArray(data) ? data : [];
  },

  async getRequestById(id: string): Promise<CashDiscountRequestItem> {
    const res = await apiClient.get(`/api/v1/doctors/cash-discount-requests/${id}`);
    return unwrap<CashDiscountRequestItem>(res);
  },

  async approve(
    id: string,
    payload: {
      approvedDiscountPercent?: number;
      approvedDiscountAmount?: number;
      doctorNotes?: string;
    },
  ): Promise<CashDiscountRequestItem> {
    const res = await apiClient.post(
      `/api/v1/doctors/cash-discount-requests/${id}/approve`,
      payload,
    );
    return unwrap<CashDiscountRequestItem>(res);
  },

  async reject(
    id: string,
    payload: { rejectionReason: string; doctorNotes?: string },
  ): Promise<CashDiscountRequestItem> {
    const res = await apiClient.post(
      `/api/v1/doctors/cash-discount-requests/${id}/reject`,
      payload,
    );
    return unwrap<CashDiscountRequestItem>(res);
  },

  async counterOffer(
    id: string,
    payload: {
      counterOfferDiscountPercent?: number;
      counterOfferDiscountAmount?: number;
      counterOfferNotes: string;
    },
  ): Promise<CashDiscountRequestItem> {
    const res = await apiClient.post(
      `/api/v1/doctors/cash-discount-requests/${id}/counter-offer`,
      payload,
    );
    return unwrap<CashDiscountRequestItem>(res);
  },
};
