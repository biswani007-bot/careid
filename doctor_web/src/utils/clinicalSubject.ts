/**
 * Canonical Clinical Subject helpers (SELF vs FAMILY_MEMBER).
 * Intentionally free of `@/` aliases and Vite asset imports so it runs cleanly
 * in both Vite/React and Node `--experimental-strip-types` unit tests.
 */

export type CanonicalClinicalSubjectType = 'SELF' | 'FAMILY_MEMBER';
export type LegacyClinicalSubjectType = 'PATIENT' | 'FAMILY_MEMBER';

export interface ClinicalSubject {
  subjectType: LegacyClinicalSubjectType;
  clinicalSubjectType: CanonicalClinicalSubjectType;
  clinicalSubjectId: string;
  patientProfileId: string;
  bookingAccountId: string;
  familyMemberId: string | null;
  displayName: string;
  bookingUserName?: string;
  relationship?: string | null;
  consentStatus?: string | null;
  appointmentId?: string | null;
  encounterId?: string | null;
}

export interface ClinicalSubjectInput {
  subjectType?: string | null;
  recipientType?: string | null;
  clinicalSubjectType?: string | null;
  clinicalSubjectId?: string | null;
  patientProfileId?: string | null;
  bookingAccountId?: string | null;
  id?: string | null;
  familyMemberId?: string | null;
  displayName?: string | null;
  fullName?: string | null;
  bookingUserName?: string | null;
  guardianName?: string | null;
  relationship?: string | null;
  consentStatus?: string | null;
  appointmentId?: string | null;
  encounterId?: string | null;
}

function cleanStr(val?: string | null): string {
  return typeof val === 'string' ? val.trim() : '';
}

export function extractFamilyMemberIdFromTarget(
  patientId?: string | null,
  explicitFamilyMemberId?: string | null
): string | null {
  const fm = cleanStr(explicitFamilyMemberId);
  if (fm) return fm;
  const pid = cleanStr(patientId);
  if (pid.toLowerCase().startsWith('family:')) {
    const sliced = pid.slice(7).trim();
    return sliced || null;
  }
  return null;
}

export function stripFamilyPrefix(id?: string | null): string {
  const raw = cleanStr(id);
  if (raw.toLowerCase().startsWith('family:')) {
    return raw.slice(7).trim();
  }
  return raw;
}

export function resolveClinicalSubjectType(
  subjectType?: string | null,
  familyMemberId?: string | null
): CanonicalClinicalSubjectType {
  if (cleanStr(familyMemberId)) return 'FAMILY_MEMBER';
  const normalized = cleanStr(subjectType).toUpperCase();
  if (normalized === 'FAMILY_MEMBER') return 'FAMILY_MEMBER';
  return 'SELF';
}

export function normalizeClinicalSubject(
  input: ClinicalSubjectInput | null | undefined
): ClinicalSubject | null {
  if (!input) return null;

  const rawId = cleanStr(input.id);
  const familyMemberId = extractFamilyMemberIdFromTarget(
    input.patientProfileId || input.id,
    input.familyMemberId
  );

  const canonicalType = resolveClinicalSubjectType(
    input.clinicalSubjectType || input.recipientType || input.subjectType,
    familyMemberId
  );
  const declaredTypes = [input.clinicalSubjectType, input.recipientType, input.subjectType]
    .map(cleanStr).filter(Boolean).map(t => t.toUpperCase() === 'PATIENT' ? 'SELF' : t.toUpperCase());
  if (declaredTypes.some(t => t !== canonicalType) ||
      (canonicalType === 'FAMILY_MEMBER' && !familyMemberId)) return null;

  const rawPatientProfileId = stripFamilyPrefix(
    cleanStr(input.bookingAccountId) || cleanStr(input.patientProfileId) || (familyMemberId ? '' : rawId)
  );
  const bookingAccountId = rawPatientProfileId;
  const patientProfileId = rawPatientProfileId || (familyMemberId ? '' : stripFamilyPrefix(rawId));

  const clinicalSubjectId =
    cleanStr(input.clinicalSubjectId) ||
    (canonicalType === 'FAMILY_MEMBER' ? familyMemberId! : patientProfileId);
  if (canonicalType === 'FAMILY_MEMBER' && (clinicalSubjectId !== familyMemberId ||
      !bookingAccountId || bookingAccountId === familyMemberId)) return null;

  if (!clinicalSubjectId && !patientProfileId && !familyMemberId) {
    return null;
  }

  const displayName =
    cleanStr(input.displayName) ||
    cleanStr(input.fullName) ||
    (canonicalType === 'FAMILY_MEMBER' ? 'Family Member' : 'Patient');

  const bookingUserName = cleanStr(input.bookingUserName) || cleanStr(input.guardianName) || undefined;

  return {
    subjectType: canonicalType === 'FAMILY_MEMBER' ? 'FAMILY_MEMBER' : 'PATIENT',
    clinicalSubjectType: canonicalType,
    clinicalSubjectId,
    patientProfileId: patientProfileId || clinicalSubjectId,
    bookingAccountId: bookingAccountId || patientProfileId || clinicalSubjectId,
    familyMemberId: canonicalType === 'FAMILY_MEMBER' ? familyMemberId : null,
    displayName,
    bookingUserName,
    relationship: cleanStr(input.relationship) || null,
    consentStatus: cleanStr(input.consentStatus) || null,
    appointmentId: cleanStr(input.appointmentId) || null,
    encounterId: cleanStr(input.encounterId) || null,
  };
}

