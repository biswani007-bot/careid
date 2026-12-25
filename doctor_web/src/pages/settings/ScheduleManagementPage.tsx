import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
import { 
  Calendar, Clock, AlertCircle, AlertTriangle, CheckCircle2, 
  Save, RefreshCw, Shield, Sparkles, Filter, Plus, Edit3, Trash2, Eye, X
} from 'lucide-react';
import { useAuth } from '@/context/AuthContext';
import { scheduleService, ScheduleFullDTO, WorkingHoursItem, GeneratedSlotDTO } from '@/services/scheduleService';
import { appointmentService } from '@/services/appointmentService';
import {
  consultationServiceApi,
  ConsultationServiceDTO,
  ConsultationTypeValue,
} from '@/services/consultationServiceApi';

const DAYS_OF_WEEK = [
  { day: 1, name: 'Monday' },
  { day: 2, name: 'Tuesday' },
  { day: 3, name: 'Wednesday' },
  { day: 4, name: 'Thursday' },
  { day: 5, name: 'Friday' },
  { day: 6, name: 'Saturday' },
  { day: 0, name: 'Sunday' },
];

const formatSchedulingError = (err: any, defaultMsg: string): string => {
  const status = err?.status || err?.statusCode || err?.response?.status;
  const msg = err?.message || '';
  if (status === 403 || msg.includes('403') || msg.includes('Forbidden')) {
    return 'Authorization failure: Please verify your clinical role and credentials are fully activated.';
  }
  if (status === 401 || msg.includes('401') || msg.includes('Unauthorized')) {
    return 'Your session has expired. Please log in again.';
  }
  if (status === 404 || msg.includes('404')) {
    return 'The requested schedule or consultation service could not be found.';
  }
  if (status === 409 || msg.includes('409') || msg.includes('Conflict')) {
    return msg || 'Schedule conflict: The selected time overlaps an existing slot, leave, or holiday.';
  }
  return msg || defaultMsg;
};

const BULK_CANCEL_REASONS = [
  'Physician Availability / Emergency',
  'Emergency Clinical Duty',
  'Patient Mutual Request',
  'Clinical Schedule Conflict',
  'Facility / Equipment Unavailable',
  'Other Administrative Reason',
];

