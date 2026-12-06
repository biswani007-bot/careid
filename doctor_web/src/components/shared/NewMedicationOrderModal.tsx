import React, { useState, useEffect, useRef } from 'react';
import {
  Pill,
  X,
  AlertCircle,
  AlertTriangle,
  Loader2,
  CheckCircle2,
  User,
  Phone,
  ShieldCheck,
  ShieldAlert,
  Save,
} from 'lucide-react';
import {
  prescriptionService,
  CreatePrescriptionPayload,
  BackendPrescription,
} from '@/services/prescriptionService';
import { requireCompletedScreening, validateScreeningSubject } from '@/utils/prescriptionScreening';

function createIdempotencyKey(): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return crypto.randomUUID();
  }
  return `rx-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
}

export interface PrescribingPatientTarget {
  id: string;
  patientProfileId?: string;
  bookingAccountId?: string;
  familyMemberId?: string | null;
  recipientType?: 'SELF' | 'FAMILY_MEMBER';
  clinicalSubjectType?: 'SELF' | 'FAMILY_MEMBER';
  clinicalSubjectId?: string;
  relationship?: string | null;
  bookingUserName?: string;
  fullName: string;
  patientNumber?: string;
  phone?: string | null;
  knownAllergies?: string[];
  dateOfBirth?: string | null;
  gender?: string | null;
}

interface NewMedicationOrderModalProps {
  isOpen: boolean;
  onClose: () => void;
  patient: PrescribingPatientTarget | null;
  doctorDisplayName?: string;
  facilityName?: string;
  appointmentId?: string | null;
  encounterId?: string | null;
  onSuccess: (created: BackendPrescription) => void;
}

export const NewMedicationOrderModal: React.FC<NewMedicationOrderModalProps> = ({
  isOpen,
  onClose,
  patient,
  doctorDisplayName = 'Attending Physician',
  facilityName,
  appointmentId,
  encounterId,
  onSuccess,
}) => {
  const [medication, setMedication] = useState('');
  const [dosage, setDosage] = useState('');
  const [frequency, setFrequency] = useState('Once daily');
  const [duration, setDuration] = useState('30 days');
  const [indication, setIndication] = useState('');
  const [instructions, setInstructions] = useState('');
  const [pickupReminder, setPickupReminder] = useState(false);
  const [pickupReminderHours, setPickupReminderHours] = useState(2);
  const [isPatientConfirmed, setIsPatientConfirmed] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [isScreening, setIsScreening] = useState(false);
  const [screeningError, setScreeningError] = useState<string | null>(null);
  const [screeningResult, setScreeningResult] = useState<{
    signature: string;
    hasConflict: boolean;
    severity: string;
    screeningStatus: 'COMPLETE' | 'INCOMPLETE';
    missingData: string[];
    patientProfileId?: string;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    familyMemberId?: string | null;
    clinicalSubjectId?: string;
    interactions: Array<{ drugA: string; drugB: string; severity: string; clinicalDescription: string; recommendation: string }>;
    allergyAlerts: Array<{ drugName: string; allergyMatched: string; severity: string; reaction: string }>;
    duplicateTherapyAlerts: Array<{ drugA: string; drugB: string; therapeuticClass: string; warning: string }>;
  } | null>(null);
  const [idempotencyKey, setIdempotencyKey] = useState<string>(() => createIdempotencyKey());
  const submitting = useRef(false);
  const screeningRequestId = useRef(0);

  const targetSubjectKey = JSON.stringify([patient?.bookingAccountId, patient?.patientProfileId, patient?.id, patient?.familyMemberId, patient?.recipientType, patient?.clinicalSubjectType, patient?.clinicalSubjectId, appointmentId, encounterId, isOpen]);
  const currentSubjectKey = useRef(targetSubjectKey);
  currentSubjectKey.current = targetSubjectKey;
  useEffect(() => {
    if (isOpen) {
      setIdempotencyKey(createIdempotencyKey());
      setFormError(null);
      setIsPatientConfirmed(false);
      setScreeningResult(null);
      setScreeningError(null);
      setIsScreening(false);
      screeningRequestId.current += 1;
    }
  }, [isOpen, targetSubjectKey]);

  if (!isOpen || !patient) return null;

  const isFamilyMember = Boolean(
    patient.familyMemberId ||
      patient.recipientType === 'FAMILY_MEMBER' ||
      patient.clinicalSubjectType === 'FAMILY_MEMBER'
  );
  const resolvedFamilyMemberId = isFamilyMember ? patient.familyMemberId || null : null;
  const resolvedRecipientType: 'SELF' | 'FAMILY_MEMBER' = isFamilyMember
    ? 'FAMILY_MEMBER'
    : 'SELF';
  const resolvedBookingAccountId =
    patient.bookingAccountId ||
    patient.patientProfileId ||
    (!isFamilyMember ? patient.id : '');
  const resolvedClinicalSubjectId =
    patient.clinicalSubjectId || resolvedFamilyMemberId || resolvedBookingAccountId || patient.id;
  const submitTargetPatientId =
    resolvedBookingAccountId ||
    (resolvedFamilyMemberId ? `family:${resolvedFamilyMemberId}` : patient.id);

  const careId = patient.patientNumber || 'CAREID-PT';
  const hasDocumentedAllergies = Boolean(patient.knownAllergies && patient.knownAllergies.length > 0);
  const currentScreeningSignature = JSON.stringify([
    targetSubjectKey,
    medication.trim().toLowerCase(),
    dosage.trim().toLowerCase(),
    frequency.trim().toLowerCase(),
  ]);
  const activeScreening =
    screeningResult && screeningResult.signature === currentScreeningSignature
      ? screeningResult
      : null;

  const isCurrentScreeningApproved = (() => {
    if (!activeScreening) return false;
    try {
      const subject = {
        bookingAccountId: resolvedBookingAccountId,
        recipientType: resolvedRecipientType,
        familyMemberId: resolvedFamilyMemberId,
        clinicalSubjectId: resolvedClinicalSubjectId,
      };
      requireCompletedScreening(subject, activeScreening);
      return true;
    } catch {
      return false;
    }
  })();

  const buildOrderPayload = (statusOverride?: 'DRAFT'): CreatePrescriptionPayload => ({
    title: `Prescription for ${indication.trim()}`,
    medicationName: medication.trim(),
    dosage: dosage.trim(),
    frequency: frequency.trim(),
    duration: duration.trim() || undefined,
    indication: indication.trim(),
    instructions: instructions.trim() || undefined,
    facilityName: facilityName?.trim() || undefined,
    providerName: doctorDisplayName,
    pickupReminderEnabled: pickupReminder,
    pickupReminderHours: pickupReminder ? pickupReminderHours : undefined,
    appointmentId: appointmentId || undefined,
    encounterId: encounterId || undefined,
    recipientType: resolvedRecipientType,
    familyMemberId: resolvedFamilyMemberId,
    clinicalSubjectType: resolvedRecipientType,
    clinicalSubjectId: resolvedClinicalSubjectId,
    bookingAccountId: resolvedBookingAccountId || undefined,
    status: statusOverride,
    idempotencyKey: statusOverride === 'DRAFT' ? `${idempotencyKey}-draft` : idempotencyKey,
  });

  const handleRunScreening = async () => {
    if (isScreening || isSubmitting) return;
    setFormError(null);
    setScreeningError(null);

    if (!medication.trim()) {
      setScreeningError('Enter a medication name before running safety screening.');
      return;
    }

    const reqId = ++screeningRequestId.current;
    const subjectSnapshotKey = targetSubjectKey;
    const signatureSnapshot = currentScreeningSignature;
    setIsScreening(true);
    try {
      if (
        (patient.recipientType && patient.recipientType !== resolvedRecipientType) ||
        (patient.clinicalSubjectType && patient.clinicalSubjectType !== resolvedRecipientType) ||
        (patient.bookingAccountId &&
          patient.patientProfileId &&
          patient.bookingAccountId !== patient.patientProfileId)
      ) {
        throw new Error('Conflicting clinical subject identifiers.');
      }
      const subject = {
        bookingAccountId: resolvedBookingAccountId,
        recipientType: resolvedRecipientType,
        familyMemberId: resolvedFamilyMemberId,
        clinicalSubjectId: resolvedClinicalSubjectId,
      };
      validateScreeningSubject(subject);

      const screening = await prescriptionService.checkInteractions({
        ...subject,
        patientProfileId: subject.bookingAccountId,
        clinicalSubjectType: subject.recipientType,
        appointmentId,
        encounterId,
        medications: [
          {
            drugName: medication.trim(),
            dosage: dosage.trim() || undefined,
            frequency: frequency.trim() || undefined,
          },
        ],
      });

      if (
        reqId !== screeningRequestId.current ||
        currentSubjectKey.current !== subjectSnapshotKey
      ) {
        return;
      }

      setScreeningResult({
        ...screening,
        signature: signatureSnapshot,
      });
    } catch (err: unknown) {
      if (
        reqId !== screeningRequestId.current ||
        currentSubjectKey.current !== subjectSnapshotKey
      ) {
        return;
      }
      const msg =
        err instanceof Error ? err.message : 'Unable to complete clinical safety screening.';
      setScreeningError(msg);
      setScreeningResult(null);
    } finally {
      if (reqId === screeningRequestId.current) {
        setIsScreening(false);
      }
    }
  };

  const handleSaveDraft = async () => {
    if (submitting.current || isSubmitting) return;
    setFormError(null);

    if (!submitTargetPatientId) {
      setFormError('No valid patient record attached to this medication order.');
      return;
    }
    if (!medication.trim()) {
      setFormError('Please enter medication name.');
      return;
    }
    if (!dosage.trim()) {
      setFormError('Please enter dosage (e.g. 20mg, 500mg).');
      return;
    }
    if (!indication.trim()) {
      setFormError('Please enter clinical indication or diagnosis for this prescription.');
      return;
    }

    submitting.current = true;
    setIsSubmitting(true);
    try {
      const subject = {
        bookingAccountId: resolvedBookingAccountId,
        recipientType: resolvedRecipientType,
        familyMemberId: resolvedFamilyMemberId,
        clinicalSubjectId: resolvedClinicalSubjectId,
      };
      validateScreeningSubject(subject);
      const payload = buildOrderPayload('DRAFT');
      const result = await prescriptionService.createPrescription(
        subject.bookingAccountId,
        payload
      );
      setIdempotencyKey(createIdempotencyKey());
      onSuccess(result);
      onClose();
    } catch (err: unknown) {
      const errorMsg = err instanceof Error ? err.message : 'Failed to save draft prescription.';
      setFormError(errorMsg);
    } finally {
      submitting.current = false;
      setIsSubmitting(false);
    }
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (submitting.current) return;
    setFormError(null);

    if (!submitTargetPatientId) {
      setFormError('No valid patient record attached to this medication order.');
      return;
    }

    if (!medication.trim()) {
      setFormError('Please enter medication name.');
      return;
    }

    if (!dosage.trim()) {
      setFormError('Please enter dosage (e.g. 20mg, 500mg).');
      return;
    }

    if (!indication.trim()) {
      setFormError('Please enter clinical indication or diagnosis for this prescription.');
      return;
    }

    if (!isPatientConfirmed) {
      setFormError(`Please confirm that this prescription is intended for ${patient.fullName} (${careId}).`);
      return;
    }

    submitting.current = true;
    setIsSubmitting(true);
    try {
      if ((patient.recipientType && patient.recipientType !== resolvedRecipientType) ||
          (patient.clinicalSubjectType && patient.clinicalSubjectType !== resolvedRecipientType) ||
          (patient.bookingAccountId && patient.patientProfileId && patient.bookingAccountId !== patient.patientProfileId)) {
        throw new Error('Conflicting clinical subject identifiers.');
      }
      const subject = { bookingAccountId: resolvedBookingAccountId, recipientType: resolvedRecipientType, familyMemberId: resolvedFamilyMemberId, clinicalSubjectId: resolvedClinicalSubjectId };
      validateScreeningSubject(subject);
      const payload = buildOrderPayload();

      let screening = activeScreening;
      if (!screening) {
        const fetched = await prescriptionService.checkInteractions({
          ...subject, patientProfileId: subject.bookingAccountId, clinicalSubjectType: subject.recipientType,
          appointmentId, encounterId, medications: [{ drugName: payload.medicationName, dosage: payload.dosage, frequency: payload.frequency }],
        });
        screening = { ...fetched, signature: currentScreeningSignature };
        setScreeningResult(screening);
      }
      requireCompletedScreening(subject, screening);
      if (currentSubjectKey.current !== targetSubjectKey) throw new Error('Clinical subject changed during screening. Please review again.');
      const result = await prescriptionService.createPrescription(subject.bookingAccountId, payload);

      // Reset form and rotate idempotency key for any subsequent order
      setMedication('');
      setDosage('');
      setFrequency('Once daily');
      setDuration('30 days');
      setIndication('');
      setInstructions('');
      setPickupReminder(false);
      setPickupReminderHours(2);
      setIsPatientConfirmed(false);
      setIdempotencyKey(createIdempotencyKey());

      onSuccess(result);
      onClose();
    } catch (err: unknown) {
      const errorMsg = err instanceof Error ? err.message : 'Failed to issue medication order.';
      setFormError(errorMsg);
    } finally {
      submitting.current = false;
      setIsSubmitting(false);
    }
  };

  return (
    <div
      data-testid="new-medication-order-modal"
      className="fixed inset-0 z-50 bg-slate-900/60 backdrop-blur-xs flex items-center justify-center p-4 animate-in fade-in"
      role="dialog"
      aria-labelledby="new-entry-title"
      aria-modal="true"
    >
      <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl space-y-4 border border-slate-200 animate-in zoom-in-95 max-h-[90vh] overflow-y-auto">
        {/* Header */}
        <div className="flex items-start justify-between border-b border-slate-100 pb-3">
          <div className="flex items-center gap-2.5 text-[#5b14b8]">
            <div className="p-2 rounded-xl bg-[#5b14b8]/10 text-[#5b14b8]">
              <Pill className="size-5" />
            </div>
            <div>
              <h3 id="new-entry-title" className="text-base font-bold text-slate-900">
                New Medication Order
              </h3>
              <p className="text-xs text-slate-500">
                Prescribed by {doctorDisplayName}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            disabled={isSubmitting}
            className="text-slate-400 hover:text-slate-600 p-1 cursor-pointer"
            aria-label="Close dialog"
          >
            <X className="size-4" />
          </button>
        </div>

        {/* 1. Verified Patient Identity Card (Phase 4 requirement) */}
        <div className="bg-purple-50/50 border border-purple-200 rounded-xl p-3.5 space-y-2">
          <div className="flex items-center justify-between flex-wrap gap-2">
            <span className="text-[10px] font-bold uppercase tracking-wider text-[#3f1d8b] flex items-center gap-1.5">
              <User className="size-3.5" />
              <span>
                PRESCRIBING FOR ({isFamilyMember ? 'FAMILY MEMBER' : 'SELF'})
              </span>
            </span>
            <div className="flex items-center gap-1.5">
              <span
                className={`text-[10px] font-bold px-2 py-0.5 rounded-full border ${
                  isFamilyMember
                    ? 'bg-indigo-100 text-indigo-800 border-indigo-200'
                    : 'bg-slate-100 text-slate-700 border-slate-200'
                }`}
              >
                {isFamilyMember
                  ? `FAMILY_MEMBER${patient.relationship ? ` • ${patient.relationship}` : ''}`
                  : 'SELF'}
              </span>
              <span className="text-[10px] font-bold px-2 py-0.5 rounded-full bg-emerald-100 text-emerald-800 border border-emerald-200 flex items-center gap-1">
                <CheckCircle2 className="size-3" />
                <span>Identity Verified</span>
              </span>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2 text-xs">
            <div>
              <span className="text-[10px] uppercase font-semibold text-slate-400 block">
                {isFamilyMember ? 'Dependent Name' : 'Patient Name'}
              </span>
              <span className="font-bold text-slate-900 text-sm block">{patient.fullName}</span>
            </div>
            <div>
              <span className="text-[10px] uppercase font-semibold text-slate-400 block">CareID (Subject ID)</span>
              <span className="font-mono font-bold text-[#3f1d8b] text-sm block">#{careId}</span>
            </div>
            {isFamilyMember && patient.bookingUserName && (
              <div>
                <span className="text-[10px] uppercase font-semibold text-slate-400 block">
                  Booking Guardian Account
                </span>
                <span className="text-slate-700 font-medium block">{patient.bookingUserName}</span>
              </div>
            )}
            <div>
              <span className="text-[10px] uppercase font-semibold text-slate-400 block">Registered Phone</span>
              <span className="text-slate-700 font-medium flex items-center gap-1">
                <Phone className="size-3 text-slate-400" />
                <span>{patient.phone || 'Not recorded'}</span>
              </span>
            </div>
            <div>
              <span className="text-[10px] uppercase font-semibold text-slate-400 block">
                Clinical Subject UUID
              </span>
              <span className="font-mono text-[10px] text-slate-500 truncate block" title={resolvedClinicalSubjectId}>
                {resolvedClinicalSubjectId}
              </span>
            </div>
          </div>
        </div>

        {/* 2. Medication Safety & Allergies Banner (Phase 4 requirement) */}
        {hasDocumentedAllergies ? (
          <div className="bg-rose-50 border border-rose-200 rounded-xl p-3 text-xs text-rose-900 space-y-1">
            <div className="flex items-center gap-1.5 font-bold text-rose-800">
              <AlertTriangle className="size-4 text-rose-600 shrink-0" />
              <span>Documented Patient Allergies:</span>
            </div>
            <div className="flex flex-wrap gap-1.5 pt-0.5 pl-5">
              {patient.knownAllergies!.map((alg, idx) => (
                <span
                  key={idx}
                  className="px-2 py-0.5 rounded-md bg-rose-100 border border-rose-200 text-rose-800 font-bold text-[11px]"
                >
                  {alg}
                </span>
              ))}
            </div>
          </div>
        ) : (
          <div className="bg-amber-50 border border-amber-200 rounded-xl p-3 text-xs text-amber-900 flex items-start gap-2">
            <AlertCircle className="size-4 text-amber-600 shrink-0 mt-0.5" />
            <div>
              <span className="font-bold block">Allergy information not documented.</span>
              <span className="text-[11px] text-amber-800">
                Exercise clinical caution before dispensing medications; verify known contraindications directly with the patient.
              </span>
            </div>
          </div>
        )}

        {/* Form Error Banner */}
        {formError && (
          <div className="p-3 rounded-xl bg-rose-50 border border-rose-200 text-rose-800 text-xs flex items-start gap-2">
            <AlertCircle className="size-4 text-rose-600 shrink-0 mt-0.5" />
            <span>{formError}</span>
          </div>
        )}

        {/* Medication Order Form */}
        <form onSubmit={handleSubmit} className="space-y-3.5 text-xs">
          <fieldset disabled={isSubmitting} className="space-y-3.5">
          <div className="space-y-1">
            <label className="font-semibold text-slate-700 block">
              Medication Name <span className="text-rose-500">*</span>
            </label>
            <input
              type="text"
              required
              value={medication}
              onChange={(e) => setMedication(e.target.value)}
              placeholder="e.g. Atorvastatin Calcium, Amoxicillin, Metformin"
              className="w-full px-3 py-2 rounded-xl border border-slate-200 focus:outline-none focus:border-[#5b14b8] focus:ring-1 focus:ring-[#5b14b8]"
            />
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1">
              <label className="font-semibold text-slate-700 block">
                Dosage <span className="text-rose-500">*</span>
              </label>
              <input
                type="text"
                required
                value={dosage}
                onChange={(e) => setDosage(e.target.value)}
                placeholder="e.g. 20mg, 500mg, 10ml"
                className="w-full px-3 py-2 rounded-xl border border-slate-200 focus:outline-none focus:border-[#5b14b8] focus:ring-1 focus:ring-[#5b14b8]"
              />
            </div>

            <div className="space-y-1">
              <label className="font-semibold text-slate-700 block">
                Frequency <span className="text-rose-500">*</span>
              </label>
              <select
                value={frequency}
                onChange={(e) => setFrequency(e.target.value)}
                className="w-full px-3 py-2 rounded-xl border border-slate-200 bg-white focus:outline-none focus:border-[#5b14b8] focus:ring-1 focus:ring-[#5b14b8]"
              >
                <option value="Once daily">Once daily</option>
                <option value="Once daily at bedtime">Once daily at bedtime</option>
                <option value="Twice daily (BID)">Twice daily (BID)</option>
                <option value="Three times daily (TID)">Three times daily (TID)</option>
                <option value="Four times daily (QID)">Four times daily (QID)</option>
                <option value="Every 8 hours">Every 8 hours</option>
                <option value="As needed (PRN)">As needed (PRN)</option>
                <option value="Weekly">Weekly</option>
              </select>
            </div>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1">
              <label className="font-semibold text-slate-700 block">
                Duration
              </label>
              <input
                type="text"
                value={duration}
                onChange={(e) => setDuration(e.target.value)}
                placeholder="e.g. 30 days, 90 days, Ongoing"
                className="w-full px-3 py-2 rounded-xl border border-slate-200 focus:outline-none focus:border-[#5b14b8] focus:ring-1 focus:ring-[#5b14b8]"
              />
            </div>

            <div className="space-y-1">
              <label className="font-semibold text-slate-700 block">
                Clinical Indication / Diagnosis <span className="text-rose-500">*</span>
              </label>
              <input
                type="text"
                required
                value={indication}
                onChange={(e) => setIndication(e.target.value)}
                placeholder="e.g. Hyperlipidemia, Angina"
                className="w-full px-3 py-2 rounded-xl border border-slate-200 focus:outline-none focus:border-[#5b14b8] focus:ring-1 focus:ring-[#5b14b8]"
              />
            </div>
          </div>

          {/* CR-08: Prescription Pickup Reminder */}
          <div className="bg-purple-50/70 p-3 rounded-xl border border-purple-100 space-y-2">
            <div className="flex items-center justify-between">
              <label className="flex items-center gap-2 cursor-pointer font-semibold text-slate-800 text-xs">
                <input
                  type="checkbox"
                  checked={pickupReminder}
                  onChange={(e) => setPickupReminder(e.target.checked)}
                  className="rounded border-slate-300 text-[#5b14b8] focus:ring-[#5b14b8]"
                />
                <span>Patient Pharmacy Pickup Reminder (CR-08)</span>
              </label>
              <span className="text-[10px] text-purple-700 bg-purple-100 px-2 py-0.5 rounded-full font-medium">
                Automated Alert
              </span>
            </div>
            {pickupReminder && (
              <div className="flex items-center gap-2 pt-1 pl-6">
                <span className="text-slate-600 text-xs">Reminder Trigger:</span>
                <select
                  value={pickupReminderHours}
                  onChange={(e) => setPickupReminderHours(Number(e.target.value))}
                  className="px-2.5 py-1 rounded-lg border border-purple-200 bg-white text-xs text-slate-800 focus:outline-none focus:border-[#5b14b8]"
                >
                  <option value={1}>1 hour post-consultation</option>
                  <option value={2}>2 hours post-consultation (Standard)</option>
                  <option value={4}>4 hours post-consultation</option>
                  <option value={12}>12 hours post-consultation</option>
                  <option value={24}>24 hours post-consultation</option>
                </select>
              </div>
            )}
          </div>

          <div className="space-y-1">
            <label className="font-semibold text-slate-700 block">
              Instructions &amp; Follow-up (Optional)
            </label>
            <textarea
              rows={2}
              value={instructions}
              onChange={(e) => setInstructions(e.target.value)}
              placeholder="e.g. Take with evening meal. Avoid grapefruit juice."
              className="w-full px-3 py-2 rounded-xl border border-slate-200 focus:outline-none focus:border-[#5b14b8] focus:ring-1 focus:ring-[#5b14b8] resize-none"
            />
          </div>

          {/* Explicit Confirmation Checkbox (Phase 5 requirement) */}
          <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 space-y-1.5">
            <label className="flex items-start gap-2.5 cursor-pointer text-xs font-semibold text-slate-800">
              <input
                type="checkbox"
                required
                checked={isPatientConfirmed}
                onChange={(e) => setIsPatientConfirmed(e.target.checked)}
                className="mt-0.5 rounded border-slate-300 text-[#5b14b8] focus:ring-[#5b14b8]"
              />
              <span>
                I confirm that this medication order is clinically intended for{' '}
                <strong className="text-slate-900">{patient.fullName}</strong> (CareID:{' '}
                <span className="font-mono text-[#3f1d8b]">#{careId}</span>).
              </span>
            </label>
          </div>

          {/* 3. Pre-Submit RX-09 Safety Screening Section */}
          <div
            data-testid="rx09-screening-panel"
            className="rounded-xl border border-slate-200 bg-slate-50/70 p-3 space-y-2.5 text-xs"
          >
            <div className="flex items-center justify-between gap-2 flex-wrap">
              <div className="flex items-center gap-1.5 font-bold text-slate-800">
                <ShieldCheck className="size-4 text-[#5b14b8]" />
                <span>RX-09 Clinical Safety Screening</span>
              </div>
              <button
                type="button"
                onClick={handleRunScreening}
                disabled={isScreening || isSubmitting || !medication.trim()}
                className="px-3 py-1.5 rounded-lg bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] disabled:opacity-50 disabled:cursor-not-allowed flex items-center gap-1.5 cursor-pointer"
              >
                {isScreening ? (
                  <>
                    <Loader2 className="size-3.5 animate-spin" />
                    <span>Screening...</span>
                  </>
                ) : (
                  <>
                    <ShieldCheck className="size-3.5" />
                    <span>{activeScreening ? 'Re-run Safety Screening' : 'Run Safety Screening'}</span>
                  </>
                )}
              </button>
            </div>

            {screeningError && (
              <div className="p-2.5 rounded-lg bg-rose-50 border border-rose-200 text-rose-800 flex items-start gap-2">
                <AlertCircle className="size-4 text-rose-600 shrink-0 mt-0.5" />
                <span>{screeningError}</span>
              </div>
            )}

            {!activeScreening && !screeningError && (
              <p className="text-[11px] text-slate-600">
                Run authoritative interaction and allergy screening before issuing an ACTIVE prescription. You can still save an unissued draft at any time.
              </p>
            )}

            {activeScreening && (activeScreening.screeningStatus !== 'COMPLETE' || activeScreening.missingData.length > 0) && (
              <div className="p-3 rounded-lg bg-amber-50 border border-amber-300 text-amber-950 space-y-1.5">
                <div className="flex items-center gap-1.5 font-bold text-amber-900">
                  <ShieldAlert className="size-4 text-amber-700 shrink-0" />
                  <span>Safety Screening Incomplete — Issuance Blocked</span>
                </div>
                <p className="text-[11px] text-amber-900">
                  Authoritative clinical screening returned <span className="font-mono font-bold">{activeScreening.screeningStatus}</span>. ACTIVE issuance is disabled; an unissued draft can still be saved.
                </p>
                {activeScreening.missingData.length > 0 && (
                  <div className="flex flex-wrap gap-1 pt-0.5">
                    {activeScreening.missingData.map((code) => (
                      <span
                        key={code}
                        className="px-2 py-0.5 rounded bg-amber-100 border border-amber-300 font-mono text-[10px] font-bold text-amber-950"
                      >
                        {code}
                      </span>
                    ))}
                  </div>
                )}
              </div>
            )}

            {activeScreening &&
              activeScreening.screeningStatus === 'COMPLETE' &&
              activeScreening.missingData.length === 0 &&
              (activeScreening.hasConflict ||
                activeScreening.interactions.length > 0 ||
                activeScreening.allergyAlerts.length > 0 ||
                activeScreening.duplicateTherapyAlerts.length > 0) && (
                <div className="p-3 rounded-lg bg-rose-50 border border-rose-200 text-rose-900 space-y-1.5">
                  <div className="flex items-center gap-1.5 font-bold text-rose-800">
                    <AlertTriangle className="size-4 text-rose-600 shrink-0" />
                    <span>Clinical Conflicts Detected — Issuance Blocked</span>
                  </div>
                  {activeScreening.allergyAlerts.map((a, idx) => (
                    <p key={`alg-${idx}`} className="text-[11px]">
                      Allergy Alert: {a.drugName} ({a.allergyMatched}) — {a.reaction}
                    </p>
                  ))}
                  {activeScreening.interactions.map((i, idx) => (
                    <p key={`int-${idx}`} className="text-[11px]">
                      Interaction: {i.drugA} + {i.drugB} ({i.severity}) — {i.clinicalDescription}
                    </p>
                  ))}
                  {activeScreening.duplicateTherapyAlerts.map((d, idx) => (
                    <p key={`dup-${idx}`} className="text-[11px]">
                      Duplicate Therapy: {d.drugA} / {d.drugB} — {d.warning}
                    </p>
                  ))}
                </div>
              )}

            {isCurrentScreeningApproved && (
              <div className="p-2.5 rounded-lg bg-emerald-50 border border-emerald-200 text-emerald-900 flex items-center gap-2">
                <CheckCircle2 className="size-4 text-emerald-600 shrink-0" />
                <span className="font-semibold">
                  Safety Screening Complete — No Drug Interactions or Allergy Conflicts Detected.
                </span>
              </div>
            )}
          </div>

          </fieldset>
          {/* Action Buttons */}
          <div className="flex items-center justify-end gap-2 pt-2 border-t border-slate-100 flex-wrap">
            <button
              type="button"
              onClick={onClose}
              disabled={isSubmitting}
              className="px-4 py-2 rounded-xl border border-slate-200 text-slate-700 hover:bg-slate-50 text-xs font-semibold cursor-pointer"
            >
              Cancel
            </button>
            <button
              type="button"
              onClick={handleSaveDraft}
              disabled={isSubmitting || isScreening}
              className="px-4 py-2 rounded-xl border border-[#5b14b8]/30 bg-purple-50 text-[#5b14b8] hover:bg-purple-100 text-xs font-bold flex items-center gap-1.5 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
            >
              <Save className="size-3.5" />
              <span>Save Draft</span>
            </button>
            <button
              type="submit"
              disabled={isSubmitting || isScreening || !isPatientConfirmed || !isCurrentScreeningApproved}
              className="px-5 py-2 rounded-xl bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-xs font-bold hover:opacity-95 transition-all shadow-sm flex items-center gap-1.5 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
            >
              {isSubmitting ? (
                <>
                  <Loader2 className="size-3.5 animate-spin" />
                  <span>Issuing Prescription...</span>
                </>
              ) : (
                <>
                  <Pill className="size-3.5" />
                  <span>Confirm &amp; Issue Prescription</span>
                </>
              )}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
};
