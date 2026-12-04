import { apiClient } from './apiClient';

export type ConsultationTypeValue =
  | 'IN_PERSON'
  | 'VIDEO'
  | 'AUDIO'
  | 'FOLLOW_UP'
  | 'HOME_VISIT'
  | 'PROCEDURE_CONSULT';

export interface ConsultationServiceDTO {
  id: string;
  doctorProfileId: string;
  facilityId?: string;
  facilityName?: string;
  name: string;
  consultationType: ConsultationTypeValue;
  durationMinutes: number;
  price: number;
  currency: string;
  practiceType: string;
  description?: string;
  preparationInstructions?: string;
  isActive: boolean;
  createdAt: string;
  updatedAt: string;
}

export interface UpsertConsultationServicePayload {
  name: string;
  consultationType: ConsultationTypeValue;
  durationMinutes: number;
  price: number;
  currency?: string;
  facilityId?: string;
  description?: string;
  preparationInstructions?: string;
  isActive?: boolean;
}

function unwrap<T>(payload: unknown): T {
  if (payload && typeof payload === 'object' && 'data' in payload) {
    return (payload as { data: T }).data;
  }
  return payload as T;
}

export const consultationServiceApi = {
  async listMyServices(): Promise<ConsultationServiceDTO[]> {
    const res = await apiClient.get<ConsultationServiceDTO[] | { data: ConsultationServiceDTO[] }>(
      '/api/v1/doctors/me/consultation-services',
    );
    const data = unwrap<ConsultationServiceDTO[]>(res.data);
    return Array.isArray(data) ? data : [];
  },

  async createService(payload: UpsertConsultationServicePayload): Promise<ConsultationServiceDTO> {
    const res = await apiClient.post<ConsultationServiceDTO | { data: ConsultationServiceDTO }>(
      '/api/v1/doctors/me/consultation-services',
      payload,
    );
    return unwrap<ConsultationServiceDTO>(res.data);
  },

  async updateService(
    serviceId: string,
    payload: Partial<UpsertConsultationServicePayload>,
  ): Promise<ConsultationServiceDTO> {
    const res = await apiClient.put<ConsultationServiceDTO | { data: ConsultationServiceDTO }>(
      `/api/v1/doctors/me/consultation-services/${serviceId}`,
      payload,
    );
    return unwrap<ConsultationServiceDTO>(res.data);
  },

  async toggleStatus(serviceId: string, isActive: boolean): Promise<ConsultationServiceDTO> {
    const res = await apiClient.patch<ConsultationServiceDTO | { data: ConsultationServiceDTO }>(
      `/api/v1/doctors/me/consultation-services/${serviceId}/status`,
      { isActive },
    );
    return unwrap<ConsultationServiceDTO>(res.data);
  },

  async deleteService(serviceId: string): Promise<{ success: boolean; message: string }> {
    const res = await apiClient.delete<{ success: boolean; message: string }>(
      `/api/v1/doctors/me/consultation-services/${serviceId}`,
    );
    return unwrap<{ success: boolean; message: string }>(res.data);
  },
};
