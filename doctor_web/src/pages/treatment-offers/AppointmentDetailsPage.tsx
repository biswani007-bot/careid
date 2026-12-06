import React, { useState, useEffect, useRef } from 'react';
import { useNavigate, useLocation, useParams, Link } from 'react-router-dom';
import { useAuth } from '@/context/AuthContext';
import { useClinicalSubject } from '@/context/ClinicalSubjectContext';
import { ClinicalPatientSelector } from '@/components/ClinicalPatientSelector';
import {
  CheckCircle2,
  AlertTriangle,
  ArrowRight,
  ArrowLeft,
  FileText,
  ExternalLink,
  ShieldCheck,
  Building,
  Clock,
  User,
  Plus,
  Activity,
  Printer,
  ChevronRight,
  RefreshCw,
  XCircle,
  FileSpreadsheet,
  Play,
  Loader2,
  Stethoscope,
} from 'lucide-react';
import { TreatmentOfferState, dtoToOfferState } from './types';
import { treatmentOfferService } from '@/services/treatmentOfferService';
import {
  patientService,
  MedicalRecord,
  PatientProfileDetail,
  calculateAge,
} from '@/services/patientService';
import { appointmentService, AppointmentDTO, formatAppointmentError } from '@/services/appointmentService';
import {
  dynamicConsultationService,
  MasterDataItemDTO,
} from '@/services/dynamicConsultationService';
import { extractCleanClinicalIndication, cleanClinicalNotes } from '@/utils/clinicalDataSanitizer';
import {
  appendSubjectQueryParams,
  resolveProfileRoute,
} from '@/utils/clinicalSubject';

function extractClinicalAlertsList(
  clinicalAlerts: AppointmentDTO['clinicalAlerts'],
  fallbackAllergies: string[] = [],
  fallbackConditions: string[] = []
): string[] {
  const items: string[] = [];
  if (Array.isArray(clinicalAlerts)) {
    for (const item of clinicalAlerts) {
      if (typeof item === 'string' && item.trim()) {
        items.push(item.trim());
      } else if (item && typeof item === 'object') {
        const rec = item as Record<string, unknown>;
        const label = rec.label || rec.title || rec.name || rec.description;
        if (typeof label === 'string' && label.trim()) {
          items.push(label.trim());
        }
      }
    }
  } else if (clinicalAlerts && typeof clinicalAlerts === 'object') {
    const obj = clinicalAlerts as Record<string, unknown>;
    for (const key of ['allergies', 'knownAllergies', 'chronicConditions', 'alerts', 'disabilities']) {
      const val = obj[key];
      if (Array.isArray(val)) {
        for (const v of val) {
          if (typeof v === 'string' && v.trim()) items.push(v.trim());
        }
      }
    }
  }
  if (items.length === 0) {
    for (const a of fallbackAllergies) {
      if (a.trim()) items.push(`Allergy: ${a.trim()}`);
    }
    for (const c of fallbackConditions) {
      if (c.trim()) items.push(c.trim());
    }
  }
  return Array.from(new Set(items));
}

