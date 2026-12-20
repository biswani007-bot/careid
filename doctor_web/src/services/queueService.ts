import { apiClient } from './apiClient';

export interface QueueEntryDTO {
  appointmentId: string;
  queueNumber: number;
  currentPosition: number;
  patientName: string;
  status: string;
  visitCategory: string;
  priorityLevel: string;
  isPositionLocked: boolean;
  etaStartUtc: string | null;
  etaEndUtc: string | null;
  extendsBeyondWindow?: boolean;
}

export interface QueuePriorityPolicy {
  enableSeniorPriority?: boolean;
  enableAccessibilityPriority?: boolean;
  enableFollowUpOptimization?: boolean;
  seniorAgeThreshold?: number;
  maxStarvationDisplacements?: number;
}

export interface QueueSessionDTO {
  slotId: string;
  slotDate: string;
  startTime: string;
  endTime: string;
  timezone: string;
  slotMode: string;
  maxCapacity: number;
  bookedCount: number;
  remainingCapacity: number;
  delayMinutes: number;
  queueStatus: string;
  queueMode?: 'MANUAL' | 'AUTONOMOUS';
  queueVersion: number;
  priorityPolicy?: QueuePriorityPolicy;
  entries: QueueEntryDTO[];
}

export interface QueuePredictionDTO {
  predictedDurationMinutes: number;
  confidenceRangeMinutes: { lower: number; upper: number };
  predictionSource: string;
  modelVersion: string;
  sampleCount: number;
  lifecycleStatus?: string;
}

export interface QueueOptimizationDTO {
  source: string;
  queueVersion: number;
  changedCount: number;
  confidenceMinutes: number;
  warnings: string[];
  recommendedOrder: Array<{
    appointmentId: string;
    queueNumber: number;
    fromPosition: number;
    toPosition: number;
    reasonCode: string;
  }>;
}

export interface QueueAuditEventDTO {
  id: string;
  action: string;
  reason?: string | null;
  performedBy?: string | null;
  createdAt: string;
}

const unwrap = <T>(raw: any): T =>
  raw && typeof raw === 'object' && 'data' in raw ? (raw.data as T) : (raw as T);

export const queueService = {
  async getSession(slotId: string): Promise<QueueSessionDTO> {
    const res = await apiClient.get<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}`);
    return unwrap<QueueSessionDTO>(res.data);
  },
  async getPredictionStatus(slotId: string): Promise<QueuePredictionDTO> {
    const res = await apiClient.get<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/prediction-status`);
    return unwrap<QueuePredictionDTO>(res.data);
  },
  async getAudit(slotId: string): Promise<QueueAuditEventDTO[]> {
    const res = await apiClient.get<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/audit`);
    const data = unwrap<QueueAuditEventDTO[]>(res.data);
    return Array.isArray(data) ? data : [];
  },
  async setState(slotId: string, queueStatus: 'ACTIVE' | 'PAUSED' | 'COMPLETED') {
    const res = await apiClient.patch<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/state`, { queueStatus });
    return unwrap<QueueSessionDTO>(res.data);
  },
  async setDelay(slotId: string, delayMinutes: number) {
    const res = await apiClient.patch<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/delay`, { delayMinutes });
    return unwrap<QueueSessionDTO>(res.data);
  },
  async updatePolicy(
    slotId: string,
    payload: {
      queueMode: 'MANUAL' | 'AUTONOMOUS';
      enableSeniorPriority: boolean;
      enableAccessibilityPriority: boolean;
      enableFollowUpOptimization: boolean;
    },
  ) {
    const res = await apiClient.patch<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/policy`, payload);
    return unwrap<QueueSessionDTO>(res.data);
  },
  async previewOptimization(slotId: string): Promise<QueueOptimizationDTO> {
    const res = await apiClient.get<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/optimization`);
    return unwrap<QueueOptimizationDTO>(res.data);
  },
  async applyOptimization(slotId: string, expectedQueueVersion: number, orderedAppointmentIds: string[]) {
    const res = await apiClient.post<any>(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/optimization/apply`, {
      expectedQueueVersion,
      orderedAppointmentIds,
    });
    return unwrap<QueueSessionDTO>(res.data);
  },
  async checkIn(slotId: string, appointmentId: string) {
    await apiClient.post(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/entries/${encodeURIComponent(appointmentId)}/check-in`);
  },
  async startConsultation(slotId: string, appointmentId: string) {
    await apiClient.post(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/entries/${encodeURIComponent(appointmentId)}/start`);
  },
  async completeConsultation(slotId: string, appointmentId: string) {
    await apiClient.post(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/entries/${encodeURIComponent(appointmentId)}/complete`);
  },
  async setLock(slotId: string, appointmentId: string, isLocked: boolean) {
    await apiClient.patch(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/entries/${encodeURIComponent(appointmentId)}/lock`, { isLocked });
  },
  async setPriority(slotId: string, appointmentId: string, priorityLevel: 'ROUTINE' | 'DOCTOR_PRIORITY') {
    await apiClient.patch(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/entries/${encodeURIComponent(appointmentId)}/priority`, { priorityLevel });
  },
  async reorder(slotId: string, appointmentId: string, newPosition: number) {
    await apiClient.patch(`/api/v1/queue/sessions/${encodeURIComponent(slotId)}/entries/${encodeURIComponent(appointmentId)}/reorder`, { newPosition });
  },
};
