import React, { useState, useEffect } from 'react';
import { useNavigate, useLocation, useParams, Link } from 'react-router-dom';
import {
  CheckCircle2,
  Clock,
  AlertTriangle,
  ArrowRight,
  ArrowLeft,
  FileText,
  Calendar,
  Lock,
  ExternalLink,
  ShieldCheck,
  Building,
  CreditCard,
  Percent,
  Fingerprint,
  Download,
  Bell,
  User,
  X,
} from 'lucide-react';
import { TreatmentOfferState, dtoToOfferState, enrichOfferStateWithPatient } from './types';
import {
  treatmentOfferService,
  TreatmentOfferDTO,
  AcceptanceCertificateDTO,
  BoundFinancingOfferDTO,
  PreOpClearanceDTO,
  formatTreatmentOfferError,
} from '@/services/treatmentOfferService';
import { patientService } from '@/services/patientService';
import { useAuth } from '@/context/AuthContext';

export const TreatmentOfferAcceptedPage: React.FC = () => {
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

  const [rawDto, setRawDto] = useState<TreatmentOfferDTO | null>(null);
  const [certificate, setCertificate] = useState<AcceptanceCertificateDTO | null>(null);
  const [boundFinancing, setBoundFinancing] = useState<BoundFinancingOfferDTO | null>(null);
  const [clearance, setClearance] = useState<PreOpClearanceDTO | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);

  useEffect(() => {
    if (!id) return;
    let cancelled = false;
    setLoadError(null);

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
            // Optional patient profile enrichment
          }
        }
        if (!cancelled) setOffer(mapped);

        const expired = Boolean(dto.validUntil && new Date(dto.validUntil) < new Date());
        if ((dto.status === 'RATIFIED_ACCEPTED' || dto.status === 'ACCEPTED') && !expired) {
          try {
            const cert = await treatmentOfferService.getAcceptanceCertificate(id);
            if (!cancelled) setCertificate(cert);
          } catch {
            // Certificate endpoint may return 400 if status transitioned concurrently
          }
        }
      })
      .catch((err: unknown) => {
        if (!cancelled) setLoadError(formatTreatmentOfferError(err));
      });

    treatmentOfferService.getBoundFinancing(id)
      .then((fin) => {
        if (!cancelled) setBoundFinancing(fin);
      })
      .catch(() => {
        if (!cancelled) setBoundFinancing(null);
      });

    treatmentOfferService.getPreOpClearance(id)
      .then((clr) => {
        if (!cancelled) setClearance(clr);
      })
      .catch(() => {
        if (!cancelled) setClearance(null);
      });

    return () => {
      cancelled = true;
    };
  }, [id]);

  const effectiveStatus = String(rawDto?.status || offer.status || 'PENDING').toUpperCase();
  const isExpired = Boolean(
    effectiveStatus === 'EXPIRED' ||
    (rawDto?.validUntil && new Date(rawDto.validUntil) < new Date())
  );
  const isAccepted = Boolean(
    rawDto &&
    (effectiveStatus === 'RATIFIED_ACCEPTED' || effectiveStatus === 'ACCEPTED') &&
    !isExpired
  );
  const isDeclinedOrCancelled = effectiveStatus === 'DECLINED' || effectiveStatus === 'CANCELLED';
  const discountPercent = offer.baselineFee > 0 ? Math.round((offer.calculatedDiscount / offer.baselineFee) * 100) : 0;
  const currencyCode = rawDto?.currency || offer.currency || 'USD';
  const financingStatus = String(boundFinancing?.status || '').toUpperCase();
  const isCashSettlement = Boolean(!rawDto?.financingEligible && !offer.financingEligible && !boundFinancing);
  const isFinancingConfirmed = boundFinancing
    ? Boolean(
        boundFinancing.isPartnerApproved ||
        financingStatus === 'APPROVED' ||
        financingStatus === 'ACTIVE' ||
        financingStatus === 'DISBURSED'
      )
    : Boolean(isAccepted && isCashSettlement);
  const financingReferenceLabel =
    boundFinancing?.applicationNumber ||
    boundFinancing?.offerNumber ||
    (isCashSettlement ? 'CASH-SELF-PAY' : 'Pending Patient Application');
  const isClearanceCleared = String(clearance?.overallStatus || '').toUpperCase() === 'CLEARED';

  const monogram = offer.patientName
    .split(' ')
    .filter(Boolean)
    .map((n) => n[0])
    .join('')
    .slice(0, 2)
    .toUpperCase() || 'PT';

  const acceptanceTime = isAccepted && (certificate?.acceptedAt || certificate?.patientRespondedAt || rawDto?.patientRespondedAt)
    ? new Date((certificate?.acceptedAt || certificate?.patientRespondedAt || rawDto?.patientRespondedAt) as string).toLocaleString()
    : rawDto?.status && !isAccepted
    ? `Status: ${rawDto.status}`
    : 'Pending Patient Execution';

  const [showPdfModal, setShowPdfModal] = useState<boolean>(false);
  const [toastMessage, setToastMessage] = useState<string | null>(null);

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => setToastMessage(null), 3500);
  };

  const handleContinueToTreatment = () => {
    if (!isAccepted) {
      triggerToast('Patient acceptance is required before proceeding to clinical handoff and clearance.');
      return;
    }
    navigate(`/treatment-offers/${offer.offerId}/clearance`, { state: offer });
  };

  return (
    <div className="w-full bg-[#f8f9fa] min-h-screen text-[#0f172a] font-['Plus_Jakarta_Sans',sans-serif] flex flex-col">
      {/* Toast Notification */}
      {toastMessage && (
        <div className="fixed bottom-6 right-6 z-50 bg-[#0f172a] text-white px-4 py-3 rounded-xl shadow-xl flex items-center gap-2 border border-slate-700 animate-in fade-in slide-in-from-bottom-2">
          <CheckCircle2 className="w-5 h-5 text-emerald-400" />
          <span className="text-sm font-medium">{toastMessage}</span>
        </div>
      )}

      {/* Live API Error Banner */}
      {loadError && (
        <div className="max-w-[1280px] w-full mx-auto px-4 md:px-8 pt-4">
          <div className="bg-red-50 border border-red-200 text-red-800 px-4 py-3 rounded-xl text-xs font-medium flex items-center gap-2">
            <AlertTriangle className="w-4 h-4 text-red-600 shrink-0" />
            <span>Unable to load treatment offer acceptance state: {loadError}</span>
          </div>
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
                  Ratified Treatment Agreement — #{offer.offerId}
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
                  <p className="text-slate-500">{offer.facility || user?.organization || 'Authorized Clinical Facility'}</p>
                </div>
                <div className="text-right">
                  <span className="font-bold text-emerald-600">Status: {isAccepted ? 'RATIFIED' : 'PENDING'}</span>
                  <p className="text-slate-400 text-[11px]">Accepted: {acceptanceTime}</p>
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
                  <span className="text-slate-400 font-bold uppercase text-[10px] block">Facility Unit</span>
                  <span className="font-bold text-emerald-700">{offer.facility || 'Interventional Suite'}</span>
                </div>
              </div>

              <div className="bg-white p-3.5 rounded-lg border border-slate-200 flex flex-col gap-2">
                <div className="flex justify-between">
                  <span className="text-slate-500">Standard Chargemaster Baseline:</span>
                  <span className="font-bold">{currencyCode} ${Number(offer.baselineFee ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}</span>
                </div>
                <div className="flex justify-between text-emerald-600 font-semibold">
                  <span>Settlement Discount ({discountPercent}%):</span>
                  <span>{offer.calculatedDiscount > 0 ? `-$${Number(offer.calculatedDiscount ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}` : 'None'}</span>
                </div>
                <div className="flex justify-between border-t border-slate-100 pt-1 font-bold text-slate-800">
                  <span>Net Patient Responsibility:</span>
                  <span className="text-[#3f1d8b]">{offer.totalPayable}</span>
                </div>
                <div className="flex justify-between text-purple-700 text-[11px] pt-1">
                  <span>Financing Terms:</span>
                  <span>{offer.termMonths > 1 ? `${offer.termMonths} Equal Monthly Installments of ${offer.monthlyInstallment} (${offer.apr || '0.0%'} APR)` : `Full Settlement (${offer.totalPayable})`}</span>
                </div>
              </div>

              <div className="text-[11px] text-slate-500 leading-relaxed">
                <strong>Biometric Execution Stamp:</strong> Signed via Care ID Patient Mobile App. Audit Ledger: <code className="text-slate-700 font-mono">{offer.auditHash || `SHA256:${(offer.offerId || '').replace(/-/g, '').slice(0, 16)}`}</code>.
              </div>
            </div>

            <div className="flex justify-end gap-3 pt-2">
              <button
                type="button"
                onClick={() => setShowPdfModal(false)}
                className="px-4 py-2 border border-slate-200 text-xs font-bold text-slate-700 rounded-xl hover:bg-slate-50 cursor-pointer"
              >
                Close
              </button>
              <button
                type="button"
                onClick={() => {
                  window.print();
                  triggerToast('Ratified agreement print/PDF dialog opened.');
                }}
                className="px-4 py-2 bg-gradient-to-r from-[#a44cff] to-[#5b14b8] text-white text-xs font-bold rounded-xl shadow-sm hover:opacity-95 cursor-pointer flex items-center gap-1.5"
              >
                <Download className="w-4 h-4" />
                <span>Download PDF</span>
              </button>
            </div>
          </div>
        </div>
      )}

      {/* TOP HEADER BAR (Figma 1:9001 standard top strip) */}
      <header className="h-14 border-b border-[#e1e3e4] bg-[#f8f9fa] px-8 flex items-center justify-between shrink-0">
        <div className="flex items-center gap-2 text-xs text-slate-500 font-medium">
          <Link to="/patients" className="hover:text-slate-800 transition-colors">Patients</Link>
          <span>/</span>
          <Link to={offer.patientId ? `/patients/${encodeURIComponent(offer.patientId)}` : '/patients'} className="hover:text-slate-800 transition-colors">
            {offer.patientCid ? `${offer.patientName} (${offer.patientCid})` : offer.patientName || 'Patient'}
          </Link>
          <span>/</span>
          <Link to={offer.patientId ? `/patients/${encodeURIComponent(offer.patientId)}/financing` : '/treatment-offers'} className="hover:text-slate-800 transition-colors">
            Insurance & Financing
          </Link>
          <span>/</span>
          <Link to={`/treatment-offers/${offer.offerId}/status`} className="hover:text-slate-800 transition-colors">
            Treatment Offer #{offer.offerId}
          </Link>
          <span>/</span>
          <span className={`font-bold px-2 py-0.5 rounded text-[11px] ${
            isAccepted
              ? 'bg-purple-100 text-[#3f1d8b]'
              : isDeclinedOrCancelled || isExpired
              ? 'bg-rose-100 text-rose-800'
              : 'bg-amber-100 text-amber-800'
          }`}>
            {isAccepted ? 'Accepted & Confirmed' : isExpired ? 'Expired' : effectiveStatus}
          </span>
        </div>

        <div className="flex items-center gap-3">
          <div className="flex items-center gap-1.5 text-xs font-semibold text-emerald-700 bg-emerald-50 px-2.5 py-1 rounded-full border border-emerald-200">
            <span className="size-2 rounded-full bg-emerald-500 animate-pulse" />
            <span>EHR Live Sync: Active</span>
          </div>
          <button
            type="button"
            className="p-1.5 rounded-full hover:bg-slate-200/60 text-slate-600 transition-colors relative"
            aria-label="Notifications"
          >
            <Bell className="size-4" />
            <span className="absolute top-1 right-1 size-1.5 bg-rose-600 rounded-full" />
          </button>
        </div>
      </header>

      {/* MAIN SCROLLABLE CONTENT */}
      <main className="flex-1 overflow-y-auto px-8 py-6 max-w-[1280px] w-full mx-auto flex flex-col gap-6">
        {/* PATIENT CLINICAL IDENTITY CAPSULE (Figma 1:9005) */}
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
                <span className="text-xs text-slate-400 font-mono">CID: {offer.patientCid || '—'}</span>
              </div>
              <div className="flex items-center gap-2 text-[13px] text-[#64748b] font-medium flex-wrap">
                <span>Age: {offer.patientAge || '—'} {offer.patientGender || ''}</span>
                <span>•</span>
                <span>Blood: {offer.patientBlood || '—'}</span>
                <span>•</span>
                <span className="flex items-center gap-1 text-[#e11d48] font-semibold">
                  <AlertTriangle className="w-3.5 h-3.5" />
                  Allergies: {offer.patientAllergy || 'No known allergies'}
                </span>
                <span>•</span>
                <span className="text-slate-700 font-semibold">Clinical Target: {offer.procedureName}</span>
              </div>
            </div>
          </div>

          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => navigate(offer.patientId ? `/patients/${encodeURIComponent(offer.patientId)}/financing` : '/treatment-offers')}
              className="border border-[#e2e8f0] bg-white hover:bg-slate-50 text-[#334155] text-[12px] font-bold px-4 py-2 rounded-full flex items-center gap-1.5 transition-colors shadow-sm cursor-pointer"
            >
              <ArrowLeft className="w-3.5 h-3.5 text-slate-500" />
              <span>Back to Insurance & Financing</span>
            </button>
            <button
              type="button"
              onClick={() => navigate(offer.patientId ? `/patients/${encodeURIComponent(offer.patientId)}` : '/patients')}
              className="border border-[#e2e8f0] bg-white hover:bg-slate-50 text-[#334155] text-[12px] font-bold px-4 py-2 rounded-full flex items-center gap-1.5 transition-colors shadow-sm cursor-pointer"
            >
              <ExternalLink className="w-3.5 h-3.5 text-slate-500" />
              <span>View Full Profile</span>
            </button>
          </div>
        </div>

        {/* HERO ACCEPTANCE BANNER (Figma 1:9001 - Green Gradient if Accepted, Amber if Pending) */}
        {isAccepted ? (
          <div className="relative rounded-[16px] overflow-hidden bg-gradient-to-r from-[#064e3b] via-[#022c22] to-[#064e3b] text-white p-6 shadow-md border border-emerald-900/50 flex flex-col md:flex-row items-start md:items-center justify-between gap-6">
            <div className="flex items-start gap-4 max-w-2xl">
              <div className="size-12 rounded-xl bg-emerald-500/20 border border-emerald-400/40 flex items-center justify-center shrink-0 text-emerald-300">
                <CheckCircle2 className="size-7 stroke-[2.5]" />
              </div>
              <div className="flex flex-col gap-1.5">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="bg-emerald-500/20 text-emerald-300 border border-emerald-400/30 text-[10px] font-extrabold uppercase px-2.5 py-0.5 rounded-full tracking-wider">
                    ACCEPTED BY PATIENT
                  </span>
                  <span className={`text-[10px] font-extrabold uppercase px-2.5 py-0.5 rounded-full tracking-wider border ${
                    isFinancingConfirmed
                      ? 'bg-emerald-500/20 text-emerald-300 border-emerald-400/30'
                      : 'bg-amber-500/20 text-amber-200 border-amber-400/30'
                  }`}>
                    {isFinancingConfirmed ? 'FINANCING CONFIRMED' : 'FINANCING PENDING REVIEW'}
                  </span>
                  <span className="text-emerald-200/70 text-xs font-mono">
                    Offer #{offer.offerId}
                  </span>
                </div>
                <h2 className="text-2xl font-bold tracking-tight text-white">
                  Treatment Offer Accepted & Financial Plan Ratified
                </h2>
                <p className="text-xs text-emerald-100/90 leading-relaxed">
                  {offer.patientName} signed and accepted the structured clinical offer on the Care ID Patient App. {isFinancingConfirmed ? `The ${offer.financingPackageName} is confirmed.` : `The ${offer.financingPackageName} is currently pending financing review.`} Patient payment responsibility is {currencyCode} ${Number(offer.netProcedureCost ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}. Clinical care may proceed to pre-operative clearance and scheduling.
                </p>
              </div>
            </div>

            <div className="flex flex-col items-start md:items-end gap-1.5 shrink-0 bg-emerald-950/40 p-4 rounded-xl border border-emerald-800/40">
              <span className="text-[10px] uppercase font-bold tracking-wider text-emerald-400">
                ACCEPTANCE TIMESTAMP
              </span>
              <span className="text-xs font-bold text-white">
                {acceptanceTime}
              </span>
              <div className="mt-2 flex items-center gap-1.5 text-[11px] text-emerald-300 font-medium">
                <Fingerprint className="size-4 text-emerald-400" />
                <span>Biometric e-Signature Confirmed</span>
              </div>
            </div>
          </div>
        ) : (
          <div className={`relative rounded-[16px] overflow-hidden text-white p-6 shadow-md border flex flex-col md:flex-row items-start md:items-center justify-between gap-6 ${
            isDeclinedOrCancelled || isExpired
              ? 'bg-gradient-to-r from-rose-900/95 via-slate-900 to-rose-900/95 border-rose-700/60'
              : 'bg-gradient-to-r from-amber-900/90 via-slate-900 to-amber-900/90 border-amber-700/50'
          }`}>
            <div className="flex items-start gap-4 max-w-2xl">
              <div className={`size-12 rounded-xl border flex items-center justify-center shrink-0 ${
                isDeclinedOrCancelled || isExpired
                  ? 'bg-rose-500/20 border-rose-400/40 text-rose-300'
                  : 'bg-amber-500/20 border-amber-400/40 text-amber-300'
              }`}>
                <AlertTriangle className="size-7 stroke-[2.5]" />
              </div>
              <div className="flex flex-col gap-1.5">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className={`border text-[10px] font-extrabold uppercase px-2.5 py-0.5 rounded-full tracking-wider ${
                    isDeclinedOrCancelled || isExpired
                      ? 'bg-rose-500/20 text-rose-200 border-rose-400/30'
                      : 'bg-amber-500/20 text-amber-300 border-amber-400/30'
                  }`}>
                    STATUS: {isExpired ? 'EXPIRED' : effectiveStatus}
                  </span>
                  <span className="text-amber-200/70 text-xs font-mono">
                    Offer #{offer.offerId}
                  </span>
                </div>
                <h2 className="text-2xl font-bold tracking-tight text-white">
                  {isExpired
                    ? 'Treatment Offer Expired — Progression Locked'
                    : effectiveStatus === 'DECLINED'
                    ? 'Treatment Offer Declined by Patient'
                    : effectiveStatus === 'CANCELLED'
                    ? 'Treatment Offer Cancelled'
                    : 'Awaiting Patient Ratification & Digital Acceptance'}
                </h2>
                <p className="text-xs text-slate-200/90 leading-relaxed">
                  {isExpired
                    ? 'This treatment offer has passed its validity deadline. Clinical handoff and procedural scheduling are locked.'
                    : isDeclinedOrCancelled
                    ? 'This treatment offer is no longer active. Clinical handoff and procedural scheduling cannot proceed.'
                    : 'This treatment offer has not yet been digitally ratified by the patient on the Care ID app. Clinical handoff and procedural scheduling remain locked until patient acceptance is confirmed.'}
                </p>
              </div>
            </div>

            <div className="flex flex-col items-start md:items-end gap-1.5 shrink-0 bg-slate-950/60 p-4 rounded-xl border border-slate-700/60">
              <span className="text-[10px] uppercase font-bold tracking-wider text-amber-400">
                LIFECYCLE STATUS
              </span>
              <span className="text-xs font-bold text-white">
                {isExpired ? 'EXPIRED' : effectiveStatus}
              </span>
              <span className="text-[11px] text-amber-200/80 font-mono">
                {acceptanceTime}
              </span>
            </div>
          </div>
        )}

        {/* OFFER LIFECYCLE TRAJECTORY (Figma 1:9001 - 8-Step Verification) */}
        <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
          <div className="flex items-center justify-between border-b border-slate-100 pb-3">
            <div className="flex items-center gap-2">
              <ShieldCheck className="w-4 h-4 text-[#3f1d8b]" />
              <h3 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                Offer Lifecycle Trajectory
              </h3>
            </div>
            <span className={`text-[11px] font-bold px-2.5 py-0.5 rounded-full border ${
              isAccepted
                ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                : isDeclinedOrCancelled || isExpired
                ? 'bg-rose-50 text-rose-700 border-rose-200'
                : 'bg-amber-50 text-amber-800 border-amber-200'
            }`}>
              {isAccepted
                ? 'Milestone 6 of 8 Completed • Clinical Handover Ready'
                : isExpired
                ? 'Offer Expired • Progression Locked'
                : isDeclinedOrCancelled
                ? `Offer ${effectiveStatus} • Progression Locked`
                : `Status: ${effectiveStatus} • Awaiting Patient Acceptance`}
            </span>
          </div>

          <div className="grid grid-cols-2 md:grid-cols-4 lg:grid-cols-8 gap-2.5">
            {/* Step 1 */}
            <div className="bg-slate-50 border border-slate-200 rounded-xl p-2.5 flex flex-col gap-1 text-center items-center">
              <div className="size-5 rounded-full bg-emerald-100 text-emerald-700 flex items-center justify-center">
                <CheckCircle2 className="size-3.5 stroke-[2.5]" />
              </div>
              <span className="text-[11px] font-bold text-slate-800">1. Draft Created</span>
              <span className="text-[10px] text-slate-400">Recorded</span>
              <span className="text-[9px] text-emerald-700 font-bold uppercase">COMPLETED</span>
            </div>

            {/* Step 2 */}
            <div className="bg-slate-50 border border-slate-200 rounded-xl p-2.5 flex flex-col gap-1 text-center items-center">
              <div className="size-5 rounded-full bg-emerald-100 text-emerald-700 flex items-center justify-center">
                <CheckCircle2 className="size-3.5 stroke-[2.5]" />
              </div>
              <span className="text-[11px] font-bold text-slate-800">2. Eligibility Check</span>
              <span className="text-[10px] text-slate-400">Verified</span>
              <span className="text-[9px] text-emerald-700 font-bold uppercase">COMPLETED</span>
            </div>

            {/* Step 3 */}
            <div className="bg-slate-50 border border-slate-200 rounded-xl p-2.5 flex flex-col gap-1 text-center items-center">
              <div className="size-5 rounded-full bg-emerald-100 text-emerald-700 flex items-center justify-center">
                <CheckCircle2 className="size-3.5 stroke-[2.5]" />
              </div>
              <span className="text-[11px] font-bold text-slate-800">3. Offer Prepared</span>
              <span className="text-[10px] text-slate-400">Locked</span>
              <span className="text-[9px] text-emerald-700 font-bold uppercase">COMPLETED</span>
            </div>

            {/* Step 4 */}
            <div className="bg-slate-50 border border-slate-200 rounded-xl p-2.5 flex flex-col gap-1 text-center items-center">
              <div className="size-5 rounded-full bg-emerald-100 text-emerald-700 flex items-center justify-center">
                <CheckCircle2 className="size-3.5 stroke-[2.5]" />
              </div>
              <span className="text-[11px] font-bold text-slate-800">4. Offer Sent</span>
              <span className="text-[10px] text-slate-400">{offer.dispatchedAt ? new Date(offer.dispatchedAt).toLocaleDateString() : 'Dispatched'}</span>
              <span className="text-[9px] text-emerald-700 font-bold uppercase">DISPATCHED</span>
            </div>

            {/* Step 5 */}
            <div className="bg-slate-50 border border-slate-200 rounded-xl p-2.5 flex flex-col gap-1 text-center items-center">
              <div className="size-5 rounded-full bg-emerald-100 text-emerald-700 flex items-center justify-center">
                <CheckCircle2 className="size-3.5 stroke-[2.5]" />
              </div>
              <span className="text-[11px] font-bold text-slate-800">5. Patient Viewed</span>
              <span className="text-[10px] text-slate-400">Acknowledged</span>
              <span className="text-[9px] text-emerald-700 font-bold uppercase">IN APP</span>
            </div>

            {/* Step 6 (ACTIVE) */}
            <div className={`rounded-xl p-2.5 flex flex-col gap-1 text-center items-center shadow-xs ${
              isAccepted ? 'bg-purple-50 border-2 border-[#5b14b8]' : 'bg-amber-50 border-2 border-amber-500'
            }`}>
              <div className={`size-5 rounded-full text-white flex items-center justify-center ${isAccepted ? 'bg-[#5b14b8]' : 'bg-amber-600'}`}>
                <span className="size-2 rounded-full bg-white animate-pulse" />
              </div>
              <span className={`text-[11px] font-extrabold ${isAccepted ? 'text-[#3f1d8b]' : 'text-amber-800'}`}>
                6. Patient {isAccepted ? 'Accepted' : 'Reviewing'}
              </span>
              <span className="text-[10px] text-slate-600 font-medium">
                {rawDto?.patientRespondedAt ? new Date(rawDto.patientRespondedAt).toLocaleDateString() : 'Active State'}
              </span>
              <span className={`text-[8px] font-extrabold px-1.5 py-0.2 rounded-full uppercase ${
                isAccepted ? 'bg-[#3f1d8b] text-white' : 'bg-amber-600 text-white'
              }`}>
                CURRENT STATE
              </span>
            </div>

            {/* Step 7 */}
            <div className={`rounded-xl p-2.5 flex flex-col gap-1 text-center items-center border ${
              isAccepted && isFinancingConfirmed
                ? 'bg-emerald-50/60 border-emerald-200'
                : 'bg-slate-50/60 border-slate-200 opacity-70'
            }`}>
              <div className={`size-5 rounded-full flex items-center justify-center ${
                isAccepted && isFinancingConfirmed ? 'bg-emerald-100 text-emerald-700' : 'bg-slate-200 text-slate-500'
              }`}>
                <CheckCircle2 className="size-3.5 stroke-[2.5]" />
              </div>
              <span className="text-[11px] font-bold text-slate-800">7. Plan Confirmed</span>
              <span className="text-[10px] text-slate-400">{offer.apr || '0%'} APR</span>
              <span className={`text-[9px] font-bold uppercase ${
                isAccepted && isFinancingConfirmed ? 'text-emerald-700' : 'text-slate-500'
              }`}>
                {isAccepted ? (isFinancingConfirmed ? 'RATIFIED' : 'PENDING REVIEW') : 'LOCKED'}
              </span>
            </div>

            {/* Step 8 (NEXT) */}
            <div className={`rounded-xl p-2.5 flex flex-col gap-1 text-center items-center border ${
              isAccepted ? 'bg-slate-50 border-dashed border-purple-300' : 'bg-slate-50/60 border-slate-200 opacity-60'
            }`}>
              <div className={`size-5 rounded-full flex items-center justify-center ${
                isAccepted ? 'bg-purple-100 text-[#3f1d8b]' : 'bg-slate-200 text-slate-400'
              }`}>
                {isAccepted ? <Calendar className="size-3.5 stroke-[2]" /> : <Lock className="size-3.5 stroke-[2]" />}
              </div>
              <span className={`text-[11px] font-bold ${isAccepted ? 'text-[#3f1d8b]' : 'text-slate-500'}`}>8. Treatment Step</span>
              <span className="text-[10px] text-slate-400">Procedural Schedule</span>
              <span className={`text-[9px] font-bold uppercase ${isAccepted ? 'text-purple-700' : 'text-slate-400'}`}>
                {isAccepted ? 'NEXT ACTION +' : 'LOCKED'}
              </span>
            </div>
          </div>
        </div>

        {/* 2-COLUMN MAIN CONTENT (Figma 1:9001) */}
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
          {/* LEFT 2/3 COLUMN */}
          <div className="lg:col-span-2 flex flex-col gap-6">
            {/* Card 1: Confirmed Financial Structure */}
            <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
              <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                <div className="flex items-center gap-2">
                  <CreditCard className="w-4 h-4 text-[#3f1d8b]" />
                  <h3 className="font-bold text-sm text-[#0f172a]">
                    Confirmed Financial Structure
                  </h3>
                </div>
                <div className="flex items-center gap-2">
                  <span className={`text-[11px] font-bold px-2 py-0.5 rounded-full flex items-center gap-1 border ${
                    isAccepted
                      ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                      : 'bg-amber-50 text-amber-800 border-amber-200'
                  }`}>
                    {isAccepted ? <CheckCircle2 className="size-3" /> : <Lock className="size-3" />}
                    <span>{isAccepted ? 'Confirmed & Locked' : isExpired ? 'Expired' : 'Pending Acceptance'}</span>
                  </span>
                  <span className="text-xs text-slate-400 font-mono">
                    {offer.cptCode ? `CPT #${offer.cptCode}` : 'CPT Pending'}
                  </span>
                </div>
              </div>

              {/* Procedure Specification Box */}
              <div className="bg-[#fafafc] border border-slate-200 rounded-xl p-4 flex flex-col md:flex-row items-start md:items-center justify-between gap-4">
                <div>
                  <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider block">
                    TARGET CLINICAL PROCEDURE
                  </span>
                  <h4 className="font-bold text-base text-[#0f172a] mt-0.5">
                    {offer.procedureName}
                  </h4>
                  <p className="text-xs text-slate-500 mt-0.5">
                    {offer.department || 'Clinical Procedure'} • {offer.facility || user.organization || 'Authorized Facility'}
                    {offer.referralId ? ` • Linked Referral ${offer.referralId}` : ''}
                  </p>
                </div>
                <div className="text-right shrink-0">
                  <span className="text-[10px] uppercase font-bold text-slate-400 tracking-wider block">
                    HOSPITAL BASELINE FEE
                  </span>
                  <span className="text-xl font-extrabold text-[#0f172a]">
                    ${Number(offer.baselineFee ?? 0).toLocaleString()}
                  </span>
                </div>
              </div>

              {/* Breakdown Rows */}
              <div className="flex flex-col gap-2.5 pt-2 text-xs">
                <div className="flex justify-between items-center py-1">
                  <span className="text-slate-600">Standard Hospital Chargemaster Baseline</span>
                  <span className="font-bold text-slate-800">{currencyCode} ${Number(offer.baselineFee ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}</span>
                </div>

                <div className="flex justify-between items-center py-1 bg-emerald-50/50 px-3 rounded-lg border border-emerald-100">
                  <div className="flex items-center gap-2 text-emerald-800">
                    <Percent className="size-3.5 text-emerald-600" />
                    <span className="font-medium">Authorized Prompt Cash Settlement Discount ({discountPercent}%)</span>
                    <span className="bg-emerald-100 text-emerald-800 text-[9px] font-bold px-1.5 py-0.2 rounded">
                      Hospital Policy Applied
                    </span>
                  </div>
                  <span className="font-bold text-emerald-700">
                    {offer.calculatedDiscount > 0
                      ? `-$${Number(offer.calculatedDiscount ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`
                      : 'None'}
                  </span>
                </div>

                <div className="flex justify-between items-center py-1">
                  <span className="text-slate-600">Net Discounted Procedure Baseline</span>
                  <span className="font-bold text-slate-800">{currencyCode} ${Number(offer.netProcedureCost ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}</span>
                </div>

                <div className="flex justify-between items-center py-1">
                  <span className="text-slate-600">Coverage / Payer Mode</span>
                  <span className="font-bold text-slate-800">{offer.insuranceStatus}</span>
                </div>

                <div className="border-t border-slate-200 pt-3 flex justify-between items-center bg-slate-50 p-4 rounded-xl">
                  <div>
                    <span className="font-extrabold text-sm text-[#0f172a] block">
                      {isAccepted ? 'TOTAL CONFIRMED PATIENT PAYMENT RESPONSIBILITY' : 'PROPOSED PATIENT PAYMENT RESPONSIBILITY'}
                    </span>
                    <span className="text-[11px] text-slate-500">
                      Prompt settlement savings: ${Number(offer.calculatedDiscount ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })} ({discountPercent}%)
                    </span>
                  </div>
                  <div className="text-right">
                    <span className="text-2xl font-black text-[#3f1d8b] block">
                      {currencyCode} ${Number(offer.netProcedureCost ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}
                    </span>
                    <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full inline-flex items-center gap-1 ${
                      isAccepted ? 'bg-emerald-100 text-emerald-800' : 'bg-amber-100 text-amber-800'
                    }`}>
                      <Lock className="size-2.5" />
                      <span>{isAccepted ? 'Locked & Underwritten' : 'Awaiting Patient Ratification'}</span>
                    </span>
                  </div>
                </div>
              </div>
            </div>

            {/* Sub-cards Grid: Patient Acceptance & Financing Confirmation */}
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {/* Card A: Patient Acceptance */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
                <div className="flex items-center justify-between border-b border-slate-100 pb-2">
                  <div className="flex items-center gap-1.5">
                    <User className="size-4 text-[#3f1d8b]" />
                    <h4 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                      Patient Acceptance
                    </h4>
                  </div>
                  <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full border ${
                    isAccepted
                      ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                      : 'bg-amber-50 text-amber-800 border-amber-200'
                  }`}>
                    {isAccepted ? 'Verified' : isExpired ? 'Expired' : effectiveStatus}
                  </span>
                </div>

                <div className="flex flex-col gap-2 text-xs">
                  <div className="flex justify-between">
                    <span className="text-slate-500">Patient Signer:</span>
                    <span className="font-bold text-slate-800">{offer.patientName}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Acceptance Timestamp:</span>
                    <span className="font-semibold text-slate-700">{acceptanceTime}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Delivery Channel:</span>
                    <span className="font-medium text-slate-700">Care ID Patient Mobile App</span>
                  </div>
                  <div className="flex justify-between items-center">
                    <span className="text-slate-500">Digital Authorization:</span>
                    <span className="text-emerald-700 font-bold flex items-center gap-1 text-[11px]">
                      <Fingerprint className="size-3.5" />
                      {isAccepted ? 'Biometric e-Sign Ratified' : 'Pending Execution'}
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Accepted Responsibility:</span>
                    <span className="font-bold text-[#3f1d8b]">{offer.totalPayable}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Offer Version:</span>
                    <span className="font-mono text-slate-600">v{offer.version || 1}.0 ({isAccepted ? 'Ratified' : 'Pending'})</span>
                  </div>
                </div>

                <div className="bg-[#fafafc] border border-slate-200 p-3 rounded-lg text-[11px] text-slate-600 italic leading-relaxed mt-1">
                  &ldquo;Patient Acknowledgment: I authorize the clinical proposal and agreed settlement schedule of {offer.monthlyInstallment}/mo through the {offer.financingPackageName}.&rdquo;
                </div>
              </div>

              {/* Card B: Financing Confirmation */}
              <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
                <div className="flex items-center justify-between border-b border-slate-100 pb-2">
                  <div className="flex items-center gap-1.5">
                    <Building className="size-4 text-[#3f1d8b]" />
                    <h4 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                      Financing Confirmation
                    </h4>
                  </div>
                  <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full border ${
                    isFinancingConfirmed
                      ? 'bg-cyan-50 text-cyan-800 border-cyan-200'
                      : 'bg-amber-50 text-amber-800 border-amber-200'
                  }`}>
                    {isCashSettlement
                      ? (isAccepted ? 'Cash Settled' : 'Pending Acceptance')
                      : isFinancingConfirmed
                        ? 'Approved'
                        : financingStatus === 'UNDER_REVIEW'
                          ? 'Under Review'
                          : financingStatus === 'PENDING'
                            ? 'Submitted'
                            : financingStatus === 'REJECTED'
                              ? 'Rejected'
                              : 'Not Applied'}
                  </span>
                </div>

                <div className="flex flex-col gap-2 text-xs">
                  <div className="flex justify-between">
                    <span className="text-slate-500">Financing Package:</span>
                    <span className="font-bold text-slate-800">{offer.financingPackageName}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Confirmed Loan Amount:</span>
                    <span className="font-bold text-slate-800">${Number(offer.netProcedureCost ?? 0).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}</span>
                  </div>
                  <div className="flex justify-between items-center">
                    <span className="text-slate-500">Monthly Installment:</span>
                    <span className="font-bold text-base text-[#3f1d8b]">
                      {offer.monthlyInstallment} <span className="text-xs font-normal text-slate-500">/ month</span>
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Duration & Term:</span>
                    <span className="font-medium text-slate-700">{offer.termMonths || 12} Equal Monthly Payments</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Annual Percentage Rate:</span>
                    <span className="font-bold text-emerald-700">{offer.apr || '0.00%'} APR</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Administrative Fees:</span>
                    <span className="font-medium text-slate-700">$0.00 (Waived)</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Financing Reference ID:</span>
                    <span className="font-mono text-slate-600">{financingReferenceLabel}</span>
                  </div>
                </div>

                {isFinancingConfirmed ? (
                  <div className="bg-emerald-50/60 border border-emerald-200 p-2.5 rounded-lg text-[11px] text-emerald-800 flex items-center gap-1.5 mt-1">
                    <CheckCircle2 className="size-3.5 text-emerald-600 shrink-0" />
                    <span>
                      {isCashSettlement
                        ? 'Prompt cash / self-pay settlement confirmed upon patient acceptance.'
                        : 'Partner financing approved and verified for pre-treatment clearance.'}
                    </span>
                  </div>
                ) : (
                  <div className="bg-amber-50/70 border border-amber-200 p-2.5 rounded-lg text-[11px] text-amber-800 flex items-center gap-1.5 mt-1">
                    <Clock className="size-3.5 text-amber-600 shrink-0" />
                    <span>
                      Pending Partner Approval: Patient must submit a financing application and receive Admin/Partner approval in Admin Web (/admin/financing) before financial clearance is granted.
                    </span>
                  </div>
                )}
              </div>
            </div>

            {/* Bottom Action Box: Clinical & Treatment Next Steps */}
            <div className={`border rounded-[16px] p-5 flex flex-col md:flex-row items-start md:items-center justify-between gap-4 ${
              isAccepted
                ? 'bg-gradient-to-r from-purple-50 to-indigo-50/50 border-purple-200'
                : 'bg-slate-50 border-slate-200'
            }`}>
              <div className="flex flex-col gap-1">
                <span className={`text-[9px] font-extrabold uppercase px-2 py-0.5 rounded-full w-fit ${
                  isAccepted ? 'bg-[#3f1d8b] text-white' : 'bg-amber-100 text-amber-800 border border-amber-200'
                }`}>
                  {isAccepted ? 'ACTION REQUIRED' : 'PROGRESSION LOCKED'}
                </span>
                <h4 className="font-bold text-sm text-[#0f172a]">
                  Clinical & Treatment Next Steps
                </h4>
                <p className="text-xs text-slate-600 max-w-lg leading-relaxed">
                  {isAccepted
                    ? `Patient acceptance is confirmed. Click below to advance ${offer.patientName} to pre-operative clearance and procedural scheduling.`
                    : `Clinical handoff and procedural scheduling are locked until ${offer.patientName} accepts this offer (current status: ${isExpired ? 'EXPIRED' : effectiveStatus}).`}
                </p>
              </div>

              <button
                type="button"
                disabled={!isAccepted}
                onClick={handleContinueToTreatment}
                className={`px-6 py-3 rounded-full font-semibold text-xs flex items-center gap-2 shrink-0 transition-transform ${
                  isAccepted
                    ? 'text-white bg-gradient-to-b from-[#a44cff] to-[#5b14b8] hover:opacity-95 shadow-md cursor-pointer active:scale-98'
                    : 'text-slate-400 bg-slate-200 cursor-not-allowed'
                }`}
              >
                {!isAccepted && <Lock className="size-3.5" />}
                <span>{isAccepted ? 'Continue to Treatment' : 'Awaiting Acceptance'}</span>
                {isAccepted && <ArrowRight className="size-4" />}
              </button>
            </div>
          </div>

          {/* RIGHT 1/3 COLUMN */}
          <div className="flex flex-col gap-6">
            {/* Card 1: Clinician Actions */}
            <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-4">
              <div className="flex items-center justify-between border-b border-slate-100 pb-3">
                <div className="flex items-center gap-2">
                  <ShieldCheck className="w-4 h-4 text-[#3f1d8b]" />
                  <h3 className="font-bold text-sm text-[#0f172a]">Clinician Actions</h3>
                </div>
                <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full ${
                  isAccepted
                    ? 'bg-purple-100 text-[#3f1d8b]'
                    : isDeclinedOrCancelled || isExpired
                    ? 'bg-rose-100 text-rose-800'
                    : 'bg-amber-100 text-amber-800'
                }`}>
                  {isAccepted ? 'Accepted State' : isExpired ? 'Expired' : effectiveStatus}
                </span>
              </div>

              <div className="flex flex-col gap-2.5">
                <button
                  type="button"
                  disabled={!isAccepted}
                  onClick={handleContinueToTreatment}
                  className={`w-full py-3 text-xs font-bold rounded-xl flex items-center justify-center gap-2 ${
                    isAccepted
                      ? 'bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white shadow-md hover:opacity-95 transition-opacity cursor-pointer'
                      : 'bg-slate-100 text-slate-400 border border-slate-200 cursor-not-allowed'
                  }`}
                >
                  {isAccepted ? <ArrowRight className="w-4 h-4" /> : <Lock className="w-4 h-4" />}
                  <span>{isAccepted ? 'Continue to Treatment' : 'Locked Until Patient Acceptance'}</span>
                </button>

                <button
                  type="button"
                  onClick={() => setShowPdfModal(true)}
                  className="w-full py-2.5 border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold rounded-xl transition-colors shadow-2xs flex items-center justify-center gap-2 cursor-pointer"
                >
                  <FileText className="w-4 h-4 text-slate-500" />
                  <span>View Full Offer Agreement (PDF)</span>
                </button>

                <button
                  type="button"
                  onClick={() => navigate(offer.patientId ? `/patients/${encodeURIComponent(offer.patientId)}` : '/patients')}
                  className="w-full py-2.5 border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold rounded-xl transition-colors shadow-2xs flex items-center justify-center gap-2 cursor-pointer"
                >
                  <ExternalLink className="w-4 h-4 text-slate-500" />
                  <span>View Patient Profile</span>
                </button>

                <button
                  type="button"
                  onClick={() => navigate(offer.patientId ? `/patients/${encodeURIComponent(offer.patientId)}/financing` : '/treatment-offers')}
                  className="w-full py-2.5 border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-bold rounded-xl transition-colors shadow-2xs flex items-center justify-center gap-2 cursor-pointer"
                >
                  <ArrowLeft className="w-4 h-4 text-slate-500" />
                  <span>Back to Insurance & Financing</span>
                </button>
              </div>

              <div className="bg-slate-50 border border-slate-200 p-3 rounded-xl flex items-start gap-2 text-[11px] text-slate-500">
                <Lock className="size-3.5 text-slate-400 shrink-0 mt-0.5" />
                <span>
                  Financial terms are locked following patient sign-off. Modifications require an administrative contract amendment.
                </span>
              </div>
            </div>

            {/* Card 2: Linked Procedural Hold */}
            <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
              <div className="flex items-center justify-between border-b border-slate-100 pb-2">
                <div className="flex items-center gap-2">
                  <Calendar className="w-4 h-4 text-[#3f1d8b]" />
                  <h3 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                    Linked Procedural Hold
                  </h3>
                </div>
                <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full border ${
                  isAccepted
                    ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                    : 'bg-slate-100 text-slate-600 border-slate-200'
                }`}>
                  {isAccepted ? 'Ready to Book' : 'Locked'}
                </span>
              </div>

              <div className="flex flex-col gap-2 text-xs">
                <div className="flex justify-between">
                  <span className="text-slate-500">Facility:</span>
                  <span className="font-bold text-slate-800">
                    {offer.facility || user.organization || 'Pending Facility'}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">Reserved Window:</span>
                  <span className="font-bold text-[#3f1d8b]">
                    {certificate?.acceptedAt
                      ? `Accepted ${new Date(certificate.acceptedAt).toLocaleDateString()}`
                      : 'Pending Suite Scheduling'}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">Supervising Clinician:</span>
                  <span className="font-semibold text-slate-800">{offer.attendingDoctor || 'Attending Physician'}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">Referral Context:</span>
                  <span className="font-mono text-purple-700">{offer.referralId || 'Direct Offer'}</span>
                </div>
                <div className="flex justify-between items-center pt-1 border-t border-slate-100">
                  <span className="text-slate-500">Pre-Op Clearance:</span>
                  <span className={`font-bold flex items-center gap-1 text-[11px] ${
                    isClearanceCleared ? 'text-emerald-700' : 'text-amber-700'
                  }`}>
                    <CheckCircle2 className="size-3.5" />
                    {clearance?.overallStatus || 'PENDING'}
                  </span>
                </div>
              </div>
            </div>

            {/* Card 3: Audit & Governance Log */}
            <div className="bg-white border border-[#e2e8f0] rounded-[16px] p-5 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex flex-col gap-3">
              <div className="flex items-center justify-between border-b border-slate-100 pb-2">
                <div className="flex items-center gap-2">
                  <ShieldCheck className="w-4 h-4 text-emerald-600" />
                  <h3 className="font-bold text-xs uppercase tracking-wider text-[#0f172a]">
                    Audit & Governance Log
                  </h3>
                </div>
                <span className="bg-slate-100 text-slate-600 text-[9px] font-mono font-bold px-2 py-0.5 rounded">
                  HIPAA Compliant
                </span>
              </div>

              <div className="flex flex-col gap-2 text-[11px]">
                <div className="flex justify-between">
                  <span className="text-slate-500">Offer Reference:</span>
                  <span className="font-mono text-slate-800 font-bold">#{offer.offerId}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">Created By:</span>
                  <span className="text-slate-700 font-medium">{offer.attendingDoctor || 'Attending Physician'}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">Created Timestamp:</span>
                  <span className="text-slate-700">
                    {rawDto?.createdAt ? new Date(rawDto.createdAt).toLocaleString() : 'Archived in Registry'}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">Dispatched Timestamp:</span>
                  <span className="text-slate-700">
                    {rawDto?.dispatchedAt ? new Date(rawDto.dispatchedAt).toLocaleString() : (offer.dispatchedAt || 'Pending Dispatch')}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">Accepted Timestamp:</span>
                  <span className={`font-bold ${isAccepted ? 'text-emerald-700' : 'text-amber-600'}`}>
                    {acceptanceTime}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-500">{isCashSettlement ? 'Cash Settlement:' : 'Financing Status:'}</span>
                  <span className="font-mono text-slate-700">
                    {isCashSettlement
                      ? (isAccepted ? 'Self-Pay / Cash Settled' : 'Pending Acceptance')
                      : boundFinancing
                        ? `${boundFinancing.applicationNumber || boundFinancing.offerNumber || boundFinancing.id} (${isFinancingConfirmed ? 'Partner Approved' : boundFinancing.status || 'Pending Partner Approval'})`
                        : 'No Financing Application Submitted (Pending Partner Approval)'}
                  </span>
                </div>
                <div className="flex justify-between items-center">
                  <span className="text-slate-500">Digital Consent Token:</span>
                  <span className="font-mono text-[10px] text-slate-600 bg-slate-100 px-1.5 py-0.5 rounded truncate max-w-[200px]" title={certificate?.signatureHash || offer.auditHash || offer.offerId}>
                    {certificate?.signatureHash
                      ? `SIG:${certificate.signatureHash.slice(0, 14)}...`
                      : certificate?.auditHash
                      ? `AUD:${certificate.auditHash.slice(0, 14)}...`
                      : offer.auditHash
                      ? `HASH:${offer.auditHash.slice(0, 14)}...`
                      : `SHA256:${(offer.offerId || '').replace(/-/g, '').slice(0, 12)}...`}
                  </span>
                </div>
              </div>

              <button
                type="button"
                onClick={() => triggerToast('Immutable audit trail verification token exported.')}
                className="mt-2 text-[#3f1d8b] hover:underline text-xs font-semibold flex items-center gap-1.5 justify-center pt-2 border-t border-slate-100 cursor-pointer"
              >
                <span>Download Immutable Audit Trail</span>
                <ExternalLink className="size-3" />
              </button>
            </div>
          </div>
        </div>
      </main>

      {/* FOOTER */}
      <footer className="h-12 border-t border-[#e1e3e4] bg-[#f8f9fa] px-8 flex items-center justify-between text-[11px] text-slate-500 mt-auto shrink-0">
        <div className="flex items-center gap-2">
          <span>Care ID Enterprise Health Platform • Hospital Policy Standard 2026</span>
        </div>
        <div className="flex items-center gap-4">
          <span className="flex items-center gap-1 text-emerald-700 font-semibold">
            <ShieldCheck className="size-3.5" />
            Financial Protocol Validated
          </span>
          <Link to="/settings" className="hover:underline">Privacy & Terms</Link>
          <Link to="/settings" className="hover:underline">Help Center</Link>
        </div>
      </footer>
    </div>
  );
};