export function getSubjectCompositeKey(subject: {
  subjectType?: string | null;
  clinicalSubjectType?: string | null;
  patientProfileId?: string | null;
  bookingAccountId?: string | null;
  id?: string | null;
  familyMemberId?: string | null;
}): string {
  const fmId = extractFamilyMemberIdFromTarget(subject.id, subject.familyMemberId);
  const type = resolveClinicalSubjectType(
    subject.clinicalSubjectType || subject.subjectType,
    fmId
  );
  const legacyType = type === 'FAMILY_MEMBER' ? 'FAMILY_MEMBER' : 'PATIENT';
  const pid =
    stripFamilyPrefix(subject.bookingAccountId) ||
    stripFamilyPrefix(subject.patientProfileId) ||
    stripFamilyPrefix(subject.id) ||
    'unknown';
  return `${legacyType}:${pid}:${fmId || 'SELF'}`;
}

export function resolveProfileRoute(
  patientProfileId?: string | null,
  familyMemberId?: string | null,
  subSection?: 'history' | 'vitals' | 'financing',
  context?: { appointmentId?: string | null; encounterId?: string | null }
): string {
  const fmId = extractFamilyMemberIdFromTarget(patientProfileId, familyMemberId);
  const cleanPatientId = stripFamilyPrefix(patientProfileId);
  const suffix = subSection ? `/${subSection}` : '';
  const params = new URLSearchParams();
  if (context?.appointmentId) params.set('appointmentId', context.appointmentId);
  if (context?.encounterId) params.set('encounterId', context.encounterId);

  if (fmId) {
    const base = `/clinical-subjects/family/${encodeURIComponent(fmId)}${suffix}`;
    if (cleanPatientId && cleanPatientId.toLowerCase() !== fmId.toLowerCase()) {
      params.set('patientProfileId', cleanPatientId);
    }
    return params.size ? `${base}?${params}` : base;
  }

  if (cleanPatientId) {
    return `/patients/${encodeURIComponent(cleanPatientId)}${suffix}${params.size ? `?${params}` : ''}`;
  }

  return '/patients';
}

export interface SubjectQueryInput {
  patientId?: string | null;
  patientProfileId?: string | null;
  bookingAccountId?: string | null;
  familyMemberId?: string | null;
  subjectType?: string | null;
  recipientType?: string | null;
  clinicalSubjectType?: string | null;
  clinicalSubjectId?: string | null;
  appointmentId?: string | null;
  encounterId?: string | null;
}