export const ScheduleManagementPage: React.FC = () => {
  const navigate = useNavigate();
  const { user } = useAuth();
  const [bulkCancelOpen, setBulkCancelOpen] = useState(false);
  const [bulkCancelDate, setBulkCancelDate] = useState(() => new Date().toISOString().slice(0, 10));
  const [bulkCancelReason, setBulkCancelReason] = useState(BULK_CANCEL_REASONS[0]);
  const [bulkCancelRemarks, setBulkCancelRemarks] = useState('');
  const [bulkCancelPreview, setBulkCancelPreview] = useState<{ eligibleCount: number; protectedInProgressCount: number } | null>(null);
  const [bulkCancelLoading, setBulkCancelLoading] = useState(false);
  const [bulkCancelError, setBulkCancelError] = useState<string | null>(null);
  const [bulkCancelResult, setBulkCancelResult] = useState<{
    date: string;
    cancelledCount: number;
    protectedInProgressCount: number;
    slotsBlockedCount: number;
    notificationsQueued: number;
  } | null>(null);

  const loadBulkCancelPreview = async (targetDate: string) => {
    setBulkCancelLoading(true);
    setBulkCancelError(null);
    setBulkCancelPreview(null);
    try {
      const res = await appointmentService.cancelDayAppointments({
        date: targetDate,
        cancellationReason: bulkCancelReason,
        dryRun: true,
      });
      setBulkCancelPreview({
        eligibleCount: res?.eligibleCount ?? 0,
        protectedInProgressCount: res?.protectedInProgressCount ?? 0,
      });
    } catch (err: any) {
      setBulkCancelError(formatSchedulingError(err, 'Failed to preview eligible appointments.'));
    } finally {
      setBulkCancelLoading(false);
    }
  };

  const openBulkCancelModal = () => {
    setBulkCancelResult(null);
    setBulkCancelError(null);
    setBulkCancelOpen(true);
    void loadBulkCancelPreview(bulkCancelDate);
  };

  const handleConfirmBulkCancel = async () => {
    setBulkCancelLoading(true);
    setBulkCancelError(null);
    try {
      const res = await appointmentService.cancelDayAppointments({
        date: bulkCancelDate,
        cancellationReason: bulkCancelReason,
        remarks: bulkCancelRemarks.trim() || undefined,
        dryRun: false,
      });
      setBulkCancelResult({
        date: res?.date ?? bulkCancelDate,
        cancelledCount: res?.cancelledCount ?? 0,
        protectedInProgressCount: res?.protectedInProgressCount ?? 0,
        slotsBlockedCount: res?.slotsBlockedCount ?? 0,
        notificationsQueued: res?.notificationsQueued ?? 0,
      });
      setBulkCancelPreview(null);
      void refreshSlotsList(schedule?.id);
    } catch (err: any) {
      setBulkCancelError(formatSchedulingError(err, 'Failed to cancel appointments for the selected date.'));
    } finally {
      setBulkCancelLoading(false);
    }
  };
  const [schedule, setSchedule] = useState<ScheduleFullDTO | null>(null);
  const [isLoading, setIsLoading] = useState(true);
  const [isSaving, setIsSaving] = useState(false);
  const [isGenerating, setIsGenerating] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [successMessage, setSuccessMessage] = useState<string | null>(null);

  // Form State
  const [slotDuration, setSlotDuration] = useState<number>(30);
  const [bufferMinutes, setBufferMinutes] = useState<number>(5);
  const [timezone, setTimezone] = useState<string>('America/New_York');
  const [workingHours, setWorkingHours] = useState<WorkingHoursItem[]>([
    { dayOfWeek: 1, startTime: '09:00', endTime: '17:00', breakStart: '12:00', breakEnd: '13:00', isEnabled: true },
    { dayOfWeek: 2, startTime: '09:00', endTime: '17:00', breakStart: '12:00', breakEnd: '13:00', isEnabled: true },
    { dayOfWeek: 3, startTime: '09:00', endTime: '17:00', breakStart: '12:00', breakEnd: '13:00', isEnabled: true },
    { dayOfWeek: 4, startTime: '09:00', endTime: '17:00', breakStart: '12:00', breakEnd: '13:00', isEnabled: true },
    { dayOfWeek: 5, startTime: '09:00', endTime: '17:00', breakStart: '12:00', breakEnd: '13:00', isEnabled: true },
    { dayOfWeek: 6, startTime: '10:00', endTime: '14:00', isEnabled: false },
    { dayOfWeek: 0, startTime: '10:00', endTime: '14:00', isEnabled: false },
  ]);

  // Slots State
  const [slots, setSlots] = useState<GeneratedSlotDTO[]>([]);
  const [slotFilter, setSlotFilter] = useState<'ALL' | 'AVAILABLE' | 'BOOKED' | 'CANCELLED'>('ALL');
  const [sourceFilter, setSourceFilter] = useState<'ALL' | 'MANUAL' | 'GENERATED'>('ALL');
  const [slotsLoading, setSlotsLoading] = useState(false);
  const [slotsError, setSlotsError] = useState<string | null>(null);

  // Manual Slot Modal State
  const [isManualModalOpen, setIsManualModalOpen] = useState(false);
  const [editingSlot, setEditingSlot] = useState<GeneratedSlotDTO | null>(null);
  const [viewingSlot, setViewingSlot] = useState<GeneratedSlotDTO | null>(null);
  const [manualDate, setManualDate] = useState<string>(() => new Date().toISOString().split('T')[0]);
  const [manualStartTime, setManualStartTime] = useState<string>('10:00');
  const [manualEndTime, setManualEndTime] = useState<string>('10:30');
  const [manualServiceId, setManualServiceId] = useState<string>('');
  const [manualNotes, setManualNotes] = useState<string>('');
  const [manualSlotMode, setManualSlotMode] = useState<'FIXED_SLOT' | 'CONSULTATION_WINDOW'>('FIXED_SLOT');
  const [manualMaxCapacity, setManualMaxCapacity] = useState<number>(10);
  const [manualSaving, setManualSaving] = useState(false);
  const [manualFormError, setManualFormError] = useState<string | null>(null);

  // Consultation Services State
  const [services, setServices] = useState<ConsultationServiceDTO[]>([]);
  const [svcLoading, setSvcLoading] = useState(false);
  const [svcSaving, setSvcSaving] = useState(false);
  const [svcName, setSvcName] = useState('');
  const [svcType, setSvcType] = useState<ConsultationTypeValue>('IN_PERSON');
  const [svcDuration, setSvcDuration] = useState<number>(30);
  const [svcPrice, setSvcPrice] = useState<string>('100.00');
  const [svcCurrency, setSvcCurrency] = useState<string>('USD');
  const [svcDescription, setSvcDescription] = useState<string>('');
  const [editingServiceId, setEditingServiceId] = useState<string | null>(null);

  const loadServices = useCallback(async () => {
    setSvcLoading(true);
    try {
      const list = await consultationServiceApi.listMyServices();
      setServices(list);
    } catch (err: any) {
      console.warn('Unable to load consultation services:', err?.message);
    } finally {
      setSvcLoading(false);
    }
  }, []);

  const refreshSlotsList = useCallback(async (scheduleId?: string, statusFilter?: 'ALL' | 'AVAILABLE' | 'BOOKED' | 'CANCELLED') => {
    setSlotsLoading(true);
    setSlotsError(null);
    try {
      const today = new Date();
      const fromDate = today.toISOString().split('T')[0];
      const twoWeeks = new Date(today);
      twoWeeks.setDate(today.getDate() + 14);
      const toDate = twoWeeks.toISOString().split('T')[0];
      const activeStatus = statusFilter ?? slotFilter;
      const res = await scheduleService.listMySlots({
        fromDate,
        toDate,
        scheduleId,
        status: activeStatus === 'CANCELLED' ? 'CANCELLED' : undefined,
      });
      setSlots(res.slots);
    } catch (err: any) {
      setSlotsError(err?.message || 'Unable to load schedule slots.');
    } finally {
      setSlotsLoading(false);
    }
  }, [slotFilter]);

  // Load Initial Schedule
  const loadSchedule = useCallback(async () => {
    setIsLoading(true);
    setErrorMessage(null);
    try {
      const list = await scheduleService.listSchedules();
      if (list.length > 0) {
        const current = list.find((s) => 
          (user?.id && s.doctorProfileId === user.id) ||
          (user?.userId && s.doctorProfileId === user.userId)
        ) || null;
        if (current) {
          setSchedule(current);
          setSlotDuration(current.slotDurationMinutes || 30);
          setBufferMinutes(current.bufferMinutes || 5);
          setTimezone(current.timezone || 'America/New_York');
          if (current.workingHours && current.workingHours.length > 0) {
            // Merge with day template
            const merged = DAYS_OF_WEEK.map((d) => {
              const found = current.workingHours.find((w) => w.dayOfWeek === d.day);
              return (
                found || {
                  dayOfWeek: d.day,
                  startTime: '09:00',
                  endTime: '17:00',
                  isEnabled: d.day >= 1 && d.day <= 5,
                }
              );
            });
            setWorkingHours(merged);
          }

          await refreshSlotsList(current.id);
        }
      }
    } catch (err: any) {
      console.error('Failed to load schedule:', err);
      setErrorMessage(formatSchedulingError(err, 'Unable to load clinical schedule.'));
    } finally {
      setIsLoading(false);
    }
  }, [user?.id, user?.userId, refreshSlotsList]);

  useEffect(() => {
    loadSchedule();
    loadServices();
  }, [loadSchedule, loadServices]);

  const handleSaveConsultationService = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!svcName.trim()) {
      setErrorMessage('Consultation service name is required.');
      return;
    }
    const parsedPrice = Number(svcPrice);
    if (Number.isNaN(parsedPrice) || parsedPrice < 0) {
      setErrorMessage('Consultation price must be a valid non-negative amount.');
      return;
    }
    setSvcSaving(true);
    setErrorMessage(null);
    setSuccessMessage(null);
    try {
      const payload = {
        name: svcName.trim(),
        consultationType: svcType,
        durationMinutes: Number(svcDuration),
        price: Number(parsedPrice.toFixed(2)),
        currency: svcCurrency.trim().toUpperCase() || 'USD',
        description: svcDescription.trim() || undefined,
      };
      if (editingServiceId) {
        await consultationServiceApi.updateService(editingServiceId, payload);
        setSuccessMessage('Consultation service updated successfully.');
      } else {
        await consultationServiceApi.createService(payload);
        setSuccessMessage('Consultation service created successfully.');
      }
      setEditingServiceId(null);
      setSvcName('');
      setSvcDescription('');
      await loadServices();
    } catch (err: any) {
      setErrorMessage(err?.message || 'Failed to save consultation service.');
    } finally {
      setSvcSaving(false);
    }
  };

  const handleEditConsultationService = (svc: ConsultationServiceDTO) => {
    setEditingServiceId(svc.id);
    setSvcName(svc.name);
    setSvcType(svc.consultationType);
    setSvcDuration(svc.durationMinutes);
    setSvcPrice(svc.price.toFixed(2));
    setSvcCurrency(svc.currency);
    setSvcDescription(svc.description || '');
  };

  const handleToggleConsultationService = async (svc: ConsultationServiceDTO) => {
    setErrorMessage(null);
    try {
      await consultationServiceApi.toggleStatus(svc.id, !svc.isActive);
      await loadServices();
    } catch (err: any) {
      setErrorMessage(err?.message || 'Failed to update consultation service status.');
    }
  };

  const handleDeleteConsultationService = async (svc: ConsultationServiceDTO) => {
    setErrorMessage(null);
    try {
      await consultationServiceApi.deleteService(svc.id);
      if (editingServiceId === svc.id) {
        setEditingServiceId(null);
        setSvcName('');
        setSvcDescription('');
      }
      setSuccessMessage(`Consultation service "${svc.name}" deactivated.`);
      await loadServices();
    } catch (err: any) {
      setErrorMessage(err?.message || 'Failed to delete consultation service.');
    }
  };

  const handleDayToggle = (day: number) => {
    setWorkingHours((prev) =>
      prev.map((item) => (item.dayOfWeek === day ? { ...item, isEnabled: !item.isEnabled } : item))
    );
  };

  const handleTimeChange = (day: number, field: 'startTime' | 'endTime' | 'breakStart' | 'breakEnd', value: string) => {
    setWorkingHours((prev) =>
      prev.map((item) => (item.dayOfWeek === day ? { ...item, [field]: value } : item))
    );
  };

  const handleSaveSchedule = async (): Promise<ScheduleFullDTO | null> => {
    setIsSaving(true);
    setErrorMessage(null);
    setSuccessMessage(null);
    try {
      const todayStr = new Date().toISOString().split('T')[0];
      const isVet = user?.workspaceType === 'VETERINARIAN' || user?.isVeterinarian;
      const titlePrefix = user?.specialty || (isVet ? 'Veterinary' : 'Clinical');
      const payload = {
        ownerType: 'DOCTOR',
        doctorProfileId: user?.id,
        title: `${titlePrefix} Outpatient Schedule`,
        timezone,
        slotDurationMinutes: Number(slotDuration),
        bufferMinutes: Number(bufferMinutes),
        maxPatientsPerSlot: 1,
        effectiveFrom: todayStr,
        isActive: true,
        workingHours: workingHours.map((wh) => ({
          dayOfWeek: wh.dayOfWeek,
          sessionType: 'MORNING',
          startTime: wh.startTime,
          endTime: wh.endTime,
          breakStart: wh.breakStart || undefined,
          breakEnd: wh.breakEnd || undefined,
          isEnabled: Boolean(wh.isEnabled),
        })),
      };

      let saved: ScheduleFullDTO;
      if (schedule && schedule.id) {
        saved = await scheduleService.updateSchedule(schedule.id, payload);
      } else {
        saved = await scheduleService.createSchedule(payload);
      }
      setSchedule(saved);
      setSuccessMessage('Schedule and working hours saved successfully to PostgreSQL.');
      await refreshSlotsList(saved.id);
      setTimeout(() => setSuccessMessage(null), 5000);
      return saved;
    } catch (err: any) {
      console.error('Save schedule failed:', err);
      setErrorMessage(formatSchedulingError(err, 'Failed to save schedule changes.'));
      return null;
    } finally {
      setIsSaving(false);
    }
  };

  const handleGenerateSlots = async () => {
    if (!schedule) {
      setErrorMessage('Please save your schedule settings first before generating slots.');
      return;
    }
    setIsGenerating(true);
    setErrorMessage(null);
    setSuccessMessage(null);
    try {
      const today = new Date();
      const fromDate = today.toISOString().split('T')[0];
      const nextWeek = new Date(today);
      nextWeek.setDate(today.getDate() + 14);
      const toDate = nextWeek.toISOString().split('T')[0];

      const res = await scheduleService.generateSlots(schedule.id, { fromDate, toDate });
      setSlots(res.slots);
      setSuccessMessage(
        `Generated ${res.generated} availability slots for the upcoming 14 days` +
        (res.skipped > 0 ? ` (${res.skipped} overlapping manual/booked slots preserved).` : '.')
      );
      setTimeout(() => setSuccessMessage(null), 5000);
    } catch (err: any) {
      console.error('Generate slots failed:', err);
      setErrorMessage(formatSchedulingError(err, 'Failed to generate availability slots.'));
    } finally {
      setIsGenerating(false);
    }
  };

  const activeServices = services.filter((s) => s.isActive);
  const selectedManualService = activeServices.find((s) => s.id === manualServiceId) || null;

  const computeEndTime = (start: string, durationMins: number): string => {
    const [hh, mm] = start.split(':').map(Number);
    const total = (hh || 0) * 60 + (mm || 0) + durationMins;
    const clamped = Math.min(total, 23 * 60 + 59);
    return `${String(Math.floor(clamped / 60)).padStart(2, '0')}:${String(clamped % 60).padStart(2, '0')}`;
  };

  const openCreateManualModal = () => {
    const tomorrow = new Date();
    tomorrow.setDate(tomorrow.getDate() + 1);
    const defaultSvc = activeServices[0];
    setEditingSlot(null);
    setManualDate(tomorrow.toISOString().split('T')[0]);
    setManualStartTime('10:00');
    setManualServiceId(defaultSvc?.id || '');
    setManualEndTime(computeEndTime('10:00', defaultSvc?.durationMinutes || 30));
    setManualNotes('');
    setManualSlotMode('FIXED_SLOT');
    setManualMaxCapacity(10);
    setManualFormError(null);
    setIsManualModalOpen(true);
  };

  const openEditManualModal = (slot: GeneratedSlotDTO) => {
    const svcId = slot.consultationServiceId || activeServices[0]?.id || '';
    setEditingSlot(slot);
    setManualDate(slot.slotDate);
    setManualStartTime(slot.startTime);
    setManualEndTime(slot.endTime);
    setManualServiceId(svcId);
    setManualNotes(slot.notes || '');
    setManualSlotMode(slot.slotMode === 'CONSULTATION_WINDOW' ? 'CONSULTATION_WINDOW' : 'FIXED_SLOT');
    setManualMaxCapacity(slot.maxCapacity && slot.maxCapacity > 0 ? slot.maxCapacity : 10);
    setManualFormError(null);
    setIsManualModalOpen(true);
  };

  const handleSaveManualSlot = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!manualServiceId) {
      setManualFormError('Please select an active consultation service.');
      return;
    }
    if (!manualDate || !manualStartTime || !manualEndTime) {
      setManualFormError('Date, start time, and end time are required.');
      return;
    }
    if (manualEndTime <= manualStartTime) {
      setManualFormError('End time must be after start time.');
      return;
    }
    setManualSaving(true);
    setManualFormError(null);
    setErrorMessage(null);
    setSuccessMessage(null);

    let targetScheduleId = schedule?.id;
    if (!targetScheduleId) {
      const saved = await handleSaveSchedule();
      if (!saved?.id) {
        setManualFormError('No active schedule configured. Please click "Save & Activate Weekly Schedule Now" above first.');
        setManualSaving(false);
        return;
      }
      targetScheduleId = saved.id;
    }

    try {
      const basePayload = {
        slotDate: manualDate,
        startTime: manualStartTime,
        endTime: manualEndTime,
        consultationServiceId: manualServiceId,
        notes: manualNotes.trim() || undefined,
        slotMode: manualSlotMode,
        ...(manualSlotMode === 'CONSULTATION_WINDOW' ? { maxCapacity: Math.max(1, Math.min(100, manualMaxCapacity)) } : {}),
      };
      if (editingSlot) {
        await scheduleService.updateManualSlot(editingSlot.id, basePayload);
        setSuccessMessage('Manual slot updated successfully.');
      } else {
        await scheduleService.createManualSlot({
          scheduleId: targetScheduleId,
          ...basePayload,
        });
        setSuccessMessage('Manual appointment slot created successfully.');
      }
      setIsManualModalOpen(false);
      await refreshSlotsList(targetScheduleId);
    } catch (err: any) {
      setManualFormError(err?.message || 'Unable to save manual slot.');
    } finally {
      setManualSaving(false);
    }
  };

  const handleCancelSlot = async (slot: GeneratedSlotDTO) => {
    if (slot.status === 'BOOKED') {
      setErrorMessage('Booked slots cannot be cancelled here. Use the Appointments workflow.');
      return;
    }
    setErrorMessage(null);
    setSuccessMessage(null);
    try {
      await scheduleService.cancelManualSlot(slot.id, 'Cancelled by doctor from Schedule Monitor');
      setSlots((prev) => prev.filter((s) => s.id !== slot.id));
      setSuccessMessage(`Slot ${slot.slotDate} ${slot.startTime}–${slot.endTime} cancelled.`);
      await refreshSlotsList(schedule?.id);
    } catch (err: any) {
      setErrorMessage(err?.message || 'Failed to cancel slot.');
    }
  };

  const activeSlotsCount = slots.filter((s) => s.status !== 'CANCELLED').length;
  const filteredSlots = slots.filter((s) => {
    if (slotFilter === 'ALL' && s.status === 'CANCELLED') return false;
    if (slotFilter !== 'ALL' && s.status !== slotFilter) return false;
    if (sourceFilter !== 'ALL' && (s.source || 'GENERATED') !== sourceFilter) return false;
    return true;
  });

  return (
    <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 space-y-8">
      {/* Settings Navigation Tabs */}
      <div className="flex items-center gap-1.5 p-1 bg-slate-100 rounded-xl w-fit">
        <button
          type="button"
          onClick={() => navigate('/settings/profile')}
          className="px-3 py-1.5 rounded-lg text-xs font-medium text-slate-600 hover:text-slate-900 transition-colors"
        >
          Profile
        </button>
        <button
          type="button"
          onClick={() => navigate('/settings/security')}
          className="px-3 py-1.5 rounded-lg text-xs font-medium text-slate-600 hover:text-slate-900 transition-colors"
        >
          Security
        </button>
        <button
          type="button"
          onClick={() => navigate('/settings/notifications')}
          className="px-3 py-1.5 rounded-lg text-xs font-medium text-slate-600 hover:text-slate-900 transition-colors"
        >
          Notifications
        </button>
        <button
          type="button"
          className="px-3 py-1.5 rounded-lg text-xs font-semibold bg-white text-slate-900 shadow-xs"
        >
          Schedule
        </button>
        <button
          type="button"
          onClick={() => navigate('/settings/ehr')}
          className="px-3 py-1.5 rounded-lg text-xs font-medium text-slate-600 hover:text-slate-900 transition-colors"
        >
          EHR Sync
        </button>
      </div>

      {/* Page Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between border-b border-gray-200 pb-5">
        <div>
          <h1 className="text-2xl font-bold text-gray-900 flex items-center gap-2">
            <Calendar className="w-7 h-7 text-[#006666]" />
            {user?.workspaceType === 'VETERINARIAN' || user?.isVeterinarian
              ? 'Veterinary Clinic Schedule & Availability'
              : 'Clinic Schedule & Hours'}
          </h1>
          <p className="mt-1 text-sm text-gray-500">
            {user?.workspaceType === 'VETERINARIAN' || user?.isVeterinarian
              ? 'Configure weekly companion animal consultation hours, booking buffers, and patient slots.'
              : 'Configure weekly clinical availability, consultation slot lengths, and AI-enabled slot utilization (CR-03, CR-04).'}
          </p>
        </div>
        <div className="mt-4 sm:mt-0 flex items-center gap-3">
          <button
            type="button"
            onClick={loadSchedule}
            disabled={isLoading}
            className="inline-flex items-center px-3 py-2 border border-gray-300 shadow-sm text-sm leading-4 font-medium rounded-md text-gray-700 bg-white hover:bg-gray-50 focus:outline-none"
          >
            <RefreshCw className={`w-4 h-4 mr-2 ${isLoading ? 'animate-spin' : ''}`} />
            Refresh
          </button>
          <button
            type="button"
            onClick={handleSaveSchedule}
            disabled={isSaving}
            className="inline-flex items-center px-4 py-2 border border-transparent shadow-sm text-sm font-medium rounded-md text-white bg-[#006666] hover:bg-[#005252] focus:outline-none"
          >
            <Save className={`w-4 h-4 mr-2 ${isSaving ? 'animate-spin' : ''}`} />
            {isSaving ? 'Saving...' : 'Save Changes'}
          </button>
        </div>
      </div>

      {/* Alerts */}
      {errorMessage && (
        <div className="rounded-md bg-red-50 p-4 border border-red-200 flex items-start gap-3">
          <AlertCircle className="w-5 h-5 text-red-600 flex-shrink-0 mt-0.5" />
          <div className="text-sm text-red-700">{errorMessage}</div>
        </div>
      )}
      {successMessage && (
        <div className="rounded-md bg-green-50 p-4 border border-green-200 flex items-start gap-3">
          <CheckCircle2 className="w-5 h-5 text-green-600 flex-shrink-0 mt-0.5" />
          <div className="text-sm text-green-700">{successMessage}</div>
        </div>
      )}

      {/* Main Grid: Weekly Hours & Slot Settings */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-8">
        {/* Left 2 Cols: Weekly Working Hours */}
        <div className="lg:col-span-2 bg-white rounded-lg shadow-sm border border-gray-200 p-6 space-y-6">
          <div className="flex flex-wrap items-center justify-between border-b border-gray-100 pb-3 gap-2">
            <h2 className="text-lg font-semibold text-gray-900 flex items-center gap-2">
              <Clock className="w-5 h-5 text-gray-500" />
              Weekly Working Hours
            </h2>
            <div className="flex items-center gap-2 flex-wrap">
              {schedule && schedule.isActive ? (
                <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-800 border border-emerald-200">
                  <CheckCircle2 className="w-3.5 h-3.5 text-emerald-600" />
                  Active Clinical Schedule ({schedule.timezone || timezone})
                </span>
              ) : (
                <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-xs font-semibold bg-amber-50 text-amber-800 border border-amber-200">
                  <AlertTriangle className="w-3.5 h-3.5 text-amber-600" />
                  Schedule Not Saved / Inactive — Click &ldquo;Save Changes&rdquo; to Activate
                </span>
              )}
              <span className="text-xs font-medium text-gray-500 bg-gray-100 px-2.5 py-1 rounded-full">
                Timezone: {timezone}
              </span>
            </div>
          </div>

          <div className="space-y-4">
            {DAYS_OF_WEEK.map((d) => {
              const current = workingHours.find((w) => w.dayOfWeek === d.day) || {
                dayOfWeek: d.day,
                startTime: '09:00',
                endTime: '17:00',
                isEnabled: false,
              };

              return (
                <div
                  key={d.day}
                  className={`p-3.5 rounded-md border transition-all ${
                    current.isEnabled ? 'bg-white border-gray-200' : 'bg-gray-50/70 border-gray-100 opacity-75'
                  }`}
                >
                  <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                    {/* Day Toggle */}
                    <div className="flex items-center gap-3 w-36">
                      <input
                        type="checkbox"
                        id={`day-${d.day}`}
                        checked={Boolean(current.isEnabled)}
                        onChange={() => handleDayToggle(d.day)}
                        className="h-4 w-4 text-[#006666] focus:ring-[#006666] border-gray-300 rounded"
                      />
                      <label htmlFor={`day-${d.day}`} className="font-medium text-sm text-gray-800 cursor-pointer">
                        {d.name}
                      </label>
                    </div>

                    {/* Time Inputs */}
                    {current.isEnabled ? (
                      <div className="flex flex-wrap items-center gap-2 text-xs sm:text-sm">
                        <span className="text-gray-500">Shift:</span>
                        <input
                          type="time"
                          value={current.startTime}
                          onChange={(e) => handleTimeChange(d.day, 'startTime', e.target.value)}
                          className="border border-gray-300 rounded px-2 py-1 text-xs focus:ring-[#006666] focus:border-[#006666]"
                        />
                        <span className="text-gray-400">to</span>
                        <input
                          type="time"
                          value={current.endTime}
                          onChange={(e) => handleTimeChange(d.day, 'endTime', e.target.value)}
                          className="border border-gray-300 rounded px-2 py-1 text-xs focus:ring-[#006666] focus:border-[#006666]"
                        />

                        <span className="text-gray-300 mx-1">|</span>
                        <span className="text-gray-500">Break:</span>
                        <input
                          type="time"
                          value={current.breakStart || '12:00'}
                          onChange={(e) => handleTimeChange(d.day, 'breakStart', e.target.value)}
                          className="border border-gray-300 rounded px-2 py-1 text-xs focus:ring-[#006666] focus:border-[#006666]"
                        />
                        <span className="text-gray-400">to</span>
                        <input
                          type="time"
                          value={current.breakEnd || '13:00'}
                          onChange={(e) => handleTimeChange(d.day, 'breakEnd', e.target.value)}
                          className="border border-gray-300 rounded px-2 py-1 text-xs focus:ring-[#006666] focus:border-[#006666]"
                        />
                      </div>
                    ) : (
                      <span className="text-xs text-gray-400 italic">Clinic Closed / Unavailable</span>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        {/* Right Col: Slot Parameters & Controls */}
        <div className="space-y-6">
          <div className="bg-white rounded-lg shadow-sm border border-gray-200 p-6 space-y-5">
            <h2 className="text-lg font-semibold text-gray-900 border-b border-gray-100 pb-3 flex items-center gap-2">
              <Shield className="w-5 h-5 text-gray-500" />
              Slot Parameters
            </h2>

            {/* Slot Duration */}
            <div>
              <label className="block text-sm font-medium text-gray-700">Consultation Slot Duration</label>
              <select
                value={slotDuration}
                onChange={(e) => setSlotDuration(Number(e.target.value))}
                className="mt-1.5 block w-full pl-3 pr-10 py-2 text-sm border-gray-300 focus:outline-none focus:ring-[#006666] focus:border-[#006666] rounded-md"
              >
                <option value={15}>15 Minutes</option>
                <option value={30}>30 Minutes (Recommended)</option>
                <option value={45}>45 Minutes</option>
                <option value={60}>60 Minutes (Comprehensive)</option>
              </select>
            </div>

            {/* Buffer Time */}
            <div>
              <label className="block text-sm font-medium text-gray-700">Buffer Time Between Appointments</label>
              <select
                value={bufferMinutes}
                onChange={(e) => setBufferMinutes(Number(e.target.value))}
                className="mt-1.5 block w-full pl-3 pr-10 py-2 text-sm border-gray-300 focus:outline-none focus:ring-[#006666] focus:border-[#006666] rounded-md"
              >
                <option value={0}>0 Minutes (Back-to-back)</option>
                <option value={5}>5 Minutes</option>
                <option value={10}>10 Minutes</option>
                <option value={15}>15 Minutes</option>
              </select>
            </div>

            {/* Timezone */}
            <div>
              <label className="block text-sm font-medium text-gray-700">Clinical Timezone</label>
              <input
                type="text"
                value={timezone}
                onChange={(e) => setTimezone(e.target.value)}
                className="mt-1.5 block w-full px-3 py-2 text-sm border border-gray-300 rounded-md focus:ring-[#006666] focus:border-[#006666]"
              />
            </div>

            {/* AI Slot Generator Trigger (CR-03) */}
            <div className="pt-3 border-t border-gray-100">
              <div className="bg-teal-50/60 p-4 rounded-lg border border-teal-100 space-y-3">
                <div className="flex items-center gap-2 text-[#006666] font-semibold text-sm">
                  <Sparkles className="w-4 h-4" />
                  AI-Enabled Slot Generation (CR-03)
                </div>
                <p className="text-xs text-gray-600 leading-relaxed">
                  Generate prospective consultation slots from your saved weekly hours. Identifies vacant and cancelled slots for targeted booking.
                </p>
                <button
                  type="button"
                  onClick={handleGenerateSlots}
                  disabled={isGenerating || !schedule}
                  className="w-full inline-flex items-center justify-center px-4 py-2 border border-transparent shadow-sm text-xs font-semibold rounded-md text-white bg-[#006666] hover:bg-[#005252] focus:outline-none"
                >
                  <Sparkles className={`w-3.5 h-3.5 mr-1.5 ${isGenerating ? 'animate-spin' : ''}`} />
                  {isGenerating ? 'Generating Slots...' : 'Generate 14-Day Slots'}
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* Bottom Section: Slot Availability & Vacancy Table (CR-03) */}
      <div className="bg-white rounded-lg shadow-sm border border-gray-200 p-6 space-y-5">
        <div className="flex flex-col lg:flex-row lg:items-center lg:justify-between border-b border-gray-100 pb-4 gap-3">
          <div>
            <h2 className="text-lg font-semibold text-gray-900 flex items-center gap-2">
              <Calendar className="w-5 h-5 text-gray-500" />
              Generated Slots &amp; Vacancy Monitor
            </h2>
            <p className="text-xs text-gray-500 mt-0.5">
              Showing manual and generated consultation availability ({timezone}). Total slots: {slotFilter === 'CANCELLED' ? filteredSlots.length : activeSlotsCount}
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              onClick={openBulkCancelModal}
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold text-red-700 bg-white border border-red-300 hover:bg-red-50 shadow-sm"
            >
              <AlertTriangle className="w-3.5 h-3.5" />
              Cancel Day Appointments
            </button>
            <button
              type="button"
              onClick={openCreateManualModal}
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold text-white bg-[#006666] hover:bg-[#005252] shadow-sm"
            >
              <Plus className="w-3.5 h-3.5" />
              + Create Manual Slot
            </button>
            <button
              type="button"
              onClick={() => refreshSlotsList(schedule?.id)}
              disabled={slotsLoading}
              className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-md text-xs font-medium border border-gray-300 text-gray-700 hover:bg-gray-50"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${slotsLoading ? 'animate-spin' : ''}`} />
              Refresh
            </button>
            <Filter className="w-4 h-4 text-gray-400 ml-1" />
            <select
              aria-label="Filter by slot source"
              value={sourceFilter}
              onChange={(e) => setSourceFilter(e.target.value as any)}
              className="text-xs border-gray-300 rounded px-2.5 py-1.5 focus:ring-[#006666] focus:border-[#006666]"
            >
              <option value="ALL">All Sources</option>
              <option value="MANUAL">Manual Only</option>
              <option value="GENERATED">Generated Only</option>
            </select>
            <select
              aria-label="Filter by slot status"
              value={slotFilter}
              onChange={(e) => {
                const next = e.target.value as 'ALL' | 'AVAILABLE' | 'BOOKED' | 'CANCELLED';
                const prev = slotFilter;
                setSlotFilter(next);
                if (next === 'CANCELLED' || prev === 'CANCELLED') {
                  void refreshSlotsList(schedule?.id, next);
                }
              }}
              className="text-xs border-gray-300 rounded px-2.5 py-1.5 focus:ring-[#006666] focus:border-[#006666]"
            >
              <option value="ALL">All Statuses ({slotFilter === 'CANCELLED' ? 'Active' : activeSlotsCount})</option>
              <option value="AVAILABLE">Vacant / Available</option>
              <option value="BOOKED">Booked</option>
              <option value="CANCELLED">Cancelled / Reusable</option>
            </select>
          </div>
        </div>

        {slotsLoading ? (
          <div className="text-center py-10 text-gray-500 text-sm">Loading schedule slots...</div>
        ) : slotsError ? (
          <div className="rounded-lg border border-red-200 bg-red-50 p-4 flex items-center justify-between text-sm text-red-700">
            <span>{slotsError}</span>
            <button
              type="button"
              onClick={() => refreshSlotsList(schedule?.id)}
              className="px-3 py-1 rounded bg-white border border-red-300 text-xs font-semibold hover:bg-red-50"
            >
              Retry
            </button>
          </div>
        ) : filteredSlots.length === 0 ? (
          <div className="text-center py-12 text-gray-400 text-sm">
            No slots found for the selected filter. Use &ldquo;+ Create Manual Slot&rdquo; or &ldquo;Generate 14-Day Slots&rdquo; above.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="min-w-full divide-y divide-gray-200 text-sm">
              <thead className="bg-gray-50 text-xs font-semibold text-gray-600 uppercase">
                <tr>
                  <th className="px-4 py-3 text-left">Date</th>
                  <th className="px-4 py-3 text-left">Time Window</th>
                  <th className="px-4 py-3 text-left">Consultation Service</th>
                  <th className="px-4 py-3 text-left">Source</th>
                  <th className="px-4 py-3 text-left">Status</th>
                  <th className="px-4 py-3 text-right">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-gray-100">
                {filteredSlots.slice(0, 50).map((slot) => {
                  const isBooked = slot.status === 'BOOKED';
                  const isCancelled = slot.status === 'CANCELLED';
                  const canMutate = !isBooked && !isCancelled;
                  const src = slot.source || 'GENERATED';
                  return (
                    <tr key={slot.id} className="hover:bg-gray-50/50">
                      <td className="px-4 py-3 font-medium text-gray-800">{slot.slotDate}</td>
                      <td className="px-4 py-3 text-gray-600">
                        <div>{slot.startTime} – {slot.endTime}</div>
                        <div className="text-xs text-gray-400">
                          {slot.durationMinutes || 30} min · {slot.timezone || timezone}
                        </div>
                      </td>
                      <td className="px-4 py-3 text-gray-700">
                        {slot.consultationService ? (
                          <div>
                            <div className="font-medium text-gray-900">{slot.consultationService.name}</div>
                            <div className="text-xs text-gray-500">
                              {slot.consultationService.consultationType} · {slot.consultationService.currency}{' '}
                              {Number(slot.consultationService.price).toFixed(2)}
                            </div>
                          </div>
                        ) : (
                          <span className="text-xs text-gray-400">Any active service</span>
                        )}
                      </td>
                      <td className="px-4 py-3">
                        <span
                          className={`inline-flex items-center px-2 py-0.5 rounded-full text-xs font-semibold ${
                            src === 'MANUAL'
                              ? 'bg-purple-100 text-purple-800'
                              : 'bg-slate-100 text-slate-700'
                          }`}
                        >
                          {src}
                        </span>
                      </td>
                      <td className="px-4 py-3">
                        <span
                          className={`inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium ${
                            slot.status === 'AVAILABLE'
                              ? 'bg-green-100 text-green-800'
                              : slot.status === 'BOOKED'
                              ? 'bg-blue-100 text-blue-800'
                              : slot.status === 'CANCELLED'
                              ? 'bg-amber-100 text-amber-800'
                              : 'bg-gray-100 text-gray-800'
                          }`}
                        >
                          {slot.status}
                        </span>
                        {slot.slotMode === 'CONSULTATION_WINDOW' && (
                          <div className="text-[11px] font-medium text-[#006666] mt-1">
                            {slot.bookedCount ?? 0}/{slot.maxCapacity ?? 1} booked
                          </div>
                        )}
                      </td>
                      <td className="px-4 py-3 text-right space-x-2 whitespace-nowrap">
                        <button
                          type="button"
                          onClick={() => setViewingSlot(slot)}
                          className="inline-flex items-center gap-1 text-xs font-medium text-gray-600 hover:text-gray-900"
                        >
                          <Eye className="w-3.5 h-3.5" />
                          View
                        </button>
                        {canMutate ? (
                          <>
                            <button
                              type="button"
                              onClick={() => openEditManualModal(slot)}
                              className="inline-flex items-center gap-1 text-xs font-medium text-[#006666] hover:underline"
                            >
                              <Edit3 className="w-3.5 h-3.5" />
                              Edit
                            </button>
                            <button
                              type="button"
                              onClick={() => handleCancelSlot(slot)}
                              className="inline-flex items-center gap-1 text-xs font-medium text-red-600 hover:underline"
                            >
                              <Trash2 className="w-3.5 h-3.5" />
                              Cancel
                            </button>
                          </>
                        ) : (
                          <span className="text-xs text-gray-400">
                            {isBooked ? 'Booked (Use Appointments)' : 'Cancelled'}
                          </span>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
            {filteredSlots.length > 50 && (
              <div className="text-center pt-3 text-xs text-gray-500">
                Showing first 50 of {filteredSlots.length} slots.
              </div>
            )}
          </div>
        )}
      </div>

      {/* Create / Edit Manual Slot Modal */}
      {isManualModalOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4">
          <div className="bg-white rounded-xl shadow-xl border border-gray-200 w-full max-w-lg p-6 space-y-4">
            <div className="flex items-center justify-between border-b border-gray-100 pb-3">
              <h3 className="text-base font-semibold text-gray-900">
                {editingSlot ? 'Edit Appointment Slot' : 'Create Manual Appointment Slot'}
              </h3>
              <button
                type="button"
                onClick={() => setIsManualModalOpen(false)}
                className="text-gray-400 hover:text-gray-600"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {activeServices.length === 0 ? (
              <div className="rounded-lg border border-amber-200 bg-amber-50 p-4 space-y-2 text-sm text-amber-900">
                <p className="font-semibold">No active consultation services configured</p>
                <p className="text-xs">
                  Create and activate at least one service under Consultation Services &amp; Pricing before adding manual slots.
                </p>
                <button
                  type="button"
                  onClick={() => setIsManualModalOpen(false)}
                  className="text-xs font-semibold text-[#006666] underline"
                >
                  Go to Consultation Services &amp; Pricing
                </button>
              </div>
            ) : (
              <form onSubmit={handleSaveManualSlot} className="space-y-4">
                {!schedule && (
                  <div className="rounded-lg border border-amber-200 bg-amber-50 p-3 space-y-2 text-xs text-amber-900">
                    <div className="flex items-center gap-1.5 font-bold">
                      <AlertTriangle className="w-4 h-4 text-amber-600 shrink-0" />
                      <span>Active Clinical Schedule Required</span>
                    </div>
                    <p className="text-[11px] text-amber-800 leading-relaxed">
                      Manual appointment slots must belong to an active schedule. You have working hours configured that have not yet been activated in PostgreSQL.
                    </p>
                    <button
                      type="button"
                      disabled={isSaving}
                      onClick={async () => {
                        const saved = await handleSaveSchedule();
                        if (saved) setManualFormError(null);
                      }}
                      className="inline-flex items-center justify-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-bold text-white bg-[#006666] hover:bg-[#005252] shadow-sm cursor-pointer"
                    >
                      <Save className={`w-3.5 h-3.5 ${isSaving ? 'animate-spin' : ''}`} />
                      {isSaving ? 'Activating Schedule...' : 'Save & Activate Weekly Schedule Now'}
                    </button>
                  </div>
                )}

                {manualFormError && (
                  <div className="rounded-md bg-red-50 border border-red-200 px-3 py-2 text-xs text-red-700">
                    {manualFormError}
                  </div>
                )}

                <div>
                  <label className="block text-xs font-semibold text-gray-700 mb-1">
                    Consultation Service *
                  </label>
                  <select
                    value={manualServiceId}
                    onChange={(e) => {
                      const nextId = e.target.value;
                      setManualServiceId(nextId);
                      const svc = activeServices.find((s) => s.id === nextId);
                      if (svc) {
                        setManualEndTime(computeEndTime(manualStartTime, svc.durationMinutes));
                      }
                    }}
                    className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
                    required
                  >
                    <option value="">Select consultation service...</option>
                    {activeServices.map((svc) => (
                      <option key={svc.id} value={svc.id}>
                        {svc.name} ({svc.consultationType} · {svc.durationMinutes} min · {svc.currency} {Number(svc.price).toFixed(2)})
                      </option>
                    ))}
                  </select>
                  {selectedManualService && (
                    <div className="mt-1.5 text-xs text-gray-600 bg-gray-50 rounded px-2.5 py-1.5 flex flex-wrap gap-3">
                      <span>Mode: <strong>{selectedManualService.consultationType}</strong></span>
                      <span>Duration: <strong>{selectedManualService.durationMinutes} min</strong></span>
                      <span>Fee: <strong>{selectedManualService.currency} {Number(selectedManualService.price).toFixed(2)}</strong></span>
                    </div>
                  )}
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                  <div>
                    <label className="block text-xs font-semibold text-gray-700 mb-1">Date *</label>
                    <input
                      type="date"
                      value={manualDate}
                      min={new Date().toISOString().split('T')[0]}
                      onChange={(e) => setManualDate(e.target.value)}
                      className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
                      required
                    />
                  </div>
                  <div>
                    <label className="block text-xs font-semibold text-gray-700 mb-1">Start Time *</label>
                    <input
                      type="time"
                      value={manualStartTime}
                      onChange={(e) => {
                        const val = e.target.value;
                        setManualStartTime(val);
                        if (selectedManualService && val) {
                          setManualEndTime(computeEndTime(val, selectedManualService.durationMinutes));
                        }
                      }}
                      className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
                      required
                    />
                  </div>
                  <div>
                    <label className="block text-xs font-semibold text-gray-700 mb-1">End Time *</label>
                    <input
                      type="time"
                      value={manualEndTime}
                      onChange={(e) => setManualEndTime(e.target.value)}
                      className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
                      required
                    />
                  </div>
                </div>

                <div className="text-xs text-gray-500">
                  Schedule Timezone: <strong className="text-gray-700">{timezone}</strong>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div>
                    <label className="block text-xs font-semibold text-gray-700 mb-1">Slot Mode</label>
                    <select
                      value={manualSlotMode}
                      onChange={(e) => setManualSlotMode(e.target.value as 'FIXED_SLOT' | 'CONSULTATION_WINDOW')}
                      className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
                    >
                      <option value="FIXED_SLOT">Fixed Slot</option>
                      <option value="CONSULTATION_WINDOW">Consultation Window</option>
                    </select>
                  </div>
                  {manualSlotMode === 'CONSULTATION_WINDOW' && (
                    <div>
                      <label className="block text-xs font-semibold text-gray-700 mb-1">Maximum Patients (1–100)</label>
                      <input
                        type="number"
                        min={1}
                        max={100}
                        value={manualMaxCapacity}
                        onChange={(e) => setManualMaxCapacity(Number(e.target.value) || 1)}
                        className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
                      />
                    </div>
                  )}
                </div>

                <div>
                  <label className="block text-xs font-semibold text-gray-700 mb-1">
                    Internal Notes (Optional)
                  </label>
                  <input
                    type="text"
                    value={manualNotes}
                    onChange={(e) => setManualNotes(e.target.value)}
                    placeholder="e.g. Dedicated follow-up slot"
                    className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
                    maxLength={500}
                  />
                </div>

                <div className="flex justify-end gap-2 pt-2 border-t border-gray-100">
                  <button
                    type="button"
                    onClick={() => setIsManualModalOpen(false)}
                    className="px-4 py-2 rounded-lg border border-gray-300 text-xs font-semibold text-gray-700 hover:bg-gray-50"
                  >
                    Cancel
                  </button>
                  <button
                    type="submit"
                    disabled={manualSaving}
                    className="px-4 py-2 rounded-lg bg-[#006666] text-xs font-semibold text-white hover:bg-[#005252] disabled:opacity-60"
                  >
                    {manualSaving ? 'Saving...' : editingSlot ? 'Save Changes' : 'Create Manual Slot'}
                  </button>
                </div>
              </form>
            )}
          </div>
        </div>
      )}

      {/* View Slot Details Modal */}
      {viewingSlot && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4">
          <div className="bg-white rounded-xl shadow-xl border border-gray-200 w-full max-w-md p-6 space-y-3 text-sm">
            <div className="flex items-center justify-between border-b border-gray-100 pb-2">
              <h3 className="font-semibold text-gray-900">Slot Details</h3>
              <button type="button" onClick={() => setViewingSlot(null)} className="text-gray-400 hover:text-gray-600">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="space-y-1.5 text-xs text-gray-700">
              <div><strong>Date:</strong> {viewingSlot.slotDate}</div>
              <div><strong>Time:</strong> {viewingSlot.startTime} – {viewingSlot.endTime} ({viewingSlot.timezone || timezone})</div>
              <div><strong>Source:</strong> {viewingSlot.source || 'GENERATED'}</div>
              <div><strong>Status:</strong> {viewingSlot.status}</div>
              {viewingSlot.consultationService && (
                <div>
                  <strong>Service:</strong> {viewingSlot.consultationService.name} ({viewingSlot.consultationService.consultationType} · {viewingSlot.consultationService.durationMinutes} min · {viewingSlot.consultationService.currency} {Number(viewingSlot.consultationService.price).toFixed(2)})
                </div>
              )}
              {viewingSlot.notes && <div><strong>Notes:</strong> {viewingSlot.notes}</div>}
              {viewingSlot.statusReason && <div><strong>Status Reason:</strong> {viewingSlot.statusReason}</div>}
            </div>
            <div className="pt-2 flex justify-end">
              <button
                type="button"
                onClick={() => setViewingSlot(null)}
                className="px-4 py-1.5 rounded-lg bg-gray-100 text-xs font-semibold text-gray-700 hover:bg-gray-200"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Consultation Services & Pricing Configuration */}
      <div className="bg-white rounded-xl border border-gray-200 p-6 shadow-sm space-y-5">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
          <div>
            <h2 className="text-lg font-semibold text-gray-900">Consultation Services &amp; Pricing</h2>
            <p className="text-xs text-gray-500">
              Configure the consultation types, durations, and fees shown to patients during booking.
            </p>
          </div>
          {editingServiceId && (
            <button
              type="button"
              onClick={() => {
                setEditingServiceId(null);
                setSvcName('');
                setSvcDescription('');
              }}
              className="text-xs text-gray-600 hover:text-gray-900 underline self-start"
            >
              Cancel Edit
            </button>
          )}
        </div>

        <form onSubmit={handleSaveConsultationService} className="grid grid-cols-1 md:grid-cols-5 gap-3">
          <input
            type="text"
            value={svcName}
            onChange={(e) => setSvcName(e.target.value)}
            placeholder="Service name (e.g. In-Person Consult)"
            className="md:col-span-2 rounded-lg border border-gray-300 px-3 py-2 text-sm"
            required
          />
          <select
            value={svcType}
            onChange={(e) => setSvcType(e.target.value as ConsultationTypeValue)}
            className="rounded-lg border border-gray-300 px-3 py-2 text-sm"
          >
            <option value="IN_PERSON">In-Person</option>
            <option value="VIDEO">Video</option>
            <option value="AUDIO">Audio</option>
            <option value="FOLLOW_UP">Follow-Up</option>
            <option value="HOME_VISIT">Home Visit</option>
            <option value="PROCEDURE_CONSULT">Procedure Consult</option>
          </select>
          <input
            type="number"
            min={5}
            max={240}
            value={svcDuration}
            onChange={(e) => setSvcDuration(Number(e.target.value))}
            placeholder="Minutes"
            className="rounded-lg border border-gray-300 px-3 py-2 text-sm"
            required
          />
          <div className="flex gap-2">
            <input
              type="number"
              step="0.01"
              min={0}
              value={svcPrice}
              onChange={(e) => setSvcPrice(e.target.value)}
              placeholder="Price"
              className="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"
              required
            />
            <input
              type="text"
              maxLength={10}
              value={svcCurrency}
              onChange={(e) => setSvcCurrency(e.target.value.toUpperCase())}
              placeholder="USD"
              className="w-20 rounded-lg border border-gray-300 px-2 py-2 text-sm uppercase"
              required
            />
          </div>
          <input
            type="text"
            value={svcDescription}
            onChange={(e) => setSvcDescription(e.target.value)}
            placeholder="Optional description of what this consultation includes"
            className="md:col-span-4 rounded-lg border border-gray-300 px-3 py-2 text-sm"
          />
          <button
            type="submit"
            disabled={svcSaving}
            className="inline-flex items-center justify-center gap-2 rounded-lg bg-[#006666] px-4 py-2 text-sm font-medium text-white hover:bg-[#005252] disabled:opacity-60"
          >
            <Save className="w-4 h-4" />
            {svcSaving ? 'Saving...' : editingServiceId ? 'Update Service' : 'Add Service'}
          </button>
        </form>

        {svcLoading ? (
          <div className="text-sm text-gray-500 py-4">Loading consultation services...</div>
        ) : services.length === 0 ? (
          <div className="text-sm text-gray-500 py-4">
            No consultation services configured yet. Add your first service above so patients can book with you.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="min-w-full divide-y divide-gray-200 text-sm">
              <thead className="bg-gray-50 text-xs font-semibold text-gray-600 uppercase">
                <tr>
                  <th className="px-4 py-3 text-left">Service</th>
                  <th className="px-4 py-3 text-left">Type</th>
                  <th className="px-4 py-3 text-left">Duration</th>
                  <th className="px-4 py-3 text-left">Fee</th>
                  <th className="px-4 py-3 text-left">Status</th>
                  <th className="px-4 py-3 text-right">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-gray-100">
                {services.map((svc) => (
                  <tr key={svc.id} className="hover:bg-gray-50/50">
                    <td className="px-4 py-3">
                      <div className="font-medium text-gray-900">{svc.name}</div>
                      {svc.description && <div className="text-xs text-gray-500">{svc.description}</div>}
                    </td>
                    <td className="px-4 py-3 text-gray-700">{svc.consultationType}</td>
                    <td className="px-4 py-3 text-gray-700">{svc.durationMinutes} min</td>
                    <td className="px-4 py-3 font-medium text-gray-900">
                      {svc.currency} {Number(svc.price).toFixed(2)}
                    </td>
                    <td className="px-4 py-3">
                      <span
                        className={`inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium ${
                          svc.isActive ? 'bg-green-100 text-green-800' : 'bg-gray-100 text-gray-700'
                        }`}
                      >
                        {svc.isActive ? 'ACTIVE' : 'INACTIVE'}
                      </span>
                    </td>
                    <td className="px-4 py-3 text-right space-x-3">
                      <button
                        type="button"
                        onClick={() => handleEditConsultationService(svc)}
                        className="text-xs font-medium text-[#006666] hover:underline"
                      >
                        Edit
                      </button>
                      <button
                        type="button"
                        onClick={() => handleToggleConsultationService(svc)}
                        className="text-xs font-medium text-gray-600 hover:underline"
                      >
                        {svc.isActive ? 'Deactivate' : 'Activate'}
                      </button>
                      <button
                        type="button"
                        onClick={() => handleDeleteConsultationService(svc)}
                        className="text-xs font-medium text-red-600 hover:underline"
                      >
                        Delete
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {bulkCancelOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/50 p-4">
          <div className="bg-white rounded-xl shadow-xl max-w-md w-full p-6 space-y-4">
            <div className="flex items-start justify-between gap-2">
              <div className="flex items-center gap-2">
                <AlertTriangle className="w-5 h-5 text-red-600 shrink-0" />
                <h3 className="text-base font-bold text-gray-900">Cancel Day Appointments</h3>
              </div>
              <button
                type="button"
                onClick={() => setBulkCancelOpen(false)}
                className="text-gray-400 hover:text-gray-600"
                aria-label="Close modal"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {bulkCancelResult ? (
              <div className="space-y-3 text-sm text-gray-700">
                <div className="rounded-lg bg-green-50 border border-green-200 p-3 space-y-1">
                  <p className="font-semibold text-green-800">Cancellation Summary ({bulkCancelResult.date})</p>
                  <p>Appointments cancelled: {bulkCancelResult.cancelledCount}</p>
                  <p>Protected (in progress): {bulkCancelResult.protectedInProgressCount}</p>
                  <p>Slots blocked: {bulkCancelResult.slotsBlockedCount}</p>
                  <p>Notifications queued: {bulkCancelResult.notificationsQueued}</p>
                </div>
                <div className="flex justify-end">
                  <button
                    type="button"
                    onClick={() => setBulkCancelOpen(false)}
                    className="px-4 py-2 rounded-lg text-sm font-semibold text-white bg-[#006666] hover:bg-[#005252]"
                  >
                    Done
                  </button>
                </div>
              </div>
            ) : (
              <div className="space-y-3">
                <p className="text-xs text-gray-600">
                  You&apos;re about to cancel all eligible appointments for this date. Affected patients will be notified.
                </p>
                <div>
                  <label className="block text-xs font-medium text-gray-700 mb-1">Date</label>
                  <input
                    type="date"
                    value={bulkCancelDate}
                    onChange={(e) => {
                      const next = e.target.value;
                      setBulkCancelDate(next);
                      if (next) void loadBulkCancelPreview(next);
                    }}
                    className="w-full text-sm border border-gray-300 rounded-md px-3 py-2"
                  />
                </div>
                {bulkCancelPreview && (
                  <div className="rounded-lg bg-red-50 border border-red-200 p-3 text-xs space-y-1">
                    <p className="font-semibold text-red-800">Eligible to cancel: {bulkCancelPreview.eligibleCount}</p>
                    {bulkCancelPreview.protectedInProgressCount > 0 && (
                      <p className="text-gray-700">Protected (in progress): {bulkCancelPreview.protectedInProgressCount}</p>
                    )}
                  </div>
                )}
                <div>
                  <label className="block text-xs font-medium text-gray-700 mb-1">Cancellation Reason</label>
                  <select
                    value={bulkCancelReason}
                    onChange={(e) => setBulkCancelReason(e.target.value)}
                    className="w-full text-sm border border-gray-300 rounded-md px-3 py-2"
                  >
                    {BULK_CANCEL_REASONS.map((r) => (
                      <option key={r} value={r}>{r}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-xs font-medium text-gray-700 mb-1">Optional Explanation</label>
                  <textarea
                    rows={2}
                    value={bulkCancelRemarks}
                    onChange={(e) => setBulkCancelRemarks(e.target.value)}
                    placeholder="Optional note for affected patients"
                    className="w-full text-sm border border-gray-300 rounded-md px-3 py-2"
                  />
                </div>
                {bulkCancelError && (
                  <p className="text-xs text-red-600 font-medium">{bulkCancelError}</p>
                )}
                <div className="flex justify-end gap-2 pt-2">
                  <button
                    type="button"
                    onClick={() => setBulkCancelOpen(false)}
                    disabled={bulkCancelLoading}
                    className="px-3 py-2 rounded-lg text-xs font-semibold border border-gray-300 text-gray-700 hover:bg-gray-50"
                  >
                    Keep Appointments
                  </button>
                  <button
                    type="button"
                    onClick={handleConfirmBulkCancel}
                    disabled={bulkCancelLoading || !bulkCancelPreview || bulkCancelPreview.eligibleCount === 0}
                    className="px-4 py-2 rounded-lg text-xs font-semibold text-white bg-red-600 hover:bg-red-700 disabled:opacity-50"
                  >
                    {bulkCancelLoading ? 'Processing...' : 'Cancel All'}
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
};
export default ScheduleManagementPage;
