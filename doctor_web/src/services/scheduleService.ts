import { apiClient } from './apiClient';

export interface WorkingHoursItem {
  id?: string;
  dayOfWeek: number; // 0=Sunday, 1=Monday, ..., 6=Saturday
  sessionType?: string;
  startTime: string; // '09:00'
  endTime: string;   // '17:00'
  breakStart?: string;
  breakEnd?: string;
  isEnabled?: boolean;
}

export interface ScheduleFullDTO {
  id: string;
  ownerType: 'DOCTOR' | 'STAFF' | 'FACILITY' | 'DEPARTMENT';
  doctorProfileId?: string;
  facilityId?: string;
  title: string;
  timezone: string;
  slotDurationMinutes: number;
  bufferMinutes: number;
  maxPatientsPerSlot: number;
  effectiveFrom: string;
  effectiveTo?: string;
  isActive: boolean;
  notes?: string;
  workingHours: WorkingHoursItem[];
  exceptions?: Array<{
    id: string;
    exceptionType: string;
    reason: string;
    fromDate: string;
    toDate: string;
    isAllDay: boolean;
  }>;
}

export interface CreateSchedulePayload {
  ownerType: string;
  doctorProfileId?: string;
  facilityId?: string;
  title: string;
  timezone: string;
  slotDurationMinutes: number;
  bufferMinutes: number;
  maxPatientsPerSlot: number;
  effectiveFrom: string;
  effectiveTo?: string;
  isActive?: boolean;
  notes?: string;
  workingHours: WorkingHoursItem[];
}

export interface SlotConsultationServiceSummary {
  id: string;
  name: string;
  consultationType: string;
  durationMinutes: number;
  price: number;
  currency: string;
}

export interface GeneratedSlotDTO {
  id: string;
  scheduleId?: string;
  slotDate: string;
  startTime: string;
  endTime: string;
  durationMinutes?: number;
  status: 'AVAILABLE' | 'BOOKED' | 'HELD' | 'BLOCKED' | 'CANCELLED' | 'HOLIDAY' | 'LEAVE' | 'EXCEPTION';
  statusReason?: string;
  source?: 'GENERATED' | 'MANUAL';
  consultationServiceId?: string | null;
  consultationService?: SlotConsultationServiceSummary | null;
  notes?: string | null;
  timezone?: string;
  currentBookings?: number;
  slotMode?: 'FIXED_SLOT' | 'CONSULTATION_WINDOW';
  maxCapacity?: number;
  bookedCount?: number;
  remainingCapacity?: number;
  delayMinutes?: number;
  queueStatus?: 'NOT_STARTED' | 'ACTIVE' | 'PAUSED' | 'COMPLETED';
  isAvailable?: boolean;
}

export interface GenerateSlotsResultDTO {
  generated: number;
  skipped: number;
  conflicts: number;
  slots: GeneratedSlotDTO[];
}

export interface MySlotsResponseDTO {
  scheduleId: string | null;
  hasActiveSchedule: boolean;
  timezone: string;
  slots: GeneratedSlotDTO[];
}

export interface CreateManualSlotPayload {
  scheduleId?: string;
  slotDate: string;
  startTime: string;
  endTime?: string;
  durationMinutes?: number;
  consultationServiceId: string;
  status?: 'AVAILABLE' | 'BLOCKED';
  notes?: string;
  slotMode?: 'FIXED_SLOT' | 'CONSULTATION_WINDOW';
  maxCapacity?: number;
}