export function buildSubjectSearchParams(input: SubjectQueryInput): URLSearchParams {
  const params = new URLSearchParams();
  const fmId = extractFamilyMemberIdFromTarget(
    input.patientId || input.patientProfileId,
    input.familyMemberId
  );
  const canonicalType = resolveClinicalSubjectType(
    input.clinicalSubjectType || input.recipientType || input.subjectType,
    fmId
  );
  const bookingId =
    stripFamilyPrefix(input.bookingAccountId) ||
    stripFamilyPrefix(input.patientProfileId) ||
    stripFamilyPrefix(input.patientId);

  if (bookingId && (!fmId || bookingId.toLowerCase() !== fmId.toLowerCase())) {
    params.set('patientId', bookingId);
  } else if (bookingId && !fmId) {
    params.set('patientId', bookingId);
  }

  if (fmId) {
    params.set('familyMemberId', fmId);
    params.set('recipientType', 'FAMILY_MEMBER');
    params.set('clinicalSubjectType', 'FAMILY_MEMBER');
    params.set('clinicalSubjectId', cleanStr(input.clinicalSubjectId) || fmId);
    if (bookingId) {
      params.set('bookingAccountId', bookingId);
    }
  } else if (bookingId) {
    params.set('recipientType', canonicalType);
    params.set('clinicalSubjectType', canonicalType);
    params.set('clinicalSubjectId', cleanStr(input.clinicalSubjectId) || bookingId);
  }

  const apptId = cleanStr(input.appointmentId);
  if (apptId) params.set('appointmentId', apptId);

  const encId = cleanStr(input.encounterId);
  if (encId) params.set('encounterId', encId);

  return params;
}

export function appendSubjectQueryParams(basePath: string, input: SubjectQueryInput): string {
  const [pathOnly, existingQuery] = basePath.split('?');
  const merged = new URLSearchParams(existingQuery || '');
  const subjectParams = buildSubjectSearchParams(input);
  subjectParams.forEach((value, key) => {
    merged.set(key, value);
  });
  const qs = merged.toString();
  return qs ? `${pathOnly}?${qs}` : pathOnly;
}

export interface ResolvedSubjectParams {
  patientProfileId: string;
  bookingAccountId: string;
  familyMemberId: string | null;
  clinicalSubjectType: CanonicalClinicalSubjectType;
  recipientType: CanonicalClinicalSubjectType;
  clinicalSubjectId: string;
  appointmentId: string | null;
  encounterId: string | null;
  isFamilyMember: boolean;
  /** Target ID to pass into `usePatientProfile(...)` (uses `family:<id>` for dependents). */
  profileLookupId: string | undefined;
}

export function resolveSubjectFromSearchParams(
  searchParams: URLSearchParams,
  routeParams?: { id?: string; familyMemberId?: string },
  fallbackSubject?: ClinicalSubject | null
): ResolvedSubjectParams {
  const queryFmId = cleanStr(searchParams.get('familyMemberId'));
  const routeFmId = cleanStr(routeParams?.familyMemberId);
  const queryPatientId =
    cleanStr(searchParams.get('patientProfileId')) ||
    cleanStr(searchParams.get('bookingAccountId')) ||
    cleanStr(searchParams.get('patientId')) ||
    cleanStr(searchParams.get('id'));
  const routePatientId = cleanStr(routeParams?.id);

  const explicitType =
    cleanStr(searchParams.get('clinicalSubjectType')) ||
    cleanStr(searchParams.get('recipientType')) ||
    cleanStr(searchParams.get('subjectType'));

  const hasExplicitUrlSubject = Boolean(queryFmId || routeFmId || queryPatientId || routePatientId || explicitType || searchParams.get('appointmentId') || searchParams.get('encounterId') || searchParams.get('clinicalSubjectId'));

  const rawFmId =
    routeFmId ||
    queryFmId ||
    extractFamilyMemberIdFromTarget(queryPatientId || routePatientId, null) ||
    (!hasExplicitUrlSubject ? fallbackSubject?.familyMemberId || null : null);

  const isFamilyMember = Boolean(rawFmId) || explicitType.toUpperCase() === 'FAMILY_MEMBER';

  const rawGuardianId =
    stripFamilyPrefix(queryPatientId) ||
    stripFamilyPrefix(routePatientId) ||
    (!hasExplicitUrlSubject
      ? fallbackSubject?.bookingAccountId || fallbackSubject?.patientProfileId || ''
      : '');

  // Never treat the familyMemberId itself as the guardian patientProfileId if we already have a distinct bookingAccountId
  const guardianId =
    rawGuardianId && (!rawFmId || rawGuardianId.toLowerCase() !== rawFmId.toLowerCase())
      ? rawGuardianId
      : !hasExplicitUrlSubject && fallbackSubject?.bookingAccountId
        ? fallbackSubject.bookingAccountId
        : !rawFmId
          ? rawGuardianId
          : '';

  const clinicalSubjectType: CanonicalClinicalSubjectType = isFamilyMember ? 'FAMILY_MEMBER' : 'SELF';
  const clinicalSubjectId = isFamilyMember
    ? rawFmId || cleanStr(searchParams.get('clinicalSubjectId'))
    : guardianId || cleanStr(searchParams.get('clinicalSubjectId'));

  const appointmentId =
    cleanStr(searchParams.get('appointmentId')) ||
    (!hasExplicitUrlSubject ? fallbackSubject?.appointmentId || null : null) ||
    null;

  const encounterId =
    cleanStr(searchParams.get('encounterId')) ||
    (!hasExplicitUrlSubject ? fallbackSubject?.encounterId || null : null) ||
    null;

  const types = ['clinicalSubjectType', 'recipientType', 'subjectType'].map(k => cleanStr(searchParams.get(k)).toUpperCase()).filter(Boolean).map(t => t === 'PATIENT' ? 'SELF' : t);
  const declaredSubject = cleanStr(searchParams.get('clinicalSubjectId'));
  const invalid = (isFamilyMember && !rawFmId) || (routeFmId && queryFmId && routeFmId !== queryFmId) ||
    types.some(t => t !== clinicalSubjectType) || (declaredSubject && declaredSubject !== clinicalSubjectId);
  const profileLookupId = invalid ? undefined : rawFmId
    ? `family:${rawFmId}`
    : guardianId
      ? guardianId
      : undefined;

  return {
    patientProfileId: invalid ? '' : guardianId,
    bookingAccountId: invalid ? '' : guardianId,
    familyMemberId: !invalid && isFamilyMember ? rawFmId || null : null,
    clinicalSubjectType,
    recipientType: clinicalSubjectType,
    clinicalSubjectId: invalid ? '' : clinicalSubjectId,
    appointmentId,
    encounterId,
    isFamilyMember,
    profileLookupId,
  };
}

