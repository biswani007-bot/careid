import React, { useState, useEffect, useCallback, useMemo, useRef } from 'react';
import { useNavigate, useParams, useSearchParams, Link } from 'react-router-dom';
import {
  Video,
  Check,
  AlertTriangle,
  Activity,
  Flag,
  Clock,
  Heart,
  Thermometer,
  Wind,
  Gauge,
  Scale,
  ShieldAlert,
  User,
  ArrowLeft,
  RotateCw,
  Pencil,
  Plus,
  X,
  Loader2,
  MessageSquare,
  Pill,
  Download,
  AlertCircle,
  ExternalLink,
  Send,
  Share2,
  Phone,
} from 'lucide-react';
import { usePatientProfile, usePatientAvatar } from '@/hooks/usePatients';
import { patientService, calculateAge, formatBloodPressureValue } from '@/services/patientService';
import { formatBloodGroup, formatGender } from '@/utils/enumFormatters';
import { useAuth } from '@/context/AuthContext';
import { useClinicalSubject } from '@/context/ClinicalSubjectContext';
import { isIssuedPrescriptionStatus, prescriptionStatusLabel } from '@/utils/prescriptionLifecycle';
import { ClinicalPatientSelector } from '@/components/ClinicalPatientSelector';
import { prescriptionService, BackendPrescription } from '@/services/prescriptionService';
import { NewMedicationOrderModal } from '@/components/shared/NewMedicationOrderModal';
import {
  appendSubjectQueryParams,
  resolveProfileRoute,
  resolveSubjectFromSearchParams,
} from '@/utils/clinicalSubject';

function formatDobAndAge(dob?: string | null, gender?: string | null): string {
  if (!dob || !dob.trim() || dob === 'null' || dob === 'undefined') {
    return gender ? `${gender} • Age unknown` : 'Not recorded';
  }
  const birthDate = new Date(dob);
  if (isNaN(birthDate.getTime())) {
    return gender ? `${gender} • Age unknown` : 'Not recorded';
  }
  const now = new Date();
  let age = now.getFullYear() - birthDate.getFullYear();
  const m = now.getMonth() - birthDate.getMonth();
  if (m < 0 || (m === 0 && now.getDate() < birthDate.getDate())) {
    age--;
  }
  const formattedDob = birthDate.toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
  });
  const genderCode = gender ? gender.charAt(0).toUpperCase() : '';
  const parts = [
    age >= 0 ? `${age}` : '',
    genderCode,
    formattedDob !== 'Invalid Date' ? formattedDob : '',
  ].filter(Boolean);
  return parts.join(' • ') || 'Not recorded';
}

