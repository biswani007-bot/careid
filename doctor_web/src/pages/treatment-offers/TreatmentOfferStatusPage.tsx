import React, { useState, useEffect } from 'react';
import { useNavigate, useLocation, useParams } from 'react-router-dom';
import {
  CheckCircle2,
  AlertTriangle,
  ExternalLink,
  ShieldCheck,
  Send,
  Calendar,
  Clock,
  Phone,
  FileText,
  RotateCcw,
  Smartphone,
  Globe,
  X,
  Stethoscope,
  Percent,
  CreditCard,
  Building,
  Hash,
  ArrowRight,
  Lock,
} from 'lucide-react';
import { TreatmentOfferState, dtoToOfferState, enrichOfferStateWithPatient } from './types';
import {
  treatmentOfferService,
  TreatmentOfferDTO,
  TreatmentOfferStatusResponse,
  BoundFinancingOfferDTO,
  formatTreatmentOfferError,
} from '@/services/treatmentOfferService';
import { patientService } from '@/services/patientService';
import { useAuth } from '@/context/AuthContext';
import { extractCleanClinicalIndication } from '@/utils/clinicalDataSanitizer';

export const TreatmentOfferStatusPage: React.FC = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const { id } = useParams<{ id: string }>();
  const { user } = useAuth();

  // Load offer state from navigation payload or fetch live by offer ID
  const incomingOffer = location.state as Partial<TreatmentOfferState> | undefined;
  const defaultOffer: TreatmentOfferState = {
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
  };

  const [offer, setOffer] = useState<TreatmentOfferState>(() => {
    return incomingOffer ? { ...defaultOffer, ...incomingOffer } : defaultOffer;
  });

  const formatCurrency = (val: number | undefined | null): string => {
    return (val ?? 0).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  };
  const formatInteger = (val: number | undefined | null): string => {
    return (val ?? 0).toLocaleString('en-US');
  };
  const formatDateSafe = (val: string | undefined | null, fallback = 'N/A'): string => {
    if (!val) return fallback;
    const d = new Date(val);
    return isNaN(d.getTime()) ? fallback : d.toLocaleString('en-US', { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
  };

  const [rawDto, setRawDto] = useState<TreatmentOfferDTO | null>(null);
  const [liveStatus, setLiveStatus] = useState<TreatmentOfferStatusResponse | null>(null);
  const [boundFinancing, setBoundFinancing] = useState<BoundFinancingOfferDTO | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);

  useEffect(() => {
    if (!id) return;
    let cancelled = false;
    setLoadError(null);

    treatmentOfferService.getTreatmentOfferStatus(id)
      .then((statusRes) => {
        if (!cancelled) setLiveStatus(statusRes);
      })
      .catch((err: unknown) => {
        if (!cancelled) setLoadError(formatTreatmentOfferError(err));
      });

    treatmentOfferService.getTreatmentOffer(id)
      .then(async (dto) => {
        if (cancelled) return;
        setRawDto(dto);
        const mapped = dtoToOfferState(dto);
        if (dto.patientProfileId) {
          try {
            const p = await patientService.getPatientById(dto.patientProfileId);
            enrichOfferStateWithPatient(mapped, p);
          } catch {
            // Patient profile enrichment optional if doctor lacks active permission
          }
        }
        if (!cancelled) setOffer(mapped);
      })
      .catch((err: unknown) => {
        if (!cancelled) setLoadError((prev) => prev || formatTreatmentOfferError(err));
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

  const effectiveStatus = String(liveStatus?.status || rawDto?.status || offer.status || 'DRAFT').toUpperCase();
  const isExpired = Boolean(
    liveStatus?.isExpired ||
    effectiveStatus === 'EXPIRED' ||
    (rawDto?.validUntil && new Date(rawDto.validUntil) < new Date())
  );
  const isAccepted = (effectiveStatus === 'RATIFIED_ACCEPTED' || effectiveStatus === 'ACCEPTED') && !isExpired;
  const isDeclinedOrCancelled = effectiveStatus === 'DECLINED' || effectiveStatus === 'CANCELLED';
  const isDraft = effectiveStatus === 'DRAFT';
  const isDispatched = ['DISPATCHED', 'PATIENT_REVIEWING', 'RATIFIED_ACCEPTED', 'ACCEPTED'].includes(effectiveStatus);
  const discountPercent = offer.baselineFee > 0 ? Math.round((offer.calculatedDiscount / offer.baselineFee) * 100) : 0;
  const currencyCode = rawDto?.currency || offer.currency || 'USD';
  const financingStatus = String(boundFinancing?.status || '').toUpperCase();
  const isFinancingConfirmed = boundFinancing
    ? financingStatus === 'APPROVED' || financingStatus === 'ACTIVE'
    : !offer.financingEligible;

  const monogram = offer.patientName
    .split(' ')
    .map((n) => n[0])
    .join('')
    .slice(0, 2)
    .toUpperCase() || 'PT';

  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const [showPdfModal, setShowPdfModal] = useState<boolean>(false);
  const [showWithdrawConfirm, setShowWithdrawConfirm] = useState<boolean>(false);

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => {
      setToastMessage(null);
    }, 3500);
  };

  const handleResendSms = async () => {
    const targetId = offer.offerId || id;
    if (!targetId) return;
    try {
      await treatmentOfferService.resendOfferNotification(targetId);
      const refreshed = await treatmentOfferService.getTreatmentOfferStatus(targetId);
      setLiveStatus(refreshed);
      triggerToast('Treatment proposal notification & SMS reminder resent successfully via CareID network.');
    } catch (err: unknown) {
      triggerToast(formatTreatmentOfferError(err));
    }
  };

  const handleWithdrawOffer = async () => {
    setShowWithdrawConfirm(false);
    const targetId = offer.offerId || id;
    if (targetId) {
      try {
        const expectedVer = offer.version ?? liveStatus?.version ?? 1;
        const cancelledDto = await treatmentOfferService.cancelTreatmentOffer(
          targetId,
          'Doctor requested withdrawal of proposal.',
          expectedVer
        );
        const mapped = dtoToOfferState(cancelledDto);
        setOffer(mapped);
        setLiveStatus((prev) => prev ? { ...prev, status: 'CANCELLED', version: cancelledDto.version } : null);
        triggerToast(`Offer #${targetId} has been successfully cancelled and withdrawn.`);
      } catch (err: unknown) {
        const msg = formatTreatmentOfferError(err);
        triggerToast(`Cancellation failed: ${msg}`);
      }
    }
  };

  return (
    <div className="flex flex-col gap-6 w-full max-w-[1280px] mx-auto pb-16 font-['Plus_Jakarta_Sans',sans-serif] text-[#0f172a] relative">
      {/* Toast Notification (Figma 1:7988) */}
      {toastMessage && (
        <div className="fixed top-20 right-6 z-50 bg-[#0f172a] text-white px-4 py-3 rounded-xl shadow-2xl flex items-center gap-2.5 border border-slate-700 animate-in fade-in slide-in-from-top-2">
          <CheckCircle2 className="w-5 h-5 text-emerald-400 shrink-0" />
          <span className="text-xs font-semibold">{toastMessage}</span>
        </div>
      )}

      {/* Live API Error Banner */}
      {loadError && (
        <div className="bg-red-50 border border-red-200 text-red-800 px-4 py-3 rounded-xl text-xs font-medium flex items-center gap-2">
          <AlertTriangle className="w-4 h-4 text-red-600 shrink-0" />
          <span>Unable to load live offer status: {loadError}</span>
        </div>
      )}

      {/* PDF Offer Agreement Modal */}
      {showPdfModal && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl max-w-[640px] w-full p-6 shadow-2xl relative flex flex-col gap-4 border border-slate-200 animate-in fade-in zoom-in-95 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b border-slate-100 pb-3">
              <div className="flex items-center gap-2">
                <FileText className="w-5 h-5 text-[#3f1d8b]" />
                <h3 className="font-bold text-base text-[#0f172a]">
                  Clinical Offer & Financial Agreement — #{offer.offerId}
                </h3>
              </div>
              <button
                type="button"
                onClick={() => setShowPdfModal(false)}
                className="text-slate-400 hover:text-slate-600 p-1 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="border border-slate-200 rounded-xl p-5 bg-[#fafafc] flex flex-col gap-4 text-xs">
              <div className="flex justify-between items-start border-b border-slate-200 pb-3">
                <div>
                  <h4 className="font-extrabold text-sm text-[#0f172a]">Care ID Clinical Agreement</h4>
                  <p className="text-slate-500">{offer.facility || rawDto?.facilityName || user.organization || 'Clinical Center'}</p>
                </div>
                <div className="text-right">
                  <span className="font-bold text-[#3f1d8b]">Offer Ref: #{offer.offerId}</span>
                  <p className="text-slate-400 text-[11px]">{offer.dispatchedAt ? `Dispatched: ${offer.dispatchedAt}` : 'Dispatched: Recent'}</p>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <span className="text-slate-400 font-bold uppercase text-[10px] block">Patient</span>
                  <span className="font-bold text-[#0f172a]">
                    {offer.patientCid ? `${offer.patientName} (${offer.patientCid})` : offer.patientName || 'Patient'}
                  </span>
                </div>
                <div>
                  <span className="text-slate-400 font-bold uppercase text-[10px] block">Procedure</span>
                  <span className="font-bold text-[#0f172a]">{offer.procedureName}</span>
                </div>
                <div>
                  <span className="text-slate-400 font-bold uppercase text-[10px] block">Attending</span>
                  <span className="font-bold text-[#0f172a]">{offer.attendingDoctor || 'Attending Physician'}</span>
                </div>
                <div>
                  <span className="text-slate-400 font-bold uppercase text-[10px] block">Procedural Facility</span>
                  <span className="font-bold text-emerald-700">{offer.facility || 'Clinical Center (Pending Scheduling)'}</span>
                </div>
              </div>

              <div className="bg-white p-3.5 rounded-lg border border-slate-200 flex flex-col gap-2">
                <div className="flex justify-between">
                  <span className="text-slate-500">Standard Chargemaster Baseline:</span>
                  <span className="font-bold">{currencyCode} ${formatCurrency(offer.baselineFee)}</span>
                </div>
                <div className="flex justify-between text-emerald-600 font-semibold">
                  <span>Authorized Settlement Discount ({discountPercent}%):</span>
                  <span>{offer.calculatedDiscount > 0 ? `-$${formatCurrency(offer.calculatedDiscount)}` : 'None'}</span>
                </div>
                <div className="flex justify-between border-t border-slate-100 pt-1 font-bold text-slate-800">
                  <span>Net Patient Responsibility:</span>
                  <span className="text-[#3f1d8b]">{currencyCode} ${formatCurrency(offer.netProcedureCost)}</span>
                </div>
                <div className="flex justify-between text-purple-700 text-[11px] pt-1">
                  <span>Financing Structure:</span>
                  <span>{offer.termMonths > 1 ? `${offer.termMonths} Equal Monthly Installments of ${offer.monthlyInstallment} (${offer.apr})` : `Full Settlement (${currencyCode} $${formatCurrency(offer.netProcedureCost)})`}</span>
                </div>
              </div>

              <div className="text-[11px] text-slate-500 leading-relaxed">
                <strong>HIPAA & Clinical Consent Notice:</strong> This clinical offer has been digitally transmitted via TLS 1.3 encrypted Care ID healthcare protocol. Digital patient execution authorizes clinical handoff and procedural scheduling.
              </div>
            </div>

            <div className="flex items-center justify-end gap-3 pt-2">
              <button
                type="button"
                onClick={() => {
                  window.print();
                }}
                className="px-4 py-2 bg-[#3f1d8b] text-white text-xs font-bold rounded-xl hover:opacity-90 cursor-pointer"
              >
                Print / Save PDF
              </button>
              <button
                type="button"
                onClick={() => setShowPdfModal(false)}
                className="px-4 py-2 border border-slate-200 text-xs font-bold text-slate-700 rounded-xl hover:bg-slate-50 cursor-pointer"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Withdraw Modal */}
      {showWithdrawConfirm && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl max-w-[400px] w-full p-6 shadow-2xl relative flex flex-col gap-4 border border-slate-200 animate-in fade-in zoom-in-95">
            <h3 className="font-bold text-base text-[#0f172a]">Withdraw Treatment Offer?</h3>
            <p className="text-xs text-slate-600 leading-relaxed">
              Withdrawing this offer will immediately revoke the patient's access to this settlement package and release any linked procedural slot reservation.
            </p>
            <div className="flex items-center justify-end gap-3 pt-2">
              <button
                type="button"
                onClick={() => setShowWithdrawConfirm(false)}
                className="px-4 py-2 border border-slate-200 text-xs font-bold text-slate-700 rounded-xl hover:bg-slate-50 cursor-pointer"
              >
                Keep Offer Active
              </button>
              <button
                type="button"
                onClick={handleWithdrawOffer}
                className="px-4 py-2 bg-rose-600 text-white text-xs font-bold rounded-xl hover:bg-rose-700 cursor-pointer"
              >
                Confirm Withdraw
              </button>
            </div>
          </div>
        </div>
      )}

      {/* 1. PATIENT CONTEXT CAPSULE (Figma 1:7987) */}
      <div className="bg-white border border-[#e2e8f0] content-stretch flex items-center justify-between p-[21px] relative rounded-[16px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] w-full">
        <div className="flex items-center gap-4">
          <div className="w-[52px] h-[52px] rounded-[12px] bg-[#3f1d8b] text-white flex items-center justify-center font-bold text-[18px] tracking-wide shrink-0 shadow-sm">
            {monogram}
          </div>
          <div className="flex flex-col gap-1">
            <div className="flex items-center gap-3">
              <h1 className="text-[18px] font-bold text-[#0f172a] leading-tight tracking-tight">
                {offer.patientName}
              </h1>
              <span className="bg-[#fef2f2] text-[#991b1b] border border-[#fecaca] text-[12px] font-semibold px-2.5 py-0.5 rounded-full">
                {offer.insuranceStatus}
              </span>
            </div>
            <div className="flex items-center gap-2 text-[13px] text-[#64748b] font-medium">
              <span>CID: {offer.patientCid || '—'}</span>
              <span>•</span>
              <span>{offer.patientAge || '—'} {offer.patientGender || ''}</span>
              <span>•</span>
              <span>{offer.patientBlood || '—'}</span>
              <span>•</span>
              <span className="flex items-center gap-1 text-[#e11d48] font-semibold">
                <AlertTriangle className="w-3.5 h-3.5" />
                {offer.patientAllergy || 'No known allergies'}
              </span>
            </div>
          </div>
        </div>

        <button
          type="button"
          onClick={() => navigate(offer.patientId ? `/patients/${encodeURIComponent(offer.patientId)}` : '/patients')}
          className="border border-[#e2e8f0] bg-white hover:bg-slate-50 text-[#334155] text-[12px] font-bold px-4 py-2 rounded-full flex items-center gap-1.5 transition-colors shadow-sm cursor-pointer"
        >
          <ExternalLink className="w-3.5 h-3.5" />
          <span>View Full Profile</span>
        </button>
      </div>

      {/* 2. STATUS HERO BANNER (Derived from live offer status) */}
      <div className={`content-stretch flex flex-col items-start p-[25px] relative rounded-[16px] shadow-[0px_1px_2px_0px_rgba(0,0,0,0.05)] w-full gap-4 border ${
        isAccepted
          ? 'bg-gradient-to-r from-[rgba(236,253,245,0.95)] via-[rgba(240,253,250,0.8)] to-white border-[rgba(167,243,208,0.9)]'
          : isDeclinedOrCancelled || isExpired
          ? 'bg-gradient-to-r from-rose-50 via-rose-50/60 to-white border-rose-200'
          : isDraft
          ? 'bg-gradient-to-r from-slate-50 via-slate-50/70 to-white border-slate-200'
          : 'bg-gradient-to-r from-amber-50/90 via-amber-50/50 to-white border-amber-200'
      }`}>
        <div className="flex items-center justify-between w-full">
          <div className="flex items-center gap-3">
            <div className={`w-10 h-10 rounded-full text-white flex items-center justify-center shrink-0 shadow-sm ${
              isAccepted
                ? 'bg-emerald-500'
                : isDeclinedOrCancelled || isExpired
                ? 'bg-rose-500'
                : isDraft
                ? 'bg-slate-500'
                : 'bg-amber-500'
            }`}>
              {isAccepted ? (
                <CheckCircle2 className="w-6 h-6" />
              ) : isDeclinedOrCancelled || isExpired ? (
                <AlertTriangle className="w-6 h-6" />
              ) : (
                <Clock className="w-6 h-6" />
              )}
            </div>
            <div>
              <div className="flex items-center gap-2.5 flex-wrap">
                <h2 className={`text-[20px] font-bold leading-tight ${
                  isAccepted
                    ? 'text-[#065f46]'
                    : isDeclinedOrCancelled || isExpired
                    ? 'text-rose-900'
                    : isDraft
                    ? 'text-slate-900'
                    : 'text-amber-900'
                }`}>
                  {isAccepted
                    ? 'Treatment Offer Accepted & Ratified'
                    : isExpired
                    ? 'Treatment Offer Expired'
                    : effectiveStatus === 'DECLINED'
                    ? 'Treatment Offer Declined by Patient'
                    : effectiveStatus === 'CANCELLED'
                    ? 'Treatment Offer Cancelled'
                    : isDraft
                    ? 'Treatment Offer Draft Prepared'
                    : 'Treatment Offer Dispatched — Awaiting Patient Acceptance'}
                </h2>
                <span className={`text-xs font-bold px-3 py-0.5 rounded-full border ${
                  isAccepted
                    ? 'bg-emerald-100 text-[#065f46] border-emerald-300'
                    : isDeclinedOrCancelled || isExpired
                    ? 'bg-rose-100 text-rose-800 border-rose-300'
                    : isDraft
                    ? 'bg-slate-100 text-slate-700 border-slate-300'
                    : 'bg-amber-100 text-amber-800 border-amber-300'
                }`}>
                  Status: {isExpired ? 'EXPIRED' : effectiveStatus} (#{offer.offerId})
                </span>
              </div>
              <p className={`text-xs font-medium mt-0.5 ${
                isAccepted
                  ? 'text-[#047857]'
                  : isDeclinedOrCancelled || isExpired
                  ? 'text-rose-700'
                  : isDraft
                  ? 'text-slate-600'
                  : 'text-amber-800'
              }`}>
                {isAccepted
                  ? `${offer.patientName || 'The patient'} has digitally ratified this structured care plan. Clinical handoff and procedural scheduling are now unlocked.`
                  : isExpired
                  ? 'This treatment proposal has passed its expiration date and can no longer be accepted or scheduled.'
                  : effectiveStatus === 'DECLINED'
                  ? `${offer.patientName || 'The patient'} declined this treatment offer.${liveStatus?.patientResponseNotes || rawDto?.patientResponseNotes ? ` Reason: ${liveStatus?.patientResponseNotes || rawDto?.patientResponseNotes}` : ''}`
                  : effectiveStatus === 'CANCELLED'
                  ? `This treatment offer was withdrawn/cancelled.${liveStatus?.cancellationReason || rawDto?.cancellationReason ? ` Reason: ${liveStatus?.cancellationReason || rawDto?.cancellationReason}` : ''}`
                  : isDraft
                  ? 'This treatment proposal is in DRAFT state and has not been dispatched to the patient yet.'
                  : `The structured care plan has been delivered via encrypted multi-channel dispatch. ${offer.patientName || 'The patient'} must ratify this offer before clinical handoff or scheduling can proceed.`}
              </p>
            </div>
          </div>
        </div>

        {/* Quick Metadata Strip */}
        <div className="flex items-center gap-6 pt-3 border-t border-slate-200/70 w-full text-xs text-slate-600 font-medium flex-wrap">
          <div className="flex items-center gap-1.5">
            <span className="text-slate-400">Offer Ref:</span>
            <strong className="text-slate-900">#{offer.offerId}</strong>
          </div>
          <div className="flex items-center gap-1.5">
            <Clock className="w-3.5 h-3.5 text-slate-400" />
            <span>
              {offer.dispatchedAt
                ? `Dispatched: ${formatDateSafe(offer.dispatchedAt)}`
                : `Status: ${isExpired ? 'EXPIRED' : effectiveStatus}`}
            </span>
          </div>
          <div className="flex items-center gap-1.5">
            <Calendar className="w-3.5 h-3.5 text-slate-400" />
            <span>
              Expiration:{' '}
              {liveStatus?.validUntil
                ? new Date(liveStatus.validUntil).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })
                : offer.expirationDate || 'Not set'}
            </span>
          </div>
          <div className="flex items-center gap-1.5">
            <Phone className="w-3.5 h-3.5 text-slate-400" />
            <span>Dispatch Channel: Care ID Patient Portal</span>
          </div>
        </div>
      </div>

      {/* 3. VISUAL OFFER LIFECYCLE TRAJECTORY (HORIZONTAL STEPPER - 5 PHASES) (Figma 1:8000) */}
      <div className="bg-white border border-[#e2e8f0] content-stretch flex flex-col gap-4 items-start p-[21px] relative rounded-[16px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] w-full">
        <div className="flex items-center justify-between w-full border-b border-slate-100 pb-2">
          <span className="text-[11px] font-bold text-slate-400 uppercase tracking-wider">
            Offer Lifecycle Trajectory
          </span>
          <span className={`text-xs font-bold ${isDeclinedOrCancelled || isExpired ? 'text-rose-600' : isAccepted ? 'text-emerald-700' : 'text-[#3f1d8b]'}`}>
            {isAccepted
              ? 'Step 5 of 5 Ready • Accepted'
              : isExpired
              ? 'Offer Expired'
              : isDeclinedOrCancelled
              ? `Offer ${effectiveStatus}`
              : isDraft
              ? 'Step 1 of 5 • Draft'
              : 'Step 3 of 5 In Progress'}
          </span>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-5 gap-3 w-full">
          {/* Phase 1: Draft Created */}
          <div className="bg-slate-50 border border-slate-200 rounded-xl p-3 flex flex-col gap-1">
            <div className="flex items-center gap-1.5 text-emerald-600 text-xs font-bold">
              <CheckCircle2 className="w-3.5 h-3.5" />
              <span>1. Draft Created</span>
            </div>
            <span className="text-[11px] text-slate-500 font-medium">
              {formatDateSafe(offer.createdAt, 'Initial Draft')}
            </span>
            <span className="text-[10px] text-slate-400">
              {offer.attendingDoctor || user.fullName || 'Attending Physician'}
            </span>
          </div>

          {/* Phase 2: Dispatched */}
          <div className={`rounded-xl p-3 flex flex-col gap-1 border ${isDispatched ? 'bg-slate-50 border-slate-200' : 'bg-slate-50/60 border-slate-200 opacity-60'}`}>
            <div className={`flex items-center gap-1.5 text-xs font-bold ${isDispatched ? 'text-emerald-600' : 'text-slate-500'}`}>
              {isDispatched && <CheckCircle2 className="w-3.5 h-3.5" />}
              <span>2. Dispatched</span>
            </div>
            <span className="text-[11px] text-slate-500 font-medium">
              {formatDateSafe(offer.dispatchedAt, isDraft ? 'Not Dispatched' : 'Dispatched')}
            </span>
            <span className="text-[10px] text-slate-400">Care ID Gateway</span>
          </div>

          {/* Phase 3: Patient Review */}
          <div className={`rounded-xl p-3 flex flex-col gap-1 border ${
            isAccepted
              ? 'bg-slate-50 border-slate-200'
              : isDeclinedOrCancelled || isExpired
              ? 'bg-rose-50 border-rose-200'
              : isDispatched
              ? 'bg-[rgba(63,29,139,0.04)] border-2 border-[#3f1d8b] shadow-[0px_0px_0px_3px_rgba(63,29,139,0.1)]'
              : 'bg-slate-50/60 border-slate-200 opacity-60'
          }`}>
            <div className={`flex items-center gap-1.5 text-xs font-bold ${
              isAccepted
                ? 'text-emerald-600'
                : isDeclinedOrCancelled || isExpired
                ? 'text-rose-700'
                : isDispatched
                ? 'text-[#3f1d8b]'
                : 'text-slate-500'
            }`}>
              {isAccepted ? (
                <CheckCircle2 className="w-3.5 h-3.5" />
              ) : isDispatched && !isDeclinedOrCancelled && !isExpired ? (
                <div className="w-2 h-2 rounded-full bg-[#3f1d8b] animate-pulse" />
              ) : null}
              <span>3. Patient Review</span>
            </div>
            <span className="text-[11px] font-bold text-[#0f172a]">
              {isAccepted
                ? 'Reviewed & Accepted'
                : isExpired
                ? 'Window Expired'
                : isDeclinedOrCancelled
                ? `Offer ${effectiveStatus}`
                : isDispatched
                ? 'Awaiting Patient Decision'
                : 'Pending Dispatch'}
            </span>
            <span className="text-[10px] text-slate-500 font-semibold">
              {liveStatus?.patientViewedAt
                ? `Viewed ${formatDateSafe(liveStatus.patientViewedAt)}`
                : liveStatus?.validUntil
                ? `Valid until ${new Date(liveStatus.validUntil).toLocaleDateString()}`
                : 'Awaiting view'}
            </span>
          </div>

          {/* Phase 4: Digital Sign-Off */}
          <div className={`rounded-xl p-3 flex flex-col gap-1 border ${
            isAccepted
              ? 'bg-slate-50 border-slate-200'
              : 'bg-slate-50/60 border-slate-200 opacity-60'
          }`}>
            <div className={`flex items-center gap-1.5 text-xs font-bold ${isAccepted ? 'text-emerald-600' : 'text-slate-500'}`}>
              {isAccepted && <CheckCircle2 className="w-3.5 h-3.5" />}
              <span>4. Digital Sign-Off</span>
            </div>
            <span className="text-[11px] text-slate-500 font-medium">
              {isAccepted
                ? formatDateSafe(liveStatus?.patientRespondedAt || rawDto?.patientRespondedAt, 'Ratified')
                : isDeclinedOrCancelled || isExpired
                ? 'Not Executed'
                : 'Pending Execution'}
            </span>
            <span className="text-[10px] text-slate-400">
              {offer.termMonths > 1 ? `${offer.apr} APR Plan` : 'Direct Settlement'}
            </span>
          </div>

          {/* Phase 5: Clinical Handoff */}
          <button
            type="button"
            disabled={!isAccepted}
            onClick={() => isAccepted && navigate(`/treatment-offers/${offer.offerId}/accepted`, { state: offer })}
            className={`rounded-xl p-3 flex flex-col gap-1 transition-all text-left border ${
              isAccepted
                ? 'bg-purple-50/70 hover:bg-purple-50 border-purple-300 hover:border-purple-400 cursor-pointer group'
                : 'bg-slate-50/60 border-slate-200 opacity-60 cursor-not-allowed'
            }`}
          >
            <div className="flex items-center justify-between w-full">
              <span className={`text-xs font-bold ${isAccepted ? 'text-[#3f1d8b] group-hover:underline' : 'text-slate-500'}`}>
                5. Clinical Handoff
              </span>
              {isAccepted ? (
                <span className="bg-[#3f1d8b] text-white text-[9px] font-bold px-1.5 py-0.5 rounded-full">
                  Proceed
                </span>
              ) : (
                <Lock className="w-3.5 h-3.5 text-slate-400" />
              )}
            </div>
            <span className={`text-[11px] font-medium ${isAccepted ? 'text-[#3f1d8b]' : 'text-slate-400'}`}>
              {isAccepted ? 'Offer Accepted' : 'Locked'}
            </span>
            <span className="text-[10px] text-slate-500">
              {isAccepted ? 'Begin Scheduling Flow →' : 'Requires Patient Acceptance'}
            </span>
          </button>
        </div>
      </div>

      {/* 4. MAIN REVIEW & STATUS GRID (Figma 1:8020) */}
      <div className="grid grid-cols-12 gap-6 items-start w-full">
        {/* LEFT COLUMN: TREATMENT & FINANCIAL BREAKDOWN (7 COLS) */}
        <div className="col-span-12 lg:col-span-7 flex flex-col gap-6">
          {/* Card 1: Target Procedure Specifications */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-[25px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
            <div className="flex items-center justify-between border-b border-slate-100 pb-3">
              <div className="flex items-center gap-3">
                <div className="w-8 h-8 rounded-lg bg-purple-50 text-[#3f1d8b] flex items-center justify-center shrink-0">
                  <Stethoscope className="w-4 h-4" />
                </div>
                <div>
                  <h3 className="text-[16px] font-bold text-[#0f172a] leading-tight">
                    Target Procedure Specifications
                  </h3>
                  <p className="text-[12px] text-slate-500 font-medium">
                    {offer.cptCode ? `${offer.cptCode} Verified • ` : ''}{offer.procedureName}
                  </p>
                </div>
              </div>
              <div className="text-right">
                <span className="text-[11px] font-bold text-slate-400 uppercase tracking-wider block">
                  Baseline Fee
                </span>
                <span className="text-base font-extrabold text-[#0f172a]">
                  {currencyCode} ${formatCurrency(offer.baselineFee)}
                </span>
              </div>
            </div>

            <div className="bg-[#f8fafc] border border-slate-200/80 rounded-xl p-3.5 text-xs text-slate-600 flex flex-col gap-1">
              <span className="font-bold text-[#0f172a]">{offer.procedureName}</span>
              <p className="text-slate-500 leading-relaxed">
                <strong>Clinical Indication:</strong> {extractCleanClinicalIndication(offer.clinicalNecessity, offer.procedureName)}
              </p>
            </div>
          </div>

          {/* Card 2: Financial Breakdown Matrix */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-[25px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
            <div className="flex items-center justify-between border-b border-slate-100 pb-3">
              <div className="flex items-center gap-3">
                <div className="w-8 h-8 rounded-lg bg-emerald-50 text-emerald-600 flex items-center justify-center shrink-0">
                  <Percent className="w-4 h-4" />
                </div>
                <div>
                  <h3 className="text-[16px] font-bold text-[#0f172a] leading-tight">
                    Financial Breakdown Matrix
                  </h3>
                  <p className="text-[12px] text-slate-500 font-medium">
                    Hospital Policy Governed • Standard 2026 Chargemaster
                  </p>
                </div>
              </div>
            </div>

            <div className="border border-slate-200 rounded-xl overflow-hidden text-xs">
              <div className="flex items-center justify-between p-3 border-b border-slate-100 bg-[#f8fafc]">
                <span className="text-slate-600 font-medium">Standard Hospital Chargemaster Baseline</span>
                <span className="font-bold text-slate-800">
                  {currencyCode} ${formatCurrency(offer.baselineFee)}
                </span>
              </div>
              <div className="flex items-center justify-between p-3 border-b border-slate-100 bg-emerald-50/40">
                <div className="flex flex-col">
                  <span className="text-emerald-800 font-bold">
                    Authorized Prompt Cash Settlement Discount ({discountPercent}%)
                  </span>
                  <span className="text-[11px] text-emerald-600">
                    Authorized clinician prompt-payment incentive
                  </span>
                </div>
                <span className="font-extrabold text-emerald-700 text-sm">
                  {offer.calculatedDiscount > 0 ? `-$${formatCurrency(offer.calculatedDiscount)}` : 'None'}
                </span>
              </div>
              <div className="flex items-center justify-between p-3 border-b border-slate-100 bg-[#f8fafc]">
                <span className="text-slate-600 font-medium">Net Discounted Procedure Baseline</span>
                <span className="font-bold text-slate-800">
                  {currencyCode} ${formatCurrency(offer.netProcedureCost)}
                </span>
              </div>
              <div className="flex items-center justify-between p-3 border-b border-slate-100 bg-white">
                <span className="text-slate-600 font-medium">Coverage / Payer Mode</span>
                <span className="font-bold text-slate-500">{offer.insuranceStatus}</span>
              </div>
              <div className="flex items-center justify-between p-3.5 bg-purple-50/60 font-bold">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="text-[#0f172a] text-xs uppercase tracking-wide">
                    Total Patient Payment Responsibility
                  </span>
                  {offer.calculatedDiscount > 0 && (
                    <span className="bg-emerald-100 text-emerald-800 text-[10px] font-bold px-2 py-0.5 rounded-full">
                      ${formatInteger(offer.calculatedDiscount)} {currencyCode} • {discountPercent}% Reduction
                    </span>
                  )}
                </div>
                <span className="text-base text-[#3f1d8b] font-extrabold">
                  {currencyCode} ${formatCurrency(offer.netProcedureCost)}
                </span>
              </div>
            </div>
          </div>

          {/* Card 3: Active Financing Integration */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-[25px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
            <div className="flex items-center justify-between border-b border-slate-100 pb-3">
              <div className="flex items-center gap-3">
                <div className="w-8 h-8 rounded-lg bg-indigo-50 text-indigo-600 flex items-center justify-center shrink-0">
                  <CreditCard className="w-4 h-4" />
                </div>
                <div>
                  <h3 className="text-[16px] font-bold text-[#0f172a] leading-tight">
                    Active Financing Integration
                  </h3>
                  <p className="text-[12px] text-slate-500 font-medium">
                    {boundFinancing
                      ? `${isFinancingConfirmed ? 'Approved' : `Status: ${boundFinancing.status}`} • ${boundFinancing.partnerName}`
                      : offer.financingEligible
                      ? `Proposed Terms • ${offer.financingPackageName}`
                      : 'Prompt Cash Settlement'}
                  </p>
                </div>
              </div>
              <span className={`text-[11px] font-bold px-2.5 py-0.5 rounded-full ${
                isFinancingConfirmed
                  ? 'bg-[#3f1d8b] text-white'
                  : 'bg-amber-100 text-amber-800 border border-amber-200'
              }`}>
                {boundFinancing && !isFinancingConfirmed
                  ? 'Pending Review'
                  : offer.termMonths > 1
                  ? `${offer.termMonths} Equal Monthly Payments`
                  : 'Single Settlement'}
              </span>
            </div>

            <div className="bg-[#fbf9fe] border border-purple-200 rounded-xl p-4 flex items-center justify-between">
              <div className="flex flex-col gap-1">
                <h4 className="font-bold text-sm text-[#0f172a]">{offer.financingPackageName}</h4>
                <p className="text-xs text-slate-600">
                  Hospital-sponsored structured installment plan with automated servicing.
                </p>
                <div className="flex items-center gap-3 text-[11px] text-slate-500 mt-1">
                  <span>APR: {offer.apr}</span>
                  <span>•</span>
                  <span>Total: {offer.totalPayable}</span>
                  <span>•</span>
                  <span className="text-emerald-700 font-semibold">No prepayment penalty</span>
                </div>
              </div>
              <div className="text-right">
                <span className="text-[10px] font-bold text-slate-500 uppercase tracking-wider block">
                  Monthly Installment
                </span>
                <span className="text-xl font-extrabold text-[#3f1d8b]">
                  {offer.monthlyInstallment} <span className="text-xs font-normal">/ mo</span>
                </span>
              </div>
            </div>
          </div>

          {/* Card 4: Clinical Protocol & Next Steps */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-[25px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
            <div className="flex items-center gap-2 border-b border-slate-100 pb-3">
              <Calendar className="w-4 h-4 text-[#3f1d8b]" />
              <h3 className="text-[16px] font-bold text-[#0f172a] leading-tight">
                Automated Dispatch Sequence & Next Steps
              </h3>
            </div>

            <div className="flex flex-col gap-3 text-xs text-slate-600">
              <div className="flex items-start gap-3 p-3 rounded-xl bg-[#f8fafc] border border-slate-200">
                <div className="w-6 h-6 rounded-full bg-[#3f1d8b] text-white flex items-center justify-center font-bold text-xs shrink-0 mt-0.5">
                  1
                </div>
                <div>
                  <strong className="text-slate-900 block">Patient Digital Acceptance</strong>
                  Patient reviews procedure breakdown, confirms 0% APR schedule, and signs digitally in the Care ID app.
                </div>
              </div>

              <div className="flex items-start gap-3 p-3 rounded-xl bg-[#f8fafc] border border-slate-200">
                <div className="w-6 h-6 rounded-full bg-[#3f1d8b] text-white flex items-center justify-center font-bold text-xs shrink-0 mt-0.5">
                  2
                </div>
                <div>
                  <strong className="text-slate-900 block">Pre-Op Clearance & Procedural Scheduling</strong>
                  Upon digital execution, clinical handoff and doctor procedure scheduling are authorized across facility calendars.
                </div>
              </div>

              <div className="flex items-start gap-3 p-3 rounded-xl bg-slate-50 border border-slate-200 text-slate-500">
                <Clock className="w-4 h-4 text-slate-400 shrink-0 mt-0.5" />
                <span>
                  Automated SMS reminder triggers on Day 3, Day 7, and Day 12 if offer remains in pending review.
                </span>
              </div>
            </div>
          </div>
        </div>

        {/* RIGHT COLUMN: DISPATCH MONITOR & CLINICIAN ACTIONS (5 COLS) */}
        <div className="col-span-12 lg:col-span-5 flex flex-col gap-6 sticky top-6">
          {/* Card 1: Live Dispatch Monitor */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-[25px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
            <div className="flex items-center justify-between border-b border-slate-100 pb-3">
              <div className="flex items-center gap-2">
                <Send className="w-4 h-4 text-[#3f1d8b]" />
                <h3 className="font-bold text-sm text-[#0f172a]">Live Dispatch Monitor</h3>
              </div>
              <span className="text-[11px] font-bold text-emerald-600 bg-emerald-50 px-2 py-0.5 rounded-full">
                Active Channels
              </span>
            </div>

            {/* Delivery Channel List */}
            <div className="flex flex-col gap-2.5 text-xs">
              <div className="bg-[#f8fafc] border border-[#f1f5f9] rounded-xl p-3 flex items-center justify-between">
                <div className="flex items-center gap-2.5">
                  <Smartphone className="w-4 h-4 text-[#3f1d8b]" />
                  <div>
                    <span className="font-bold text-slate-900 block">Care ID Patient App</span>
                    <span className="text-[11px] text-slate-500">
                      {liveStatus?.patientViewedAt
                        ? `Viewed by patient on ${new Date(liveStatus.patientViewedAt).toLocaleDateString()}`
                        : offer.dispatchedAt
                        ? `Dispatched on ${offer.dispatchedAt}`
                        : 'Encrypted push notification channel'}
                    </span>
                  </div>
                </div>
                <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full ${
                  liveStatus?.patientViewedAt
                    ? 'bg-purple-100 text-[#3f1d8b]'
                    : offer.dispatchedAt
                    ? 'bg-emerald-100 text-emerald-800'
                    : 'bg-slate-100 text-slate-700'
                }`}>
                  {liveStatus?.patientViewedAt ? 'Viewed' : offer.dispatchedAt ? 'Delivered' : 'Pending'}
                </span>
              </div>

              <div className="bg-[#f8fafc] border border-[#f1f5f9] rounded-xl p-3 flex items-center justify-between">
                <div className="flex items-center gap-2.5">
                  <Phone className="w-4 h-4 text-[#3f1d8b]" />
                  <div>
                    <span className="font-bold text-slate-900 block">SMS Priority Link</span>
                    <span className="text-[11px] text-slate-500">
                      {offer.dispatchedAt ? `Notification sent with offer #${offer.offerId}` : 'Multi-channel dispatch delivery'}
                    </span>
                  </div>
                </div>
                <span className="bg-emerald-100 text-emerald-800 text-[10px] font-bold px-2 py-0.5 rounded-full">
                  {offer.dispatchedAt ? 'Dispatched' : 'Queued'}
                </span>
              </div>

              <div className="bg-[#f8fafc] border border-[#f1f5f9] rounded-xl p-3 flex items-center justify-between">
                <div className="flex items-center gap-2.5">
                  <Globe className="w-4 h-4 text-[#3f1d8b]" />
                  <div>
                    <span className="font-bold text-slate-900 block">Patient Portal Web</span>
                    <span className="text-[11px] text-slate-500">
                      {liveStatus?.patientRespondedAt
                        ? `Response recorded on ${new Date(liveStatus.patientRespondedAt).toLocaleDateString()}`
                        : liveStatus?.status
                        ? `Live backend status: ${liveStatus.status}`
                        : 'Web portal session sync active'}
                    </span>
                  </div>
                </div>
                <span className="bg-purple-100 text-[#3f1d8b] text-[10px] font-bold px-2 py-0.5 rounded-full">
                  Synced
                </span>
              </div>
            </div>

            {/* Resend Button */}
            <button
              type="button"
              disabled={isAccepted || isDeclinedOrCancelled || isExpired || isDraft}
              onClick={handleResendSms}
              className={`w-full py-2.5 border border-[#e2e8f0] rounded-xl text-xs font-bold transition-colors flex items-center justify-center gap-2 shadow-xs ${
                isAccepted || isDeclinedOrCancelled || isExpired || isDraft
                  ? 'text-slate-400 bg-slate-50 cursor-not-allowed'
                  : 'text-slate-700 hover:bg-slate-50 cursor-pointer'
              }`}
            >
              <RotateCcw className="w-3.5 h-3.5 text-slate-500" />
              <span>Resend Patient SMS Link</span>
            </button>
          </div>

          {/* Card 2: Clinician Actions */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-[25px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
            <div className="flex items-center gap-2 border-b border-slate-100 pb-3">
              <Building className="w-4 h-4 text-[#3f1d8b]" />
              <h3 className="font-bold text-sm text-[#0f172a]">Clinician Actions & Controls</h3>
            </div>

            <div className="flex flex-col gap-2.5">
              <button
                type="button"
                disabled={!isAccepted}
                onClick={() => isAccepted && navigate(`/treatment-offers/${offer.offerId}/accepted`, { state: offer })}
                className={`w-full py-3 text-xs font-bold rounded-xl shadow-md transition-all flex items-center justify-center gap-2 ${
                  isAccepted
                    ? 'bg-[#24005A] hover:bg-[#34007a] text-white cursor-pointer'
                    : 'bg-slate-100 text-slate-400 border border-slate-200 shadow-none cursor-not-allowed'
                }`}
              >
                {!isAccepted && <Lock className="w-4 h-4 text-slate-400" />}
                <span>
                  {isAccepted
                    ? 'Proceed to Clinical Handoff & Scheduling'
                    : isExpired
                    ? 'Locked — Offer Expired'
                    : isDeclinedOrCancelled
                    ? `Locked — Offer ${effectiveStatus}`
                    : 'Awaiting Patient Acceptance'}
                </span>
                {isAccepted && <ArrowRight className="w-4 h-4 text-emerald-400" />}
              </button>

              <button
                type="button"
                onClick={() => setShowPdfModal(true)}
                className="w-full py-2.5 border border-[#e2e8f0] bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold rounded-xl transition-colors flex items-center justify-center gap-2 cursor-pointer"
              >
                <FileText className="w-4 h-4 text-slate-500" />
                <span>View Full Offer Agreement (PDF)</span>
              </button>

              <button
                type="button"
                disabled={!isDraft}
                onClick={() => {
                  if (!isDraft) return;
                  const params = new URLSearchParams();
                  const targetOfferId = offer.offerId || id;
                  if (targetOfferId) {
                    params.set('offerId', targetOfferId);
                  }
                  if (offer.patientId) {
                    params.set('patientId', offer.patientId);
                  }
                  const qs = params.toString();
                  navigate(
                    `/treatment-offers/new/step-1${qs ? `?${qs}` : ''}`,
                    { state: offer }
                  );
                }}
                className={`w-full py-2.5 border border-[#e2e8f0] text-xs font-bold rounded-xl transition-colors ${
                  isDraft
                    ? 'bg-white hover:bg-slate-50 text-slate-700 cursor-pointer'
                    : 'bg-slate-50 text-slate-400 cursor-not-allowed'
                }`}
                title={!isDraft ? 'Only DRAFT offers can be modified' : undefined}
              >
                Modify Offer Terms {!isDraft && '(Draft Only)'}
              </button>

              <button
                type="button"
                disabled={isDeclinedOrCancelled || isExpired}
                onClick={() => setShowWithdrawConfirm(true)}
                className={`w-full py-2 text-xs font-bold rounded-xl transition-colors ${
                  isDeclinedOrCancelled || isExpired
                    ? 'text-slate-400 cursor-not-allowed'
                    : 'text-rose-600 hover:text-rose-700 hover:bg-rose-50 cursor-pointer'
                }`}
              >
                Withdraw / Cancel Offer
              </button>

              {/* Developer Bypass (Restricted to Development Mode via import.meta.env.DEV) */}
              {import.meta.env.DEV && (
                <div className="pt-2 border-t border-slate-100 flex flex-col gap-1" data-testid="developer-bypass-container">
                  <button
                    type="button"
                    onClick={() => navigate(`/treatment-offers/${offer.offerId}/cath-lab-safety`, { state: offer })}
                    className="text-[11px] text-slate-400 hover:text-slate-600 flex items-center justify-center gap-1.5 py-1 text-center transition-colors cursor-pointer"
                  >
                    <ShieldCheck className="w-3.5 h-3.5 text-slate-400" />
                    <span>Developer Testing: Direct Cath Lab Time-Out Bypass</span>
                  </button>
                </div>
              )}
            </div>
          </div>

          {/* Card 3: Audit & Governance Trail */}
          <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-[21px] shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3 text-xs text-slate-600">
            <div className="flex items-center gap-2 font-bold text-[#0f172a] border-b border-slate-100 pb-2">
              <ShieldCheck className="w-4 h-4 text-[#3f1d8b]" />
              <span>Audit & Governance Trail</span>
            </div>
            <div className="flex justify-between">
              <span className="text-slate-400">Attending Physician:</span>
              <span className="font-semibold text-slate-800">{offer.attendingDoctor || 'Attending Physician'}</span>
            </div>
            <div className="flex justify-between">
              <span className="text-slate-400">Facility:</span>
              <span className="font-semibold text-slate-800">{offer.facility || rawDto?.facilityName || user.organization || 'Clinical Center'}</span>
            </div>
            <div className="flex justify-between">
              <span className="text-slate-400">Offer Version:</span>
              <span className="font-semibold text-slate-800">v{rawDto?.version ?? liveStatus?.version ?? offer.version ?? 1}.0</span>
            </div>
            <div className="flex flex-col gap-1.5 pt-2 border-t border-slate-100">
              <span className="text-[10px] font-bold text-slate-400 uppercase tracking-wide">
                Lifecycle History ({rawDto?.history?.length ?? 0} Events)
              </span>
              {rawDto?.history && rawDto.history.length > 0 ? (
                <div className="flex flex-col gap-1.5 max-h-44 overflow-y-auto pr-1">
                  {rawDto.history.map((entry) => (
                    <div key={entry.id} className="bg-slate-50 border border-slate-200 rounded-lg p-2 flex flex-col gap-0.5">
                      <div className="flex items-center justify-between gap-2">
                        <span className="font-bold text-[11px] text-[#0f172a]">{entry.action}</span>
                        <span className="text-[10px] text-slate-400">{formatDateSafe(entry.createdAt)}</span>
                      </div>
                      <span className="text-[10px] text-slate-500">
                        {entry.previousStatus} → {entry.newStatus} • {entry.performerRole}
                      </span>
                      {entry.notes && (
                        <span className="text-[10px] text-slate-600 italic">{entry.notes}</span>
                      )}
                    </div>
                  ))}
                </div>
              ) : (
                <div className="text-[11px] text-slate-400 bg-slate-50 p-2 rounded border border-slate-200">
                  No history events recorded yet.
                </div>
              )}
            </div>
            <div className="flex flex-col gap-1 pt-1 border-t border-slate-100">
              <span className="text-[10px] text-slate-400 uppercase tracking-wide">
                Offer Reference Hash:
              </span>
              <div className="flex items-center gap-1.5 font-mono text-[11px] text-slate-500 bg-slate-50 p-1.5 rounded border border-slate-200 break-all">
                <Hash className="w-3.5 h-3.5 shrink-0 text-purple-600" />
                <span>{offer.auditHash || rawDto?.id || offer.offerId}</span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};