// =============================================================================
// Locked Backend Endpoint Builders (PROJECT.md Contracts)
// =============================================================================

export function buildFamilyProfileUrl(familyMemberId: string): string {
  return `/api/v1/doctors/clinical-subjects/family/${encodeURIComponent(stripFamilyPrefix(familyMemberId))}/profile`;
}

export function buildPatientProfileUrl(patientProfileId: string): string {
  const fmId = extractFamilyMemberIdFromTarget(patientProfileId, null);
  if (fmId) {
    return buildFamilyProfileUrl(fmId);
  }
  return `/api/v1/doctors/patients/${encodeURIComponent(stripFamilyPrefix(patientProfileId))}`;
}

export function buildMedicalRecordsUrl(
  patientId: string,
  options?: {
    familyMemberId?: string | null;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    page?: number;
    limit?: number;
    category?: string;
  }
): string {
  const fmId = extractFamilyMemberIdFromTarget(patientId, options?.familyMemberId);
  const query = new URLSearchParams();
  if (options?.page) query.set('page', String(options.page));
  if (options?.limit) query.set('limit', String(options.limit));
  if (options?.category && options.category !== 'ALL') query.set('category', options.category);

  if (fmId) {
    query.set('familyMemberId', fmId);
    query.set('recipientType', 'FAMILY_MEMBER');
  }

  const cleanPatientId = stripFamilyPrefix(patientId);
  if (options?.recipientType) {
    query.set('recipientType', options.recipientType);
  }
  const qs = query.toString();
  return `/api/v1/doctors/patients/${encodeURIComponent(cleanPatientId)}/medical-records${qs ? `?${qs}` : ''}`;
}

export function buildVitalsUrl(
  patientId: string,
  options?: {
    familyMemberId?: string | null;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    limit?: number;
  }
): string {
  const fmId = extractFamilyMemberIdFromTarget(patientId, options?.familyMemberId);
  const query = new URLSearchParams();
  if (options?.limit) query.set('limit', String(options.limit));

  if (fmId) {
    query.set('familyMemberId', fmId);
    query.set('recipientType', 'FAMILY_MEMBER');
  }

  const cleanPatientId = stripFamilyPrefix(patientId);
  if (options?.recipientType) {
    query.set('recipientType', options.recipientType);
  }
  const qs = query.toString();
  return `/api/v1/doctors/patients/${encodeURIComponent(cleanPatientId)}/vitals${qs ? `?${qs}` : ''}`;
}

