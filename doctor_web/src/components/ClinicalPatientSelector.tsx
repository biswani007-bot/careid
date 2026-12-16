import React from 'react';
import { useClinicalSubject, ClinicalSubject } from '@/context/ClinicalSubjectContext';
import { getSubjectCompositeKey } from '@/utils/clinicalSubject';

interface ClinicalPatientSelectorProps {
  subjects?: ClinicalSubject[];
  onSelect?: (subject: ClinicalSubject) => void;
  onChangePatient?: () => void;
  className?: string;
}

export const ClinicalPatientSelector: React.FC<ClinicalPatientSelectorProps> = ({
  subjects,
  onSelect,
  onChangePatient,
  className = '',
}) => {
  const { selectedSubject, availableSubjects, setSelectedSubject } = useClinicalSubject();
  const list = subjects && subjects.length > 0 ? subjects : availableSubjects;

  if (!selectedSubject && list.length === 0) {
    return null;
  }

  const activeKey = selectedSubject ? getSubjectCompositeKey(selectedSubject) : '';

  const handleChange = (e: React.ChangeEvent<HTMLSelectElement>) => {
    const val = e.target.value;
    const found = list.find((s) => getSubjectCompositeKey(s) === val);
    if (found) {
      setSelectedSubject(found);
      onSelect?.(found);
    }
  };

  const isFamily =
    selectedSubject?.clinicalSubjectType === 'FAMILY_MEMBER' ||
    selectedSubject?.subjectType === 'FAMILY_MEMBER';

  return (
    <div
      className={`flex flex-wrap items-center gap-3 rounded-xl border border-indigo-100 bg-indigo-50/60 px-4 py-2.5 ${className}`}
    >
      <div className="flex flex-col">
        <span className="text-[11px] font-semibold uppercase tracking-wider text-indigo-700">
          Clinical Subject
        </span>
        {selectedSubject && (
          <div className="flex flex-wrap items-center gap-2 text-xs text-slate-600">
            <span className="font-semibold text-slate-900">{selectedSubject.displayName}</span>
            <span className="rounded-full border border-indigo-200 bg-white px-2 py-0.5 text-[11px] font-medium text-indigo-700">
              {isFamily ? 'Family Member' : 'Self'}
            </span>
            {selectedSubject.relationship && (
              <span className="text-slate-500">({selectedSubject.relationship})</span>
            )}
            {selectedSubject.bookingUserName && isFamily && (
              <span className="text-slate-500">Booked by: {selectedSubject.bookingUserName}</span>
            )}
            {selectedSubject.consentStatus && (
              <span className="rounded-full border border-emerald-200 bg-emerald-50 px-2 py-0.5 text-[11px] font-medium text-emerald-700">
                Consent: {selectedSubject.consentStatus}
              </span>
            )}
          </div>
        )}
      </div>

      {(list.length > 0 || (onChangePatient && selectedSubject)) && (
        <div className="flex flex-col sm:flex-row sm:items-center gap-2 w-full sm:w-auto sm:ml-auto">
          {list.length > 0 && (
            <select
              aria-label="Select Clinical Subject"
              value={activeKey}
              onChange={handleChange}
              className="w-full sm:w-auto rounded-lg border border-indigo-200 bg-white px-3 py-1.5 text-sm font-medium text-slate-800 shadow-sm focus:border-indigo-500 focus:outline-none"
            >
              {!activeKey && <option value="">Select clinical subject...</option>}
              {list.map((s) => {
                const key = getSubjectCompositeKey(s);
                const isMember =
                  s.clinicalSubjectType === 'FAMILY_MEMBER' || s.subjectType === 'FAMILY_MEMBER';
                const label =
                  isMember && s.bookingUserName
                    ? `${s.displayName} (${s.relationship ? `${s.relationship} • ` : ''}Booked by: ${s.bookingUserName})`
                    : `${s.displayName} (${isMember ? 'Family Member' : 'Self'})`;
                return (
                  <option key={key} value={key}>
                    {label}
                  </option>
                );
              })}
            </select>
          )}
          {onChangePatient && selectedSubject && (
            <button
              type="button"
              onClick={onChangePatient}
              className="h-9 px-3.5 rounded-lg bg-white hover:bg-indigo-100/60 border border-indigo-200 text-xs font-semibold text-[#28006d] transition-colors flex items-center justify-center gap-1.5 shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] cursor-pointer shrink-0"
              title="Switch to another patient"
            >
              <span>Change Patient</span>
            </button>
          )}
        </div>
      )}
    </div>
  );
};