export const PatientProfilePage: React.FC = () => {
  const navigate = useNavigate();
  const { id, familyMemberId } = useParams<{ id?: string; familyMemberId?: string }>();
  const [searchParams] = useSearchParams();
  const { setSelectedSubject } = useClinicalSubject();
  const resolvedSubject = resolveSubjectFromSearchParams(searchParams, { id, familyMemberId });
  const resolvedProfileId = resolvedSubject.profileLookupId;

  const { patient, isLoading, error, refetch } = usePatientProfile(resolvedProfileId);
  const avatarSrc = usePatientAvatar(patient?.photoUrl, patient?.gender);
  const [avatarError, setAvatarError] = useState(false);
  const [isCopied, setIsCopied] = useState(false);

  const activeFamilyMemberId = resolvedSubject.familyMemberId;
  const isFamilySubject = Boolean(activeFamilyMemberId);
  const guardianOrSelfId =
    patient?.bookingAccountId ||
    patient?.patientProfileId ||
    searchParams.get('patientProfileId') ||
    searchParams.get('bookingAccountId') ||
    (!activeFamilyMemberId ? patient?.id || id || '' : '');
  const clinicalSubjectType: 'SELF' | 'FAMILY_MEMBER' = isFamilySubject
    ? 'FAMILY_MEMBER'
    : 'SELF';
  const clinicalSubjectId = isFamilySubject
    ? activeFamilyMemberId || patient?.id || ''
    : guardianOrSelfId;

  useEffect(() => {
    if (!patient) return;
    setSelectedSubject({
      subjectType: isFamilySubject ? 'FAMILY_MEMBER' : 'PATIENT',
      clinicalSubjectType,
      clinicalSubjectId: clinicalSubjectId || patient.id,
      patientProfileId: guardianOrSelfId || patient.id,
      bookingAccountId: guardianOrSelfId || patient.id,
      familyMemberId: activeFamilyMemberId,
      displayName: patient.displayName || patient.fullName,
      bookingUserName: patient.bookingUserName,
      relationship: patient.relationship || null,
      consentStatus: patient.consentStatus || null,
      appointmentId: resolvedSubject.appointmentId,
      encounterId: resolvedSubject.encounterId,
    });
  }, [
    patient,
    isFamilySubject,
    clinicalSubjectType,
    clinicalSubjectId,
    guardianOrSelfId,
    activeFamilyMemberId,
    resolvedSubject.appointmentId,
    resolvedSubject.encounterId,
    setSelectedSubject,
  ]);

  const patientInitials = useMemo(() => {
    if (!patient?.fullName) return 'PT';
    const parts = patient.fullName.trim().split(/\s+/);
    if (parts.length >= 2) {
      return `${parts[0][0]}${parts[parts.length - 1][0]}`.toUpperCase();
    }
    return patient.fullName.slice(0, 2).toUpperCase();
  }, [patient?.fullName]);

  useEffect(() => {
    setAvatarError(false);
  }, [patient?.id, avatarSrc]);

  // Clinical Alerts & Conditions Editing State
  const [isEditingAlerts, setIsEditingAlerts] = useState(false);
  const [editAllergies, setEditAllergies] = useState<string[]>([]);
  const [editChronic, setEditChronic] = useState<string[]>([]);
  const [allergyInput, setAllergyInput] = useState('');
  const [chronicInput, setChronicInput] = useState('');
  const [isSavingAlerts, setIsSavingAlerts] = useState(false);
  const [alertsError, setAlertsError] = useState<string | null>(null);
  const [toastMessage, setToastMessage] = useState<string | null>(null);

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => setToastMessage(null), 3500);
  };

  const { user } = useAuth();
  const [prescriptionRows, setPrescriptions] = useState<BackendPrescription[]>([]);
  const rxScope = JSON.stringify([guardianOrSelfId, activeFamilyMemberId]);
  const rxScopeRef = useRef(rxScope);
  rxScopeRef.current = rxScope;
  const rxGeneration = useRef(0);
  const [loadedRxScope, setLoadedRxScope] = useState<string | null>(null);
  const prescriptions = useMemo(() => loadedRxScope === rxScope ? prescriptionRows.filter(r => (r.familyMemberId ?? null) === activeFamilyMemberId) : [], [loadedRxScope, rxScope, prescriptionRows, activeFamilyMemberId]);
  const [isLoadingPrescriptions, setIsLoadingPrescriptions] = useState<boolean>(true);
  const [prescriptionsError, setPrescriptionsError] = useState<string | null>(null);
  const [isPrescribeModalOpen, setIsPrescribeModalOpen] = useState<boolean>(false);
  const [downloadingRxId, setDownloadingRxId] = useState<string | null>(null);

  const loadPrescriptions = useCallback(
    async (
      patientId: string,
      fmId?: string | null,
      recipientType?: 'SELF' | 'FAMILY_MEMBER'
    ) => {
      const targetId = patientId || (fmId ? `family:${fmId}` : '');
      if (!targetId) return;
      const scope = JSON.stringify([patientId, fmId ?? null]);
      const request = ++rxGeneration.current;
      const current = () => rxScopeRef.current === scope && rxGeneration.current === request;
      setLoadedRxScope(null);
      setIsLoadingPrescriptions(true);
      setPrescriptionsError(null);
      try {
        const list = await prescriptionService.getPatientPrescriptions(
          targetId,
          fmId,
          recipientType || (fmId ? 'FAMILY_MEMBER' : 'SELF')
        );
        if (!current()) return;
        setPrescriptions(list);
        setLoadedRxScope(scope);
      } catch (err: unknown) {
        if (!current()) return;
        setPrescriptionsError(
          err instanceof Error ? err.message : 'Failed to load patient prescriptions'
        );
      } finally {
        if (current()) setIsLoadingPrescriptions(false);
      }
    },
    []
  );

  useEffect(() => {
    if (patient?.id || activeFamilyMemberId) {
      loadPrescriptions(
        guardianOrSelfId || (activeFamilyMemberId ? `family:${activeFamilyMemberId}` : ''),
        activeFamilyMemberId,
        clinicalSubjectType
      );
    }
  }, [patient?.id, guardianOrSelfId, activeFamilyMemberId, clinicalSubjectType, loadPrescriptions]);

  const activePrescriptionsCount = useMemo(() => {
    return prescriptions.filter((p) => isIssuedPrescriptionStatus(p.status)).length;
  }, [prescriptions]);

  const handleDownloadPdf = async (rxId: string) => {
    if (!rxId) return;
    try {
      setDownloadingRxId(rxId);
      triggerToast('Generating official prescription PDF...');
      await prescriptionService.downloadPrescriptionPdf(rxId);
      triggerToast('Prescription PDF downloaded successfully.');
    } catch (err: unknown) {
      triggerToast(`Download error: ${err instanceof Error ? err.message : 'Failed to download prescription PDF'}`);
    } finally {
      setDownloadingRxId(null);
    }
  };

  const handleOpenAlertsModal = () => {
    setEditAllergies(patient?.knownAllergies || []);
    setEditChronic(patient?.chronicConditions || []);
    setAllergyInput('');
    setChronicInput('');
    setAlertsError(null);
    setIsEditingAlerts(true);
  };

  const handleSaveAlerts = async () => {
    if (!patient) return;
    setIsSavingAlerts(true);
    setAlertsError(null);
    try {
      await patientService.updateClinicalAlerts(patient.id, {
        knownAllergies: editAllergies,
        chronicConditions: editChronic,
      });
      setIsEditingAlerts(false);
      triggerToast('Clinical alerts & conditions updated successfully.');
      refetch();
    } catch (err: unknown) {
      setAlertsError(err instanceof Error ? err.message : 'Failed to update clinical alerts.');
    } finally {
      setIsSavingAlerts(false);
    }
  };

  // Synchronize latest profile data with Recently Viewed
  useEffect(() => {
    if (patient) {
      patientService.updateRecentlyViewedPatient(patient, { addIfMissing: true });
    }
  }, [patient]);

  // Loading skeleton matching Figma layout 1:473
  if (isLoading) {
    return (
      <div className="w-full space-y-6 animate-pulse" aria-busy="true">
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-4 items-start">
          <div className="lg:col-span-9 flex flex-col gap-4">
            {/* Header skeleton */}
            <div className="bg-white border border-[#cbc4d4] rounded-xl p-[21px] flex flex-col sm:flex-row gap-6 items-start">
              <div className="size-24 rounded-full bg-slate-200 shrink-0" />
              <div className="flex-1 space-y-3 w-full">
                <div className="h-8 bg-slate-200 rounded w-1/3" />
                <div className="flex gap-2">
                  <div className="h-5 bg-slate-200 rounded w-24" />
                  <div className="h-5 bg-slate-200 rounded w-20" />
                </div>
                <div className="border-t border-slate-100 pt-4 grid grid-cols-2 sm:grid-cols-4 gap-4">
                  <div className="h-10 bg-slate-100 rounded" />
                  <div className="h-10 bg-slate-100 rounded" />
                  <div className="h-10 bg-slate-100 rounded" />
                  <div className="h-10 bg-slate-100 rounded" />
                </div>
              </div>
            </div>

            {/* Medical alerts skeleton */}
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
              <div className="h-24 bg-slate-100 rounded-lg" />
              <div className="h-24 bg-slate-100 rounded-lg" />
              <div className="h-24 bg-slate-100 rounded-lg" />
            </div>

            {/* Vitals skeleton */}
            <div className="bg-white border border-[#cbc4d4] rounded-xl p-[21px] space-y-4">
              <div className="h-6 bg-slate-200 rounded w-32" />
              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-6 gap-3">
                {Array.from({ length: 6 }).map((_, idx) => (
                  <div key={idx} className="h-20 bg-slate-100 rounded-lg" />
                ))}
              </div>
            </div>
          </div>

          {/* Quick facts skeleton */}
          <div className="lg:col-span-3">
            <div className="bg-white border border-[#cbc4d4] rounded-xl p-[21px] space-y-4">
              <div className="h-5 bg-slate-200 rounded w-24" />
              <div className="space-y-3">
                <div className="h-12 bg-slate-100 rounded" />
                <div className="h-12 bg-slate-100 rounded" />
                <div className="h-12 bg-slate-100 rounded" />
              </div>
            </div>
          </div>
        </div>
      </div>
    );
  }

  // Error state
  if (error) {
    return (
      <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
        <div className="size-16 rounded-full bg-rose-50 text-[#ba1a1a] mx-auto flex items-center justify-center">
          <AlertTriangle className="size-8" />
        </div>
        <h2 className="text-xl font-bold text-slate-900">Failed to Load Patient Profile</h2>
        <p className="text-xs text-slate-600 max-w-md mx-auto">{error}</p>
        <div className="flex items-center justify-center gap-3 pt-2">
          <button
            type="button"
            onClick={() => refetch()}
            className="px-4 py-2 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors flex items-center gap-1.5"
          >
            <RotateCw className="size-3.5" />
            <span>Retry</span>
          </button>
          <button
            type="button"
            onClick={() => navigate('/patients')}
            className="px-4 py-2 rounded-xl border border-slate-300 text-slate-700 text-xs font-medium hover:bg-slate-50 transition-colors flex items-center gap-1.5"
          >
            <ArrowLeft className="size-3.5" />
            <span>Back to Patient Directory</span>
          </button>
        </div>
      </div>
    );
  }

  // Not found state
  if (!patient) {
    return (
      <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
        <div className="size-16 rounded-full bg-slate-100 text-slate-500 mx-auto flex items-center justify-center">
          <User className="size-8" />
        </div>
        <h2 className="text-xl font-bold text-slate-900">Patient Profile Not Found</h2>
        <p className="text-xs text-slate-500">
          No patient record found matching identifier <span className="font-mono font-semibold text-slate-700">{id}</span> in the clinical registry.
        </p>
        <button
          type="button"
          onClick={() => navigate('/patients')}
          className="px-5 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors"
        >
          Return to Patient Directory
        </button>
      </div>
    );
  }



  const allergiesText =
    patient.knownAllergies && patient.knownAllergies.length > 0
      ? patient.knownAllergies.join(', ')
      : 'No known allergies documented';

  const chronicText =
    patient.chronicConditions && patient.chronicConditions.length > 0
      ? patient.chronicConditions.join(', ')
      : 'No chronic conditions reported';

  const highRiskText =
    patient.disabilities && patient.disabilities.length > 0
      ? patient.disabilities.join(', ')
      : 'None reported';

  const insuranceLabel =
    patient.insurancePolicy?.status || (patient.healthCard ? 'Active' : 'Uninsured');

  const emergencyName = patient.emergencyContact
    ? `${patient.emergencyContact.name} (${patient.emergencyContact.relationship || 'Contact'})`
    : 'Not recorded';

  const emergencyPhone =
    patient.emergencyContact?.phone || patient.phone || '—';

  const subjectQueryPayload = {
    patientId: guardianOrSelfId || undefined,
    bookingAccountId: guardianOrSelfId || undefined,
    familyMemberId: activeFamilyMemberId,
    recipientType: clinicalSubjectType,
    clinicalSubjectType,
    clinicalSubjectId: clinicalSubjectId || undefined,
  };

  return (
    <div className="w-full max-w-full overflow-x-hidden space-y-6" data-node-id="1:473">
      <ClinicalPatientSelector
        onSelect={(subj) => {
          navigate(
            resolveProfileRoute(
              subj.bookingAccountId || subj.patientProfileId,
              subj.familyMemberId
            )
          );
        }}
      />

      {/* 12-Column Main Workspace Grid (Figma node 1:509) */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-5 items-start">
        {/* Left / Main Content Column (Span 9) (Figma node 1:510) */}
        <div className="lg:col-span-9 min-w-0 flex flex-col gap-5">
          {/* 1. Patient Header Card (Figma node 1:511) */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 sm:p-6 shadow-sm relative overflow-hidden flex flex-col gap-5">
            {/* Decorative Corner Overlay (Figma node 1:512) */}
            <div
              className="absolute -top-16 -right-16 size-36 rounded-bl-full bg-[#28006d]/5 pointer-events-none"
              aria-hidden="true"
            />

            {/* SECTION 1: Patient Identity (Avatar + Name + CareID + Status + Phone) */}
            <div className="flex flex-col sm:flex-row sm:items-center gap-4 sm:gap-5 min-w-0">
              {/* Patient Avatar with Verified Badge (Figma node 1:513) */}
              <div className="relative shrink-0 self-start sm:self-center">
                <div className="size-20 sm:size-24 rounded-full border-4 border-[#f8f9fa] shadow-sm overflow-hidden bg-slate-100 flex items-center justify-center">
                  {!avatarError && patient.photoUrl && avatarSrc ? (
                    <img
                      src={avatarSrc}
                      alt={patient.fullName}
                      className="size-full object-cover"
                      onError={() => setAvatarError(true)}
                    />
                  ) : (
                    <div className="size-full bg-gradient-to-br from-[#28006d] to-[#5b14b8] text-white font-bold text-xl sm:text-2xl flex items-center justify-center">
                      {patientInitials}
                    </div>
                  )}
                </div>
                <div
                  className="absolute -bottom-1 -right-1 size-6 sm:size-7 rounded-full bg-[#dcfce7] border-2 border-white shadow-sm flex items-center justify-center text-[#15803d]"
                  title="Verified Identity"
                >
                  <Check className="size-3.5 sm:size-4 stroke-[2.5]" aria-hidden="true" />
                </div>
              </div>

              {/* Identity Info: Name, CareID, Phone, Status */}
              <div className="min-w-0 flex-1 space-y-2">
                <h1 className="text-xl sm:text-2xl lg:text-[28px] font-bold text-[#191c1d] leading-tight break-words">
                  {patient.fullName}
                </h1>

                <div className="flex flex-wrap items-center gap-2 text-xs sm:text-sm">
                  {patient.patientNumber && patient.patientNumber !== patient.phone && (
                    <span className="bg-[#3f1d8b]/15 text-[#28006d] font-semibold rounded-md px-2.5 py-0.5 tracking-wide">
                      #{patient.patientNumber}
                    </span>
                  )}
                  <span
                    className={`font-semibold rounded-full px-2.5 py-0.5 text-xs border ${
                      isFamilySubject
                        ? 'bg-indigo-50 text-indigo-800 border-indigo-200'
                        : 'bg-slate-100 text-slate-700 border-slate-200'
                    }`}
                  >
                    {isFamilySubject
                      ? `Family Member${patient.relationship ? ` (${patient.relationship})` : ''}`
                      : 'Self'}
                  </span>
                  {isFamilySubject && patient.bookingUserName && (
                    <span className="text-xs text-[#494552] bg-slate-100 px-2.5 py-0.5 rounded-full">
                      Booked by: {patient.bookingUserName}
                    </span>
                  )}
                  <span className="bg-[#76f1ff]/30 text-[#006971] font-medium rounded-full px-2.5 py-0.5 flex items-center gap-1.5 text-xs">
                    <span className="size-1.5 rounded-full bg-[#006971]" />
                    <span>{patient.profileStatus || 'Active'}</span>
                  </span>
                  {patient.phone && (
                    <span className="inline-flex items-center gap-1 text-xs text-[#494552] bg-slate-100 font-medium px-2 py-0.5 rounded-md">
                      <Phone className="size-3 text-slate-500" />
                      <span>{patient.phone}</span>
                    </span>
                  )}
                </div>
              </div>
            </div>

            {/* SECTION 2: Responsive Action Buttons in Dedicated Row / Grid */}
            <div className="pt-2 border-t border-slate-100">
              <div className="grid grid-cols-2 sm:flex sm:flex-wrap items-center gap-2 sm:gap-2.5">
                {/* 1. Share Profile */}
                <button
                  type="button"
                  onClick={() => {
                    if (navigator.clipboard) {
                      navigator.clipboard.writeText(window.location.href);
                      setIsCopied(true);
                      setTimeout(() => setIsCopied(false), 2000);
                    }
                  }}
                  className="col-span-1 sm:w-auto h-10 px-3.5 py-2 border border-[#28006d]/30 hover:border-[#28006d] text-[#28006d] hover:bg-purple-50/80 rounded-xl text-xs sm:text-sm font-semibold transition-all flex items-center justify-center gap-1.5 shadow-2xs focus:outline-none focus:ring-2 focus:ring-[#28006d]/30 cursor-pointer"
                  title="Copy secure link to patient profile"
                >
                  {isCopied ? (
                    <>
                      <Check className="size-4 shrink-0 text-[#15803d]" />
                      <span className="text-[#15803d]">Copied!</span>
                    </>
                  ) : (
                    <>
                      <Share2 className="size-4 shrink-0" aria-hidden="true" />
                      <span>Share Profile</span>
                    </>
                  )}
                </button>

                {/* 2. Message Patient */}
                <button
                  type="button"
                  onClick={() => {
                    if (guardianOrSelfId || activeFamilyMemberId) {
                      navigate(appendSubjectQueryParams('/communication/chat', subjectQueryPayload));
                    } else {
                      navigate('/communication/chat');
                    }
                  }}
                  className="col-span-1 sm:w-auto h-10 px-3.5 py-2 border border-[#006971]/30 hover:border-[#006971] text-[#006971] hover:bg-teal-50/80 rounded-xl text-xs sm:text-sm font-semibold transition-all flex items-center justify-center gap-1.5 shadow-2xs focus:outline-none focus:ring-2 focus:ring-[#006971]/30 cursor-pointer"
                  title="Send a secure clinical message to this patient"
                >
                  <MessageSquare className="size-4 shrink-0" aria-hidden="true" />
                  <span>Message Patient</span>
                </button>

                {/* 3. + Create Referral */}
                <button
                  type="button"
                  onClick={() => {
                    if (guardianOrSelfId || activeFamilyMemberId) {
                      navigate(appendSubjectQueryParams('/referrals/new', subjectQueryPayload));
                    } else {
                      navigate('/referrals/new');
                    }
                  }}
                  className="col-span-1 sm:w-auto h-10 px-3.5 py-2 border border-[#5b14b8]/40 hover:border-[#5b14b8] text-[#5b14b8] hover:bg-purple-50 rounded-xl text-xs sm:text-sm font-semibold transition-all flex items-center justify-center gap-1.5 shadow-2xs focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/30 cursor-pointer"
                  title="Create a clinical specialist or facility referral for this patient"
                >
                  <Send className="size-4 shrink-0" aria-hidden="true" />
                  <span>+ Create Referral</span>
                </button>

                {/* 4. + Prescribe Medicine */}
                <button
                  type="button"
                  onClick={() => setIsPrescribeModalOpen(true)}
                  className="col-span-1 sm:w-auto h-10 px-3.5 py-2 bg-[#006971] hover:bg-[#005259] text-white rounded-xl text-xs sm:text-sm font-semibold transition-all flex items-center justify-center gap-1.5 shadow-xs focus:outline-none focus:ring-2 focus:ring-[#006971]/40 cursor-pointer"
                  title="Issue an authorized electronic medication order for this patient"
                >
                  <Pill className="size-4 shrink-0" aria-hidden="true" />
                  <span>+ Prescribe Medicine</span>
                </button>

                {/* 5. Start Consultation */}
                <button
                  type="button"
                  onClick={() => {
                    if (guardianOrSelfId || activeFamilyMemberId) {
                      const parsedAge = patient?.dateOfBirth ? calculateAge(patient.dateOfBirth) : null;
                      navigate(
                        appendSubjectQueryParams('/treatment-offers/new/step-1', subjectQueryPayload),
                        {
                          state: {
                            patientId: guardianOrSelfId,
                            bookingAccountId: guardianOrSelfId,
                            familyMemberId: activeFamilyMemberId,
                            recipientType: clinicalSubjectType,
                            clinicalSubjectType,
                            clinicalSubjectId,
                            relationship: patient.relationship || undefined,
                            bookingUserName: patient.bookingUserName || undefined,
                            patientName: patient?.fullName,
                            patientCid: patient?.patientNumber || (patient as unknown as { mrn?: string })?.mrn,
                            patientGender: patient?.gender,
                            patientAge: parsedAge !== null ? `${parsedAge}` : undefined,
                            patientBlood: patient?.bloodGroup || undefined,
                            patientDob: patient?.dateOfBirth || undefined,
                            patientAllergy: patient?.knownAllergies?.join(', '),
                            insuranceStatus: patient?.insurancePolicy?.providerName
                              ? `Insured (${patient.insurancePolicy.providerName})`
                              : undefined,
                          },
                        }
                      );
                    } else {
                      navigate('/treatment-offers/new/step-1');
                    }
                  }}
                  className="col-span-2 sm:col-span-1 sm:w-auto h-10 px-4 py-2 bg-[#28006d] hover:bg-[#3f1d8b] text-white rounded-xl text-xs sm:text-sm font-semibold transition-all flex items-center justify-center gap-2 shadow-xs focus:outline-none focus:ring-2 focus:ring-[#28006d]/40 cursor-pointer"
                  title="Initiate clinical consultation workflow"
                >
                  <Video className="size-4 shrink-0" aria-hidden="true" />
                  <span>Start Consultation</span>
                </button>
              </div>
            </div>

            {/* SECTION 3: Demographics Information Grid */}
            <div className="border-t border-[#cbc4d4]/60 pt-4 mt-1 grid grid-cols-2 sm:grid-cols-4 gap-4 sm:gap-6">
              {/* Age / Gender / DOB */}
              <div className="space-y-1">
                <p className="text-xs font-semibold text-[#494552] uppercase tracking-wider">
                  Age / Gender / DOB
                </p>
                <p className="text-sm font-medium text-[#191c1d] leading-snug">
                  {formatDobAndAge(patient.dateOfBirth, formatGender(patient.gender, ''))}
                </p>
              </div>

              {/* Blood Group */}
              <div className="space-y-1">
                <p className="text-xs font-semibold text-[#494552] uppercase tracking-wider">
                  Blood Group
                </p>
                <p className="text-sm font-medium text-[#4c0010] flex items-center gap-1.5">
                  <span className="size-2 rounded-full bg-[#ba1a1a]" />
                  <span>{formatBloodGroup(patient.bloodGroup, 'Not specified')}</span>
                </p>
              </div>

              {/* Height */}
              <div className="space-y-1">
                <p className="text-xs font-semibold text-[#494552] uppercase tracking-wider">
                  Height
                </p>
                <p className="text-sm font-medium text-[#191c1d]">
                  {(() => {
                    const h = (patient as unknown as { heightCm?: number | null }).heightCm;
                    return h != null ? `${h} cm` : 'Not recorded';
                  })()}
                </p>
              </div>

              {/* Weight */}
              <div className="space-y-1">
                <p className="text-xs font-semibold text-[#494552] uppercase tracking-wider">
                  Weight
                </p>
                <p className="text-sm font-medium text-[#191c1d]">
                  {(() => {
                    const w = (patient as unknown as { weightKg?: number | null }).weightKg;
                    return w != null ? `${w} kg` : 'Not recorded';
                  })()}
                </p>
              </div>

              {/* Primary Physician */}
              <div className="space-y-1">
                <p className="text-xs font-semibold text-[#494552] uppercase tracking-wider">
                  Primary Physician
                </p>
                <p className="text-sm font-medium text-[#191c1d]">
                  {(patient as unknown as { primaryPhysician?: { fullName?: string } }).primaryPhysician?.fullName ||
                    (user?.fullName ? (user.fullName.startsWith('Dr.') ? user.fullName : `Dr. ${user.fullName}`) : 'Attending Physician')}
                </p>
              </div>

              {/* Insurance Status */}
              <div className="space-y-1">
                <p className="text-xs font-semibold text-[#494552] uppercase tracking-wider">
                  Insurance Status
                </p>
                <p className="text-sm font-medium text-[#15803d] flex items-center gap-1.5">
                  <Check className="size-3.5 stroke-[2.5]" aria-hidden="true" />
                  <span>{insuranceLabel}</span>
                </p>
              </div>
            </div>
          </div>

          {/* 2. Medical Alerts Row (Figma node 1:561) */}
          <div className="space-y-2">
            <div className="flex items-center justify-between px-1">
              <span className="text-xs font-semibold uppercase tracking-wider text-[#494552]">
                Clinical Alerts &amp; Safety Warnings
              </span>
              <button
                type="button"
                onClick={handleOpenAlertsModal}
                className="inline-flex items-center gap-1 px-2.5 py-1 text-xs font-semibold text-[#006971] bg-[#006971]/10 hover:bg-[#006971]/20 rounded-lg transition-colors"
                title="Edit allergies and chronic conditions"
              >
                <Pencil className="size-3" />
                <span>Edit Alerts</span>
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
              {/* Known Allergies (Figma node 1:562) */}
              <div className="bg-[#ffdad6]/30 border border-[#ffdad6] rounded-lg p-[17px] flex items-start gap-3">
                <div className="text-[#ba1a1a] shrink-0 mt-0.5">
                  <AlertTriangle className="size-5" aria-hidden="true" />
                </div>
                <div className="space-y-1">
                  <h2 className="text-base font-semibold text-[#191c1d]">
                    Known Allergies
                  </h2>
                  <p className="text-sm text-[#494552] leading-snug">
                    {allergiesText}
                  </p>
                </div>
              </div>

              {/* Chronic Conditions (Figma node 1:569) */}
              <div className="bg-[#fff7ed] border border-[#fed7aa] rounded-lg p-[17px] flex items-start gap-3">
                <div className="text-[#ea580c] shrink-0 mt-0.5">
                  <Activity className="size-5" aria-hidden="true" />
                </div>
                <div className="space-y-1">
                  <h2 className="text-base font-semibold text-[#191c1d]">
                    Chronic Conditions
                  </h2>
                  <p className="text-sm text-[#494552] leading-snug">
                    {chronicText}
                  </p>
                </div>
              </div>

              {/* High Risk Indicators (Figma node 1:576) */}
              <div className="bg-[#f3f4f5] border border-[#cbc4d4] rounded-lg p-[17px] flex items-start gap-3">
                <div className="text-[#006971] shrink-0 mt-0.5">
                  <Flag className="size-5" aria-hidden="true" />
                </div>
                <div className="space-y-1">
                  <h2 className="text-base font-semibold text-[#191c1d]">
                    High Risk Indicators
                  </h2>
                  <p className="text-sm text-[#494552] leading-snug">
                    {highRiskText}
                  </p>
                </div>
              </div>
            </div>
          </div>

          {/* Patient-Reported Clinical History */}
          {( (patient.currentMedications && patient.currentMedications.length > 0) ||
             (patient.previousSurgeries && patient.previousSurgeries.length > 0) ||
             (patient.familyHealthHistory && patient.familyHealthHistory.length > 0) ) && (
            <div className="bg-white border border-[#cbc4d4] rounded-xl p-[21px] shadow-sm space-y-4">
              <div className="flex items-center justify-between">
                <h2 className="text-base font-semibold text-[#191c1d]">
                  Patient-Reported Clinical History
                </h2>
                <span className="text-[11px] font-semibold uppercase tracking-wider px-2.5 py-0.5 rounded-full bg-[#f3f4f5] text-[#494552]">
                  Patient-Reported
                </span>
              </div>
              <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                <div className="bg-[#f8f9fa] border border-[#e1e3e4] rounded-lg p-3.5 space-y-1.5">
                  <p className="text-xs font-semibold uppercase tracking-wider text-[#494552]">
                    Current Medications (Patient-Reported)
                  </p>
                  {patient.currentMedications && patient.currentMedications.length > 0 ? (
                    <ul className="space-y-1 text-sm text-[#191c1d]">
                      {patient.currentMedications.map((m, idx) => (
                        <li key={idx}>
                          <span className="font-medium">{m.name}</span>
                          {[m.strength, m.dosage, m.frequency, m.timing].filter(Boolean).length > 0 && (
                            <span className="text-xs text-[#494552]">
                              {' '}({[m.strength, m.dosage, m.frequency, m.timing].filter(Boolean).join(' • ')})
                            </span>
                          )}
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <p className="text-xs text-[#716d7a]">None reported</p>
                  )}
                </div>

                <div className="bg-[#f8f9fa] border border-[#e1e3e4] rounded-lg p-3.5 space-y-1.5">
                  <p className="text-xs font-semibold uppercase tracking-wider text-[#494552]">
                    Previous Surgeries
                  </p>
                  {patient.previousSurgeries && patient.previousSurgeries.length > 0 ? (
                    <ul className="space-y-1 text-sm text-[#191c1d]">
                      {patient.previousSurgeries.map((s, idx) => {
                        const dateLabel =
                          s.month && s.month !== 'Unknown' && s.year
                            ? `${s.month} ${s.year}`
                            : s.year || (s.month && s.month !== 'Unknown' ? s.month : '');
                        return (
                          <li key={idx}>
                            <span className="font-medium">{s.name}</span>
                            {dateLabel && (
                              <span className="text-xs text-[#494552]"> ({dateLabel})</span>
                            )}
                          </li>
                        );
                      })}
                    </ul>
                  ) : (
                    <p className="text-xs text-[#716d7a]">None reported</p>
                  )}
                </div>

                <div className="bg-[#f8f9fa] border border-[#e1e3e4] rounded-lg p-3.5 space-y-1.5">
                  <p className="text-xs font-semibold uppercase tracking-wider text-[#494552]">
                    Family Health History
                  </p>
                  {patient.familyHealthHistory && patient.familyHealthHistory.length > 0 ? (
                    <div className="flex flex-wrap gap-1.5">
                      {patient.familyHealthHistory.map((item, idx) => (
                        <span
                          key={idx}
                          className="px-2 py-0.5 bg-white border border-[#cbc4d4] rounded text-xs text-[#191c1d]"
                        >
                          {item}
                        </span>
                      ))}
                    </div>
                  ) : (
                    <p className="text-xs text-[#716d7a]">None reported</p>
                  )}
                </div>
              </div>
            </div>
          )}

          {/* 3. Current Vitals Card (Figma node 1:583) */}
          <div className="bg-white border border-[#cbc4d4] rounded-xl p-[21px] shadow-sm space-y-4">
            {/* Vitals Header */}
            <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2">
              <div className="flex items-center gap-2 shrink-0">
                <Activity className="size-5 text-[#28006d]" aria-hidden="true" />
                <h2 className="text-xl font-semibold text-[#191c1d]">
                  Current Vitals
                </h2>
              </div>
              <div className="flex items-center gap-1.5 text-xs font-medium text-[#494552] tracking-[0.5px] min-w-0">
                <Clock className="size-3.5 shrink-0" aria-hidden="true" />
                <span className="truncate">Last Updated: {patient.vitals?.lastUpdated || 'No recent telemetry recorded'}</span>
              </div>
            </div>

            {/* 6 Physiological Telemetry Tiles (Figma node 1:593) */}
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-6 gap-3">
              {/* BP */}
              <div className="bg-[#f3f4f5] border border-[#e1e3e4] rounded-lg p-3 space-y-1">
                <div className="flex items-center gap-1 text-xs font-medium text-[#494552] tracking-[0.5px]">
                  <Gauge className="size-3.5" aria-hidden="true" />
                  <span>BP</span>
                </div>
                <div>
                  <span className="text-xl font-semibold text-[#191c1d]">
                    {formatBloodPressureValue(patient.vitals?.bp) || '—'}
                  </span>
                  {formatBloodPressureValue(patient.vitals?.bp) && patient.vitals?.bpUnit && (
                    <span className="text-xs text-[#494552] ml-1 font-normal">
                      {patient.vitals.bpUnit}
                    </span>
                  )}
                </div>
              </div>

              {/* HR */}
              <div className="bg-[#f3f4f5] border border-[#e1e3e4] rounded-lg p-3 space-y-1">
                <div className="flex items-center gap-1 text-xs font-medium text-[#494552] tracking-[0.5px]">
                  <Heart className="size-3.5 text-[#ba1a1a]" aria-hidden="true" />
                  <span>HR</span>
                </div>
                <div>
                  <span className="text-xl font-semibold text-[#191c1d]">
                    {patient.vitals?.hr || '—'}
                  </span>
                  {patient.vitals?.hrUnit && (
                    <span className="text-xs text-[#494552] ml-1 font-normal">
                      {patient.vitals.hrUnit}
                    </span>
                  )}
                </div>
              </div>

              {/* Temp */}
              <div className="bg-[#f3f4f5] border border-[#e1e3e4] rounded-lg p-3 space-y-1">
                <div className="flex items-center gap-1 text-xs font-medium text-[#494552] tracking-[0.5px]">
                  <Thermometer className="size-3.5 text-[#ea580c]" aria-hidden="true" />
                  <span>Temp</span>
                </div>
                <div>
                  <span className="text-xl font-semibold text-[#191c1d]">
                    {patient.vitals?.temp || '—'}
                  </span>
                  {patient.vitals?.tempUnit && (
                    <span className="text-xs text-[#494552] ml-1 font-normal">
                      {patient.vitals.tempUnit}
                    </span>
                  )}
                </div>
              </div>

              {/* SpO2 */}
              <div className="bg-[#f3f4f5] border border-[#e1e3e4] rounded-lg p-3 space-y-1">
                <div className="flex items-center gap-1 text-xs font-medium text-[#494552] tracking-[0.5px]">
                  <Wind className="size-3.5 text-[#006971]" aria-hidden="true" />
                  <span>SpO2</span>
                </div>
                <div>
                  <span className="text-xl font-semibold text-[#191c1d]">
                    {patient.vitals?.spo2 || '—'}
                  </span>
                  {patient.vitals?.spo2Unit && (
                    <span className="text-xs text-[#494552] ml-1 font-normal">
                      {patient.vitals.spo2Unit}
                    </span>
                  )}
                </div>
              </div>

              {/* Resp */}
              <div className="bg-[#f3f4f5] border border-[#e1e3e4] rounded-lg p-3 space-y-1">
                <div className="flex items-center gap-1 text-xs font-medium text-[#494552] tracking-[0.5px]">
                  <Activity className="size-3.5" aria-hidden="true" />
                  <span>Resp</span>
                </div>
                <div>
                  <span className="text-xl font-semibold text-[#191c1d]">
                    {patient.vitals?.resp || '—'}
                  </span>
                  {patient.vitals?.respUnit && (
                    <span className="text-xs text-[#494552] ml-1 font-normal">
                      {patient.vitals.respUnit}
                    </span>
                  )}
                </div>
              </div>

              {/* BMI */}
              <div className="bg-[#f3f4f5] border border-[#e1e3e4] rounded-lg p-3 space-y-1">
                <div className="flex items-center gap-1 text-xs font-medium text-[#494552] tracking-[0.5px]">
                  <Scale className="size-3.5" aria-hidden="true" />
                  <span>BMI</span>
                </div>
                <div>
                  <span className="text-xl font-semibold text-[#191c1d]">
                    {patient.vitals?.bmi || '—'}
                  </span>
                </div>
              </div>
            </div>
          </div>

          {/* Prescriptions & Medication History Card */}
          <div className="bg-white border border-[#cbc4d4] rounded-xl p-[21px] shadow-sm space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-[#cbc4d4]">
              <div className="flex items-center gap-2.5 min-w-0">
                <div className="size-8 rounded-lg bg-teal-50 border border-teal-200 text-[#006971] flex items-center justify-center shrink-0">
                  <Pill className="size-4" />
                </div>
                <div className="min-w-0">
                  <div className="flex items-center gap-2 flex-wrap">
                    <h2 className="text-base font-semibold text-[#191c1d]">
                      Prescriptions &amp; Medication History
                    </h2>
                    <span className="bg-[#76f1ff]/30 text-[#006971] text-xs font-semibold px-2 py-0.5 rounded-full shrink-0">
                      {prescriptions.length} Total • {activePrescriptionsCount} Active
                    </span>
                  </div>
                  <p className="text-xs text-[#494552]">
                    Verified medication orders issued by CareID clinicians
                  </p>
                </div>
              </div>

              <div className="flex items-center gap-2 shrink-0 self-start sm:self-center">
                <button
                  type="button"
                  onClick={() => setIsPrescribeModalOpen(true)}
                  className="bg-[#006971] hover:bg-[#005259] text-white text-xs font-semibold rounded-lg px-3 py-1.5 flex items-center gap-1.5 shadow-sm transition-colors cursor-pointer"
                >
                  <Plus className="size-3.5 stroke-[2.5]" />
                  <span>Prescribe Medicine</span>
                </button>
                <Link
                  to={appendSubjectQueryParams('/records/prescriptions', subjectQueryPayload)}
                  className="border border-[#cbc4d4] hover:bg-slate-50 text-[#191c1d] text-xs font-semibold rounded-lg px-3 py-1.5 flex items-center gap-1 transition-colors"
                >
                  <span>Full Records</span>
                  <ExternalLink className="size-3 text-[#494552]" />
                </Link>
              </div>
            </div>

            {/* Prescriptions Content */}
            {isLoadingPrescriptions ? (
              <div className="py-10 flex flex-col items-center justify-center text-slate-400 gap-2">
                <Loader2 className="size-6 animate-spin text-[#006971]" />
                <span className="text-xs font-medium">Loading clinical prescriptions from secure backend...</span>
              </div>
            ) : prescriptionsError ? (
              <div className="p-4 bg-rose-50 border border-rose-200 rounded-lg flex items-center justify-between text-xs text-rose-700">
                <div className="flex items-center gap-2">
                  <AlertCircle className="size-4 shrink-0" />
                  <span>{prescriptionsError}</span>
                </div>
                <button
                  type="button"
                  onClick={() =>
                    loadPrescriptions(
                      guardianOrSelfId || (activeFamilyMemberId ? `family:${activeFamilyMemberId}` : ''),
                      activeFamilyMemberId,
                      clinicalSubjectType
                    )
                  }
                  className="underline font-semibold hover:text-rose-900"
                >
                  Retry
                </button>
              </div>
            ) : prescriptions.length === 0 ? (
              <div className="py-8 px-4 text-center rounded-lg border border-dashed border-[#cbc4d4] bg-[#f8f9fa] space-y-3">
                <div className="mx-auto size-10 rounded-full bg-slate-100 flex items-center justify-center text-slate-400">
                  <Pill className="size-5" />
                </div>
                <div className="space-y-1">
                  <p className="text-sm font-semibold text-[#191c1d]">No prescriptions recorded for this patient</p>
                  <p className="text-xs text-[#494552] max-w-md mx-auto">
                    This patient has no active or archived medication orders in CareID. Use the Prescribe Medicine button to issue a new medication order.
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => setIsPrescribeModalOpen(true)}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#006971] hover:bg-[#005259] text-white text-xs font-semibold transition-colors cursor-pointer shadow-xs"
                >
                  <Plus className="size-3.5 stroke-[2.5]" />
                  <span>Prescribe First Medication</span>
                </button>
              </div>
            ) : (
              <div className="divide-y divide-slate-100">
                {prescriptions.map((rx) => {
                  const isIssued = isIssuedPrescriptionStatus(rx.status);
                  const statusLabel = prescriptionStatusLabel(rx.status);
                  const rawItem = rx.items?.[0];
                  const primaryMed = rx.medications?.[0] || (rawItem ? {
                    name: rawItem.drugName || '',
                    dosage: rawItem.dosage || '',
                    frequency: rawItem.frequency || '',
                    duration: rawItem.durationDays ? `${rawItem.durationDays} days` : undefined,
                    instructions: rawItem.instructions,
                  } : undefined);
                  const displayTitle = rx.title || primaryMed?.name || rx.notes || rx.diagnosisCode || 'Prescription Order';
                  return (
                    <div
                      key={rx.id}
                      className="py-3.5 flex flex-col sm:flex-row sm:items-center justify-between gap-3 hover:bg-slate-50/80 rounded-lg px-2 -mx-2 transition-colors"
                    >
                      <div className="space-y-1 min-w-0">
                        <div className="flex items-center gap-2 flex-wrap">
                          <span className="font-semibold text-sm text-[#191c1d]">
                            {displayTitle}
                          </span>
                          <span
                            className={`text-[10px] font-bold px-2 py-0.5 rounded-full border ${
                              isIssued
                                ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                                : rx.status === 'DRAFT'
                                ? 'bg-amber-50 text-amber-800 border-amber-200'
                                : 'bg-slate-100 text-slate-600 border-slate-200'
                            }`}
                          >
                            {statusLabel}
                          </span>
                          {rx.pickupReminderEnabled && (
                            <span className="text-[10px] font-medium px-2 py-0.5 rounded-full bg-purple-50 text-[#5b14b8] border border-purple-200">
                              Pickup Reminder Active
                            </span>
                          )}
                        </div>

                        {/* Dosage & Instructions */}
                        <div className="text-xs text-[#494552] flex flex-wrap items-center gap-x-3 gap-y-1">
                          {primaryMed ? (
                            <>
                              <span><strong>Dosage:</strong> {primaryMed.dosage || 'Standard'}</span>
                              <span>•</span>
                              <span><strong>Frequency:</strong> {primaryMed.frequency || 'Once daily'}</span>
                              {primaryMed.duration && (
                                <>
                                  <span>•</span>
                                  <span><strong>Duration:</strong> {primaryMed.duration}</span>
                                </>
                              )}
                            </>
                          ) : (
                            <span>{rx.description || rx.notes || 'Clinical regimen as directed'}</span>
                          )}
                        </div>

                        <div className="text-[11px] text-[#7a7583] flex flex-wrap items-center gap-x-2 gap-y-0.5 pt-0.5">
                          <span>Prescribed: {rx.createdAt ? new Date(rx.createdAt).toLocaleDateString() : 'N/A'}</span>
                          <span>•</span>
                          <span className="truncate max-w-[180px]">Doctor: {rx.doctorName || rx.prescribedBy || 'Attending Physician'}</span>
                        </div>
                      </div>

                      {/* Action buttons (only for issued prescriptions) */}
                      {isIssued && (
                        <div className="flex items-center gap-2 shrink-0 self-end sm:self-center">
                          <button
                            type="button"
                            disabled={downloadingRxId === rx.id}
                            onClick={() => handleDownloadPdf(rx.id)}
                            className="px-2.5 py-1.5 rounded-lg border border-slate-200 hover:bg-slate-100 text-slate-700 text-xs font-medium flex items-center gap-1.5 transition-colors cursor-pointer disabled:opacity-50"
                            title="Download official PDF prescription document"
                          >
                            {downloadingRxId === rx.id ? (
                              <Loader2 className="size-3.5 animate-spin text-[#006971]" />
                            ) : (
                              <Download className="size-3.5" />
                            )}
                            <span>PDF</span>
                          </button>
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        </div>

        {/* Right Sidebar Panel (Span 3) (Figma node 1:636) */}
        <div className="lg:col-span-3 min-w-0">
          {/* Quick Facts Card (Figma node 1:637) */}
          <div className="bg-white border border-[#cbc4d4] rounded-xl p-[21px] shadow-sm space-y-4">
            <h2 className="text-base font-semibold text-[#191c1d] pb-[9px] border-b border-[#cbc4d4]">
              Quick Facts
            </h2>

            <div className="space-y-4">
              {/* Emergency Contact */}
              <div className="space-y-1">
                <p className="text-xs font-medium text-[#494552] tracking-[0.5px]">
                  Emergency Contact
                </p>
                <p className="text-sm text-[#191c1d]">
                  {emergencyName}
                </p>
                {emergencyPhone !== '—' ? (
                  <a
                    href={`tel:${emergencyPhone}`}
                    className="text-base text-[#28006d] font-normal hover:underline block"
                  >
                    {emergencyPhone}
                  </a>
                ) : (
                  <span className="text-sm text-[#494552] block">—</span>
                )}
              </div>

              {/* Assigned Nurse */}
              <div className="space-y-1">
                <p className="text-xs font-medium text-[#494552] tracking-[0.5px]">
                  Assigned Nurse
                </p>
                <div className="flex items-center gap-2 pt-0.5">
                  <div className="size-6 rounded-full bg-[#e1e3e4] flex items-center justify-center text-[#494552] shrink-0">
                    <User className="size-3.5" aria-hidden="true" />
                  </div>
                  <span className="text-sm text-[#191c1d]">
                    {(patient as unknown as { assignedNurse?: string }).assignedNurse || 'Unassigned'}
                  </span>
                </div>
              </div>

              {/* Primary Hospital */}
              <div className="space-y-1">
                <p className="text-xs font-medium text-[#494552] tracking-[0.5px]">
                  Primary Hospital
                </p>
                <p className="text-sm text-[#191c1d]">
                  {patient.currentCity ? `${patient.currentCity} Medical Center` : (user?.organization || 'Not specified')}
                </p>
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* Primary Action CTA Button (Figma node 1:662) */}
      <button
        type="button"
        onClick={() =>
          navigate(resolveProfileRoute(guardianOrSelfId || patient.id, activeFamilyMemberId, 'financing'))
        }
        className="w-full h-12 rounded-full bg-gradient-to-b from-[#a44cff] to-[#5b14b8] hover:opacity-95 text-white font-bold text-sm flex items-center justify-center gap-2 shadow-[0px_4px_6px_-1px_rgba(63,29,139,0.3),0px_2px_4px_-2px_rgba(63,29,139,0.3)] transition-all focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
      >
        <ShieldAlert className="size-4" aria-hidden="true" />
        <span>Insurance &amp; Financing Hub</span>
      </button>

      {/* Clinical Alerts & Conditions Edit Modal */}
      {isEditingAlerts && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/50 p-4">
          <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl space-y-5 animate-in fade-in zoom-in-95">
            <div className="flex items-center justify-between border-b pb-3">
              <div>
                <h3 className="text-lg font-bold text-slate-900">Update Clinical Alerts</h3>
                <p className="text-xs text-slate-500">Document allergies and chronic conditions for patient clinical safety</p>
              </div>
              <button
                type="button"
                onClick={() => setIsEditingAlerts(false)}
                className="p-1 rounded-lg text-slate-400 hover:text-slate-600 hover:bg-slate-100"
              >
                <X className="size-5" />
              </button>
            </div>

            {alertsError && (
              <div className="p-3 bg-rose-50 border border-rose-200 text-rose-700 text-xs rounded-lg flex items-center gap-2">
                <AlertTriangle className="size-4 shrink-0" />
                <span>{alertsError}</span>
              </div>
            )}

            {/* Known Allergies section */}
            <div className="space-y-2">
              <label className="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-1.5">
                <AlertTriangle className="size-3.5 text-rose-500" />
                Known Allergies
              </label>
              <div className="flex flex-wrap gap-1.5 min-h-[36px] p-2 bg-slate-50 border border-slate-200 rounded-lg">
                {editAllergies.length === 0 ? (
                  <span className="text-xs text-slate-400 italic">No allergies documented</span>
                ) : (
                  editAllergies.map((allergy, idx) => (
                    <span
                      key={idx}
                      className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-xs font-semibold bg-rose-100 text-rose-800 border border-rose-200"
                    >
                      {allergy}
                      <button
                        type="button"
                        onClick={() => setEditAllergies(editAllergies.filter((_, i) => i !== idx))}
                        className="hover:text-rose-950"
                      >
                        <X className="size-3" />
                      </button>
                    </span>
                  ))
                )}
              </div>
              <div className="flex gap-2">
                <input
                  type="text"
                  placeholder="e.g. Penicillin, Peanuts, Latex..."
                  value={allergyInput}
                  onChange={(e) => setAllergyInput(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') {
                      e.preventDefault();
                      const val = allergyInput.trim();
                      if (val && !editAllergies.includes(val)) {
                        setEditAllergies([...editAllergies, val]);
                        setAllergyInput('');
                      }
                    }
                  }}
                  className="flex-1 text-xs border border-slate-300 rounded-lg px-3 py-2 focus:outline-none focus:ring-2 focus:ring-[#006971]"
                />
                <button
                  type="button"
                  onClick={() => {
                    const val = allergyInput.trim();
                    if (val && !editAllergies.includes(val)) {
                      setEditAllergies([...editAllergies, val]);
                      setAllergyInput('');
                    }
                  }}
                  className="px-3 py-2 bg-slate-100 hover:bg-slate-200 text-slate-700 rounded-lg text-xs font-semibold flex items-center gap-1"
                >
                  <Plus className="size-3.5" />
                  Add
                </button>
              </div>
            </div>

            {/* Chronic Conditions section */}
            <div className="space-y-2">
              <label className="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-1.5">
                <Activity className="size-3.5 text-amber-500" />
                Chronic Conditions
              </label>
              <div className="flex flex-wrap gap-1.5 min-h-[36px] p-2 bg-slate-50 border border-slate-200 rounded-lg">
                {editChronic.length === 0 ? (
                  <span className="text-xs text-slate-400 italic">No chronic conditions reported</span>
                ) : (
                  editChronic.map((cond, idx) => (
                    <span
                      key={idx}
                      className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-xs font-semibold bg-amber-100 text-amber-800 border border-amber-200"
                    >
                      {cond}
                      <button
                        type="button"
                        onClick={() => setEditChronic(editChronic.filter((_, i) => i !== idx))}
                        className="hover:text-amber-950"
                      >
                        <X className="size-3" />
                      </button>
                    </span>
                  ))
                )}
              </div>
              <div className="flex gap-2">
                <input
                  type="text"
                  placeholder="e.g. Hypertension, Asthma, CAD..."
                  value={chronicInput}
                  onChange={(e) => setChronicInput(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') {
                      e.preventDefault();
                      const val = chronicInput.trim();
                      if (val && !editChronic.includes(val)) {
                        setEditChronic([...editChronic, val]);
                        setChronicInput('');
                      }
                    }
                  }}
                  className="flex-1 text-xs border border-slate-300 rounded-lg px-3 py-2 focus:outline-none focus:ring-2 focus:ring-[#006971]"
                />
                <button
                  type="button"
                  onClick={() => {
                    const val = chronicInput.trim();
                    if (val && !editChronic.includes(val)) {
                      setEditChronic([...editChronic, val]);
                      setChronicInput('');
                    }
                  }}
                  className="px-3 py-2 bg-slate-100 hover:bg-slate-200 text-slate-700 rounded-lg text-xs font-semibold flex items-center gap-1"
                >
                  <Plus className="size-3.5" />
                  Add
                </button>
              </div>
            </div>

            {/* Modal Actions */}
            <div className="flex items-center justify-end gap-3 pt-4 border-t">
              <button
                type="button"
                disabled={isSavingAlerts}
                onClick={() => setIsEditingAlerts(false)}
                className="px-4 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-100 rounded-lg transition-colors"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={isSavingAlerts}
                onClick={handleSaveAlerts}
                className="px-5 py-2 text-xs font-semibold text-white bg-[#006971] hover:bg-[#005259] disabled:opacity-50 rounded-lg transition-colors flex items-center gap-1.5 shadow-sm"
              >
                {isSavingAlerts ? (
                  <>
                    <Loader2 className="size-3.5 animate-spin" />
                    Saving...
                  </>
                ) : (
                  <>
                    <Check className="size-3.5" />
                    Save Changes
                  </>
                )}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* New Medication Order Modal */}
      {patient && (
        <NewMedicationOrderModal
          isOpen={isPrescribeModalOpen}
          onClose={() => setIsPrescribeModalOpen(false)}
          patient={{
            id: patient.id,
            patientProfileId: guardianOrSelfId || patient.id,
            bookingAccountId: guardianOrSelfId || patient.id,
            familyMemberId: activeFamilyMemberId,
            recipientType: clinicalSubjectType,
            clinicalSubjectType,
            clinicalSubjectId: clinicalSubjectId || patient.id,
            relationship: patient.relationship || null,
            bookingUserName: patient.bookingUserName,
            fullName: patient.fullName,
            patientNumber: patient.patientNumber,
            phone: patient.phoneNumber || patient.phone,
            knownAllergies: patient.knownAllergies,
            dateOfBirth: patient.dateOfBirth,
            gender: patient.gender,
          }}
          facilityName={user?.organization || undefined}
          doctorDisplayName={user?.fullName || 'Dr. Attending'}
          onSuccess={(created) => {
            if (guardianOrSelfId || activeFamilyMemberId || patient?.id) {
              loadPrescriptions(
                guardianOrSelfId ||
                  (activeFamilyMemberId ? `family:${activeFamilyMemberId}` : patient.id),
                activeFamilyMemberId,
                clinicalSubjectType
              );
            }
            setIsPrescribeModalOpen(false);
            triggerToast(`Prescription order for ${created.title} created successfully.`);
          }}
        />
      )}

      {/* Toast Notification */}
      {toastMessage && (
        <div className="fixed bottom-6 right-6 z-50 flex items-center gap-2 rounded-lg bg-slate-900 px-4 py-3 text-white shadow-xl animate-in fade-in slide-in-from-bottom-2">
          <Check className="size-4 text-emerald-400" />
          <span className="text-xs font-semibold">{toastMessage}</span>
          <button
            type="button"
            onClick={() => setToastMessage(null)}
            className="ml-2 text-slate-400 hover:text-white"
          >
            <X className="size-3.5" />
          </button>
        </div>
      )}
    </div>
  );
};
