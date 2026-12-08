import React, { createContext, useContext, useState, useCallback, useEffect } from 'react';
import {
  ClinicalSubject,
  ClinicalSubjectInput,
  normalizeClinicalSubject,
} from '@/utils/clinicalSubject';

export type { ClinicalSubject, ClinicalSubjectInput };

interface ClinicalSubjectContextValue {
  selectedSubject: ClinicalSubject | null;
  availableSubjects: ClinicalSubject[];
  setSelectedSubject: (subject: ClinicalSubject | ClinicalSubjectInput | null) => void;
  setAvailableSubjects: (subjects: Array<ClinicalSubject | ClinicalSubjectInput>) => void;
  clearSubject: () => void;
}

const STORAGE_KEY = 'careid_doctor_clinical_subject';

const ClinicalSubjectContext = createContext<ClinicalSubjectContextValue | undefined>(undefined);

function hasActiveAccessToken(): boolean {
  try {
    return Boolean(
      sessionStorage.getItem('careid_access_token') ||
        localStorage.getItem('careid_access_token')
    );
  } catch {
    return false;
  }
}

export const ClinicalSubjectProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [selectedSubject, setSelectedSubjectState] = useState<ClinicalSubject | null>(() => {
    try {
      const raw = sessionStorage.getItem(STORAGE_KEY);
      if (!raw) return null;
      return normalizeClinicalSubject(JSON.parse(raw) as ClinicalSubjectInput);
    } catch {
      return null;
    }
  });
  const [availableSubjects, setAvailableSubjectsState] = useState<ClinicalSubject[]>([]);

  const setSelectedSubject = useCallback(
    (subject: ClinicalSubject | ClinicalSubjectInput | null) => {
      const normalized = subject ? normalizeClinicalSubject(subject) : null;
      setSelectedSubjectState(normalized);
      try {
        if (normalized) {
          sessionStorage.setItem(STORAGE_KEY, JSON.stringify(normalized));
        } else {
          sessionStorage.removeItem(STORAGE_KEY);
        }
      } catch {
        // ignore storage errors
      }
    },
    []
  );

  const setAvailableSubjects = useCallback(
    (subjects: Array<ClinicalSubject | ClinicalSubjectInput>) => {
      const normalized = subjects
        .map((s) => normalizeClinicalSubject(s))
        .filter((s): s is ClinicalSubject => s !== null);
      setAvailableSubjectsState(normalized);
      setSelectedSubjectState((prev) => {
        if (!prev) return prev;
        const fresh = normalized.find(
          (s) =>
            s.clinicalSubjectId === prev.clinicalSubjectId &&
            s.clinicalSubjectType === prev.clinicalSubjectType
        );
        if (!fresh) return prev;
        try {
          sessionStorage.setItem(STORAGE_KEY, JSON.stringify(fresh));
        } catch {
          // ignore storage errors
        }
        return fresh;
      });
    },
    []
  );

  const clearSubject = useCallback(() => {
    setSelectedSubject(null);
  }, [setSelectedSubject]);

  useEffect(() => {
    const onStorage = (event: StorageEvent) => {
      if (
        (event.key === null || event.key === 'careid_access_token') &&
        !hasActiveAccessToken()
      ) {
        clearSubject();
      }
    };
    const onAuthExpired = () => {
      clearSubject();
    };
    window.addEventListener('storage', onStorage);
    window.addEventListener('careid:auth_expired', onAuthExpired);
    return () => {
      window.removeEventListener('storage', onStorage);
      window.removeEventListener('careid:auth_expired', onAuthExpired);
    };
  }, [clearSubject]);

  return (
    <ClinicalSubjectContext.Provider
      value={{
        selectedSubject,
        availableSubjects,
        setSelectedSubject,
        setAvailableSubjects,
        clearSubject,
      }}
    >
      {children}
    </ClinicalSubjectContext.Provider>
  );
};

// eslint-disable-next-line react-refresh/only-export-components
export function useClinicalSubject(): ClinicalSubjectContextValue {
  const ctx = useContext(ClinicalSubjectContext);
  if (!ctx) {
    throw new Error('useClinicalSubject must be used within a ClinicalSubjectProvider');
  }
  return ctx;
}
