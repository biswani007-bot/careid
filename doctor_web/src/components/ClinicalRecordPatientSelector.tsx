import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { AlertCircle, ArrowRight, Loader2, Search, User } from 'lucide-react';
import { usePatientList } from '@/hooks/usePatients';

export type SelectableClinicalPatient = ReturnType<typeof usePatientList>['patients'][number];

export interface ClinicalRecordPatientSelectorProps {
  title: string;
  description: string;
  onSelectPatient: (patient: SelectableClinicalPatient) => void;
}

export const ClinicalRecordPatientSelector: React.FC<ClinicalRecordPatientSelectorProps> = ({
  title,
  description,
  onSelectPatient,
}) => {
  const [patientSearchTerm, setPatientSearchTerm] = useState('');
  const {
    patients: searchablePatients,
    isLoading: isSearchPatientsLoading,
    error: searchPatientsError,
  } = usePatientList({
    q: patientSearchTerm.trim() || undefined,
    limit: 25,
  });

  return (
    <div className="w-full space-y-6">
      <div className="bg-white border border-[#cbc4d4] rounded-2xl p-6 shadow-sm space-y-6">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-4 border-b border-[#e1e3e4]">
          <div className="space-y-1">
            <h2 className="text-xl font-bold text-[#191c1d] flex items-center gap-2">
              <User className="size-5 text-[#28006d]" />
              <span>{title}</span>
            </h2>
            <p className="text-xs text-[#494552]">{description}</p>
          </div>
        </div>

        {/* Search Bar */}
        <div className="relative">
          <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 size-4 text-[#7a7583]" />
          <input
            type="text"
            value={patientSearchTerm}
            onChange={(e) => setPatientSearchTerm(e.target.value)}
            placeholder="Search patients by name, CareID (e.g. PT-...), or phone number..."
            className="w-full pl-10 pr-4 py-2.5 text-sm bg-slate-50 border border-[#cbc4d4] rounded-xl focus:outline-none focus:ring-2 focus:ring-[#28006d] transition-all"
          />
        </div>

        {/* Patient Directory */}
        {isSearchPatientsLoading ? (
          <div className="py-12 flex flex-col items-center justify-center text-slate-400 gap-2">
            <Loader2 className="size-6 animate-spin text-[#28006d]" />
            <span className="text-xs font-medium">Searching patient directory...</span>
          </div>
        ) : searchPatientsError ? (
          <div className="p-4 bg-rose-50 border border-rose-200 text-rose-700 text-xs rounded-lg flex items-center gap-2">
            <AlertCircle className="size-4 shrink-0" />
            <span>{searchPatientsError}</span>
          </div>
        ) : searchablePatients.length === 0 ? (
          <div className="py-10 text-center text-slate-500 space-y-2 border border-dashed border-[#cbc4d4] rounded-xl">
            <User className="size-8 mx-auto text-slate-300" />
            <p className="text-sm font-semibold text-[#191c1d]">No patients found matching your search</p>
            <p className="text-xs text-[#7a7583]">Try a different search term or clear the search input.</p>
          </div>
        ) : (
          <div className="divide-y divide-[#e1e3e4] border border-[#e1e3e4] rounded-xl overflow-hidden">
            {searchablePatients.map((p) => (
              <div
                key={p.familyMemberId ? `${p.id}:${p.familyMemberId}` : p.id}
                className="p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4 hover:bg-slate-50 transition-colors"
              >
                <div className="flex items-center gap-3.5">
                  <div className="size-10 rounded-full bg-[#3f1d8b]/10 text-[#28006d] font-bold text-sm flex items-center justify-center shrink-0">
                    {p.fullName ? p.fullName.slice(0, 2).toUpperCase() : 'PT'}
                  </div>
                  <div>
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="font-semibold text-sm text-[#191c1d]">{p.fullName}</span>
                      <span className="bg-[#3f1d8b]/15 text-[#28006d] text-xs font-semibold px-2 py-0.5 rounded">
                        #{p.patientNumber || p.id.slice(0, 8)}
                      </span>
                    </div>
                    <div className="text-xs text-[#494552] flex flex-wrap items-center gap-x-3 gap-y-0.5 mt-0.5">
                      <span>Phone: {p.phone || 'N/A'}</span>
                      <span>•</span>
                      <span>Gender: {p.gender || 'N/A'}</span>
                      {p.dateOfBirth && (
                        <>
                          <span>•</span>
                          <span>DOB: {String(p.dateOfBirth).substring(0, 10)}</span>
                        </>
                      )}
                    </div>
                  </div>
                </div>

                <div className="flex items-center gap-2 shrink-0 self-end sm:self-center">
                  <Link
                    to={`/patients/${p.id}`}
                    className="px-3 py-1.5 rounded-lg border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-100 transition-colors"
                  >
                    View Profile
                  </Link>
                  <button
                    type="button"
                    onClick={() => onSelectPatient(p)}
                    className="px-3.5 py-1.5 rounded-lg bg-[#28006d] hover:bg-[#3f1d8b] text-white text-xs font-semibold transition-colors flex items-center gap-1.5 shadow-xs cursor-pointer"
                  >
                    <span>Select Patient</span>
                    <ArrowRight className="size-3.5" />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};
