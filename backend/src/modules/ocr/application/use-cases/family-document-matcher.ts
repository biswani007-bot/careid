export interface FamilyDocumentMatchInput {
  memberFullName: string;
  memberNotes?: string | null;
  guardianFullName?: string | null;
  documentCategory: string;
  documentSubtype?: string | null;
  fields: Array<{ label: string; value: string; confidence?: number }>;
  overallConfidence: number;
  extractionFailed?: boolean;
}

export interface FamilyDocumentMatchResult {
  autoApproved: boolean;
  status: 'COMPLETED' | 'REVIEW_REQUIRED';
  blockedReasons: string[];
  approvalReason?: string;
  extractedName?: string;
  extractedDob?: string;
  memberDob?: string;
}

const SUPPORTED_DOC_CATEGORIES = new Set([
  'IDENTITY',
  'PASSPORT',
  'DRIVERS_LICENSE',
  'BIRTH_CERTIFICATE',
  'NATIONAL_ID',
  'GOVERNMENT_ID',
  'HEALTH_RECORD',
  'MEDICAL_REPORT',
  'CLINICAL_DOCUMENT',
]);

export function normalizeIdentityString(val?: string | null): string {
  return String(val || '')
    .toLowerCase()
    .replace(/[^a-z0-9]/g, '');
}

export function normalizeDateToIso(val?: string | null): string | null {
  if (!val) return null;
  const s = String(val).trim();
  if (!s) return null;
  const iso = /^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$/.exec(s);
  if (iso) {
    return `${iso[1]}-${iso[2].padStart(2, '0')}-${iso[3].padStart(2, '0')}`;
  }
  const dmy = /^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$/.exec(s);
  if (dmy) {
    const a = Number(dmy[1]);
    const b = Number(dmy[2]);
    // If first part > 12, it is definitely DD/MM/YYYY; otherwise prefer DD/MM/YYYY if b <= 12
    const day = a > 12 ? a : (b > 12 ? b : a);
    const month = a > 12 ? b : (b > 12 ? a : b);
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return `${dmy[3]}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
    }
  }
  const parsed = new Date(s);
  if (!Number.isNaN(parsed.getTime())) {
    return parsed.toISOString().split('T')[0];
  }
  return null;
}

export function extractDobFromMemberNotes(notes?: string | null): string | null {
  if (!notes) return null;
  const m = /DOB\s*:\s*([0-9]{4}[-/][0-9]{1,2}[-/][0-9]{1,2}|[0-9]{1,2}[-/][0-9]{1,2}[-/][0-9]{4})/i.exec(notes);
  return m ? normalizeDateToIso(m[1]) : null;
}

export function evaluateFamilySupportingDocumentOcrMatch(
  input: FamilyDocumentMatchInput,
): FamilyDocumentMatchResult {
  const blockedReasons: string[] = [];

  if (input.extractionFailed || !Array.isArray(input.fields) || input.fields.length === 0) {
    blockedReasons.push('OCR_EXTRACTION_FAILED_OR_EMPTY');
  }

  const catUpper = String(input.documentCategory || '').trim().toUpperCase();
  const subUpper = String(input.documentSubtype || '').trim().toUpperCase();
  const isSupportedDoc =
    SUPPORTED_DOC_CATEGORIES.has(catUpper) || SUPPORTED_DOC_CATEGORIES.has(subUpper);
  if (!isSupportedDoc) {
    blockedReasons.push(`UNSUPPORTED_DOCUMENT_TYPE:${catUpper || 'UNKNOWN'}`);
  }

  if (input.overallConfidence < 0.80) {
    blockedReasons.push('LOW_OCR_CONFIDENCE');
  }

  const hasUncertain = (input.fields || []).some((f) =>
    String(f?.value || '').includes('?'),
  );
  if (hasUncertain) {
    blockedReasons.push('UNCERTAIN_EXTRACTED_FIELDS');
  }

  const fieldMap = new Map<string, string>();
  for (const f of input.fields || []) {
    if (f?.label && f?.value) {
      fieldMap.set(String(f.label).trim().toLowerCase(), String(f.value).trim());
    }
  }

  const extractedName =
    fieldMap.get('fullname') ||
    fieldMap.get('full_name') ||
    fieldMap.get('full name') ||
    fieldMap.get('name') ||
    fieldMap.get('patientname') ||
    fieldMap.get('patient name') ||
    fieldMap.get('holdername') ||
    fieldMap.get('childname') ||
    undefined;

  const normMemberName = normalizeIdentityString(input.memberFullName);
  const normExtractedName = normalizeIdentityString(extractedName);
  if (!normExtractedName) {
    blockedReasons.push('MISSING_EXTRACTED_NAME');
  } else if (
    normMemberName &&
    normExtractedName !== normMemberName &&
    !normExtractedName.includes(normMemberName) &&
    !normMemberName.includes(normExtractedName)
  ) {
    blockedReasons.push('IDENTITY_NAME_MISMATCH');
  }

  const rawExtractedDob =
    fieldMap.get('dateofbirth') ||
    fieldMap.get('date_of_birth') ||
    fieldMap.get('date of birth') ||
    fieldMap.get('dob') ||
    fieldMap.get('birthdate') ||
    undefined;
  const extractedDob = normalizeDateToIso(rawExtractedDob) || undefined;
  const memberDob = extractDobFromMemberNotes(input.memberNotes) || undefined;

  if (memberDob) {
    if (!extractedDob) {
      blockedReasons.push('INSUFFICIENT_IDENTITY_PROOF_MISSING_DOB');
    } else if (extractedDob !== memberDob) {
      blockedReasons.push('IDENTITY_DOB_MISMATCH');
    }
  } else {
    // Do not treat a matching name alone as sufficient proof of identity
    const docId =
      fieldMap.get('documentnumber') ||
      fieldMap.get('idnumber') ||
      fieldMap.get('id number') ||
      fieldMap.get('certificatenumber') ||
      fieldMap.get('passportnumber');
    const extractedGuardian =
      fieldMap.get('guardianname') ||
      fieldMap.get('parentname') ||
      fieldMap.get('mothername') ||
      fieldMap.get('fathername');
    const normGuardian = normalizeIdentityString(input.guardianFullName);
    const normExtGuardian = normalizeIdentityString(extractedGuardian);
    const guardianMatched = Boolean(
      normGuardian &&
      normExtGuardian &&
      (normExtGuardian.includes(normGuardian) || normGuardian.includes(normExtGuardian)),
    );
    if (!docId || (!extractedDob && !guardianMatched)) {
      blockedReasons.push('INSUFFICIENT_IDENTITY_PROOF_NAME_ONLY');
    }
  }

  const autoApproved = blockedReasons.length === 0;
  return {
    autoApproved,
    status: autoApproved ? 'COMPLETED' : 'REVIEW_REQUIRED',
    blockedReasons,
    approvalReason: autoApproved
      ? `Automatically approved supporting document for ${input.memberFullName}: verified document type (${catUpper}), normalized name, secondary identity factor, and confidence ${(input.overallConfidence * 100).toFixed(0)}%.`
      : undefined,
    extractedName,
    extractedDob,
    memberDob,
  };
}