export function buildPrescriptionsUrl(
  patientProfileId?: string | null,
  options?: {
    familyMemberId?: string | null;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    page?: number;
    limit?: number;
  }
): string {
  const rawPatientId = cleanStr(patientProfileId);
  const fmId = extractFamilyMemberIdFromTarget(rawPatientId, options?.familyMemberId);
  const page = options?.page ?? 1;
  const limit = options?.limit ?? 50;
  const query = new URLSearchParams();
  query.set('page', String(page));
  query.set('limit', String(limit));

  const cleanPatientId = stripFamilyPrefix(rawPatientId);
  const isPatientIdActuallyFamily =
    !cleanPatientId ||
    rawPatientId.toLowerCase().startsWith('family:') ||
    (fmId !== null && cleanPatientId.toLowerCase() === fmId.toLowerCase());

  if (fmId && isPatientIdActuallyFamily) {
    return `/api/v1/doctors/clinical-subjects/family/${encodeURIComponent(fmId)}/prescriptions?${query.toString()}`;
  }

  if (fmId) {
    query.set('familyMemberId', fmId);
    query.set('recipientType', 'FAMILY_MEMBER');
  } else if (options?.recipientType) {
    query.set('recipientType', options.recipientType);
  }

  return `/api/v1/doctors/patients/${encodeURIComponent(cleanPatientId)}/prescriptions?${query.toString()}`;
}

export function buildTimelineUrl(
  patientId: string,
  options?: {
    familyMemberId?: string | null;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    page?: number;
    limit?: number;
  }
): string {
  const fmId = extractFamilyMemberIdFromTarget(patientId, options?.familyMemberId);
  const cleanPatientId = stripFamilyPrefix(patientId);
  const query = new URLSearchParams();
  if (options?.page) query.set('page', String(options.page));
  if (options?.limit) query.set('limit', String(options.limit));
  if (fmId) {
    query.set('familyMemberId', fmId);
    query.set('recipientType', 'FAMILY_MEMBER');
  } else if (options?.recipientType) {
    query.set('recipientType', options.recipientType);
  }
  const qs = query.toString();
  return `/api/v1/doctors/patients/${encodeURIComponent(cleanPatientId)}/medical-records/timeline${qs ? `?${qs}` : ''}`;
}

export function buildMedicalRecordExportUrl(
  patientId: string,
  options?: {
    familyMemberId?: string | null;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
    format?: 'json' | 'csv';
  }
): string {
  const fmId = extractFamilyMemberIdFromTarget(patientId, options?.familyMemberId);
  const cleanPatientId = stripFamilyPrefix(patientId);
  const query = new URLSearchParams();
  query.set('format', options?.format || 'json');
  if (fmId) {
    query.set('familyMemberId', fmId);
    query.set('recipientType', 'FAMILY_MEMBER');
  } else if (options?.recipientType) {
    query.set('recipientType', options.recipientType);
  }
  return `/api/v1/doctors/patients/${encodeURIComponent(cleanPatientId)}/medical-records/export?${query.toString()}`;
}

export function matchesProfileId(
  profile: { id?: string | null; familyMemberId?: string | null; subjectType?: string | null } | null | undefined,
  requestedId?: string | null
): boolean {
  if (!profile || !requestedId) return false;
  const trimmed = requestedId.trim();
  if (!trimmed) return false;

  const isFamilyRequest = trimmed.toLowerCase().startsWith('family:');
  const targetId = stripFamilyPrefix(trimmed).toLowerCase();

  if (isFamilyRequest) {
    return (
      profile.familyMemberId?.toLowerCase() === targetId ||
      profile.id?.toLowerCase() === targetId
    );
  }

  if (profile.familyMemberId) {
    return false;
  }

  return profile.id?.toLowerCase() === targetId;
}

export function filterRecordsByClinicalSubject<
  T extends {
    patientProfileId?: string | null;
    patientId?: string | null;
    patient?: { id?: string | null } | null;
    familyMemberId?: string | null;
  },
