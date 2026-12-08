import React, { useState, useEffect } from 'react';
import { useNavigate, useLocation, useParams, Link } from 'react-router-dom';
import { useAuth } from '@/context/AuthContext';
import {
  CheckCircle2,
  AlertTriangle,
  ArrowRight,
  ArrowLeft,
  FileText,
  Calendar,
  Lock,
  ShieldCheck,
  Building,
  Clock,
  Bell,
  Plus,
  Activity,
  ChevronLeft,
  ChevronRight,
  MapPin,
  Send,
  Smartphone,
  CreditCard,
  AlertCircle,
} from 'lucide-react';
import { TreatmentOfferState, dtoToOfferState, enrichOfferStateWithPatient } from './types';
import { patientService } from '@/services/patientService';
import {
  appointmentService,
  AppointmentDTO,
  ScheduleSlotDTO,
  formatAppointmentError,
} from '@/services/appointmentService';
import { facilityService, FacilityRoomDTO } from '@/services/facilityService';
import {
  treatmentOfferService,
  PreOpClearanceDTO,
  BoundFinancingOfferDTO,
  formatTreatmentOfferError,
} from '@/services/treatmentOfferService';
import { extractCleanClinicalIndication } from '@/utils/clinicalDataSanitizer';
import {
  dynamicConsultationService,
  HolidayDTO,
  AppointmentPolicyDTO,
} from '@/services/dynamicConsultationService';

interface ProcedureSchedulingPageProps {
  initialMode?: 'select' | 'review' | 'confirmed';
}