export const AppointmentDetailsPage: React.FC = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const { id } = useParams<{ id: string }>();
  const { user } = useAuth();
  const { setSelectedSubject } = useClinicalSubject();

  const isDirectAppointmentRoute = location.pathname.startsWith('/appointments/');

  const incomingOffer = location.state as TreatmentOfferState | undefined;
  const [offer, setOffer] = useState<TreatmentOfferState>(
    incomingOffer || {
      patientId: '',
      patientName: '',
      patientCid: '',
      patientAge: '',
      patientGender: '',
      patientBlood: '',
      patientAllergy: '',
      insuranceStatus: '',
      referralId: '',
      cptCode: '',
      procedureName: '',
      department: '',
      facility: user.organization || '',
      clinicalNecessity: '',
      baselineFee: 0,
      discountEnabled: false,
      discountMode: 'fixed',
      discountValue: 0,
      calculatedDiscount: 0,
      netProcedureCost: 0,
      financingPackageId: '',
      financingPackageName: '',
      monthlyInstallment: '',
      termMonths: 12,
      apr: '',
      totalPayable: '',
      offerTitle: '',
      expirationDate: '',
      clinicalHoldDays: 14,
      doctorNotes: '',
      complianceConfirmed: false,
      clinicianAttested: false,
      offerId: !isDirectAppointmentRoute && id ? id : '',
      attendingDoctor: user.fullName || '',
      doctorSpecialty: user.specialty || '',
      auditHash: '',
    }
  );

  const [hasOfferRecord, setHasOfferRecord] = useState<boolean>(Boolean(incomingOffer?.offerId));
  const [realAppointment, setRealAppointment] = useState<AppointmentDTO | null>(null);
  const [patientProfile, setPatientProfile] = useState<PatientProfileDetail | null>(null);
  const [patientRecords, setPatientRecords] = useState<MedicalRecord[]>([]);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [isLoading, setIsLoading] = useState<boolean>(true);

  const [isStartingVisit, setIsStartingVisit] = useState<boolean>(false);
  const startVisitLockRef = useRef<boolean>(false);

  // Load either direct Appointment by ID or Treatment Offer + linked Appointment
  useEffect(() => {
    if (!id) {
      setIsLoading(false);
      return;
    }
    let cancelled = false;
    setLoadError(null);
    setIsLoading(true);
    setRealAppointment(null);
    setPatientProfile(null);
    setPatientRecords([]);

    const searchParams = new URLSearchParams(location.search);
    const queryApptId = searchParams.get('appointmentId');

    if (isDirectAppointmentRoute) {
      appointmentService
        .getAppointmentById(id)
        .then((appt) => {
          if (!cancelled) {
            setRealAppointment(appt);
          }
        })
        .catch((err: unknown) => {
          if (!cancelled) {
            setLoadError(formatAppointmentError(err));
          }
        })
        .finally(() => {
          if (!cancelled) setIsLoading(false);
        });
    } else {
      treatmentOfferService
        .getTreatmentOffer(id)
        .then(async (dto) => {
          if (cancelled) return;
          setHasOfferRecord(true);
          const mapped = dtoToOfferState(dto);
          if (!cancelled) {
            setOffer(mapped);
            const targetApptId = queryApptId || mapped.appointmentId;
            if (targetApptId) {
              try {
                const appt = await appointmentService.getAppointmentById(targetApptId);
                if (!cancelled) setRealAppointment(appt);
              } catch (apptErr) {
                if (!cancelled) setLoadError(formatAppointmentError(apptErr));
              }
            }
          }
        })
        .catch(async (offerErr: unknown) => {
          // Fallback: if URL ID is actually an appointment ID
          try {
            const appt = await appointmentService.getAppointmentById(queryApptId || id);
            if (!cancelled) {
              setRealAppointment(appt);
              setLoadError(null);
            }
          } catch {
            if (!cancelled) {
              setLoadError(formatAppointmentError(offerErr));
            }
          }
        })
        .finally(() => {
          if (!cancelled) setIsLoading(false);
        });
    }

    return () => {
      cancelled = true;
    };
  }, [id, isDirectAppointmentRoute, location.search]);

  // Resolve authoritative clinical subject identifiers (SELF vs FAMILY_MEMBER)
  const isFamilySubject = Boolean(
    realAppointment?.recipientType === 'FAMILY_MEMBER' ||
      realAppointment?.clinicalSubjectType === 'FAMILY_MEMBER' ||
      realAppointment?.familyMemberId ||
      realAppointment?.familyMember?.id
  );
  const resolvedFamilyMemberId = isFamilySubject
    ? realAppointment?.familyMemberId || realAppointment?.familyMember?.id || null
    : null;
  const verifiedAppointmentSubject = Boolean(realAppointment?.patientProfileId &&
    (isFamilySubject ? realAppointment.recipientType === 'FAMILY_MEMBER' && realAppointment.familyMemberId &&
      realAppointment.familyMemberId !== realAppointment.patientProfileId &&
      (!realAppointment.familyMember?.id || realAppointment.familyMember.id === realAppointment.familyMemberId)
      : realAppointment.recipientType === 'SELF') &&
    (!realAppointment.bookingAccountId || realAppointment.bookingAccountId === realAppointment.patientProfileId));
  const resolvedGuardianId = verifiedAppointmentSubject ? realAppointment!.patientProfileId : '';
  const resolvedClinicalSubjectType: 'SELF' | 'FAMILY_MEMBER' = isFamilySubject
    ? 'FAMILY_MEMBER'
    : 'SELF';
  const resolvedClinicalSubjectId = isFamilySubject
    ? verifiedAppointmentSubject ? resolvedFamilyMemberId || '' : ''
    : resolvedGuardianId;
  const profileLookupTarget = !verifiedAppointmentSubject ? '' : resolvedFamilyMemberId
    ? `family:${resolvedFamilyMemberId}`
    : resolvedGuardianId;

  // Hydrate patient/dependent profile & scoped medical records + sync ClinicalSubjectContext
  useEffect(() => {
    setPatientProfile(null);
    setPatientRecords([]);
    if (!profileLookupTarget) return;
    let cancelled = false;

    patientService
      .getPatientById(profileLookupTarget)
      .then((profile) => {
        if (!cancelled) setPatientProfile(profile);
      })
      .catch(() => {
        // Appointment payload still has demographics
      });

    if (resolvedGuardianId || resolvedFamilyMemberId) {
      patientService
        .getPatientMedicalRecords(resolvedGuardianId || resolvedFamilyMemberId || '', {
          familyMemberId: resolvedFamilyMemberId,
          recipientType: resolvedClinicalSubjectType,
        })
        .then((recs) => {
          if (!cancelled) setPatientRecords(recs);
        })
        .catch(() => {
          if (!cancelled) setPatientRecords([]);
        });
    }

    return () => {
      cancelled = true;
    };
  }, [profileLookupTarget, resolvedGuardianId, resolvedFamilyMemberId, resolvedClinicalSubjectType]);

  const resolvedDisplayName = isFamilySubject
    ? realAppointment?.familyMember?.fullName ||
      realAppointment?.patientDisplayName ||
      patientProfile?.fullName ||
      offer.patientName ||
      'Family Member'
    : realAppointment?.patientDisplayName ||
      (realAppointment?.patient
        ? `${realAppointment.patient.firstName || ''} ${realAppointment.patient.lastName || ''}`.trim() ||
          realAppointment.patient.fullName
        : '') ||
      patientProfile?.fullName ||
      offer.patientName ||
      'Patient';

  const resolvedBookingGuardianName = isFamilySubject
    ? patientProfile?.bookingUserName ||
      (realAppointment?.patient
        ? realAppointment.patient.fullName ||
          `${realAppointment.patient.firstName || ''} ${realAppointment.patient.lastName || ''}`.trim()
        : undefined)
    : undefined;

  const resolvedRelationship = isFamilySubject
    ? realAppointment?.familyMember?.relationship || patientProfile?.relationship || null
    : null;

  useEffect(() => {
    if (!verifiedAppointmentSubject) return;
    setSelectedSubject({
      subjectType: isFamilySubject ? 'FAMILY_MEMBER' : 'PATIENT',
      clinicalSubjectType: resolvedClinicalSubjectType,
      clinicalSubjectId: resolvedClinicalSubjectId,
      patientProfileId: resolvedGuardianId || resolvedClinicalSubjectId,
      bookingAccountId: resolvedGuardianId || resolvedClinicalSubjectId,
      familyMemberId: resolvedFamilyMemberId,
      displayName: resolvedDisplayName,
      bookingUserName: resolvedBookingGuardianName,
      relationship: resolvedRelationship,
      appointmentId: realAppointment?.id || null,
      encounterId: realAppointment?.encounterId || null,
    });
  }, [
    isFamilySubject,
    resolvedClinicalSubjectType,
    resolvedClinicalSubjectId,
    resolvedGuardianId,
    resolvedFamilyMemberId,
    resolvedDisplayName,
    resolvedBookingGuardianName,
    resolvedRelationship,
    realAppointment?.id,
    realAppointment?.encounterId,
    setSelectedSubject,
  ]);

  const formatDoctorName = (
    doc?: { firstName?: string; lastName?: string; fullName?: string },
    fallback?: string
  ): string => {
    if (doc?.fullName && doc.fullName.trim()) {
      const clean = doc.fullName.replace(/^Dr\.\s*/i, '').trim();
      return clean ? `Dr. ${clean}` : fallback || 'Attending Physician';
    }
    if (doc?.firstName || doc?.lastName) {
      const raw = `${doc.firstName || ''} ${doc.lastName || ''}`.trim();
      const clean = raw.replace(/^Dr\.\s*/i, '').trim();
      return clean ? `Dr. ${clean}` : fallback || 'Attending Physician';
    }
    if (fallback && fallback.trim()) {
      const clean = fallback.replace(/^Dr\.\s*/i, '').trim();
      return clean ? `Dr. ${clean}` : 'Attending Physician';
    }
    return 'Not assigned';
  };

  const assignedDoctor = realAppointment?.doctorProfile || realAppointment?.doctor;
  const attendingDoctorDisplay = formatDoctorName(
    assignedDoctor,
    user?.fullName || offer.attendingDoctor
  );
  const doctorSpecialization =
    assignedDoctor?.primarySpecialization ||
    assignedDoctor?.specialization ||
    offer.doctorSpecialty ||
    user?.specialty ||
    'Not specified';
  const doctorLicense =
    assignedDoctor?.registrationNumber || user?.profile?.licenseNumber || '';

  const isEligibleToStartVisit = Boolean(
    realAppointment?.id &&
      ['SCHEDULED', 'CONFIRMED', 'ARRIVED', 'IN_PROGRESS'].includes(
        String(realAppointment.status || '').toUpperCase()
      )
  );
  const isScheduled = Boolean(
    realAppointment &&
      realAppointment.status !== 'CANCELLED' &&
      realAppointment.status !== 'NO_SHOW'
  );

  const resolvedDob = isFamilySubject
    ? realAppointment?.familyMember?.dateOfBirth || patientProfile?.dateOfBirth
    : realAppointment?.patient?.dateOfBirth || patientProfile?.dateOfBirth || offer.patientDob;
  const computedAge = calculateAge(resolvedDob);
  const resolvedGender =
    (isFamilySubject
      ? realAppointment?.familyMember?.gender
      : realAppointment?.patient?.gender) ||
    patientProfile?.gender ||
    offer.patientGender ||
    '';
  const resolvedMrn =
    (isFamilySubject
      ? realAppointment?.familyMember?.careIdNumber
      : realAppointment?.patient?.careIdNumber ||
        realAppointment?.patient?.mrn ||
        realAppointment?.patient?.patientNumber) ||
    patientProfile?.patientNumber ||
    offer.patientCid ||
    '';
  const resolvedBlood = patientProfile?.bloodGroup || offer.patientBlood || '';

  const resolvedAllergies = isFamilySubject
    ? realAppointment?.familyMember?.knownAllergies || patientProfile?.knownAllergies || []
    : patientProfile?.knownAllergies || realAppointment?.patient?.knownAllergies || [];
  const resolvedConditions = isFamilySubject
    ? realAppointment?.familyMember?.chronicConditions || patientProfile?.chronicConditions || []
    : patientProfile?.chronicConditions || realAppointment?.patient?.chronicConditions || [];

  const scopedAlerts = extractClinicalAlertsList(
    realAppointment?.clinicalAlerts,
    resolvedAllergies,
    resolvedConditions
  );

  const preAuthorizedRecords = Array.isArray(realAppointment?.preAuthorizedVaultRecords)
    ? realAppointment.preAuthorizedVaultRecords
    : [];

  const appointmentDisplayId = realAppointment?.appointmentNumber
    ? `#${realAppointment.appointmentNumber}`
    : realAppointment?.id
      ? `#${realAppointment.id.slice(0, 8).toUpperCase()}`
      : offer.offerId
        ? `#${offer.offerId.slice(0, 8).toUpperCase()}`
        : 'Pending';

  const consultationTypeDisplay =
    realAppointment?.consultationType ||
    realAppointment?.type ||
    (offer.procedureName ? 'Procedure Consultation' : 'Not specified');
  const timezoneDisplay =
    realAppointment?.timezone ||
    (typeof Intl !== 'undefined' ? Intl.DateTimeFormat().resolvedOptions().timeZone : 'Local');
  const reasonDisplay =
    realAppointment?.reasonForVisit ||
    realAppointment?.reason ||
    extractCleanClinicalIndication(offer.clinicalNecessity, offer.procedureName) ||
    'Not specified';
  const facilityNameDisplay =
    realAppointment?.facility?.name || offer.facility || 'Not specified';
  const facilityAddressDisplay =
    realAppointment?.facility?.address || realAppointment?.facility?.city || 'Not specified';
  const notesDisplay = cleanClinicalNotes(realAppointment?.notes);

  const doctorInitials = attendingDoctorDisplay
    .replace(/^Dr\.\s*/i, '')
    .split(' ')
    .filter(Boolean)
    .map((n) => n[0])
    .join('')
    .slice(0, 2)
    .toUpperCase() || 'DR';
  const patientInitials =
    resolvedDisplayName
      .split(' ')
      .filter(Boolean)
      .map((n) => n[0])
      .join('')
      .slice(0, 2)
      .toUpperCase() || 'PT';

  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const [isCancelModalOpen, setIsCancelModalOpen] = useState<boolean>(false);
  const [isRescheduleModalOpen, setIsRescheduleModalOpen] = useState<boolean>(false);
  const [cancellationReasons, setCancellationReasons] = useState<MasterDataItemDTO[]>([]);
  const [selectedCancelReason, setSelectedCancelReason] = useState<string>('PATIENT_REQUEST');
  const [customCancelNotes, setCustomCancelNotes] = useState<string>('');
  const [rescheduleDate, setRescheduleDate] = useState<string>('');
  const [rescheduleReason, setRescheduleReason] = useState<string>('Clinical schedule update');
  const [isActionSubmitting, setIsActionSubmitting] = useState<boolean>(false);

  useEffect(() => {
    let active = true;
    dynamicConsultationService.getMasterDataItems('CANCELLATION_REASONS').then((items) => {
      if (!active) return;
      setCancellationReasons(items);
      if (items.length > 0) {
        setSelectedCancelReason(items[0].name);
      }
    });
    return () => {
      active = false;
    };
  }, []);

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => setToastMessage(null), 3500);
  };

  const handleStartVisit = async () => {
    if (!realAppointment?.id || !isEligibleToStartVisit || !verifiedAppointmentSubject) return;
    if (startVisitLockRef.current || isStartingVisit) return;

    startVisitLockRef.current = true;
    setIsStartingVisit(true);
    setLoadError(null);

    try {
      const visit = await appointmentService.startVisit(realAppointment.id);
      if (visit.appointmentId !== realAppointment.id || !visit.encounterId ||
          visit.clinicalSubjectType !== resolvedClinicalSubjectType || visit.clinicalSubjectId !== resolvedClinicalSubjectId ||
          (visit.familyMemberId ?? null) !== resolvedFamilyMemberId ||
          (visit.bookingAccountId && visit.bookingAccountId !== resolvedGuardianId)) {
        throw new Error('Start Visit returned a conflicting clinical subject.');
      }
      const nextStatus = (visit.status || 'IN_PROGRESS') as AppointmentDTO['status'];
      setRealAppointment((prev) =>
        prev
          ? {
              ...prev,
              status: nextStatus,
              encounterId: visit.encounterId,
            }
          : prev
      );

      const bookingId = visit.bookingAccountId || resolvedGuardianId;
      const fmId = resolvedFamilyMemberId;
      const subjectType = resolvedClinicalSubjectType;
      const subjectId = resolvedClinicalSubjectId;

      setSelectedSubject({
        subjectType: subjectType === 'FAMILY_MEMBER' ? 'FAMILY_MEMBER' : 'PATIENT',
        clinicalSubjectType: subjectType,
        clinicalSubjectId: subjectId,
        patientProfileId: bookingId,
        bookingAccountId: bookingId,
        familyMemberId: fmId,
        displayName: resolvedDisplayName,
        bookingUserName: resolvedBookingGuardianName,
        relationship: resolvedRelationship,
        appointmentId: visit.appointmentId,
        encounterId: visit.encounterId,
      });

      const targetUrl = appendSubjectQueryParams('/records/prescriptions', {
        patientId: bookingId,
        bookingAccountId: bookingId,
        familyMemberId: fmId,
        recipientType: subjectType,
        clinicalSubjectType: subjectType,
        clinicalSubjectId: subjectId,
        appointmentId: visit.appointmentId,
        encounterId: visit.encounterId,
      });

      navigate(targetUrl, {
        state: {
          startVisit: visit,
          appointmentId: visit.appointmentId,
          encounterId: visit.encounterId,
          patientId: bookingId,
          bookingAccountId: bookingId,
          familyMemberId: fmId,
          recipientType: subjectType,
          clinicalSubjectType: subjectType,
          clinicalSubjectId: subjectId,
          openNewOrder: true,
        },
      });
    } catch (err: unknown) {
      const msg = formatAppointmentError(err);
      setLoadError(msg);
      triggerToast(`Unable to start visit: ${msg}`);
    } finally {
      startVisitLockRef.current = false;
      setIsStartingVisit(false);
    }
  };

  const handleCancelAppointment = () => {
    if (!realAppointment?.id) {
      triggerToast('No authenticated appointment record found to cancel.');
      return;
    }
    setIsCancelModalOpen(true);
  };

  const confirmCancelAppointment = async () => {
    if (!realAppointment?.id) return;
    setIsActionSubmitting(true);
    const fullReason = customCancelNotes.trim()
      ? `${selectedCancelReason}: ${customCancelNotes.trim()}`
      : selectedCancelReason;

    try {
      const updated = await appointmentService.cancelAppointment(realAppointment.id, fullReason);
      setRealAppointment(updated);
      setIsCancelModalOpen(false);
      triggerToast(
        `Appointment #${updated.appointmentNumber || updated.id.slice(0, 8)} cancelled.`
      );
    } catch (err: unknown) {
      triggerToast(`Cancellation failed: ${formatAppointmentError(err)}`);
    } finally {
      setIsActionSubmitting(false);
    }
  };

  const handleRescheduleAppointment = () => {
    if (!realAppointment?.id) {
      triggerToast('No authenticated appointment record found to reschedule.');
      return;
    }
    setRescheduleDate(realAppointment.appointmentDate || '');
    setIsRescheduleModalOpen(true);
  };

  const confirmRescheduleAppointment = async () => {
    if (!realAppointment?.id || !rescheduleDate) return;
    setIsActionSubmitting(true);
    try {
      const updated = await appointmentService.rescheduleAppointment(realAppointment.id, {
        appointmentDate: rescheduleDate,
        startTime: realAppointment.startTime || '09:30',
        endTime: realAppointment.endTime || '11:00',
        reason: rescheduleReason,
      });
      setRealAppointment(updated);
      setIsRescheduleModalOpen(false);
      triggerToast(`Appointment rescheduled to ${rescheduleDate}.`);
    } catch (err: unknown) {
      triggerToast(`Rescheduling failed: ${formatAppointmentError(err)}`);
    } finally {
      setIsActionSubmitting(false);
    }
  };

  const profileRoute = resolveProfileRoute(resolvedGuardianId, resolvedFamilyMemberId, undefined, { appointmentId: realAppointment?.id, encounterId: realAppointment?.encounterId });
  const recordsRoute = appendSubjectQueryParams('/records', {
    patientId: resolvedGuardianId,
    bookingAccountId: resolvedGuardianId,
    familyMemberId: resolvedFamilyMemberId,
    recipientType: resolvedClinicalSubjectType,
    clinicalSubjectType: resolvedClinicalSubjectType,
    clinicalSubjectId: resolvedClinicalSubjectId,
    appointmentId: realAppointment?.id,
    encounterId: realAppointment?.encounterId,
  });
  const clinicalNoteRoute = appendSubjectQueryParams('/records/notes/new', {
    patientId: resolvedGuardianId,
    bookingAccountId: resolvedGuardianId,
    familyMemberId: resolvedFamilyMemberId,
    recipientType: resolvedClinicalSubjectType,
    clinicalSubjectType: resolvedClinicalSubjectType,
    clinicalSubjectId: resolvedClinicalSubjectId,
    appointmentId: realAppointment?.id,
    encounterId: realAppointment?.encounterId,
  });

  if (realAppointment && !verifiedAppointmentSubject) {
    return <div role="alert">Clinical subject could not be verified. Clinical actions are unavailable.</div>;
  }
  return (
    <div className="w-full bg-[#f8f9fa] min-h-screen text-[#0f172a] font-['Plus_Jakarta_Sans',sans-serif] flex flex-col">
      {toastMessage && (
        <div className="fixed bottom-6 right-6 z-50 bg-[#0f172a] text-white px-4 py-3 rounded-xl shadow-xl flex items-center gap-2 border border-slate-700">
          <CheckCircle2 className="w-5 h-5 text-emerald-400" />
          <span className="text-sm font-medium">{toastMessage}</span>
        </div>
      )}

      {/* TOP WORKSPACE HEADER */}
      <header className="h-14 border-b border-[#e1e3e4] bg-[#f8f9fa] px-8 flex items-center justify-between shrink-0">
        <div className="flex items-center gap-2 text-xs text-slate-500 font-medium">
          <span className="font-semibold text-slate-700">Clinical Workspace</span>
          <span>/</span>
          <Link to="/dashboard" className="hover:text-slate-800 transition-colors">
            Dashboard
          </Link>
          <span>/</span>
          <Link to="/patients" className="hover:text-slate-800 transition-colors">
            Patients
          </Link>
          <span>/</span>
          <Link to={profileRoute} className="hover:text-slate-800 transition-colors">
            {resolvedDisplayName}
            {resolvedMrn ? ` (${resolvedMrn})` : ''}
          </Link>
          {hasOfferRecord && offer.offerId && (
            <>
              <span>/</span>
              <Link
                to={`/treatment-offers/${offer.offerId}/status`}
                className="hover:text-slate-800 transition-colors"
              >
                Offer #{offer.offerId.slice(0, 8)}
              </Link>
            </>
          )}
          <span>/</span>
          <span className="bg-purple-100 text-[#3f1d8b] font-bold px-2 py-0.5 rounded text-[11px]">
            Appointment Details
          </span>
        </div>

        <div className="flex items-center gap-3">
          <button
            type="button"
            disabled={!verifiedAppointmentSubject || isLoading}
            onClick={() => navigate(clinicalNoteRoute)}
            className="h-8 px-3 rounded-full text-white font-medium text-xs bg-gradient-to-b from-[#a44cff] to-[#5b14b8] flex items-center gap-1.5 shadow-2xs hover:opacity-95 cursor-pointer"
          >
            <Plus className="size-3.5" />
            <span>Document Clinical Note</span>
          </button>

          <div className="flex items-center gap-2 pl-2 border-l border-slate-200">
            <div className="size-7 rounded-full bg-[#3f1d8b] text-white flex items-center justify-center font-bold text-xs">
              {doctorInitials}
            </div>
            <div className="text-left hidden md:block">
              <span className="text-xs font-bold block text-slate-800 leading-tight">
                {attendingDoctorDisplay}
              </span>
              <span className="text-[10px] text-slate-500 block leading-tight">
                {doctorSpecialization}
              </span>
            </div>
          </div>
        </div>
      </header>

      {/* CLINICAL SUBJECT CONTEXT RIBBON */}
      <div className="border-b border-[#e1e3e4] bg-white px-8 py-3 shrink-0">
        <div className="max-w-[1280px] mx-auto flex flex-col gap-3">
          <div className="flex items-center justify-between flex-wrap gap-4">
            <div className="flex items-center gap-3">
              <div className="size-10 rounded-xl bg-[#3f1d8b] text-white flex items-center justify-center font-bold text-sm shrink-0">
                {patientInitials}
              </div>
              <div className="flex flex-col">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="font-bold text-sm text-[#0f172a]">{resolvedDisplayName}</span>
                  <span
                    className={`text-[11px] font-bold px-2 py-0.5 rounded-full border ${
                      isFamilySubject
                        ? 'bg-indigo-50 text-indigo-800 border-indigo-200'
                        : 'bg-slate-100 text-slate-700 border-slate-200'
                    }`}
                  >
                    {isFamilySubject
                      ? `FAMILY_MEMBER${resolvedRelationship ? ` • ${resolvedRelationship}` : ''}`
                      : 'SELF'}
                  </span>
                  {resolvedMrn && (
                    <span className="text-xs text-slate-500 font-mono">ID {resolvedMrn}</span>
                  )}
                  {isFamilySubject && resolvedBookingGuardianName && (
                    <span className="text-xs text-slate-500">
                      Booked by Guardian: <strong>{resolvedBookingGuardianName}</strong>
                    </span>
                  )}
                </div>
                <div className="flex items-center gap-2 text-xs text-slate-500 font-medium flex-wrap mt-0.5">
                  <span>
                    {[
                      computedAge !== null ? `${computedAge} yrs` : null,
                      resolvedGender || null,
                    ]
                      .filter(Boolean)
                      .join(' • ') || 'Demographics on file'}
                  </span>
                  {resolvedBlood && (
                    <>
                      <span>•</span>
                      <span>Blood: {resolvedBlood}</span>
                    </>
                  )}
                  <span>•</span>
                  <span>Type: {consultationTypeDisplay}</span>
                  {offer.cptCode && (
                    <>
                      <span>•</span>
                      <span className="font-mono text-purple-700">CPT #{offer.cptCode}</span>
                    </>
                  )}
                </div>
              </div>
            </div>

            {/* Scoped Allergies / Alerts summary */}
            <div className="flex items-center gap-2 flex-wrap">
              {scopedAlerts.length > 0 ? (
                scopedAlerts.slice(0, 3).map((alert) => (
                  <span
                    key={alert}
                    className="bg-rose-50 text-rose-700 border border-rose-200 text-xs font-semibold px-2.5 py-1 rounded-full"
                  >
                    {alert}
                  </span>
                ))
              ) : (
                <span className="bg-slate-100 text-slate-600 border border-slate-200 text-xs font-medium px-2.5 py-1 rounded-full">
                  No active clinical alerts on file
                </span>
              )}
            </div>
          </div>

          <ClinicalPatientSelector />
        </div>
      </div>

      {loadError && (
        <div className="max-w-[1280px] w-full mx-auto px-8 pt-4">
          <div className="bg-red-50 border border-red-200 text-red-800 px-4 py-3 rounded-xl text-xs font-medium flex items-center gap-2">
            <AlertTriangle className="w-4 h-4 text-red-600 shrink-0" />
            <span>Unable to load appointment details: {loadError}</span>
          </div>
        </div>
      )}

      {/* MAIN CONTENT */}
      <main className="flex-1 overflow-y-auto px-8 py-6 max-w-[1280px] w-full mx-auto flex flex-col gap-6">
        {isLoading ? (
          <div className="bg-white border border-[#e2e8f0] rounded-2xl p-10 flex items-center justify-center gap-3 text-slate-600">
            <Loader2 className="size-5 animate-spin text-[#5b14b8]" />
            <span className="text-sm font-medium">Loading authoritative appointment record...</span>
          </div>
        ) : (
          <>
            {/* Header & Primary Visit Action */}
            <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
              <div>
                <div className="flex items-center gap-2.5 mb-1.5 flex-wrap">
                  <span
                    className={`text-xs font-black px-2.5 py-0.5 rounded-full uppercase tracking-wider ${
                      !isScheduled
                        ? 'bg-rose-100 text-rose-800'
                        : realAppointment?.status === 'IN_PROGRESS'
                          ? 'bg-emerald-100 text-emerald-800'
                          : realAppointment?.status === 'COMPLETED'
                            ? 'bg-slate-200 text-slate-800'
                            : 'bg-cyan-100 text-cyan-900'
                    }`}
                  >
                    {realAppointment?.status || 'PENDING'}
                  </span>
                  <span className="bg-purple-100 text-[#3f1d8b] text-xs font-extrabold px-2.5 py-0.5 rounded-full uppercase tracking-wider">
                    {realAppointment?.appointmentDate || 'Date not scheduled'}
                  </span>
                  <span className="text-xs text-slate-500 font-mono">
                    Appointment {appointmentDisplayId}
                  </span>
                </div>
                <h1 className="text-2xl font-bold tracking-tight text-[#0f172a]">
                  {offer.procedureName || reasonDisplay}
                </h1>
              </div>

              <div className="flex items-center gap-2 flex-wrap">
                {realAppointment?.id && (
                  <button
                    type="button"
                    onClick={handleStartVisit}
                    disabled={!isEligibleToStartVisit || isStartingVisit}
                    className="h-10 px-5 rounded-xl bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-xs font-bold shadow-md hover:opacity-95 disabled:opacity-50 disabled:cursor-not-allowed flex items-center gap-2 cursor-pointer"
                  >
                    {isStartingVisit ? (
                      <>
                        <Loader2 className="size-4 animate-spin" />
                        <span>Starting Visit...</span>
                      </>
                    ) : (
                      <>
                        <Play className="size-4" />
                        <span>
                          {realAppointment.status === 'IN_PROGRESS'
                            ? 'Resume Visit & Prescribe'
                            : 'Start Visit'}
                        </span>
                      </>
                    )}
                  </button>
                )}

                {isScheduled && realAppointment?.id && (
                  <>
                    <button
                      type="button"
                      onClick={handleRescheduleAppointment}
                      className="border border-[#e2e8f0] bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold px-3 py-2 rounded-lg transition-colors flex items-center gap-1.5 cursor-pointer"
                    >
                      <RefreshCw className="size-3.5 text-slate-500" />
                      <span>Reschedule</span>
                    </button>
                    <button
                      type="button"
                      onClick={handleCancelAppointment}
                      className="border border-rose-200 bg-white hover:bg-rose-50 text-rose-700 text-xs font-bold px-3 py-2 rounded-lg transition-colors flex items-center gap-1.5 cursor-pointer"
                    >
                      <XCircle className="size-3.5 text-rose-500" />
                      <span>Cancel</span>
                    </button>
                  </>
                )}

                <button
                  type="button"
                  onClick={() => window.print()}
                  className="size-9 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 flex items-center justify-center cursor-pointer text-slate-600"
                  aria-label="Print Appointment Details"
                >
                  <Printer className="size-4" />
                </button>
              </div>
            </div>

            {/* SUMMARY CARDS */}
            <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-4 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col justify-between gap-2">
                <div className="flex items-center justify-between">
                  <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                    APPOINTMENT DATE & TIME
                  </span>
                  <Clock className="size-4 text-purple-700" />
                </div>
                <div>
                  {realAppointment?.startTime ? (
                    <>
                      <span className="text-xl font-black text-[#0f172a] block">
                        {realAppointment.startTime}
                        {realAppointment.endTime ? ` – ${realAppointment.endTime}` : ''}
                      </span>
                      <span className="text-xs font-bold text-[#3f1d8b]">
                        {realAppointment.appointmentDate}
                      </span>
                    </>
                  ) : (
                    <span className="text-base font-bold text-slate-600 block">
                      Not scheduled
                    </span>
                  )}
                </div>
                <div className="text-[11px] text-slate-500">Timezone: {timezoneDisplay}</div>
              </div>

              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-4 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col justify-between gap-2">
                <div className="flex items-center justify-between">
                  <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                    CONSULTATION & FACILITY
                  </span>
                  <Building className="size-4 text-purple-700" />
                </div>
                <div>
                  <span className="text-base font-black text-[#0f172a] block">
                    {consultationTypeDisplay}
                  </span>
                  <span className="text-xs font-bold text-slate-700 block mt-0.5">
                    {facilityNameDisplay}
                  </span>
                </div>
                <div className="text-[11px] text-slate-500">{facilityAddressDisplay}</div>
              </div>

              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-4 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col justify-between gap-2">
                <div className="flex items-center justify-between">
                  <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                    ASSIGNED DOCTOR
                  </span>
                  <Stethoscope className="size-4 text-purple-700" />
                </div>
                <div>
                  <span className="text-base font-black text-[#0f172a] block">
                    {attendingDoctorDisplay}
                  </span>
                  <span className="text-xs font-semibold text-slate-700">
                    {doctorSpecialization}
                  </span>
                </div>
                <div className="text-[11px] text-slate-500 font-mono">
                  {doctorLicense ? `Reg #${doctorLicense}` : 'Verified CareID Clinician'}
                </div>
              </div>

              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-4 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col justify-between gap-2">
                <div className="flex items-center justify-between">
                  <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                    CLINICAL SUBJECT IDENTITY
                  </span>
                  <User className="size-4 text-purple-700" />
                </div>
                <div>
                  <span className="text-base font-black text-[#3f1d8b] block">
                    {resolvedDisplayName}
                  </span>
                  <span className="text-xs font-bold text-slate-700">
                    {isFamilySubject ? 'Dependent / Family Member' : 'Primary Account Holder (Self)'}
                  </span>
                </div>
                <div className="text-[11px] text-slate-500 font-mono">
                  Subject ID: {resolvedClinicalSubjectId || 'Pending'}
                </div>
              </div>
            </div>

            {/* 2-COLUMN BODY */}
            <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
              {/* LEFT 2/3 */}
              <div className="lg:col-span-2 flex flex-col gap-6">
                {/* Reason for Visit & Notes */}
                <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                  <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                    <div className="flex items-center gap-2">
                      <Activity className="size-4 text-[#3f1d8b]" />
                      <h3 className="font-bold text-sm text-[#0f172a]">
                        Reason for Visit & Clinical Context
                      </h3>
                    </div>
                    <span className="text-xs text-slate-500 font-medium">
                      Duration: {realAppointment?.durationMinutes || 30} mins
                    </span>
                  </div>

                  <div className="space-y-3 text-xs leading-relaxed">
                    <div>
                      <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider block">
                        REASON FOR VISIT
                      </span>
                      <p className="text-slate-800 mt-1 font-medium">{reasonDisplay}</p>
                    </div>
                    {notesDisplay && (
                      <div>
                        <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider block">
                          APPOINTMENT NOTES
                        </span>
                        <p className="text-slate-700 mt-1">{notesDisplay}</p>
                      </div>
                    )}
                    {hasOfferRecord && offer.totalPayable && (
                      <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-center justify-between">
                        <div>
                          <span className="text-[10px] uppercase font-bold text-slate-400 block">
                            LINKED TREATMENT OFFER
                          </span>
                          <span className="font-bold text-slate-800">
                            {offer.offerTitle || offer.procedureName}
                          </span>
                        </div>
                        <span className="font-bold text-[#3f1d8b]">{offer.totalPayable}</span>
                      </div>
                    )}
                  </div>
                </div>

                {/* Scoped Clinical Alerts */}
                <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                  <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                    <div className="flex items-center gap-2">
                      <FileText className="size-4 text-[#3f1d8b]" />
                      <h3 className="font-bold text-sm text-[#0f172a]">
                        Scoped Clinical Alerts & Allergies
                      </h3>
                    </div>
                    <span className="text-xs text-slate-500 font-semibold">
                      {isFamilySubject ? 'Dependent-Scoped Only' : 'Patient-Scoped'}
                    </span>
                  </div>

                  {scopedAlerts.length > 0 ? (
                    <ul className="space-y-2 text-xs">
                      {scopedAlerts.map((alert) => (
                        <li
                          key={alert}
                          className="p-3 rounded-xl bg-rose-50/50 border border-rose-200 text-rose-900 font-medium flex items-center gap-2"
                        >
                          <AlertTriangle className="size-4 text-rose-600 shrink-0" />
                          <span>{alert}</span>
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <p className="text-xs text-slate-500">
                      No allergies, chronic condition alerts, or clinical flags recorded for this{' '}
                      {isFamilySubject ? 'dependent' : 'patient'}.
                    </p>
                  )}
                </div>

                {/* Pre-Authorized & Scoped Medical Records */}
                <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
                  <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                    <div className="flex items-center gap-2">
                      <FileSpreadsheet className="size-4 text-[#3f1d8b]" />
                      <h3 className="font-bold text-sm text-[#0f172a]">
                        Authorized Clinical Records ({resolvedDisplayName})
                      </h3>
                    </div>
                    <Link
                      to={recordsRoute}
                      className="border border-purple-200 hover:bg-purple-50 text-[#3f1d8b] text-xs font-bold px-3 py-1 rounded-lg transition-colors"
                    >
                      Open All Records
                    </Link>
                  </div>

                  {preAuthorizedRecords.length > 0 || patientRecords.length > 0 ? (
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs">
                      {(preAuthorizedRecords.length > 0
                        ? preAuthorizedRecords.slice(0, 4).map((r) => ({
                            id: String(r.id || r.medicalRecordId || ''),
                            title: String(r.title || r.recordTitle || 'Shared Vault Record'),
                            date: r.createdAt ? String(r.createdAt) : '',
                            status: String(r.status || r.category || 'AUTHORIZED'),
                          }))
                        : patientRecords.slice(0, 4).map((r) => ({
                            id: r.id,
                            title: r.title || 'Clinical Record',
                            date: r.createdAt || '',
                            status: r.status || 'FINAL',
                          }))
                      ).map((rec) => (
                        <div
                          key={rec.id || rec.title}
                          className="p-3 rounded-xl bg-[#fafafc] border border-slate-200 flex flex-col justify-between gap-2"
                        >
                          <div>
                            <span className="font-bold text-slate-800 block truncate">
                              {rec.title}
                            </span>
                            <span className="text-[10px] text-slate-400">
                              {rec.date ? new Date(rec.date).toLocaleDateString() : 'Authorized'} •{' '}
                              {rec.status}
                            </span>
                          </div>
                          {rec.id && (
                            <Link
                              to={appendSubjectQueryParams(`/records/${encodeURIComponent(rec.id)}`, {
                                patientId: resolvedGuardianId,
                                familyMemberId: resolvedFamilyMemberId,
                                recipientType: resolvedClinicalSubjectType,
                              })}
                              className="text-[#3f1d8b] font-bold text-[11px] hover:underline flex items-center gap-1"
                            >
                              <ExternalLink className="size-3" /> View Record
                            </Link>
                          )}
                        </div>
                      ))}
                    </div>
                  ) : (
                    <p className="text-xs text-slate-500">
                      No pre-authorized vault records or prior records linked to this appointment.
                    </p>
                  )}
                </div>
              </div>

              {/* RIGHT 1/3 */}
              <div className="flex flex-col gap-6">
                {/* Visit Initiation Card */}
                <div className="bg-white border-2 border-purple-200 rounded-[16px] p-5 shadow-sm flex flex-col gap-4">
                  <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                    <h4 className="font-bold text-sm text-[#0f172a]">Visit & Prescription</h4>
                    <span className="bg-purple-50 text-[#3f1d8b] text-[10px] font-bold px-2 py-0.5 rounded-full">
                      {realAppointment?.status || 'PENDING'}
                    </span>
                  </div>

                  <p className="text-xs text-slate-600 leading-relaxed">
                    Starting the visit creates or resumes the clinical encounter for{' '}
                    <strong>{resolvedDisplayName}</strong> and binds prescriptions directly to this
                    appointment&apos;s verified clinical subject.
                  </p>

                  {realAppointment?.id && (
                    <button
                      type="button"
                      onClick={handleStartVisit}
                      disabled={!isEligibleToStartVisit || isStartingVisit}
                      className="w-full py-3 bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-xs font-bold rounded-xl shadow-md hover:opacity-95 disabled:opacity-50 disabled:cursor-not-allowed flex items-center justify-center gap-2 cursor-pointer"
                    >
                      {isStartingVisit ? (
                        <>
                          <Loader2 className="w-4 h-4 animate-spin" />
                          <span>Starting Encounter...</span>
                        </>
                      ) : (
                        <>
                          <span>
                            {realAppointment.status === 'IN_PROGRESS'
                              ? 'Resume Visit & Open Prescription Builder'
                              : 'Start Visit & Open Prescription Builder'}
                          </span>
                          <ArrowRight className="w-4 h-4" />
                        </>
                      )}
                    </button>
                  )}

                  {hasOfferRecord && offer.offerId && (
                    <button
                      type="button"
                      onClick={() =>
                        navigate(
                          appendSubjectQueryParams(`/treatment-offers/${offer.offerId}/pre-op`, {
                            patientId: resolvedGuardianId,
                            familyMemberId: resolvedFamilyMemberId,
                            recipientType: resolvedClinicalSubjectType,
                            appointmentId: realAppointment?.id,
                          }),
                          { state: { ...offer, appointmentId: realAppointment?.id } }
                        )
                      }
                      className="w-full py-2.5 border border-slate-200 text-slate-700 text-xs font-bold rounded-xl hover:bg-slate-50 flex items-center justify-center gap-2 cursor-pointer"
                    >
                      <span>Pre-Op Readiness Checklist</span>
                      <ArrowRight className="w-3.5 h-3.5" />
                    </button>
                  )}
                </div>

                {/* Navigation Shortcuts */}
                <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-2">
                  <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                    NAVIGATION SHORTCUTS
                  </span>
                  <div className="flex flex-col gap-1 text-xs">
                    <Link
                      to={profileRoute}
                      className="py-2 px-2.5 rounded-lg hover:bg-slate-50 text-slate-700 font-medium flex items-center justify-between"
                    >
                      <span>View Clinical Subject Profile</span>
                      <ChevronRight className="size-3.5 text-slate-400" />
                    </Link>
                    <Link
                      to={recordsRoute}
                      className="py-2 px-2.5 rounded-lg hover:bg-slate-50 text-slate-700 font-medium flex items-center justify-between"
                    >
                      <span>View Subject Health Records</span>
                      <ChevronRight className="size-3.5 text-slate-400" />
                    </Link>
                    <Link
                      to="/patients"
                      className="py-2 px-2.5 rounded-lg hover:bg-slate-50 text-purple-700 font-semibold flex items-center gap-1.5"
                    >
                      <ArrowLeft className="size-3" />
                      <span>Back to Patients Directory</span>
                    </Link>
                  </div>
                </div>
              </div>
            </div>
          </>
        )}
      </main>

      <footer className="h-12 border-t border-[#e1e3e4] bg-[#f8f9fa] px-8 flex items-center justify-between text-[11px] text-slate-500 mt-auto shrink-0">
        <div>CareID Clinical Workspace</div>
        <div className="flex items-center gap-4">
          <span className="text-emerald-700 font-semibold flex items-center gap-1">
            <ShieldCheck className="size-3.5" />
            Authoritative Subject Verification
          </span>
        </div>
      </footer>

      {/* MODAL: APPOINTMENT CANCELLATION */}
      {isCancelModalOpen && (
        <div className="fixed inset-0 bg-slate-900/50 z-50 flex items-center justify-center p-4">
          <div className="bg-white rounded-xl shadow-xl max-w-md w-full p-6">
            <div className="flex items-center justify-between pb-3 border-b border-slate-200">
              <h3 className="font-bold text-base text-slate-900">Cancel Appointment</h3>
              <button
                type="button"
                onClick={() => setIsCancelModalOpen(false)}
                className="text-slate-400 hover:text-slate-600"
              >
                ✕
              </button>
            </div>
            <div className="py-4 space-y-4 text-sm">
              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">
                  Cancellation Reason
                </label>
                <select
                  value={selectedCancelReason}
                  onChange={(e) => setSelectedCancelReason(e.target.value)}
                  className="w-full border border-slate-300 rounded-lg px-3 py-2 text-xs"
                >
                  {cancellationReasons.length > 0 ? (
                    cancellationReasons.map((r) => (
                      <option key={r.id || r.name} value={r.name}>
                        {r.name}
                      </option>
                    ))
                  ) : (
                    <>
                      <option value="PATIENT_REQUEST">Patient Request</option>
                      <option value="CLINICIAN_UNAVAILABLE">Clinician Unavailable</option>
                      <option value="CLINICAL_RESCHEDULE">Clinical Reschedule Required</option>
                    </>
                  )}
                </select>
              </div>
              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">
                  Additional Notes
                </label>
                <textarea
                  rows={3}
                  value={customCancelNotes}
                  onChange={(e) => setCustomCancelNotes(e.target.value)}
                  className="w-full border border-slate-300 rounded-lg px-3 py-2 text-xs"
                  placeholder="Optional cancellation details..."
                />
              </div>
            </div>
            <div className="flex justify-end gap-2 pt-3 border-t border-slate-200">
              <button
                type="button"
                onClick={() => setIsCancelModalOpen(false)}
                className="px-4 py-2 rounded-lg border border-slate-200 text-xs font-semibold text-slate-700"
              >
                Keep Appointment
              </button>
              <button
                type="button"
                onClick={confirmCancelAppointment}
                disabled={isActionSubmitting}
                className="px-4 py-2 rounded-lg bg-rose-600 text-white text-xs font-semibold hover:bg-rose-700 disabled:opacity-50"
              >
                {isActionSubmitting ? 'Cancelling...' : 'Confirm Cancel'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL: APPOINTMENT RESCHEDULE */}
      {isRescheduleModalOpen && (
        <div className="fixed inset-0 bg-slate-900/50 z-50 flex items-center justify-center p-4">
          <div className="bg-white rounded-xl shadow-xl max-w-md w-full p-6">
            <div className="flex items-center justify-between pb-3 border-b border-slate-200">
              <h3 className="font-bold text-base text-slate-900">Reschedule Appointment</h3>
              <button
                type="button"
                onClick={() => setIsRescheduleModalOpen(false)}
                className="text-slate-400 hover:text-slate-600"
              >
                ✕
              </button>
            </div>
            <div className="py-4 space-y-4 text-sm">
              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">New Date</label>
                <input
                  type="date"
                  value={rescheduleDate}
                  onChange={(e) => setRescheduleDate(e.target.value)}
                  className="w-full border border-slate-300 rounded-lg px-3 py-2 text-xs"
                />
              </div>
              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Reason</label>
                <input
                  type="text"
                  value={rescheduleReason}
                  onChange={(e) => setRescheduleReason(e.target.value)}
                  className="w-full border border-slate-300 rounded-lg px-3 py-2 text-xs"
                />
              </div>
            </div>
            <div className="flex justify-end gap-2 pt-3 border-t border-slate-200">
              <button
                type="button"
                onClick={() => setIsRescheduleModalOpen(false)}
                className="px-4 py-2 rounded-lg border border-slate-200 text-xs font-semibold text-slate-700"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={confirmRescheduleAppointment}
                disabled={isActionSubmitting}
                className="px-4 py-2 rounded-lg bg-[#3f1d8b] text-white text-xs font-semibold hover:bg-[#28006d] disabled:opacity-50"
              >
                {isActionSubmitting ? 'Rescheduling...' : 'Confirm Reschedule'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