>(
  records: T[],
  criteria: {
    activePatientId?: string | null;
    activeFamilyMemberId?: string | null;
    patientId?: string | null;
    patientUserId?: string | null;
    scopedToDedicatedFamilyEndpoint?: boolean;
  }
): T[] {
  const fmId = extractFamilyMemberIdFromTarget(
    criteria.activePatientId,
    criteria.activeFamilyMemberId
  );

  if (fmId) {
    const cleanFm = fmId.toLowerCase();
    return records.filter((r) => {
      const recFm = cleanStr(r.familyMemberId).toLowerCase();
      if (recFm) {
        return recFm === cleanFm;
      }
      return false;
    });
  }

  const targetId = stripFamilyPrefix(criteria.activePatientId).toLowerCase();
  if (!targetId) return records;

  const patientUserId = cleanStr(criteria.patientUserId).toLowerCase();
  const patientId = cleanStr(criteria.patientId).toLowerCase();

  return records.filter((r) => {
    if (cleanStr(r.familyMemberId)) {
      return false;
    }
    const recId = cleanStr(r.patientProfileId || r.patientId || r.patient?.id).toLowerCase();
    if (!recId) return true;
    return (
      recId === targetId ||
      (Boolean(patientUserId) && recId === patientUserId) ||
      (Boolean(patientId) && recId === patientId)
    );
  });
}

export interface RecordRouteCandidate {
  id: string;
  title?: string | null;
  status?: string | null;
  familyMemberId?: string | null;
  encounters?: Array<{ encounterType?: string | null }> | null;
  attachments?: Array<{ category?: string | null; mimeType?: string | null; fileName?: string | null }> | null;
}

export function getSafeReturnTo(searchParams: URLSearchParams): string | null {
  const raw = searchParams.get('returnTo');
  if (!raw) return null;
  const trimmed = raw.trim();
  if (!trimmed.startsWith('/') || trimmed.startsWith('//')) {
    return null;
  }
  return trimmed;
}

export function buildRecordViewerRoute(
  record: RecordRouteCandidate,
  subject: {
    patientId?: string | null;
    familyMemberId?: string | null;
    recipientType?: string | null;
  },
  returnTo?: string | null
): string {
  const cats = (record.attachments || []).map((a) => cleanStr(a.category).toUpperCase());
  const encType = cleanStr(record.encounters?.[0]?.encounterType).toUpperCase();
  const titleLower = cleanStr(record.title).toLowerCase();

  const isImaging =
    encType === 'IMAGING_RECORD' ||
    encType === 'RADIOLOGY' ||
    encType === 'IMAGING' ||
    cats.some((c) =>
      ['RADIOLOGY', 'IMAGING', 'DENTAL_IMAGING', 'DENTAL_XRAY', 'RETINAL_IMAGING', 'MRI', 'CT', 'XRAY', 'ULTRASOUND'].includes(c)
    ) ||
    /\b(x-?ray|mri|ct\s*scan|ultrasound|radiology|imaging|echocardiogram|angiogram|fluoroscopy|dicom)\b/i.test(titleLower);

  const isLab =
    !isImaging &&
    (encType === 'LAB_REPORT' ||
      encType === 'LAB_RESULT' ||
      cats.some((c) => ['LAB_REPORT', 'LAB_RESULT', 'LABORATORY', 'PATHOLOGY'].includes(c)) ||
      /\b(lab|laboratory|cbc|cmp|metabolic|blood\s*panel|lipid|coagulation|inr|hba1c|urinalysis|pathology)\b/i.test(titleLower));

  const encodedId = encodeURIComponent(record.id);
  const basePath = isImaging
    ? `/records/imaging/${encodedId}`
    : isLab
    ? `/records/labs/${encodedId}`
    : `/records/${encodedId}`;

  const effectiveFmId = cleanStr(subject.familyMemberId) || cleanStr(record.familyMemberId) || null;
  const routeWithSubject = appendSubjectQueryParams(basePath, {
    patientId: subject.patientId,
    familyMemberId: effectiveFmId,
    recipientType: effectiveFmId ? 'FAMILY_MEMBER' : (subject.recipientType as 'SELF' | 'FAMILY_MEMBER' | undefined) || 'SELF',
  });

  if (returnTo && returnTo.startsWith('/') && !returnTo.startsWith('//')) {
    const separator = routeWithSubject.includes('?') ? '&' : '?';
    return `${routeWithSubject}${separator}returnTo=${encodeURIComponent(returnTo)}`;
  }

  return routeWithSubject;
}