export const ProcedureSchedulingPage: React.FC<ProcedureSchedulingPageProps> = ({ initialMode }) => {
  const navigate = useNavigate();
  const location = useLocation();
  const { id } = useParams<{ id: string }>();
  const { user } = useAuth();

  // Load offer state from navigation payload or fetch live by offer ID
  const incomingOffer = location.state as TreatmentOfferState | undefined;
  const [offer, setOffer] = useState<TreatmentOfferState>(
    incomingOffer || {
      patientId: '',
      patientName: 'Patient Record',
      patientCid: '',
      patientAge: '',
      patientGender: '',
      patientBlood: '',
      patientAllergy: '',
      insuranceStatus: 'Self-Pay / Clinical Financing',
      referralId: '',
      cptCode: '',
      procedureName: 'Clinical Procedure',
      department: 'Clinical Department',
      facility: user.organization || 'Clinical Center',
      clinicalNecessity: '',
      baselineFee: 0,
      discountEnabled: false,
      discountMode: 'fixed',
      discountValue: 0,
      calculatedDiscount: 0,
      netProcedureCost: 0,
      financingPackageId: '',
      financingPackageName: 'Pending Financing Plan',
      monthlyInstallment: '$0.00',
      termMonths: 12,
      apr: '0.0%',
      totalPayable: '$0.00',
      offerTitle: 'Treatment Proposal',
      expirationDate: '',
      clinicalHoldDays: 14,
      doctorNotes: '',
      complianceConfirmed: false,
      clinicianAttested: false,
      offerId: id || '',
      attendingDoctor: user.fullName || 'Attending Physician',
      doctorSpecialty: user.specialty || 'Specialist',
      auditHash: '',
    }
  );

  const [resolvedFacilityId, setResolvedFacilityId] = useState<string>('');
  const [facilityTimezone, setFacilityTimezone] = useState<string>('UTC');
  const [facilityCurrency, setFacilityCurrency] = useState<string>('USD');
  const [facilityRooms, setFacilityRooms] = useState<FacilityRoomDTO[]>([]);
  const [liveSlots, setLiveSlots] = useState<ScheduleSlotDTO[]>([]);
  const [weekOffset, setWeekOffset] = useState<number>(0);
  const [isSlotsLoading, setIsSlotsLoading] = useState<boolean>(false);
  const [selectedSlot, setSelectedSlot] = useState<ScheduleSlotDTO | null>(null);
  const [activeHoldId, setActiveHoldId] = useState<string | null>(null);
  const [clearance, setClearance] = useState<PreOpClearanceDTO | null>(null);
  const [boundFinancing, setBoundFinancing] = useState<BoundFinancingOfferDTO | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);

  // Dynamic Appointment Policies & Holiday Calendar
  const [holidays, setHolidays] = useState<HolidayDTO[]>([]);
  const [appointmentPolicy, setAppointmentPolicy] = useState<AppointmentPolicyDTO | null>(null);

  useEffect(() => {
    let active = true;
    dynamicConsultationService.getHolidays().then((hList) => {
      if (active) setHolidays(hList);
    });
    dynamicConsultationService.getAppointmentPolicy(resolvedFacilityId).then((pol) => {
      if (active) setAppointmentPolicy(pol);
    });
    return () => {
      active = false;
    };
  }, [resolvedFacilityId]);

  useEffect(() => {
    if (!id) return;
    let cancelled = false;
    setLoadError(null);

    treatmentOfferService.getTreatmentOffer(id)
      .then(async (dto) => {
        if (cancelled) return;
        if (dto.facilityId) {
          setResolvedFacilityId(dto.facilityId);
        }
        const mapped = dtoToOfferState(dto);
        if (dto.patientProfileId) {
          try {
            const p = await patientService.getPatientById(dto.patientProfileId);
            enrichOfferStateWithPatient(mapped, p);
          } catch {
            // Optional patient profile enrichment
          }
        }
        if (!cancelled) setOffer(mapped);
      })
      .catch((err: unknown) => {
        if (!cancelled) setLoadError(formatTreatmentOfferError(err));
      });

    treatmentOfferService.getPreOpClearance(id)
      .then((clr) => {
        if (!cancelled) setClearance(clr);
      })
      .catch(() => {
        if (!cancelled) setClearance(null);
      });

    treatmentOfferService.getBoundFinancing(id)
      .then((fin) => {
        if (!cancelled) setBoundFinancing(fin);
      })
      .catch(() => {
        if (!cancelled) setBoundFinancing(null);
      });

    return () => {
      cancelled = true;
    };
  }, [id]);

  const doctorName = user?.fullName ? `Dr. ${user.fullName.replace(/^Dr\.\s*/i, '')}` : offer.attendingDoctor || 'Attending Physician';
  const cleanDocBase = (user?.fullName || '').replace(/^Dr\.\s*/i, '').replace(/,.*$/, '').trim();
  const doctorShortName = cleanDocBase ? `Dr. ${cleanDocBase.split(/\s+/).pop()}` : (offer.attendingDoctor || 'Attending Physician');
  const doctorInitials = (user?.fullName || offer.attendingDoctor || 'AP')
    .replace(/^Dr\.\s*/i, '')
    .split(' ')
    .filter(Boolean)
    .map(n => n[0])
    .join('')
    .slice(0, 2)
    .toUpperCase();
  const patientInitials = (offer.patientName || 'PT')
    .split(' ')
    .filter(Boolean)
    .map(n => n[0])
    .join('')
    .slice(0, 2)
    .toUpperCase();

  // Determine active view mode: 'select' (1:10206), 'review' (1:10786), 'confirmed' (1:11274)
  const resolveInitialMode = React.useCallback((): 'select' | 'review' | 'confirmed' => {
    if (initialMode) return initialMode;
    if (location.pathname.endsWith('/review')) return 'review';
    if (location.pathname.endsWith('/scheduled')) return 'confirmed';
    return 'select';
  }, [initialMode, location.pathname]);

  const [mode, setMode] = useState<'select' | 'review' | 'confirmed'>(resolveInitialMode);
  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const [bookedAppointment, setBookedAppointment] = useState<AppointmentDTO | null>(null);
  const [isBooking, setIsBooking] = useState<boolean>(false);
  const [bookingError, setBookingError] = useState<string | null>(null);
  const [selectedDayIndex, setSelectedDayIndex] = useState<number>(2);

  // Dynamic upcoming week calculation for procedural scheduling
  const nextTargetDate = React.useMemo(() => {
    const d = new Date();
    d.setDate(d.getDate() + 3);
    return d;
  }, []);

  const weekDays = React.useMemo(() => {
    const start = new Date(nextTargetDate);
    start.setDate(start.getDate() + weekOffset * 7);
    // Find monday of that target week
    const day = start.getDay();
    const diff = start.getDate() - day + (day === 0 ? -6 : 1);
    const mon = new Date(start.setDate(diff));

    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return [0, 1, 2, 3, 4, 5, 6].map((offset) => {
      const cur = new Date(mon);
      cur.setDate(mon.getDate() + offset);
      return {
        name: names[offset],
        dateLabel: cur.toLocaleDateString('en-US', { month: 'short', day: 'numeric' }),
        fullDateStr: cur.toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric', year: 'numeric' }),
        iso: cur.toISOString().split('T')[0],
      };
    });
  }, [nextTargetDate, weekOffset]);

  const selectedDayIso = weekDays[selectedDayIndex]?.iso;
  const morningSlots = React.useMemo(() => {
    return liveSlots.filter((slot) => {
      if (selectedDayIso && slot.slotDate && slot.slotDate !== selectedDayIso) return false;
      const h = parseInt(slot.startTime?.split(':')[0] || '0', 10);
      return h < 13;
    });
  }, [liveSlots, selectedDayIso]);
  const afternoonSlots = React.useMemo(() => {
    return liveSlots.filter((slot) => {
      if (selectedDayIso && slot.slotDate && slot.slotDate !== selectedDayIso) return false;
      const h = parseInt(slot.startTime?.split(':')[0] || '0', 10);
      return h >= 13;
    });
  }, [liveSlots, selectedDayIso]);

  useEffect(() => {
    setMode(resolveInitialMode());
  }, [resolveInitialMode]);

  // Load live facility rooms and schedule slots
  useEffect(() => {
    let cancelled = false;
    const loadSchedulingData = async () => {
      let facId = resolvedFacilityId;
      if (!facId) {
        try {
          const facs = await facilityService.getFacilities({ limit: 5 });
          if (facs.data && facs.data.length > 0) {
            facId = facs.data[0].id;
            if (!cancelled) setResolvedFacilityId(facId);
          }
        } catch {
          return;
        }
      }
      if (!facId || cancelled) return;

      try {
        const facDetails = await facilityService.getFacilityById(facId);
        if (!cancelled && facDetails) {
          if (facDetails.timezone) setFacilityTimezone(facDetails.timezone);
          if (facDetails.billingCurrency) setFacilityCurrency(facDetails.billingCurrency);
        }
      } catch {}

      try {
        const rooms = await facilityService.getFacilityRooms(facId);
        if (!cancelled) setFacilityRooms(rooms);
      } catch {
        // Rooms optional
      }

      try {
        setIsSlotsLoading(true);
        const doctorProfileId =
          offer.doctorProfileId ||
          offer.attendingDoctorId ||
          (user as { profile?: { id?: string } })?.profile?.id ||
          user?.id ||
          '';

        if (doctorProfileId && weekDays.length > 0) {
          const fromDate = weekDays[0].iso;
          const toDate = weekDays[weekDays.length - 1].iso;
          const availability = await appointmentService.getDoctorAvailability(doctorProfileId, {
            fromDate,
            toDate,
            facilityId: facId,
          });
          if (!cancelled) {
            if (availability.timezone) setFacilityTimezone(availability.timezone);
            const slots = Array.isArray(availability.slots) ? availability.slots : [];
            setLiveSlots(slots);
            const targetIso = weekDays[selectedDayIndex]?.iso;
            const daySlots = slots.filter((s) => s.slotDate === targetIso);
            let firstAvailable = daySlots.find((s) => s.status === 'AVAILABLE');
            if (!firstAvailable) {
              const firstAvailIdx = weekDays.findIndex((wd) =>
                slots.some((s) => s.slotDate === wd.iso && s.status === 'AVAILABLE')
              );
              if (firstAvailIdx >= 0) {
                setSelectedDayIndex(firstAvailIdx);
                firstAvailable = slots.find(
                  (s) => s.slotDate === weekDays[firstAvailIdx].iso && s.status === 'AVAILABLE'
                );
              }
            }
            setSelectedSlot(firstAvailable || null);
          }
        } else if (!cancelled) {
          setLiveSlots([]);
          setSelectedSlot(null);
        }
      } catch {
        if (!cancelled) {
          setLiveSlots([]);
          setSelectedSlot(null);
        }
      } finally {
        if (!cancelled) setIsSlotsLoading(false);
      }
    };
    loadSchedulingData();
    return () => {
      cancelled = true;
    };
  }, [resolvedFacilityId, weekDays]);

  useEffect(() => {
    const searchParams = new URLSearchParams(location.search);
    const appointmentId = searchParams.get('appointmentId') || offer.appointmentId;
    if (appointmentId) {
      appointmentService.getAppointmentById(appointmentId)
        .then((appt) => {
          setBookedAppointment(appt);
        })
        .catch((err: unknown) => {
          setBookingError(formatAppointmentError(err));
        });
    } else if (offer.patientId && (location.pathname.endsWith('/scheduled') || location.pathname.endsWith('/appointment'))) {
      appointmentService.listAppointments({ patientProfileId: offer.patientId, limit: 1 })
        .then((res) => {
          if (res.data && res.data.length > 0) {
            setBookedAppointment(res.data[0]);
          }
        })
        .catch((err: unknown) => {
          setBookingError(formatAppointmentError(err));
        });
    }
  }, [location.search, location.pathname, offer.appointmentId, offer.patientId]);

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => setToastMessage(null), 3500);
  };

  // Step transitions
  const handleProceedToReview = async () => {
    if (!selectedSlot) {
      triggerToast('Please select an available procedural slot before continuing.');
      return;
    }
    if (resolvedFacilityId && !activeHoldId) {
      try {
        const hold = await appointmentService.createAppointmentHold({
          facilityId: resolvedFacilityId,
          slotId: selectedSlot.id,
          procedureCategory: 'CATH_LAB',
          holdDurationMinutes: appointmentPolicy?.slotHoldMinutes || 45,
        });
        const realHoldId = hold?.holdId || hold?.id;
        if (realHoldId) setActiveHoldId(realHoldId);
      } catch (err: unknown) {
        triggerToast(`Slot hold error: ${formatAppointmentError(err)}`);
        return;
      }
    }
    setMode('review');
    navigate(`/treatment-offers/${offer.offerId}/schedule/review`, { state: offer });
  };

  const handleBackToSelect = async () => {
    if (activeHoldId) {
      try {
        await appointmentService.releaseAppointmentHold(activeHoldId);
      } catch {
        // Best-effort hold release
      }
      setActiveHoldId(null);
    }
    setMode('select');
    navigate(`/treatment-offers/${offer.offerId}/schedule`, { state: offer });
  };

  const handleCancelScheduling = async () => {
    if (activeHoldId) {
      try {
        await appointmentService.releaseAppointmentHold(activeHoldId);
      } catch {
        // Best-effort hold release
      }
      setActiveHoldId(null);
    }
    navigate(`/treatment-offers/${offer.offerId}/clearance`, { state: offer });
  };

  const handleConfirmBooking = async () => {
    if (isBooking) return;
    setIsBooking(true);
    setBookingError(null);
    try {
      if (!selectedSlot) {
        throw new Error('Please select an authentic procedural slot before confirming reservation.');
      }
      if (!canConfirmBooking) {
        throw new Error(bookingGateReason || 'Required clinical or financing gates are not yet satisfied.');
      }

      const doctorProfileId =
        offer.doctorProfileId ||
        offer.attendingDoctorId ||
        (user as { profile?: { id?: string } })?.profile?.id ||
        user?.id ||
        (user as { sub?: string })?.sub ||
        '';
      const patientProfileId = offer.patientId;
      if (!patientProfileId) {
        throw new Error('Patient profile identifier is required for scheduling.');
      }

      const dateStr = selectedSlot.slotDate;
      const startTime = selectedSlot.startTime;
      const endTime = selectedSlot.endTime;
      const durationMinutes = selectedSlot.durationMinutes || 90;

      // Fetch authentic facility ID if not already resolved from offer
      let facilityId = resolvedFacilityId;
      if (!facilityId) {
        const facs = await facilityService.getFacilities();
        if (facs.data && facs.data.length > 0) {
          facilityId = facs.data[0].id;
        }
      }
      if (!facilityId) {
        throw new Error('Facility identifier is required for scheduling.');
      }

      const isOfferUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(offer.offerId);

      const newAppt = await appointmentService.createAppointment({
        doctorProfileId,
        patientProfileId,
        facilityId,
        appointmentDate: dateStr,
        startTime,
        endTime,
        durationMinutes,
        type: 'IN_PERSON',
        reason: offer.procedureName || 'Scheduled Clinical Procedure',
        notes: `Procedure booking for Treatment Offer #${offer.offerId}`,
        ...(selectedSlot?.scheduleId ? { scheduleId: selectedSlot.scheduleId } : {}),
        ...(selectedSlot?.id ? { slotId: selectedSlot.id } : {}),
        ...(activeHoldId ? { holdId: activeHoldId } : {}),
        ...(isOfferUuid ? { treatmentOfferId: offer.offerId } : {}),
      });

      // Backend atomically converts hold to BOOKED; clear local reference after success
      setActiveHoldId(null);
      setBookedAppointment(newAppt);
      setMode('confirmed');
      navigate(`/treatment-offers/${offer.offerId}/scheduled?appointmentId=${encodeURIComponent(newAppt.id)}`, {
        state: {
          ...offer,
          appointmentId: newAppt.id,
        },
      });
      triggerToast(`Appointment #${newAppt.appointmentNumber || newAppt.id.slice(0, 8)} locked into procedural schedule.`);
    } catch (err: unknown) {
      const msg = formatAppointmentError(err);
      setBookingError(msg);
      triggerToast(`Scheduling error: ${msg}`);
      // Do NOT set mode to 'confirmed' on failure; keep clinician on review screen
    } finally {
      setIsBooking(false);
    }
  };

  const handleGoToAppointmentDetails = () => {
    const apptId = bookedAppointment?.id || offer.appointmentId;
    const url = apptId
      ? `/treatment-offers/${offer.offerId}/appointment?appointmentId=${encodeURIComponent(apptId)}`
      : `/treatment-offers/${offer.offerId}/appointment`;
    navigate(url, { state: { ...offer, appointmentId: apptId } });
  };

  const handleGoToPreOpChecklist = () => {
    const apptId = bookedAppointment?.id || offer.appointmentId;
    const url = apptId
      ? `/treatment-offers/${offer.offerId}/pre-op?appointmentId=${encodeURIComponent(apptId)}`
      : `/treatment-offers/${offer.offerId}/pre-op`;
    navigate(url, { state: { ...offer, appointmentId: apptId } });
  };

  const discountPercent = offer.baselineFee > 0 ? Math.round((offer.calculatedDiscount / offer.baselineFee) * 100) : 0;
  const financingStatus = String(boundFinancing?.status || '').toUpperCase();
  const isFinancingConfirmed = boundFinancing
    ? financingStatus === 'APPROVED' || financingStatus === 'ACTIVE'
    : !offer.financingEligible;
  const offerStatusUpper = String((offer as TreatmentOfferState & { status?: string }).status || '').toUpperCase();
  const isOfferAccepted = !offerStatusUpper || ['RATIFIED_ACCEPTED', 'ACCEPTED'].includes(offerStatusUpper);
  const clearanceRequirements = clearance?.requirements || [];
  const clearanceCompleted = clearance?.completedGatesCount ?? clearanceRequirements.filter((r) => ['CLEARED', 'APPROVED', 'WAIVED'].includes(String(r.status).toUpperCase())).length;
  const clearanceTotal = clearance?.totalGatesCount ?? clearanceRequirements.length;
  const clearancePercentage = clearance?.readinessPercentage ?? (clearanceTotal > 0 ? Math.round((clearanceCompleted / clearanceTotal) * 100) : 0);
  const isClearanceReady = clearance ? clearance.overallStatus === 'CLEARED' : false;
  const bookingGateReason = !selectedSlot
    ? 'Select an available procedure slot first.'
    : !isOfferAccepted
    ? `Treatment offer must be accepted by the patient (current status: ${offerStatusUpper || 'PENDING'}).`
    : !isFinancingConfirmed
    ? `Financing approval is required before scheduling (status: ${financingStatus || 'PENDING'}).`
    : !clearance
    ? 'Verifying clinical clearance requirements...'
    : !isClearanceReady
    ? `Pre-procedure clinical clearance is incomplete (${clearance.overallStatus}).`
    : null;
  const canConfirmBooking = Boolean(!isBooking && selectedSlot && isOfferAccepted && isFinancingConfirmed && isClearanceReady);

  return (
    <div className="w-full bg-[#f8f9fa] min-h-screen text-[#0f172a] font-['Plus_Jakarta_Sans',sans-serif] flex flex-col">
      {/* Toast Notification */}
      {toastMessage && (
        <div className="fixed bottom-6 right-6 z-50 bg-[#0f172a] text-white px-4 py-3 rounded-xl shadow-xl flex items-center gap-2 border border-slate-700 animate-in fade-in slide-in-from-bottom-2">
          <CheckCircle2 className="w-5 h-5 text-emerald-400" />
          <span className="text-sm font-medium">{toastMessage}</span>
        </div>
      )}

      {/* TOP WORKSPACE HEADER (Responsive) */}
      <header className="min-h-14 border-b border-[#e1e3e4] bg-[#f8f9fa] px-4 sm:px-6 lg:px-8 py-2 flex items-center justify-between gap-3 flex-wrap shrink-0">
        <div className="flex items-center gap-1.5 sm:gap-2 text-xs text-slate-500 font-medium flex-wrap min-w-0">
          <span className="font-semibold text-slate-700">Clinical Workspace</span>
          <span>&gt;</span>
          <span className="text-[#3f1d8b] font-bold">Enterprise View</span>
          <span>•</span>
          <Link to="/patients" className="hover:text-slate-800 transition-colors">Patients</Link>
          <span>/</span>
          <Link to={`/patients/${offer.patientId}`} className="hover:text-slate-800 transition-colors truncate max-w-[200px] sm:max-w-none">
            {offer.patientName} ({offer.patientCid})
          </Link>
          <span>/</span>
          <Link to={`/treatment-offers/${offer.offerId}/clearance`} className="hover:text-slate-800 transition-colors">
            Clearance Handoff
          </Link>
          <span>/</span>
          <span className="bg-purple-100 text-[#3f1d8b] font-bold px-2 py-0.5 rounded text-[11px]">
            {mode === 'select' && 'Doctor Procedure Availability'}
            {mode === 'review' && 'Slot Confirmation & Final Review'}
            {mode === 'confirmed' && 'Procedure Scheduled Successfully'}
          </span>
        </div>

        <div className="flex items-center gap-2 sm:gap-3 shrink-0">
          <div className="hidden sm:flex items-center gap-1.5 text-xs font-semibold text-emerald-700 bg-emerald-50 px-2.5 py-1 rounded-full border border-emerald-200">
            <span className="size-2 rounded-full bg-emerald-500 animate-pulse" />
            <span>Live EHR Sync</span>
          </div>

          <button
            type="button"
            className="p-1.5 rounded-full hover:bg-slate-200/60 text-slate-600 transition-colors relative"
            aria-label="Notifications"
          >
            <Bell className="size-4" />
          </button>

          <button
            type="button"
            onClick={() => navigate(offer.patientId ? `/treatment-offers/new/step-1?patientId=${encodeURIComponent(offer.patientId)}` : '/treatment-offers/new/step-1')}
            className="h-8 px-3 rounded-full text-white font-medium text-xs bg-gradient-to-b from-[#a44cff] to-[#5b14b8] flex items-center gap-1.5 shadow-xs hover:opacity-95 cursor-pointer"
          >
            <Plus className="size-3.5" />
            <span>New Encounter</span>
          </button>

          <div className="flex items-center gap-2 pl-2 border-l border-slate-200">
            <div className="size-7 rounded-full bg-[#3f1d8b] text-white flex items-center justify-center font-bold text-xs">
              {doctorInitials}
            </div>
            <div className="text-left hidden md:block">
              <span className="text-xs font-bold block text-slate-800 leading-tight">{doctorName}</span>
              <span className="text-[10px] text-slate-500 block leading-tight">Attending Physician</span>
            </div>
          </div>
        </div>
      </header>

      {/* PATIENT CLINICAL CONTEXT RIBBON */}
      <div className="border-b border-[#e1e3e4] bg-white px-4 sm:px-6 lg:px-8 py-3 shrink-0">
        <div className="max-w-[1280px] mx-auto flex items-center justify-between flex-wrap gap-4">
          <div className="flex items-center gap-3">
            <div className="size-10 rounded-xl bg-[#3f1d8b] text-white flex items-center justify-center font-bold text-sm shrink-0">
              {patientInitials}
            </div>
            <div className="flex flex-col">
              <div className="flex items-center gap-2">
                <span className="font-bold text-sm text-[#0f172a]">{offer.patientName}</span>
                <span className="text-xs text-slate-400 font-mono">CID {offer.patientCid}</span>
                {offer.patientAllergy && (
                  <span className="bg-rose-50 text-rose-700 border border-rose-200 text-[10px] font-bold px-1.5 py-0.2 rounded">
                    Allergy: {offer.patientAllergy}
                  </span>
                )}
              </div>
              <div className="flex items-center gap-2 text-xs text-slate-500 font-medium">
                <span>
                  {[offer.patientAge ? `${offer.patientAge} yrs` : null, offer.patientGender || null].filter(Boolean).join(' • ') || 'Demographics on file'}
                </span>
                <span>•</span>
                <span>Blood: {offer.patientBlood || 'On file'}</span>
                <span>•</span>
                <span className="text-emerald-700 font-semibold">{offer.insuranceStatus || 'Self-Pay / Clinical Financing'}</span>
              </div>
            </div>
          </div>

          <div className="bg-[#fafafc] border border-slate-200 px-3.5 py-1.5 rounded-xl flex items-center gap-3">
            <div className="flex flex-col text-right">
              <span className="text-[9px] uppercase font-bold text-slate-400 tracking-wider">TARGET PROCEDURE</span>
              <span className="text-xs font-bold text-[#0f172a]">{offer.procedureName}</span>
              <span className="text-[10px] text-slate-500 font-mono">
                {offer.cptCode ? `CPT #${offer.cptCode}` : 'CPT Pending'} • Tier 1 Outpatient
              </span>
            </div>
          </div>
        </div>
      </div>

      {loadError && (
        <div className="max-w-[1280px] w-full mx-auto px-8 pt-4">
          <div className="bg-red-50 border border-red-200 text-red-800 px-4 py-3 rounded-xl text-xs font-medium flex items-center gap-2">
            <AlertTriangle className="w-4 h-4 text-red-600 shrink-0" />
            <span>Unable to load live treatment offer scheduling context: {loadError}</span>
          </div>
        </div>
      )}

      {/* ========================================================================= */}
      {/* MODE 1: CATH LAB PROCEDURAL SLOT SELECTION (FIGMA NODE 1:10206)           */}
      {/* ========================================================================= */}
      {mode === 'select' && (
        <main className="flex-1 overflow-y-auto px-8 py-6 max-w-[1280px] w-full mx-auto flex flex-col gap-6 animate-in fade-in">
          {/* Header Bar */}
          <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
            <div>
              <div className="flex items-center gap-2 mb-1">
                <h1 className="text-2xl font-bold tracking-tight text-[#0f172a]">
                  Doctor Procedure Availability & Slot Selection
                </h1>
                <span className="bg-cyan-50 text-cyan-800 border border-cyan-200 text-xs font-bold px-2.5 py-0.5 rounded-full">
                  {isFinancingConfirmed ? 'Financial Clearance Ratified' : 'Financing Pending Review'} • Offer #{offer.offerId}
                </span>
              </div>
              <p className="text-xs text-slate-500">
                Select an available doctor procedure slot from {doctorName}'s assigned clinic schedule at {offer.facility || user.organization || 'the facility'}.
              </p>
            </div>

            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => {
                  setWeekOffset((prev) => prev);
                  triggerToast('Refreshing doctor procedure availability...');
                }}
                className="border border-[#e2e8f0] bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold px-3 py-1.5 rounded-lg transition-colors flex items-center gap-1.5 cursor-pointer"
              >
                <span>Refresh Availability</span>
              </button>
              <button
                type="button"
                onClick={async () => {
                  if (!activeHoldId) {
                    triggerToast(selectedSlot ? 'Slot selected; hold will be created when proceeding to review.' : 'No active slot hold.');
                    return;
                  }
                  try {
                    const hold = await appointmentService.getAppointmentHold(activeHoldId);
                    triggerToast(`Hold active (${hold.remainingSeconds ? `${Math.ceil(hold.remainingSeconds / 60)}m remaining` : 'Active'}).`);
                  } catch (err: unknown) {
                    triggerToast(formatAppointmentError(err));
                  }
                }}
                className="border border-[#e2e8f0] bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold px-3 py-1.5 rounded-lg transition-colors flex items-center gap-1.5 cursor-pointer"
              >
                <span>Recheck Hold Status</span>
              </button>
            </div>
          </div>

          {/* Procedure & Facility Quick Spec Card (Horizontal Ribbon - Figma 1:10206) */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-4 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] grid grid-cols-2 md:grid-cols-5 gap-3 text-xs">
            <div className="flex flex-col gap-0.5">
              <span className="text-[10px] uppercase font-bold text-slate-400">MEDICAL SERVICES</span>
              <span className="font-bold text-slate-800">{offer.procedureName}</span>
              <span className="text-[11px] text-slate-500">
                {offer.cptCode ? `CPT #${offer.cptCode}` : 'CPT Pending'} • Tier 1 Outpatient
              </span>
            </div>
            <div className="flex flex-col gap-0.5">
              <span className="text-[10px] uppercase font-bold text-slate-400">ESTIMATED DURATION</span>
              <span className="font-bold text-[#3f1d8b]">90 Min OR / Slot</span>
              <span className="text-[11px] text-slate-500">Plus 120 Min Monitored Recovery</span>
            </div>
            <div className="flex flex-col gap-0.5">
              <span className="text-[10px] uppercase font-bold text-slate-400">SUPERVISING ATTENDING</span>
              <span className="font-bold text-slate-800">{doctorName}, MD</span>
              <span className="text-[11px] text-slate-500">
                {user.specialty || 'Attending Specialist'}
                {user.profile?.licenseNumber ? ` • Lic #${user.profile.licenseNumber}` : ''}
              </span>
            </div>
            <div className="flex flex-col gap-0.5">
              <span className="text-[10px] uppercase font-bold text-slate-400">FACILITY / UNIT</span>
              <span className="font-bold text-slate-800">
                {offer.facility || user.organization || 'Facility Pending'}
              </span>
              <span className="text-[11px] text-slate-500">
                {facilityRooms[0]?.roomName || offer.department || 'Interventional Suite'}
              </span>
              <span className="text-[10px] text-purple-700 font-bold flex items-center gap-1 mt-0.5">
                <Clock className="size-3 text-purple-600" />
                {facilityTimezone} &bull; {facilityCurrency}
              </span>
            </div>
            <div className="bg-cyan-50/60 border border-cyan-200 p-2 rounded-xl flex flex-col gap-0.5 col-span-2 md:col-span-1">
              <span className="text-[10px] uppercase font-bold text-cyan-800 flex items-center gap-1">
                <ShieldCheck className="size-3 text-cyan-600" />
                PREP PROTOCOL
              </span>
              <span className="font-bold text-cyan-900 text-[11px]">NPO: Fasting 8 hrs prior</span>
              <span className="text-[10px] text-cyan-700">Pre-op Check-in 2.0h before slot</span>
            </div>
          </div>

          {/* 2-COLUMN SCHEDULING INTERACTION */}
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            {/* LEFT 2/3: CALENDAR & SLOTS */}
            <div className="lg:col-span-2 flex flex-col gap-6">
              {/* Date Navigator Card */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                  <div className="flex items-center gap-2">
                    <Calendar className="size-4 text-[#3f1d8b]" />
                    <h3 className="font-bold text-sm text-[#0f172a]">
                      Week of {weekDays[0]?.dateLabel} – {weekDays[weekDays.length - 1]?.dateLabel}
                    </h3>
                  </div>
                  <div className="flex items-center gap-1.5">
                    <button
                      type="button"
                      onClick={() => {
                        setWeekOffset((prev) => prev - 1);
                        setSelectedSlot(null);
                      }}
                      className="size-7 rounded-lg border border-slate-200 hover:bg-slate-50 flex items-center justify-center cursor-pointer transition-colors"
                      title="Previous Week"
                    >
                      <ChevronLeft className="size-4 text-slate-600" />
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setWeekOffset(0);
                        setSelectedSlot(null);
                      }}
                      className={`px-2.5 py-1 text-xs font-bold rounded-lg cursor-pointer transition-colors ${
                        weekOffset === 0
                          ? 'bg-[#3f1d8b] text-white shadow-xs'
                          : 'bg-slate-100 text-slate-700 hover:bg-slate-200'
                      }`}
                      title="Navigate to Target Week"
                    >
                      Target Week
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setWeekOffset((prev) => prev + 1);
                        setSelectedSlot(null);
                      }}
                      className="size-7 rounded-lg border border-slate-200 hover:bg-slate-50 flex items-center justify-center cursor-pointer transition-colors"
                      title="Next Week"
                    >
                      <ChevronRight className="size-4 text-slate-600" />
                    </button>
                  </div>
                </div>

                {/* Day selector pills */}
                <div className="grid grid-cols-5 gap-2">
                  {weekDays.map((wd, idx) => {
                    const isSelected = selectedDayIndex === idx;
                    const dayHoliday = holidays.find((h) => h.date === wd.iso);
                    return (
                      <div
                        key={wd.name}
                        onClick={() => {
                          setSelectedDayIndex(idx);
                          const targetIso = weekDays[idx]?.iso;
                          if (selectedSlot && selectedSlot.slotDate !== targetIso) {
                            setSelectedSlot(null);
                          }
                        }}
                        className={`rounded-xl p-3 text-center flex flex-col gap-1 cursor-pointer transition-all ${
                          isSelected
                            ? 'border-2 border-[#5b14b8] bg-[#1e1b4b] text-white shadow-sm relative'
                            : 'border border-slate-200 bg-slate-50/50 hover:bg-slate-50 text-slate-800'
                        }`}
                      >
                        <span className={`text-[10px] uppercase font-bold ${isSelected ? 'text-cyan-300' : 'text-slate-400'}`}>
                          {wd.name}
                        </span>
                        <span className={`text-base font-extrabold ${isSelected ? 'text-white' : 'text-slate-800'}`}>
                          {wd.dateLabel}
                        </span>
                        <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full ${
                          dayHoliday
                            ? 'bg-rose-100 text-rose-800 border border-rose-200'
                            : isSelected
                            ? 'bg-purple-500/30 text-purple-200'
                            : 'bg-cyan-50 text-cyan-800'
                        }`}>
                          {dayHoliday ? 'Holiday' : isSelected ? 'Selected' : 'Available'}
                        </span>
                        {isSelected && (
                          <span className="size-2 rounded-full bg-cyan-400 absolute top-2 right-2 animate-pulse" />
                        )}
                      </div>
                    );
                  })}
                </div>

                {/* Holiday Warning Banner */}
                {holidays.find((h) => h.date === weekDays[selectedDayIndex]?.iso) && (
                  <div className="bg-rose-50 border border-rose-200 rounded-xl p-3 flex items-center gap-2 text-rose-800 text-xs font-semibold">
                    <AlertTriangle className="size-4 shrink-0 text-rose-600" />
                    <span>
                      Facility Holiday: {holidays.find((h) => h.date === weekDays[selectedDayIndex]?.iso)?.name} — Procedural suites reserved for emergency cases per institutional policy.
                    </span>
                  </div>
                )}

                {/* Legend */}
                <div className="flex items-center gap-4 text-[11px] text-slate-500 pt-1 border-t border-slate-100 flex-wrap">
                  <span className="flex items-center gap-1.5">
                    <span className="size-2.5 rounded-full bg-cyan-500" /> Available
                  </span>
                  <span className="flex items-center gap-1.5 font-bold text-[#3f1d8b]">
                    <span className="size-2.5 rounded-full bg-[#3f1d8b]" /> Selected / Tentative Hold
                  </span>
                  <span className="flex items-center gap-1.5">
                    <span className="size-2.5 rounded-full bg-amber-400" /> Hold / Pending
                  </span>
                  <span className="flex items-center gap-1.5">
                    <span className="size-2.5 rounded-full bg-slate-300" /> Booked
                  </span>
                  <span className="flex items-center gap-1.5">
                    <span className="size-2.5 rounded-full bg-rose-500" /> Clinical Conflict
                  </span>
                </div>
              </div>

              {/* MORNING PROCEDURAL WINDOW (08:00 - 13:00) */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between border-b border-slate-100 pb-2">
                  <div className="flex items-center gap-2">
                    <Clock className="size-4 text-purple-700" />
                    <h4 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                      MORNING PROCEDURAL WINDOW (08:00 – 13:00)
                    </h4>
                  </div>
                  <span className="text-xs text-slate-400 font-medium">
                    {liveSlots.length > 0 ? `${liveSlots.length} Live Facility Slots` : 'Direct Scheduling Window'}
                  </span>
                </div>

                <div className="flex flex-col gap-3">
                  {isSlotsLoading ? (
                    <div className="border border-slate-200 bg-slate-50/80 rounded-xl p-5 text-center text-xs text-slate-500 animate-pulse">
                      Loading morning procedural slots...
                    </div>
                  ) : morningSlots.length === 0 ? (
                    <div className="border border-dashed border-slate-300 bg-slate-50 rounded-xl p-5 text-center text-xs text-slate-600">
                      <p className="font-bold text-slate-800">
                        {liveSlots.length === 0
                          ? 'No generated schedule slots available for this facility.'
                          : 'No morning procedure slots available for this date.'}
                      </p>
                      <p className="text-[11px] text-slate-500 mt-1">
                        {liveSlots.length === 0
                          ? 'Facility rooms and schedule profiles must be configured by a facility administrator before slots can be reserved.'
                          : 'Please select an available afternoon slot or choose another date on the calendar.'}
                      </p>
                    </div>
                  ) : (
                    morningSlots.map((slot) => {
                      const isSelected = selectedSlot?.id === slot.id;
                      const isBooked = slot.status !== 'AVAILABLE' && slot.status !== 'OPEN';
                      return (
                        <div
                          key={slot.id}
                          className={`rounded-xl p-3.5 flex items-center justify-between transition-colors ${
                            isSelected
                              ? 'border-2 border-[#5b14b8] bg-[#1e1b4b] text-white shadow-md'
                              : isBooked
                                ? 'border border-slate-200 bg-slate-50/60 opacity-70'
                                : 'border border-slate-200 hover:border-purple-300 bg-white'
                          }`}
                        >
                          <div className="flex items-center gap-4">
                            <div className="text-center w-24">
                              <span className={`text-xs font-bold block ${isSelected ? 'text-cyan-300' : 'text-slate-800'}`}>
                                {slot.startTime}
                              </span>
                              <span className={`text-[10px] ${isSelected ? 'text-purple-200' : 'text-slate-400'}`}>
                                {slot.endTime}
                              </span>
                            </div>
                            <div>
                              <div className="flex items-center gap-2">
                                <span className={`text-xs font-bold ${isSelected ? 'text-white' : 'text-slate-800'}`}>
                                  {facilityRooms[0]?.roomName || offer.facility || 'Procedure Suite'}
                                </span>
                                <span
                                  className={`text-[9px] font-bold px-1.5 py-0.5 rounded ${
                                    isSelected
                                      ? 'bg-cyan-500/20 text-cyan-300 border border-cyan-400/40'
                                      : isBooked
                                        ? 'bg-slate-200 text-slate-600'
                                        : 'bg-emerald-50 text-emerald-700 border border-emerald-200'
                                  }`}
                                >
                                  {isSelected ? 'Selected' : isBooked ? 'Occupied' : 'Available'}
                                </span>
                              </div>
                              <p className={`text-[11px] ${isSelected ? 'text-indigo-200' : 'text-slate-500'}`}>
                                {slot.slotDate} • Attending: {doctorName}, MD
                              </p>
                            </div>
                          </div>
                          {!isBooked && (
                            <button
                              type="button"
                              onClick={() => {
                                setSelectedSlot(slot);
                                triggerToast(`Selected slot ${slot.startTime} – ${slot.endTime}.`);
                              }}
                              className={`px-3 py-1.5 text-xs font-bold rounded-lg cursor-pointer ${
                                isSelected
                                  ? 'bg-cyan-400 text-indigo-950'
                                  : 'border border-purple-200 hover:bg-purple-50 text-[#3f1d8b]'
                              }`}
                            >
                              {isSelected ? 'Selected' : 'Select Slot'}
                            </button>
                          )}
                        </div>
                      );
                    })
                  )}
                </div>
              </div>

              {/* AFTERNOON PROCEDURAL WINDOW (13:30 - 18:30) */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between border-b border-slate-100 pb-2">
                  <div className="flex items-center gap-2">
                    <Clock className="size-4 text-purple-700" />
                    <h4 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                      AFTERNOON PROCEDURAL WINDOW (13:30 – 18:30)
                    </h4>
                  </div>
                  <span className="text-xs text-slate-400 font-medium">
                    {afternoonSlots.length > 0 ? `${afternoonSlots.length} Live Facility Slots` : 'Direct Scheduling Window'}
                  </span>
                </div>

                <div className="flex flex-col gap-3">
                  {isSlotsLoading ? (
                    <div className="border border-slate-200 bg-slate-50/80 rounded-xl p-5 text-center text-xs text-slate-500 animate-pulse">
                      Loading afternoon procedural slots...
                    </div>
                  ) : afternoonSlots.length === 0 ? (
                    <div className="border border-dashed border-slate-300 bg-slate-50 rounded-xl p-5 text-center text-xs text-slate-600">
                      <p className="font-bold text-slate-800">
                        {liveSlots.length === 0
                          ? 'No generated schedule slots available for this facility.'
                          : 'No afternoon procedure slots available for this date.'}
                      </p>
                      <p className="text-[11px] text-slate-500 mt-1">
                        {liveSlots.length === 0
                          ? 'Facility rooms and schedule profiles must be configured by a facility administrator before slots can be reserved.'
                          : 'Please select an available morning slot or choose another date on the calendar.'}
                      </p>
                    </div>
                  ) : (
                    afternoonSlots.map((slot) => {
                      const isSelected = selectedSlot?.id === slot.id;
                      const isBooked = slot.status !== 'AVAILABLE' && slot.status !== 'OPEN';
                      return (
                        <div
                          key={slot.id}
                          className={`rounded-xl p-3.5 flex items-center justify-between transition-colors ${
                            isSelected
                              ? 'border-2 border-[#5b14b8] bg-[#1e1b4b] text-white shadow-md'
                              : isBooked
                                ? 'border border-slate-200 bg-slate-50/60 opacity-70'
                                : 'border border-slate-200 hover:border-purple-300 bg-white'
                          }`}
                        >
                          <div className="flex items-center gap-4">
                            <div className="text-center w-24">
                              <span className={`text-xs font-bold block ${isSelected ? 'text-cyan-300' : 'text-slate-800'}`}>
                                {slot.startTime}
                              </span>
                              <span className={`text-[10px] ${isSelected ? 'text-purple-200' : 'text-slate-400'}`}>
                                {slot.endTime}
                              </span>
                            </div>
                            <div>
                              <div className="flex items-center gap-2">
                                <span className={`text-xs font-bold ${isSelected ? 'text-white' : 'text-slate-800'}`}>
                                  {facilityRooms[0]?.roomName || offer.facility || 'Procedure Suite'}
                                </span>
                                <span
                                  className={`text-[9px] font-bold px-1.5 py-0.5 rounded ${
                                    isSelected
                                      ? 'bg-cyan-500/20 text-cyan-300 border border-cyan-400/40'
                                      : isBooked
                                        ? 'bg-slate-200 text-slate-600'
                                        : 'bg-emerald-50 text-emerald-700 border border-emerald-200'
                                  }`}
                                >
                                  {isSelected ? 'Selected' : isBooked ? 'Occupied' : 'Available'}
                                </span>
                              </div>
                              <p className={`text-[11px] ${isSelected ? 'text-indigo-200' : 'text-slate-500'}`}>
                                {slot.slotDate} • Attending: {doctorName}, MD
                              </p>
                            </div>
                          </div>
                          {!isBooked && (
                            <button
                              type="button"
                              onClick={() => {
                                setSelectedSlot(slot);
                                triggerToast(`Selected slot ${slot.startTime} – ${slot.endTime}.`);
                              }}
                              className={`px-3 py-1.5 text-xs font-bold rounded-lg cursor-pointer ${
                                isSelected
                                  ? 'bg-cyan-400 text-indigo-950'
                                  : 'border border-purple-200 hover:bg-purple-50 text-[#3f1d8b]'
                              }`}
                            >
                              {isSelected ? 'Selected' : 'Select Slot'}
                            </button>
                          )}
                        </div>
                      );
                    })
                  )}
                </div>
              </div>

              {/* Schedule Verification Capsule */}
              <div className="bg-slate-50 border border-slate-200 rounded-xl p-3.5 flex items-center justify-between text-xs text-slate-600 flex-wrap gap-2">
                <span className="font-bold text-slate-800">Assigned Clinic Schedule:</span>
                <span>• Attending: {doctorName}</span>
                <span>• Facility: {offer.facility || user.organization || 'Clinical Center'}</span>
                <span>• {facilityRooms[0]?.roomName || offer.department || 'Facility Procedure Slot'} ({facilityTimezone})</span>
              </div>
            </div>

            {/* RIGHT 1/3: SELECTION SUMMARY CARD */}
            <div className="flex flex-col gap-6">
              <div className="bg-white border-2 border-[#5b14b8] rounded-[16px] p-5 shadow-sm flex flex-col gap-4">
                <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                  <div className="flex items-center gap-2">
                    <Calendar className="size-4 text-[#3f1d8b]" />
                    <h3 className="font-bold text-base text-[#0f172a]">
                      Selected Procedure Slot
                    </h3>
                  </div>
                  <span className="bg-[#3f1d8b] text-white text-[10px] font-extrabold px-2 py-0.5 rounded-full uppercase">
                    ASSIGNED SCHEDULE
                  </span>
                </div>

                {/* Date & Window Box */}
                <div className="bg-purple-50/60 border border-purple-200 rounded-xl p-3.5 flex flex-col gap-2">
                  <div className="flex items-center justify-between">
                    <span className="text-[10px] uppercase font-bold text-[#3f1d8b]">DATE & WINDOW</span>
                    <span className={`text-[9px] font-bold px-1.5 py-0.2 rounded ${
                      selectedSlot
                        ? 'bg-emerald-100 text-emerald-800'
                        : 'bg-amber-100 text-amber-800'
                    }`}>
                      {selectedSlot ? 'Slot Selected' : 'Pending Selection'}
                    </span>
                  </div>
                  <h4 className="text-base font-black text-[#0f172a]">
                    {(weekDays[selectedDayIndex] || weekDays[2]).fullDateStr}
                  </h4>
                  <div className="flex items-center justify-between">
                    <span className="font-bold text-sm text-[#3f1d8b]">
                      {selectedSlot ? `${selectedSlot.startTime} – ${selectedSlot.endTime}` : 'Slot Pending Selection'}
                    </span>
                    <span className="text-xs text-slate-500 font-mono">(90 mins)</span>
                  </div>
                  <div className="text-[11px] text-purple-900 bg-purple-100/60 p-2 rounded-lg font-medium">
                    Pre-op Check-in: 2 hours prior to scheduled slot
                  </div>
                </div>

                {/* Details Breakdown */}
                <div className="flex flex-col gap-2 text-xs">
                  <div className="flex justify-between">
                    <span className="text-slate-500">Room / Unit:</span>
                    <span className="font-bold text-slate-800 text-right">
                      {offer.facility || user.organization || 'Authorized Facility'}<br />
                      <span className="text-[11px] text-slate-500 font-normal">
                        {facilityRooms[0]?.roomName || offer.department || 'Procedure Suite'}
                      </span>
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Supervising MD:</span>
                    <span className="font-bold text-slate-800">{doctorName}, MD</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Clinical Staff:</span>
                    <span className="text-slate-700 text-right">
                      Facility Care Team<br />
                      <span className="text-[11px] text-slate-500">Assigned per suite roster</span>
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Clinical Protocol:</span>
                    <span className="text-right font-medium text-slate-700">
                      Per Clinical Plan<br />
                      <span className="text-[10px] text-slate-500 font-semibold">{offer.department || 'Facility Procedure Slot'}</span>
                    </span>
                  </div>
                </div>

                {/* Prerequisite Pipeline Mini */}
                <div className="border-t border-slate-100 pt-3 flex flex-col gap-1.5 text-[11px]">
                  <span className="font-bold text-slate-400 uppercase text-[9px] tracking-wider">
                    PREREQUISITE CLEARANCE PIPELINE
                  </span>
                  <div className="flex items-center justify-between text-slate-700">
                    <span className="flex items-center gap-1.5">
                      <CheckCircle2 className="size-3 text-emerald-600" /> Financial Authorization
                    </span>
                    <span className={`font-semibold ${isFinancingConfirmed ? 'text-emerald-700' : 'text-amber-700'}`}>
                      {isFinancingConfirmed ? `Ratified (${discountPercent}% Disc)` : 'Pending Review'}
                    </span>
                  </div>
                  <div className="flex items-center justify-between text-slate-700">
                    <span className="flex items-center gap-1.5">
                      <CheckCircle2 className="size-3 text-emerald-600" /> Informed Consent
                    </span>
                    <span className="font-semibold text-emerald-700">Patient Ratified</span>
                  </div>
                  <div className="flex items-center justify-between text-slate-700">
                    <span className="flex items-center gap-1.5">
                      <Clock className="size-3 text-amber-500" /> Pre-Op Clearance
                    </span>
                    <span className="font-semibold text-slate-700">
                      {clearance ? `${clearanceCompleted}/${clearanceTotal} (${clearance.overallStatus})` : 'Loading...'}
                    </span>
                  </div>
                </div>

                <div className="bg-slate-50 p-2.5 rounded-lg text-[10px] text-slate-500 leading-relaxed">
                  Automatic priority SMS Alert & Care ID In-App Notification will be dispatched to {offer.patientName} upon confirmation.
                </div>

                {/* Actions */}
                <div className="flex flex-col gap-2 pt-1">
                  <button
                    type="button"
                    disabled={!selectedSlot}
                    onClick={handleProceedToReview}
                    className={`w-full py-3 text-white text-xs font-bold rounded-xl shadow-md transition-all flex items-center justify-center gap-2 ${
                      selectedSlot
                        ? 'bg-gradient-to-b from-[#a44cff] to-[#5b14b8] hover:opacity-95 cursor-pointer'
                        : 'bg-slate-300 cursor-not-allowed opacity-60'
                    }`}
                  >
                    <span>Continue to Confirm Slot</span>
                    <ArrowRight className="w-4 h-4" />
                  </button>

                  <button
                    type="button"
                    onClick={() => navigate(`/treatment-offers/${offer.offerId}/clearance`, { state: offer })}
                    className="w-full py-2 border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold rounded-xl transition-colors cursor-pointer flex items-center justify-center gap-1.5"
                  >
                    <ArrowLeft className="size-3.5" />
                    <span>Back to Clinical Handoff</span>
                  </button>

                  <button
                    type="button"
                    onClick={handleCancelScheduling}
                    className="text-[11px] text-slate-400 hover:text-slate-600 py-1 text-center cursor-pointer"
                  >
                    ✕ Cancel Scheduling
                  </button>
                </div>
              </div>
            </div>
          </div>
        </main>
      )}

      {/* ========================================================================= */}
      {/* MODE 2: SLOT CONFIRMATION & FINAL REVIEW (FIGMA NODE 1:10786)             */}
      {/* ========================================================================= */}
      {mode === 'review' && (
        <main className="flex-1 overflow-y-auto px-4 sm:px-6 lg:px-8 py-6 max-w-[1280px] w-full mx-auto flex flex-col gap-6 animate-in fade-in">
          {/* Progress Tracker */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-4 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs">
            {/* Step 1 */}
            <div className="flex items-center gap-3 p-2.5 rounded-xl bg-emerald-50/50 border border-emerald-100 min-w-0">
              <div className="size-7 rounded-full bg-emerald-600 text-white flex items-center justify-center font-bold text-xs shrink-0">
                ✓
              </div>
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-bold text-slate-400 block">STEP 1 • COMPLETE</span>
                <span className="font-bold text-slate-800 block truncate">Slot Selection</span>
              </div>
            </div>

            {/* Step 2 (ACTIVE) */}
            <div className="flex items-center gap-3 p-2.5 rounded-xl bg-purple-50 border-2 border-[#5b14b8] shadow-xs min-w-0">
              <div className="size-7 rounded-full bg-[#5b14b8] text-white flex items-center justify-center font-bold text-xs shrink-0">
                2
              </div>
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-extrabold text-[#3f1d8b] block">CURRENT STEP</span>
                <span className="font-extrabold text-[#3f1d8b] block truncate">Confirmation &amp; Final Review</span>
              </div>
            </div>

            {/* Step 3 */}
            <div className="flex items-center gap-3 p-2.5 rounded-xl bg-slate-50 border border-slate-200 opacity-70 min-w-0">
              <div className="size-7 rounded-full bg-slate-200 text-slate-600 flex items-center justify-center font-bold text-xs shrink-0">
                3
              </div>
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-bold text-slate-400 block">UPCOMING</span>
                <span className="font-medium text-slate-600 block truncate">Scheduled &amp; Synced</span>
              </div>
            </div>
          </div>

          {/* Hero Review Banner */}
          <div className="rounded-[16px] bg-white border border-slate-200 p-5 sm:p-6 shadow-sm flex flex-col lg:flex-row items-start lg:items-center justify-between gap-4">
            <div className="min-w-0">
              <span className="text-[10px] uppercase font-bold text-[#3f1d8b] tracking-wider block">
                SCHEDULING REVIEW
              </span>
              <h1 className="text-xl sm:text-2xl font-bold tracking-tight text-[#0f172a] mt-0.5">
                Ready to Schedule Procedure
              </h1>
              <p className="text-xs text-slate-500 mt-1 max-w-xl leading-relaxed">
                Verify procedure date, time, facility, financial status, and clinical clearance gates before confirming the appointment.
              </p>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 w-full lg:w-auto shrink-0">
              <div className="bg-purple-50 border border-purple-200 p-3 rounded-xl flex flex-col sm:text-right min-w-0">
                <span className="text-[9px] uppercase font-bold text-purple-700">SELECTED SLOT</span>
                <span className="font-bold text-xs text-[#0f172a] truncate">
                  {selectedSlot
                    ? `${selectedSlot.slotDate} • ${selectedSlot.startTime}–${selectedSlot.endTime}`
                    : 'No slot selected'}
                </span>
              </div>
              <div className={`border p-3 rounded-xl flex flex-col sm:text-right min-w-0 ${
                isFinancingConfirmed
                  ? 'bg-emerald-50 border-emerald-200'
                  : 'bg-amber-50 border-amber-200'
              }`}>
                <span className={`text-[9px] uppercase font-bold ${
                  isFinancingConfirmed ? 'text-emerald-800' : 'text-amber-800'
                }`}>FINANCIAL STATUS</span>
                <span className={`font-bold text-xs truncate ${
                  isFinancingConfirmed ? 'text-emerald-900' : 'text-amber-900'
                }`}>
                  {isFinancingConfirmed
                    ? (boundFinancing ? `Verified (${boundFinancing.status})` : 'Verified / Self-Pay')
                    : `Pending (${financingStatus || 'REQUIRED'})`}
                </span>
              </div>
            </div>
          </div>

          {/* 2-COLUMN REVIEW MATRIX */}
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6 items-start">
            {/* LEFT 2/3 COLUMN */}
            <div className="lg:col-span-2 flex flex-col gap-6 min-w-0">
              {/* Card 1: Procedural & Facility Specifications */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 sm:p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3 flex-wrap">
                  <div className="flex items-center gap-2 min-w-0">
                    <Building className="size-4 text-[#3f1d8b] shrink-0" />
                    <h3 className="font-bold text-sm text-[#0f172a]">
                      Procedural &amp; Facility Specifications
                    </h3>
                  </div>
                  <span className={`text-[10px] font-bold px-2.5 py-0.5 rounded-full ${
                    selectedSlot
                      ? 'bg-purple-100 text-[#3f1d8b]'
                      : 'bg-amber-100 text-amber-800'
                  }`}>
                    {selectedSlot ? 'Slot Ready for Confirmation' : 'Select Slot Required'}
                  </span>
                </div>

                <div className="grid grid-cols-1 md:grid-cols-2 gap-3 text-xs">
                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">PROCEDURE</span>
                    <span className="font-bold text-[#0f172a] break-words">{offer.procedureName || 'Clinical Procedure'}</span>
                    <span className="text-[11px] text-slate-500 font-mono">
                      {offer.cptCode ? `CPT #${offer.cptCode}` : `Offer #${offer.offerId.slice(0, 8).toUpperCase()}`}
                    </span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">CLINICAL INDICATION</span>
                    <span className="font-bold text-[#0f172a] break-words">
                      {extractCleanClinicalIndication(offer.clinicalNecessity, offer.procedureName) || 'Authorized Clinical Procedure'}
                    </span>
                    <span className="text-[11px] text-slate-500 truncate">
                      {offer.referralId ? `Ref #${offer.referralId}` : `Patient: ${offer.patientName}`}
                    </span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">FACILITY LOCATION</span>
                    <span className="font-bold text-[#0f172a] break-words">{offer.facility || user.organization || 'Designated Clinical Center'}</span>
                    <span className="text-[11px] text-slate-500 truncate">
                      {facilityRooms[0] ? `${facilityRooms[0].roomName} (${facilityRooms[0].roomNumber})` : offer.department || 'Clinical Care Unit'}
                    </span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">DATE, TIME &amp; DURATION</span>
                    <span className="font-bold text-[#3f1d8b] break-words">
                      {selectedSlot
                        ? `${selectedSlot.slotDate} • ${selectedSlot.startTime} – ${selectedSlot.endTime}`
                        : 'No slot selected'}
                    </span>
                    <span className="text-[11px] text-slate-500">
                      {selectedSlot?.durationMinutes ? `${selectedSlot.durationMinutes} minutes` : 'Duration per selected slot'}
                    </span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">PATIENT CHECK-IN</span>
                    <span className="font-bold text-[#0f172a]">
                      {selectedSlot ? `Arrive prior to ${selectedSlot.startTime}` : 'Per facility instructions'}
                    </span>
                    <span className="text-[11px] text-slate-500">Standard facility registration &amp; intake</span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">ATTENDING PHYSICIAN</span>
                    <span className="font-bold text-[#0f172a] break-words">{doctorName}</span>
                    <span className="text-[11px] text-slate-500 truncate">
                      {user.specialty || offer.doctorSpecialty || 'Attending Specialist'}
                      {user.profile?.licenseNumber ? ` • Lic #${user.profile.licenseNumber}` : ''}
                    </span>
                  </div>
                </div>
              </div>

              {/* Card 2: Financial Status Snapshot */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 sm:p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
                <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3 flex-wrap">
                  <div>
                    <h3 className="font-bold text-sm text-[#0f172a]">Financial &amp; Offer Summary</h3>
                    <p className="text-xs text-slate-500">Authoritative treatment offer &amp; financing status</p>
                  </div>
                  <span className={`text-[10px] font-bold px-2.5 py-0.5 rounded-full flex items-center gap-1 ${
                    isFinancingConfirmed
                      ? 'bg-emerald-100 text-emerald-800'
                      : 'bg-amber-100 text-amber-900'
                  }`}>
                    <Lock className="size-2.5" />
                    <span>{isFinancingConfirmed ? 'Financial Gate Verified' : 'Financing Verification Pending'}</span>
                  </span>
                </div>

                <div className="flex flex-col gap-2 text-xs">
                  <div className="flex justify-between gap-2 py-1">
                    <span className="text-slate-600">Standard Procedure Fee</span>
                    <span className="font-bold text-slate-800">{facilityCurrency} ${offer.baselineFee.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}</span>
                  </div>
                  {offer.calculatedDiscount > 0 && (
                    <div className="flex justify-between gap-2 py-1 text-emerald-700 bg-emerald-50 px-2.5 rounded-lg border border-emerald-100">
                      <span className="font-medium">Offer Discount ({discountPercent}%)</span>
                      <span className="font-bold">-${offer.calculatedDiscount.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}</span>
                    </div>
                  )}
                  <div className="flex justify-between items-center gap-2 py-2 border-t border-slate-200 mt-1">
                    <div>
                      <span className="font-bold text-sm text-slate-800 block">Net Procedure Amount</span>
                      <span className="text-[11px] text-slate-500">Per accepted treatment offer {offer.offerId.slice(0, 8).toUpperCase()}</span>
                    </div>
                    <span className="text-xl font-black text-[#3f1d8b]">{offer.totalPayable}</span>
                  </div>
                </div>

                <div className="bg-slate-50 border border-slate-200 p-3 rounded-xl flex items-center justify-between gap-2 text-xs flex-wrap">
                  <div className="flex items-center gap-2 min-w-0">
                    <CreditCard className="size-4 text-[#3f1d8b] shrink-0" />
                    <span className="font-bold text-slate-800 truncate">
                      {boundFinancing?.partnerName || offer.financingPackageName || 'Self-Pay / Standard'}
                    </span>
                    {boundFinancing?.applicationNumber && (
                      <span className="text-slate-500 font-mono text-[11px]">
                        • {boundFinancing.applicationNumber}
                      </span>
                    )}
                  </div>
                  <span className={`font-semibold text-[11px] ${isFinancingConfirmed ? 'text-emerald-700' : 'text-amber-700'}`}>
                    {boundFinancing ? boundFinancing.status : (offer.financingEligible ? 'No Application Submitted' : 'Verified')}
                  </span>
                </div>
              </div>

              {/* Card 3: Patient Preparation & Clinical Instructions */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 sm:p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
                <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3 flex-wrap">
                  <div>
                    <h3 className="font-bold text-sm text-[#0f172a]">
                      Patient Preparation &amp; Clinical Instructions
                    </h3>
                    <p className="text-xs text-slate-500">Instructions sourced from treatment offer &amp; clinical profile</p>
                  </div>
                </div>

                <div className="flex flex-col gap-2.5 text-xs">
                  <div className="bg-purple-50/50 border border-purple-200 p-3.5 rounded-xl flex flex-col gap-1">
                    <span className="font-bold text-[#3f1d8b]">Physician Clinical Notes</span>
                    <p className="text-[12px] text-slate-700 leading-relaxed break-words">
                      {offer.doctorNotes?.trim() ||
                        'Follow attending physician pre-procedure preparation instructions and arrive on time for facility intake.'}
                    </p>
                  </div>

                  {offer.patientAllergy && (
                    <div className="bg-amber-50/60 border border-amber-200 p-3.5 rounded-xl flex flex-col gap-1">
                      <span className="font-bold text-amber-900">Documented Allergy Note</span>
                      <p className="text-[12px] text-amber-800 break-words">{offer.patientAllergy}</p>
                    </div>
                  )}
                </div>
              </div>
            </div>

            {/* RIGHT 1/3 COLUMN */}
            <div className="flex flex-col gap-6 min-w-0">
              {/* Card 1: Prerequisite Gatekeeper */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3">
                  <h4 className="font-bold text-xs uppercase tracking-wider text-slate-500">
                    SCHEDULING GATES
                  </h4>
                  <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full ${
                    isClearanceReady
                      ? 'bg-emerald-100 text-emerald-800'
                      : 'bg-amber-100 text-amber-900'
                  }`}>
                    {clearance ? `${clearanceCompleted} of ${clearanceTotal} Cleared` : 'Evaluating...'}
                  </span>
                </div>

                <div className="flex flex-col gap-1.5">
                  <div className="flex justify-between text-xs">
                    <span className="text-slate-600 font-medium">Clearance Readiness</span>
                    <span className="font-bold text-[#3f1d8b]">{clearance ? `${clearancePercentage}%` : '—'}</span>
                  </div>
                  <div className="w-full h-2 rounded-full bg-slate-100 overflow-hidden">
                    <div
                      className="h-full bg-gradient-to-r from-amber-400 to-[#5b14b8] rounded-full transition-all"
                      style={{ width: `${clearance ? clearancePercentage : 0}%` }}
                    />
                  </div>
                  <span className={`text-[11px] font-medium mt-1 ${isClearanceReady ? 'text-emerald-700' : 'text-amber-700'}`}>
                    {isClearanceReady
                      ? 'All mandatory pre-procedure requirements cleared'
                      : `Clearance status: ${clearance?.overallStatus || 'PENDING'}`}
                  </span>
                </div>

                <div className="flex flex-col gap-2 pt-2 text-xs border-t border-slate-100">
                  <div className={`flex items-center gap-2 ${isOfferAccepted ? 'text-emerald-800' : 'text-amber-800'}`}>
                    {isOfferAccepted ? (
                      <CheckCircle2 className="size-4 text-emerald-600 shrink-0" />
                    ) : (
                      <AlertCircle className="size-4 text-amber-600 shrink-0" />
                    )}
                    <span>Patient Offer Acceptance ({offerStatusUpper || 'PENDING'})</span>
                  </div>

                  <div className={`flex items-center gap-2 ${isFinancingConfirmed ? 'text-emerald-800' : 'text-amber-800'}`}>
                    {isFinancingConfirmed ? (
                      <CheckCircle2 className="size-4 text-emerald-600 shrink-0" />
                    ) : (
                      <AlertCircle className="size-4 text-amber-600 shrink-0" />
                    )}
                    <span>Financial Gate ({boundFinancing?.status || (offer.financingEligible ? 'PENDING' : 'Verified')})</span>
                  </div>

                  {clearanceRequirements.length > 0 ? (
                    clearanceRequirements.map((req) => {
                      const reqCleared = ['CLEARED', 'APPROVED', 'WAIVED'].includes(String(req.status).toUpperCase());
                      return (
                        <div
                          key={req.code || req.id}
                          className={`flex items-center gap-2 ${
                            reqCleared
                              ? 'text-emerald-800'
                              : 'text-amber-800 bg-amber-50 p-2 rounded-lg border border-amber-200'
                          }`}
                        >
                          {reqCleared ? (
                            <CheckCircle2 className="size-4 text-emerald-600 shrink-0" />
                          ) : (
                            <AlertCircle className="size-4 text-amber-600 shrink-0" />
                          )}
                          <div className="min-w-0">
                            <span className={`${reqCleared ? '' : 'font-bold'} break-words`}>{req.name}</span>
                            {!reqCleared && (
                              <p className="text-[10px] text-amber-700">Status: {req.status}</p>
                            )}
                          </div>
                        </div>
                      );
                    })
                  ) : (
                    <div className="text-[11px] text-slate-500">
                      {clearance ? 'No additional pre-operative requirements.' : 'Loading clearance requirements...'}
                    </div>
                  )}
                </div>
              </div>

              {/* Card 2: Patient Sync Preview */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
                <h4 className="font-bold text-xs uppercase tracking-wider text-slate-500">
                  PATIENT PORTAL SYNC
                </h4>
                <div className="flex flex-col gap-2 text-xs">
                  <div className="flex items-center justify-between gap-2 p-2.5 rounded-lg bg-slate-50">
                    <span className="font-medium text-slate-700">Patient App Upcoming List</span>
                    <span className="bg-purple-100 text-purple-800 text-[10px] font-bold px-2 py-0.5 rounded">On Confirm</span>
                  </div>
                  <div className="flex items-center justify-between gap-2 p-2.5 rounded-lg bg-slate-50">
                    <span className="font-medium text-slate-700">In-App Confirmation Notification</span>
                    <span className="bg-purple-100 text-purple-800 text-[10px] font-bold px-2 py-0.5 rounded">On Confirm</span>
                  </div>
                  <div className="flex items-center justify-between gap-2 p-2.5 rounded-lg bg-slate-50">
                    <span className="font-medium text-slate-700">Push Notification</span>
                    <span className="bg-slate-200 text-slate-700 text-[10px] font-bold px-2 py-0.5 rounded">Device Dependent</span>
                  </div>
                </div>
              </div>

              {/* Action Box */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
                {bookingGateReason && (
                  <div className="p-2.5 rounded-lg bg-amber-50 border border-amber-200 text-amber-800 text-xs font-medium">
                    {bookingGateReason}
                  </div>
                )}
                {bookingError && (
                  <div className="p-2.5 rounded-lg bg-rose-50 border border-rose-200 text-rose-700 text-xs font-semibold">
                    {bookingError}
                  </div>
                )}
                <button
                  type="button"
                  onClick={handleConfirmBooking}
                  disabled={!canConfirmBooking}
                  className="w-full py-3 px-4 bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-xs font-bold rounded-xl shadow-md hover:opacity-95 transition-opacity flex items-center justify-center gap-2 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
                >
                  <span>{isBooking ? 'Confirming Appointment...' : 'Confirm & Schedule Procedure'}</span>
                  <ArrowRight className="w-4 h-4 shrink-0" />
                </button>

                <button
                  type="button"
                  onClick={handleBackToSelect}
                  disabled={isBooking}
                  className="w-full py-2.5 px-4 border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold rounded-xl transition-colors cursor-pointer flex items-center justify-center gap-1.5 disabled:opacity-50"
                >
                  <span>Change Procedural Slot</span>
                </button>

                <div className="border-t border-slate-100 pt-2 flex items-center justify-between text-[11px] text-slate-500">
                  <span>Attending Clinician</span>
                  <span className="font-bold text-slate-800 truncate">{doctorShortName}</span>
                </div>
              </div>
            </div>
          </div>
        </main>
      )}

      {/* ========================================================================= */}
      {/* MODE 3: PROCEDURE SCHEDULED SUCCESSFULLY (FIGMA NODE 1:11274)            */}
      {/* ========================================================================= */}
      {mode === 'confirmed' && (
        <main className="flex-1 overflow-y-auto px-4 sm:px-6 lg:px-8 py-6 max-w-[1280px] w-full mx-auto flex flex-col gap-6 animate-in fade-in">
          {/* HERO SUCCESS BANNER */}
          <div className="relative rounded-[16px] overflow-hidden bg-gradient-to-r from-[#28006d] via-[#1e1b4b] to-[#28006d] text-white p-5 sm:p-6 shadow-md border border-purple-900/50 flex flex-col gap-4">
            <div className="flex items-start gap-4">
              <div className="size-11 sm:size-12 rounded-xl bg-emerald-500/20 border border-emerald-400/40 flex items-center justify-center shrink-0 text-emerald-300">
                <CheckCircle2 className="size-6 sm:size-7 stroke-[2.5]" />
              </div>
              <div className="flex flex-col gap-1 min-w-0">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="bg-emerald-500/20 text-emerald-300 border border-emerald-400/30 text-[10px] font-extrabold uppercase px-2.5 py-0.5 rounded-full">
                    {bookedAppointment?.status || 'SCHEDULED'}
                  </span>
                  <span className="text-purple-200 text-xs font-mono">
                    Offer #{offer.offerId.slice(0, 8).toUpperCase()}
                  </span>
                </div>
                <h1 className="text-xl sm:text-2xl font-bold tracking-tight text-white break-words">
                  Procedure Scheduled Successfully
                </h1>
                <p className="text-xs text-purple-100/90 leading-relaxed max-w-3xl break-words">
                  {offer.procedureName || bookedAppointment?.reason || 'Clinical Procedure'} has been saved to the CareID schedule at {bookedAppointment?.facility?.name || offer.facility || user.organization || 'the assigned clinical facility'} and synced to {offer.patientName}&apos;s CareID Patient App.
                </p>
              </div>
            </div>

            {/* 5-Metric Quick Bar */}
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3 pt-3 border-t border-purple-800/60 text-xs">
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-bold text-purple-300 block">APPOINTMENT ID</span>
                <span className="font-mono font-bold text-white break-all">
                  {bookedAppointment?.appointmentNumber || bookedAppointment?.id || 'Pending ID'}
                </span>
              </div>
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-bold text-purple-300 block">DATE &amp; TIME</span>
                <span className="font-bold text-cyan-300 break-words">
                  {bookedAppointment?.appointmentDate
                    ? `${String(bookedAppointment.appointmentDate).split('T')[0]} • ${bookedAppointment.startTime}${bookedAppointment.endTime ? `–${bookedAppointment.endTime}` : ''}`
                    : 'Not persisted'}
                </span>
              </div>
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-bold text-purple-300 block">FACILITY</span>
                <span className="font-bold text-white break-words">
                  {bookedAppointment?.facility?.name || offer.facility || user.organization || 'Authorized Facility'}
                </span>
              </div>
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-bold text-purple-300 block">ATTENDING DOCTOR</span>
                <span className="font-bold text-white break-words">{doctorName}</span>
              </div>
              <div className="min-w-0">
                <span className="text-[10px] uppercase font-bold text-purple-300 block">BOOKING STATUS</span>
                <span className="font-bold text-emerald-300">
                  {bookedAppointment?.status || 'PENDING'}
                </span>
              </div>
            </div>
          </div>

          {/* PROCEDURAL BOOKING LIFECYCLE STEPPER */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
            <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3 flex-wrap">
              <h3 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                PROCEDURAL BOOKING LIFECYCLE
              </h3>
              <span className="bg-emerald-50 text-emerald-700 border border-emerald-200 text-[11px] font-bold px-2.5 py-0.5 rounded-full">
                Stage 5 of 6 • {bookedAppointment?.status || 'SCHEDULED'}
              </span>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-6 gap-2.5 text-center">
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex flex-col items-center gap-1 min-w-0">
                <CheckCircle2 className="size-4 text-emerald-600 shrink-0" />
                <span className="text-xs font-bold text-slate-800">01 Treatment Offer</span>
                <span className="text-[10px] text-slate-500 truncate max-w-full">{offerStatusUpper || 'Accepted'}</span>
              </div>
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex flex-col items-center gap-1 min-w-0">
                <CheckCircle2 className={`size-4 shrink-0 ${isFinancingConfirmed ? 'text-emerald-600' : 'text-amber-600'}`} />
                <span className="text-xs font-bold text-slate-800">02 Financial Gate</span>
                <span className="text-[10px] text-slate-500 truncate max-w-full">
                  {boundFinancing ? boundFinancing.status : (isFinancingConfirmed ? 'Verified' : 'Pending Review')}
                </span>
              </div>
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex flex-col items-center gap-1 min-w-0">
                <CheckCircle2 className={`size-4 shrink-0 ${isClearanceReady ? 'text-emerald-600' : 'text-amber-600'}`} />
                <span className="text-xs font-bold text-slate-800">03 Clinical Clearance</span>
                <span className="text-[10px] text-slate-500 truncate max-w-full">{clearance?.overallStatus || 'Verified'}</span>
              </div>
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex flex-col items-center gap-1 min-w-0">
                <CheckCircle2 className="size-4 text-emerald-600 shrink-0" />
                <span className="text-xs font-bold text-slate-800">04 Slot Selected</span>
                <span className="text-[10px] text-slate-500 truncate max-w-full">
                  {bookedAppointment?.startTime || selectedSlot?.startTime || 'Slot Held'}
                </span>
              </div>
              <div className="p-3 rounded-xl bg-purple-50 border-2 border-[#5b14b8] flex flex-col items-center gap-1 shadow-xs min-w-0">
                <div className="size-4 rounded-full bg-[#5b14b8] flex items-center justify-center shrink-0">
                  <span className="size-1.5 rounded-full bg-white" />
                </div>
                <span className="text-xs font-extrabold text-[#3f1d8b]">05 Procedure Booked</span>
                <span className="text-[10px] text-purple-700 font-bold truncate max-w-full">
                  {bookedAppointment?.status || 'SCHEDULED'}
                </span>
              </div>
              <div className="p-3 rounded-xl bg-slate-50 border border-dashed border-cyan-300 flex flex-col items-center gap-1 min-w-0">
                <Calendar className="size-4 text-cyan-600 shrink-0" />
                <span className="text-xs font-bold text-slate-800">06 Pre-Op Readiness</span>
                <span className="text-[10px] text-cyan-700 font-bold truncate max-w-full">Next Step</span>
              </div>
            </div>
          </div>

          {/* 2-COLUMN CONFIRMED WORKSPACE */}
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6 items-start">
            {/* LEFT 2/3 COLUMN */}
            <div className="lg:col-span-2 flex flex-col gap-6 min-w-0">
              {/* Card 1: Persisted Appointment Record */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 sm:p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3 flex-wrap">
                  <div className="flex items-center gap-2 min-w-0">
                    <Activity className="size-4 text-[#3f1d8b] shrink-0" />
                    <h3 className="font-bold text-sm text-[#0f172a]">
                      Persisted Appointment Record
                    </h3>
                  </div>
                  <span className="bg-purple-100 text-[#3f1d8b] text-[10px] font-bold px-2.5 py-0.5 rounded-full">
                    {bookedAppointment?.status || 'SCHEDULED'}
                  </span>
                </div>

                <div className="grid grid-cols-1 md:grid-cols-2 gap-3 text-xs">
                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">PROCEDURE</span>
                    <span className="font-bold text-[#0f172a] break-words">
                      {bookedAppointment?.reason || offer.procedureName || 'Clinical Procedure'}
                    </span>
                    <span className="text-[11px] text-slate-500">
                      {offer.cptCode ? `CPT ${offer.cptCode}` : `Patient: ${offer.patientName}`}
                    </span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">SCHEDULED WINDOW</span>
                    <span className="font-bold text-[#0f172a] break-words">
                      {bookedAppointment?.appointmentDate
                        ? `${String(bookedAppointment.appointmentDate).split('T')[0]} • ${bookedAppointment.startTime}–${bookedAppointment.endTime}`
                        : 'Pending'}
                    </span>
                    <span className="text-[11px] text-slate-500">
                      {bookedAppointment?.durationMinutes ? `${bookedAppointment.durationMinutes} min` : 'Per schedule'}
                      {bookedAppointment?.timezone ? ` • ${bookedAppointment.timezone}` : ''}
                    </span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">ATTENDING PHYSICIAN</span>
                    <span className="font-bold text-[#0f172a] break-words">{doctorName}</span>
                    <span className="text-[11px] text-slate-500 truncate">
                      {user.specialty || offer.doctorSpecialty || 'Attending Specialist'}
                      {user.profile?.licenseNumber ? ` • Lic #${user.profile.licenseNumber}` : ''}
                    </span>
                  </div>

                  <div className="bg-[#fafafc] border border-slate-200 p-3.5 rounded-xl flex flex-col justify-between gap-1 min-w-0">
                    <span className="text-[10px] uppercase font-bold text-slate-400">DEPARTMENT / PROTOCOL</span>
                    <span className="font-bold text-[#0f172a] break-words">{offer.department || 'Clinical Procedure'}</span>
                    <span className="text-[11px] text-slate-500">Appointment #{bookedAppointment?.appointmentNumber || '—'}</span>
                  </div>
                </div>

                <div className="bg-slate-50 border border-slate-200 p-3.5 rounded-xl flex items-center justify-between gap-3 text-xs flex-wrap">
                  <div className="flex items-center gap-3 min-w-0">
                    <MapPin className="size-5 text-[#3f1d8b] shrink-0" />
                    <div className="min-w-0">
                      <span className="font-bold text-slate-800 block break-words">
                        {bookedAppointment?.facility?.name || offer.facility || user.organization || 'Authorized Clinical Facility'}
                      </span>
                      <span className="text-[11px] text-slate-500 break-words">
                        {bookedAppointment?.facility?.address || offer.department || 'Facility address on file'}
                      </span>
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      const addr = bookedAppointment?.facility?.address || bookedAppointment?.facility?.name || offer.facility || 'Clinical Facility';
                      navigator.clipboard?.writeText(addr).catch(() => {});
                      triggerToast(`Facility copied: ${addr}`);
                    }}
                    className="border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 font-bold px-3 py-1.5 rounded-lg text-xs cursor-pointer shadow-2xs shrink-0"
                  >
                    Copy Location
                  </button>
                </div>

                <div className={`border p-3 rounded-xl flex items-center justify-between gap-2 text-xs flex-wrap ${
                  isFinancingConfirmed
                    ? 'bg-emerald-50/60 border-emerald-200 text-emerald-900'
                    : 'bg-amber-50/60 border-amber-200 text-amber-900'
                }`}>
                  <div className="flex items-center gap-2 min-w-0">
                    <CheckCircle2 className={`size-4 shrink-0 ${isFinancingConfirmed ? 'text-emerald-600' : 'text-amber-600'}`} />
                    <span className="break-words">
                      Offer Total: {facilityCurrency} ${offer.netProcedureCost.toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}
                      {boundFinancing?.applicationNumber ? ` • Financing ${boundFinancing.applicationNumber}` : ''}
                    </span>
                  </div>
                  <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full shrink-0 ${
                    isFinancingConfirmed ? 'bg-emerald-100 text-emerald-800' : 'bg-amber-100 text-amber-800'
                  }`}>
                    {boundFinancing ? boundFinancing.status : (isFinancingConfirmed ? 'Verified' : 'Pending Review')}
                  </span>
                </div>
              </div>

              {/* Card 2: Patient Synchronization & Notification Status */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 sm:p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3 flex-wrap">
                  <div className="flex items-center gap-2 min-w-0">
                    <Send className="size-4 text-[#3f1d8b] shrink-0" />
                    <h3 className="font-bold text-sm text-[#0f172a]">
                      Patient Portal Sync &amp; Notifications
                    </h3>
                  </div>
                  <span className="text-xs text-slate-600 font-semibold">
                    Backend Record: {bookedAppointment?.status || 'SCHEDULED'}
                  </span>
                </div>

                <div className="flex flex-col gap-3 text-xs">
                  <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-start justify-between gap-3">
                    <div className="flex items-start gap-3 min-w-0">
                      <Calendar className="size-4 text-purple-700 shrink-0 mt-0.5" />
                      <div className="min-w-0">
                        <span className="font-bold text-slate-800 block">CareID Patient App Upcoming Appointments</span>
                        <p className="text-[11px] text-slate-500 break-words">
                          Persisted under {offer.patientName}&apos;s appointments ({bookedAppointment?.appointmentNumber || bookedAppointment?.id || 'Pending'}).
                        </p>
                      </div>
                    </div>
                    <span className="bg-emerald-100 text-emerald-900 text-[10px] font-bold px-2 py-0.5 rounded shrink-0">
                      {bookedAppointment?.id ? 'Persisted' : 'Pending'}
                    </span>
                  </div>

                  <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-start justify-between gap-3">
                    <div className="flex items-start gap-3 min-w-0">
                      <Smartphone className="size-4 text-purple-700 shrink-0 mt-0.5" />
                      <div className="min-w-0">
                        <span className="font-bold text-slate-800 block">Patient In-App Notification</span>
                        <p className="text-[11px] text-slate-500 break-words">
                          Confirmation notification queued in CareID Notification Center for {offer.patientName}.
                        </p>
                      </div>
                    </div>
                    <span className="bg-purple-100 text-[#3f1d8b] text-[10px] font-bold px-2 py-0.5 rounded shrink-0">
                      In-App Sent
                    </span>
                  </div>

                  <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-start justify-between gap-3">
                    <div className="flex items-start gap-3 min-w-0">
                      <Send className="size-4 text-slate-500 shrink-0 mt-0.5" />
                      <div className="min-w-0">
                        <span className="font-bold text-slate-800 block">External Push / SMS Dispatch</span>
                        <p className="text-[11px] text-slate-500 break-words">
                          Delivered only when patient device token and notification gateway credentials are active.
                        </p>
                      </div>
                    </div>
                    <span className="bg-slate-200 text-slate-700 text-[10px] font-bold px-2 py-0.5 rounded shrink-0">
                      Device Dependent
                    </span>
                  </div>
                </div>
              </div>
            </div>

            {/* RIGHT 1/3 COLUMN */}
            <div className="flex flex-col gap-6 min-w-0">
              {/* Card 1: Clinical Clearance Milestones */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                <div className="flex items-center justify-between gap-2 border-b border-slate-100 pb-3">
                  <h4 className="font-bold text-xs uppercase tracking-wider text-slate-500">
                    CLINICAL MILESTONES
                  </h4>
                  <span className="text-[10px] font-bold text-slate-500">
                    {clearance ? `${clearanceCompleted}/${clearanceTotal} Cleared` : 'Synced'}
                  </span>
                </div>

                <div className="flex flex-col gap-2.5 text-xs">
                  {clearanceRequirements.length > 0 ? (
                    clearanceRequirements.map((req) => {
                      const reqCleared = ['CLEARED', 'APPROVED', 'WAIVED'].includes(String(req.status).toUpperCase());
                      return (
                        <div
                          key={req.code || req.id}
                          className={`p-3 rounded-xl border flex flex-col gap-1 ${
                            reqCleared
                              ? 'bg-emerald-50/50 border-emerald-200'
                              : 'bg-amber-50/60 border-amber-200'
                          }`}
                        >
                          <div className="flex items-center justify-between gap-2">
                            <span className="font-bold text-slate-900 break-words">{req.name}</span>
                            <span className={`text-[9px] font-bold px-2 py-0.5 rounded shrink-0 ${
                              reqCleared ? 'bg-emerald-100 text-emerald-800' : 'bg-amber-100 text-amber-900'
                            }`}>
                              {req.status}
                            </span>
                          </div>
                          {req.unmetReason && (
                            <p className="text-[11px] text-amber-800 break-words">{req.unmetReason}</p>
                          )}
                        </div>
                      );
                    })
                  ) : (
                    <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 text-slate-600 text-xs">
                      No additional clinical prerequisites configured for this offer.
                    </div>
                  )}
                </div>
              </div>

              {/* Card 2: Physician Action Console */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
                <span className="text-[10px] uppercase font-bold text-slate-500 tracking-wider">
                  PHYSICIAN ACTION CONSOLE
                </span>

                <button
                  type="button"
                  onClick={handleGoToAppointmentDetails}
                  className="w-full py-3 px-4 bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-xs font-bold rounded-xl shadow-md hover:opacity-95 transition-opacity flex items-center justify-center gap-2 cursor-pointer text-center"
                >
                  <span>View Scheduled Procedure &amp; Appointment Details</span>
                  <ArrowRight className="w-4 h-4 shrink-0" />
                </button>

                <button
                  type="button"
                  onClick={handleGoToPreOpChecklist}
                  className="w-full py-2.5 px-4 border border-purple-200 bg-purple-50/60 hover:bg-purple-100 text-[#3f1d8b] text-xs font-bold rounded-xl transition-colors cursor-pointer flex items-center justify-center gap-2 text-center"
                >
                  <Activity className="size-4 shrink-0" />
                  <span>Inspect Pre-Procedure Readiness Checklist</span>
                </button>

                <button
                  type="button"
                  onClick={() => navigate(`/patients/${offer.patientId}`)}
                  className="w-full py-2 px-3 rounded-xl border border-slate-200 bg-white hover:bg-slate-50 text-xs text-slate-700 font-semibold text-center cursor-pointer truncate"
                >
                  ← Return to {offer.patientName} Clinical Profile
                </button>

                <button
                  type="button"
                  onClick={() => {
                    window.print();
                    triggerToast('Print summary dialog opened.');
                  }}
                  className="pt-2.5 border-t border-slate-100 flex items-center justify-between gap-2 text-xs text-slate-700 font-semibold hover:text-[#3f1d8b] cursor-pointer"
                >
                  <span className="flex items-center gap-1.5 min-w-0">
                    <FileText className="size-3.5 text-slate-500 shrink-0" />
                    <span className="truncate">Print Scheduling Summary</span>
                  </span>
                  <span className="text-purple-700 font-bold shrink-0">Print</span>
                </button>
              </div>

              {/* Card 3: Appointment Audit Reference */}
              <div className="bg-slate-50 border border-slate-200 rounded-[16px] p-4 flex flex-col gap-2 text-xs">
                <div className="flex items-center gap-1.5 text-slate-800 font-bold">
                  <ShieldCheck className="size-4 text-emerald-600 shrink-0" />
                  <span>Appointment Audit Reference</span>
                </div>
                <p className="text-[11px] text-slate-500 leading-relaxed">
                  Persisted appointment identifier in the CareID backend database.
                </p>
                <div className="bg-white p-2 rounded border border-slate-200 font-mono text-[10px] text-slate-600 break-all">
                  {bookedAppointment?.id || offer.offerId}
                </div>
                <div className="flex justify-between items-center gap-2 text-[10px] text-slate-500 pt-1">
                  <span className="truncate">Clinician: {doctorName}</span>
                  <span className="text-emerald-700 font-bold shrink-0">Status: {bookedAppointment?.status || 'SCHEDULED'}</span>
                </div>
              </div>
            </div>
          </div>
        </main>
      )}

      {/* FOOTER */}
      <footer className="min-h-12 border-t border-[#e1e3e4] bg-[#f8f9fa] px-4 sm:px-6 lg:px-8 py-3 flex flex-col sm:flex-row items-center justify-between gap-2 text-[11px] text-slate-500 mt-auto shrink-0">
        <div className="flex items-center gap-2">
          <span>Care ID Enterprise Health Platform • Hospital Policy Standard 2026</span>
        </div>
        <div className="flex items-center gap-4 flex-wrap justify-center">
          <span className="text-emerald-700 font-semibold flex items-center gap-1">
            <ShieldCheck className="size-3.5" />
            CareID Scheduling Active
          </span>
          <Link to="/settings" className="hover:underline">Privacy &amp; Terms</Link>
          <Link to="/settings" className="hover:underline">Help Center</Link>
        </div>
      </footer>
    </div>
  );
};