export const scheduleService = {
  /**
   * List schedules, optionally filtered by doctor or facility
   */
  async listSchedules(params?: { doctorProfileId?: string; facilityId?: string }): Promise<ScheduleFullDTO[]> {
    const query = new URLSearchParams();
    if (params?.doctorProfileId) query.append('doctorProfileId', params.doctorProfileId);
    if (params?.facilityId) query.append('facilityId', params.facilityId);
    const qs = query.toString();
    const res = await apiClient.get<ScheduleFullDTO[] | { data: ScheduleFullDTO[] }>(
      `/api/v1/schedules${qs ? `?${qs}` : ''}`
    );
    const payload = res.data;
    if (Array.isArray(payload)) return payload;
    if (payload && typeof payload === 'object' && 'data' in payload && Array.isArray((payload as { data: ScheduleFullDTO[] }).data)) {
      return (payload as { data: ScheduleFullDTO[] }).data;
    }
    return [];
  },

  /**
   * Get schedule details by ID
   */
  async getScheduleById(id: string): Promise<ScheduleFullDTO> {
    const res = await apiClient.get<ScheduleFullDTO | { data: ScheduleFullDTO }>(
      `/api/v1/schedules/${encodeURIComponent(id)}`
    );
    const payload = res.data;
    if (payload && typeof payload === 'object' && 'data' in payload && (payload as { data: ScheduleFullDTO }).data) {
      return (payload as { data: ScheduleFullDTO }).data;
    }
    return payload as ScheduleFullDTO;
  },

  /**
   * Create a schedule profile
   */
  async createSchedule(payload: CreateSchedulePayload): Promise<ScheduleFullDTO> {
    const res = await apiClient.post<ScheduleFullDTO | { data: ScheduleFullDTO }>(
      '/api/v1/schedules',
      payload
    );
    const data = res.data;
    return (data && typeof data === 'object' && 'data' in data && (data as { data: ScheduleFullDTO }).data)
      ? (data as { data: ScheduleFullDTO }).data
      : (data as ScheduleFullDTO);
  },

  /**
   * Update an existing schedule profile and working hours
   */
  async updateSchedule(id: string, payload: Partial<CreateSchedulePayload>): Promise<ScheduleFullDTO> {
    const res = await apiClient.put<ScheduleFullDTO | { data: ScheduleFullDTO }>(
      `/api/v1/schedules/${encodeURIComponent(id)}`,
      payload
    );
    const data = res.data;
    return (data && typeof data === 'object' && 'data' in data && (data as { data: ScheduleFullDTO }).data)
      ? (data as { data: ScheduleFullDTO }).data
      : (data as ScheduleFullDTO);
  },

  /**
   * Trigger slot generation engine for a date range
   */
  async generateSlots(id: string, payload: { fromDate: string; toDate: string }): Promise<GenerateSlotsResultDTO> {
    const res = await apiClient.post<any>(
      `/api/v1/schedules/${encodeURIComponent(id)}/generate-slots`,
      payload
    );
    const outer = res.data;
    const inner = outer && typeof outer === 'object' && 'data' in outer ? outer.data : outer;
    if (Array.isArray(inner)) {
      return { generated: inner.length, skipped: 0, conflicts: 0, slots: inner };
    }
    const slots = Array.isArray(inner?.slots) ? inner.slots : [];
    return {
      generated: Number(inner?.generated ?? slots.length),
      skipped: Number(inner?.skipped ?? 0),
      conflicts: Number(inner?.conflicts ?? 0),
      slots,
    };
  },

  /**
   * List authenticated doctor's manual and generated slots
   */
  async listMySlots(params?: {
    fromDate?: string;
    toDate?: string;
    status?: string;
    source?: string;
    scheduleId?: string;
  }): Promise<MySlotsResponseDTO> {
    const query = new URLSearchParams();
    if (params?.fromDate) query.append('fromDate', params.fromDate);
    if (params?.toDate) query.append('toDate', params.toDate);
    if (params?.status) query.append('status', params.status);
    if (params?.source) query.append('source', params.source);
    if (params?.scheduleId) query.append('scheduleId', params.scheduleId);
    const qs = query.toString();
    const res = await apiClient.get<any>(`/api/v1/schedules/me/slots${qs ? `?${qs}` : ''}`);
    const outer = res.data;
    const inner = outer && typeof outer === 'object' && 'data' in outer ? outer.data : outer;
    return {
      scheduleId: inner?.scheduleId ?? null,
      hasActiveSchedule: Boolean(inner?.hasActiveSchedule),
      timezone: inner?.timezone || 'UTC',
      slots: Array.isArray(inner?.slots) ? inner.slots : [],
    };
  },

  /**
   * Create a manual appointment slot
   */
  async createManualSlot(payload: CreateManualSlotPayload): Promise<GeneratedSlotDTO> {
    const res = await apiClient.post<any>('/api/v1/schedules/me/slots', payload);
    const outer = res.data;
    return outer && typeof outer === 'object' && 'data' in outer ? outer.data : outer;
  },

  /**
   * Edit an eligible unbooked slot
   */
  async updateManualSlot(slotId: string, payload: Partial<CreateManualSlotPayload>): Promise<GeneratedSlotDTO> {
    const res = await apiClient.patch<any>(`/api/v1/schedules/me/slots/${encodeURIComponent(slotId)}`, payload);
    const outer = res.data;
    return outer && typeof outer === 'object' && 'data' in outer ? outer.data : outer;
  },

  /**
   * Soft-cancel an eligible unbooked slot
   */
  async cancelManualSlot(slotId: string, reason?: string): Promise<{ id: string; status: string; message?: string }> {
    const qs = reason ? `?reason=${encodeURIComponent(reason)}` : '';
    const res = await apiClient.delete<any>(`/api/v1/schedules/me/slots/${encodeURIComponent(slotId)}${qs}`);
    const outer = res.data;
    return outer && typeof outer === 'object' && 'data' in outer ? outer.data : outer;
  },

  /**
   * Get generated slots in a date range
   */
  async getSlots(id: string, fromDate: string, toDate: string): Promise<GeneratedSlotDTO[]> {
    const query = new URLSearchParams({ fromDate, toDate });
    const res = await apiClient.get<GeneratedSlotDTO[] | { data: GeneratedSlotDTO[] }>(
      `/api/v1/schedules/${encodeURIComponent(id)}/slots?${query.toString()}`
    );
    const payload = res.data;
    if (Array.isArray(payload)) return payload;
    if (payload && typeof payload === 'object' && 'data' in payload && Array.isArray((payload as { data: GeneratedSlotDTO[] }).data)) {
      return (payload as { data: GeneratedSlotDTO[] }).data;
    }
    return [];
  },

  /**
   * Block a schedule for time-off / emergency
   */
  async blockSchedule(id: string, payload: {
    exceptionType?: string;
    reason: string;
    fromDate: string;
    toDate: string;
    isAllDay?: boolean;
    startTime?: string;
    endTime?: string;
  }): Promise<ScheduleFullDTO> {
    const res = await apiClient.post<ScheduleFullDTO | { data: ScheduleFullDTO }>(
      `/api/v1/schedules/${encodeURIComponent(id)}/block`,
      payload
    );
    const data = res.data;
    return (data && typeof data === 'object' && 'data' in data && (data as { data: ScheduleFullDTO }).data)
      ? (data as { data: ScheduleFullDTO }).data
      : (data as ScheduleFullDTO);
  },
};
