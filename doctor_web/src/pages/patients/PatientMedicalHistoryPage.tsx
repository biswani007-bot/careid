import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate, useParams, useSearchParams, Link } from 'react-router-dom';
import {
  ArrowLeft,
  Activity,
  Heart,
  AlertTriangle,
  Plus,
  Loader2,
  FileText,
  Calendar,
  CheckCircle2,
  X,
  Stethoscope,
} from 'lucide-react';
import { patientService, PatientProfileDetail, MedicalRecord, calculateAge } from '@/services/patientService';
import { formatBloodGroup, formatGender } from '@/utils/enumFormatters';
import { consultationService } from '@/services/consultationService';
import { useClinicalSubject } from '@/context/ClinicalSubjectContext';
import { ClinicalPatientSelector } from '@/components/ClinicalPatientSelector';
import {
  resolveProfileRoute,
  resolveSubjectFromSearchParams,
} from '@/utils/clinicalSubject';
import { formatClinicalNotesAsText } from '@/utils/clinicalNotesFormatter';

export const PatientMedicalHistoryPage: React.FC = () => {
  const { id, familyMemberId } = useParams<{ id?: string; familyMemberId?: string }>();
  const [searchParams] = useSearchParams();
  const navigate = useNavigate();
  const { selectedSubject, setSelectedSubject } = useClinicalSubject();

  const resolvedSubject = resolveSubjectFromSearchParams(
    searchParams,
    { id, familyMemberId },
    selectedSubject
  );
  const activeFamilyMemberId = resolvedSubject.familyMemberId;
  const activeGuardianId = resolvedSubject.bookingAccountId || resolvedSubject.patientProfileId;
  const lookupId = resolvedSubject.profileLookupId;

  const [patient, setPatient] = useState<PatientProfileDetail | null>(null);
  const [records, setRecords] = useState<MedicalRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [isAddModalOpen, setIsAddModalOpen] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [modalError, setModalError] = useState<string | null>(null);
  const [toastMessage, setToastMessage] = useState<string | null>(null);

  const [formTitle, setFormTitle] = useState('');
  const [formCategory, setFormCategory] = useState<
    'SURGICAL_HISTORY' | 'CHRONIC_CONDITION' | 'FAMILY_HISTORY' | 'PAST_ILLNESS'
  >('SURGICAL_HISTORY');
  const [formDate, setFormDate] = useState(new Date().toISOString().split('T')[0]);
  const [formDescription, setFormDescription] = useState('');
  const [formDiagnosisCode, setFormDiagnosisCode] = useState('');
  const [formFacility, setFormFacility] = useState('');

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => setToastMessage(null), 3500);
  };

  const loadData = useCallback(async () => {
    if (!lookupId) {
      setLoading(false);
      return;
    }
    setLoading(true);
    setError(null);
    try {
      const [pt, recs] = await Promise.all([
        patientService.getPatientById(lookupId),
        patientService.getPatientMedicalRecords(activeGuardianId || lookupId, {
          includeArchived: true,
          familyMemberId: activeFamilyMemberId,
          recipientType: activeFamilyMemberId ? 'FAMILY_MEMBER' : 'SELF',
        }),
      ]);
      setPatient(pt);
      setRecords(recs || []);
      const guardianId = pt.bookingAccountId || pt.patientProfileId || activeGuardianId || pt.id;
      const fmId = activeFamilyMemberId || pt.familyMemberId || null;
      setSelectedSubject({
        subjectType: fmId ? 'FAMILY_MEMBER' : 'PATIENT',
        clinicalSubjectType: fmId ? 'FAMILY_MEMBER' : 'SELF',
        clinicalSubjectId: fmId || guardianId,
        patientProfileId: guardianId,
        bookingAccountId: guardianId,
        familyMemberId: fmId,
        displayName: pt.displayName || pt.fullName,
        bookingUserName: pt.bookingUserName,
        relationship: pt.relationship || null,
        consentStatus: pt.consentStatus || null,
      });
    } catch (err: unknown) {
      console.error('Failed to load medical history:', err);
      setError(err instanceof Error ? err.message : 'Failed to retrieve patient medical history.');
    } finally {
      setLoading(false);
    }
  }, [lookupId, activeGuardianId, activeFamilyMemberId, setSelectedSubject]);

  useEffect(() => {
    loadData();
  }, [loadData]);

  const effectiveGuardianId =
    patient?.bookingAccountId || patient?.patientProfileId || activeGuardianId || patient?.id || '';
  const effectiveFmId = activeFamilyMemberId || patient?.familyMemberId || null;

  const handleCreateEntry = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!effectiveGuardianId || !formTitle.trim()) {
      setModalError('Title or condition name is required.');
      return;
    }
    setIsSubmitting(true);
    setModalError(null);
    try {
      await consultationService.createMedicalRecord(effectiveGuardianId, {
        title: `[${formCategory.replace('_', ' ')}] ${formTitle.trim()}`,
        chiefComplaint: formCategory.replace('_', ' '),
        clinicalNotes: formDescription.trim(),
        treatmentPlan: 'Documented in longitudinal medical history.',
        status: 'FINAL',
        recipientType: effectiveFmId ? 'FAMILY_MEMBER' : 'SELF',
        familyMemberId: effectiveFmId || undefined,
        clinicalSubjectType: effectiveFmId ? 'FAMILY_MEMBER' : 'SELF',
        clinicalSubjectId: effectiveFmId || effectiveGuardianId,
        bookingAccountId: effectiveGuardianId,
        encounter: {
          facilityName: formFacility.trim() || undefined,
          encounterType: formCategory,
          encounterDate: new Date(formDate).toISOString(),
        },
        diagnoses: formDiagnosisCode.trim()
          ? [
              {
                description: formTitle.trim(),
                code: formDiagnosisCode.trim().toUpperCase(),
                type: 'SECONDARY',
                status: 'ACTIVE',
              },
            ]
          : undefined,
      });

      triggerToast('Medical history entry recorded successfully.');
      setIsAddModalOpen(false);
      setFormTitle('');
      setFormDescription('');
      setFormDiagnosisCode('');
      setFormFacility('');
      await loadData();
    } catch (err: unknown) {
      console.error('Failed to save history entry:', err);
      setModalError(
        err instanceof Error ? err.message : 'Failed to record entry. Please verify inputs.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  if (loading) {
    return (
      <div className="min-h-[600px] flex flex-col items-center justify-center gap-3">
        <Loader2 className="size-8 animate-spin text-[#5b14b8]" />
        <span className="text-sm font-medium text-[#494552]">
          Loading longitudinal medical history...
        </span>
      </div>
    );
  }

  if (error || !patient) {
    return (
      <div className="p-8 max-w-5xl mx-auto">
        <div className="p-6 bg-red-50 border border-red-200 rounded-xl flex flex-col items-center text-center gap-4">
          <AlertTriangle className="size-10 text-red-600" />
          <div>
            <h3 className="text-base font-semibold text-red-900">Medical History Unavailable</h3>
            <p className="text-sm text-red-700 mt-1">
              {error || 'Patient profile could not be resolved.'}
            </p>
          </div>
          <button
            type="button"
            onClick={() => navigate('/patients')}
            className="px-4 py-2 bg-red-600 hover:bg-red-700 text-white rounded-lg text-sm font-medium transition"
          >
            Return to Patients Directory
          </button>
        </div>
      </div>
    );
  }

  const backProfileRoute = resolveProfileRoute(effectiveGuardianId, effectiveFmId);
  const vitalsRoute = resolveProfileRoute(effectiveGuardianId, effectiveFmId, 'vitals');
  const computedAge = calculateAge(patient.dateOfBirth);

  return (
    <div className="p-6 max-w-7xl mx-auto space-y-6">
      {toastMessage && (
        <div className="fixed bottom-6 right-6 z-50 bg-[#1a1721] text-white px-4 py-3 rounded-xl shadow-xl flex items-center gap-2 text-sm border border-purple-500/30">
          <CheckCircle2 className="size-5 text-emerald-400" />
          <span>{toastMessage}</span>
        </div>
      )}

      <ClinicalPatientSelector
        onSelect={(subj) => {
          navigate(
            resolveProfileRoute(
              subj.bookingAccountId || subj.patientProfileId,
              subj.familyMemberId,
              'history'
            )
          );
        }}
      />

      {/* Breadcrumb Navigation */}
      <div className="flex items-center gap-3">
        <button
          type="button"
          onClick={() => navigate(backProfileRoute)}
          className="p-2 hover:bg-gray-100 rounded-lg text-[#494552] transition flex items-center gap-1 text-sm font-medium"
        >
          <ArrowLeft className="size-4" />
          <span>Back to {effectiveFmId ? 'Family Member' : 'Patient'} Profile</span>
        </button>
        <span className="text-gray-300">/</span>
        <span className="text-sm font-semibold text-[#1a1721]">Longitudinal Medical History</span>
      </div>

      {/* Patient Hero Banner */}
      <div className="bg-white border border-[#e5e7eb] rounded-2xl p-6 shadow-sm flex flex-col md:flex-row items-start md:items-center justify-between gap-4">
        <div className="flex items-center gap-4">
          <div className="size-16 rounded-2xl bg-purple-100 text-[#5b14b8] flex items-center justify-center font-bold text-xl border border-purple-200">
            {patient.fullName
              ? patient.fullName
                  .split(' ')
                  .map((n) => n[0])
                  .join('')
                  .slice(0, 2)
                  .toUpperCase()
              : 'PT'}
          </div>
          <div>
            <div className="flex items-center gap-2 flex-wrap">
              <h1 className="text-xl font-bold text-[#1a1721]">{patient.fullName}</h1>
              <span className="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200">
                {patient.patientNumber || 'CareID Verified'}
              </span>
              {effectiveFmId && (
                <span className="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-indigo-50 text-indigo-700 border border-indigo-200">
                  Family Member{patient.relationship ? ` (${patient.relationship})` : ''}
                </span>
              )}
            </div>
            <p className="text-sm text-[#716d7a] mt-0.5">
              {formatGender(patient.gender, 'Not recorded')} •{' '}
              {computedAge !== null ? `Age ${computedAge}` : 'Age unknown'} • Blood Group:{' '}
              <span className="font-semibold text-[#1a1721]">
                {formatBloodGroup(patient.bloodGroup, 'Not recorded')}
              </span>
            </p>
          </div>
        </div>

        {/* Quick Actions */}
        <div className="flex items-center gap-2">
          <Link
            to={vitalsRoute}
            className="px-3.5 py-2 border border-[#e5e7eb] hover:bg-gray-50 rounded-xl text-xs font-semibold text-[#494552] transition flex items-center gap-1.5"
          >
            <Activity className="size-4 text-[#5b14b8]" />
            <span>View Telemetry</span>
          </Link>
          <button
            type="button"
            onClick={() => setIsAddModalOpen(true)}
            className="px-4 py-2 bg-[#5b14b8] hover:bg-[#4a0f96] text-white rounded-xl text-xs font-semibold transition flex items-center gap-1.5 shadow-sm"
          >
            <Plus className="size-4" />
            <span>Add History Entry</span>
          </button>
        </div>
      </div>

      {/* Chronic Conditions & Allergies Quick Summary */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        <div className="bg-white border border-[#e5e7eb] rounded-2xl p-5 shadow-sm">
          <div className="flex items-center gap-2 mb-3">
            <Heart className="size-4 text-rose-500" />
            <h2 className="text-sm font-bold text-[#1a1721]">
              Chronic Conditions & Active Diagnoses
            </h2>
          </div>
          {patient.chronicConditions && patient.chronicConditions.length > 0 ? (
            <div className="flex flex-wrap gap-2">
              {patient.chronicConditions.map((c, i) => (
                <span
                  key={i}
                  className="px-3 py-1 bg-rose-50 border border-rose-200 text-rose-800 rounded-lg text-xs font-medium"
                >
                  {c}
                </span>
              ))}
            </div>
          ) : (
            <p className="text-xs text-[#716d7a]">No chronic conditions documented on file.</p>
          )}
        </div>

        <div className="bg-white border border-[#e5e7eb] rounded-2xl p-5 shadow-sm">
          <div className="flex items-center gap-2 mb-3">
            <AlertTriangle className="size-4 text-amber-500" />
            <h2 className="text-sm font-bold text-[#1a1721]">Documented Drug & Food Allergies</h2>
          </div>
          {patient.knownAllergies && patient.knownAllergies.length > 0 ? (
            <div className="flex flex-wrap gap-2">
              {patient.knownAllergies.map((a, i) => (
                <span
                  key={i}
                  className="px-3 py-1 bg-amber-50 border border-amber-200 text-amber-800 rounded-lg text-xs font-medium"
                >
                  {a}
                </span>
              ))}
            </div>
          ) : (
            <p className="text-xs text-[#716d7a]">No known allergies recorded.</p>
          )}
        </div>
      </div>

      {/* Patient-Reported Medications, Surgeries & Family History */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        <div className="bg-white border border-[#e5e7eb] rounded-2xl p-5 shadow-sm">
          <h2 className="text-sm font-bold text-[#1a1721] mb-3">
            Current Medications (Patient-Reported)
          </h2>
          {patient.currentMedications && patient.currentMedications.length > 0 ? (
            <ul className="space-y-1.5 text-xs text-[#1a1721]">
              {patient.currentMedications.map((m, i) => (
                <li key={i} className="px-3 py-1.5 bg-slate-50 border border-slate-200 rounded-lg">
                  <span className="font-semibold">{m.name}</span>
                  {[m.strength, m.dosage, m.frequency, m.timing].filter(Boolean).length > 0 && (
                    <span className="text-[#716d7a]">
                      {' '}• {[m.strength, m.dosage, m.frequency, m.timing].filter(Boolean).join(' • ')}
                    </span>
                  )}
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-xs text-[#716d7a]">No patient-reported medications recorded.</p>
          )}
        </div>

        <div className="bg-white border border-[#e5e7eb] rounded-2xl p-5 shadow-sm">
          <h2 className="text-sm font-bold text-[#1a1721] mb-3">Previous Surgeries</h2>
          {patient.previousSurgeries && patient.previousSurgeries.length > 0 ? (
            <ul className="space-y-1.5 text-xs text-[#1a1721]">
              {patient.previousSurgeries.map((s, i) => {
                const dateLabel =
                  s.month && s.month !== 'Unknown' && s.year
                    ? `${s.month} ${s.year}`
                    : s.year || (s.month && s.month !== 'Unknown' ? s.month : '');
                return (
                  <li key={i} className="px-3 py-1.5 bg-slate-50 border border-slate-200 rounded-lg">
                    <span className="font-semibold">{s.name}</span>
                    {dateLabel && <span className="text-[#716d7a]"> ({dateLabel})</span>}
                  </li>
                );
              })}
            </ul>
          ) : (
            <p className="text-xs text-[#716d7a]">No previous surgeries recorded.</p>
          )}
        </div>

        <div className="bg-white border border-[#e5e7eb] rounded-2xl p-5 shadow-sm">
          <h2 className="text-sm font-bold text-[#1a1721] mb-3">Family Health History</h2>
          {patient.familyHealthHistory && patient.familyHealthHistory.length > 0 ? (
            <div className="flex flex-wrap gap-2">
              {patient.familyHealthHistory.map((f, i) => (
                <span
                  key={i}
                  className="px-3 py-1 bg-indigo-50 border border-indigo-200 text-indigo-800 rounded-lg text-xs font-medium"
                >
                  {f}
                </span>
              ))}
            </div>
          ) : (
            <p className="text-xs text-[#716d7a]">No family health history recorded.</p>
          )}
        </div>
      </div>

      {/* Longitudinal Clinical History Timeline */}
      <div className="bg-white border border-[#e5e7eb] rounded-2xl p-6 shadow-sm space-y-4">
        <div className="flex items-center justify-between border-b border-gray-100 pb-4">
          <div className="flex items-center gap-2">
            <FileText className="size-5 text-[#5b14b8]" />
            <h2 className="text-base font-bold text-[#1a1721]">
              Documented History & Clinical Encounters ({records.length})
            </h2>
          </div>
        </div>

        {records.length === 0 ? (
          <div className="py-12 text-center space-y-2">
            <Stethoscope className="size-10 text-gray-300 mx-auto" />
            <p className="text-sm font-medium text-[#494552]">No longitudinal records found</p>
            <p className="text-xs text-[#716d7a]">
              Click &quot;Add History Entry&quot; to record surgical or chronic history.
            </p>
          </div>
        ) : (
          <div className="space-y-4">
            {records.map((rec) => (
              <div
                key={rec.id}
                className="p-4 border border-gray-100 rounded-xl bg-gray-50/50 hover:bg-white hover:border-purple-200 transition space-y-2"
              >
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <span className="font-semibold text-sm text-[#1a1721]">{rec.title}</span>
                    <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-purple-100 text-[#5b14b8]">
                      {rec.status}
                    </span>
                  </div>
                  <div className="flex items-center gap-1.5 text-xs text-[#716d7a]">
                    <Calendar className="size-3.5" />
                    <span>{new Date(rec.createdAt).toLocaleDateString()}</span>
                  </div>
                </div>

                {rec.chiefComplaint && (
                  <p className="text-xs font-medium text-[#494552]">
                    Chief Complaint: {rec.chiefComplaint}
                  </p>
                )}
                {rec.clinicalNotes && (
                  <p className="text-xs text-[#716d7a] whitespace-pre-wrap">
                    {formatClinicalNotesAsText(rec.clinicalNotes) || rec.clinicalNotes}
                  </p>
                )}

                {rec.diagnoses && rec.diagnoses.length > 0 && (
                  <div className="flex flex-wrap gap-1.5 pt-1">
                    {rec.diagnoses.map((d, idx) => (
                      <span
                        key={idx}
                        className="px-2 py-0.5 bg-blue-50 text-blue-700 border border-blue-200 rounded text-[11px] font-mono"
                      >
                        {d.code ? `${d.code}: ` : ''}
                        {d.description}
                      </span>
                    ))}
                  </div>
                )}
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Add History Entry Modal */}
      {isAddModalOpen && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-xs flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl w-full max-w-lg shadow-2xl overflow-hidden border border-[#e5e7eb]">
            <div className="p-5 border-b border-gray-100 flex items-center justify-between">
              <h3 className="text-base font-bold text-[#1a1721]">Add Medical History Entry</h3>
              <button
                type="button"
                onClick={() => setIsAddModalOpen(false)}
                className="p-1 hover:bg-gray-100 rounded-lg text-gray-500"
              >
                <X className="size-5" />
              </button>
            </div>
            <form onSubmit={handleCreateEntry} className="p-5 space-y-4">
              {modalError && (
                <div className="p-3 bg-red-50 text-red-700 text-xs rounded-lg border border-red-200">
                  {modalError}
                </div>
              )}

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">Category</label>
                <select
                  value={formCategory}
                  onChange={(e) =>
                    setFormCategory(
                      e.target.value as
                        | 'SURGICAL_HISTORY'
                        | 'CHRONIC_CONDITION'
                        | 'FAMILY_HISTORY'
                        | 'PAST_ILLNESS'
                    )
                  }
                  className="w-full h-10 px-3 rounded-xl border border-gray-200 text-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/20 focus:border-[#5b14b8]"
                >
                  <option value="SURGICAL_HISTORY">Past Surgical History</option>
                  <option value="CHRONIC_CONDITION">Chronic Condition</option>
                  <option value="FAMILY_HISTORY">Family History</option>
                  <option value="PAST_ILLNESS">Past Illness / Hospitalization</option>
                </select>
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Title / Condition / Procedure *
                </label>
                <input
                  type="text"
                  required
                  placeholder="e.g. Appendectomy, Type 2 Diabetes"
                  value={formTitle}
                  onChange={(e) => setFormTitle(e.target.value)}
                  className="w-full h-10 px-3 rounded-xl border border-gray-200 text-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/20 focus:border-[#5b14b8]"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs font-semibold text-[#494552] mb-1">
                    Date / Onset
                  </label>
                  <input
                    type="date"
                    value={formDate}
                    onChange={(e) => setFormDate(e.target.value)}
                    className="w-full h-10 px-3 rounded-xl border border-gray-200 text-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/20 focus:border-[#5b14b8]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-semibold text-[#494552] mb-1">
                    ICD-10 Code (Optional)
                  </label>
                  <input
                    type="text"
                    placeholder="e.g. E11.9"
                    value={formDiagnosisCode}
                    onChange={(e) => setFormDiagnosisCode(e.target.value)}
                    className="w-full h-10 px-3 rounded-xl border border-gray-200 text-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/20 focus:border-[#5b14b8]"
                  />
                </div>
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Facility / Hospital (Optional)
                </label>
                <input
                  type="text"
                  placeholder="e.g. City General Hospital"
                  value={formFacility}
                  onChange={(e) => setFormFacility(e.target.value)}
                  className="w-full h-10 px-3 rounded-xl border border-gray-200 text-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/20 focus:border-[#5b14b8]"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Clinical Details & Notes
                </label>
                <textarea
                  rows={3}
                  placeholder="Clinical observations, outcomes, complications..."
                  value={formDescription}
                  onChange={(e) => setFormDescription(e.target.value)}
                  className="w-full p-3 rounded-xl border border-gray-200 text-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/20 focus:border-[#5b14b8]"
                />
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setIsAddModalOpen(false)}
                  className="px-4 py-2 border border-gray-200 rounded-xl text-xs font-semibold text-gray-600 hover:bg-gray-50"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="px-5 py-2 bg-[#5b14b8] hover:bg-[#4a0f96] text-white rounded-xl text-xs font-semibold flex items-center gap-1.5 disabled:opacity-50"
                >
                  {isSubmitting && <Loader2 className="size-3.5 animate-spin" />}
                  <span>Save Record</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};
