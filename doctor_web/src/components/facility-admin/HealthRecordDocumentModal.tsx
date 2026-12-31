import React, { useEffect, useState } from 'react';
import {
  X,
  ZoomIn,
  ZoomOut,
  RotateCcw,
  Download,
  ExternalLink,
  FileText,
  AlertCircle,
  Loader2,
  Sparkles,
  Stethoscope,
  ClipboardList,
  Activity,
  FlaskConical,
  Pill,
  Lightbulb,
  CalendarClock,
  HeartPulse,
  MessageSquareText,
  FileSearch,
  Building2,
  UserRound,
  Calendar,
  Tag,
  type LucideIcon,
} from 'lucide-react';
import {
  facilityAdminApi,
  fetchProtectedFacilityFileBlob,
  useFacilityAdminQuery,
  type SubjectType,
} from '@/services/facilityAdminService';

const HIDDEN_TECHNICAL_KEYS = new Set([
  'schemaversion',
  'source',
  'verifiedbyclinician',
  'selectedsubcategory',
  'subcategory',
  'id',
  'storagekey',
  'storageurl',
  'checksum',
  'medicalrecordid',
  'patientprofileid',
  'familymemberid',
  'petid',
  'createdat',
  'updatedat',
]);

const LABEL_OVERRIDES: Record<string, string> = {
  title: 'Document Title',
  documenttype: 'Document Type',
  documentdate: 'Document Date',
  patientname: 'Patient Name',
  attendingdoctor: 'Attending Doctor',
  facilityname: 'Facility / Clinic',
  documenteddiagnosis: 'Diagnosis',
  diagnosis: 'Diagnosis',
  chiefcomplaint: 'Chief Complaint',
  clinicalsummary: 'Clinical Summary',
  clinicalnotes: 'Clinical Notes',
  clinicalfindings: 'Clinical Findings',
  examination: 'Examination',
  physicalexamination: 'Physical Examination',
  treatmentplan: 'Treatment Plan',
  managementplan: 'Management Plan',
  followupinstructions: 'Follow-Up Instructions',
  followup: 'Follow-Up',
  advisedinvestigations: 'Advised Investigations',
  laboratoryinvestigations: 'Laboratory Investigations',
  labresults: 'Lab Results',
  testresults: 'Test Results',
  recommendations: 'Recommendations',
  medications: 'Medications',
  medicationdetails: 'Medication Details',
  vitals: 'Vital Signs',
  symptoms: 'Symptoms',
  additionalfields: 'Additional Details',
  extractedfields: 'Extracted Fields',
  righteyeod: 'Right Eye (OD)',
  lefteyeos: 'Left Eye (OS)',
  specimentype: 'Specimen Type',
  vaccinename: 'Vaccine Name',
  dosenumber: 'Dose Number',
  administeredby: 'Administered By',
  batchnumber: 'Batch Number',
  procedurename: 'Procedure Name',
  toothnumber: 'Tooth Number',
  toothsurface: 'Tooth Surface',
  visualacuity: 'Visual Acuity',
  referencerange: 'Reference Range',
  testname: 'Test Name',
  weightkg: 'Weight (kg)',
  temperaturec: 'Temperature (°C)',
};

function normalizeKey(key: string): string {
  return key.replace(/[_\s-]+/g, '').toLowerCase();
}

function toDisplayLabel(key: string): string {
  const lower = key.replace(/[_\s-]+/g, '').toLowerCase();
  if (LABEL_OVERRIDES[lower]) return LABEL_OVERRIDES[lower];
  return key
    .replace(/([a-z0-9])([A-Z])/g, '$1 $2')
    .replace(/[_-]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

/**
 * Safely parses nested JSON strings without ever exposing raw JSON text to users.
 */
function safeParseValue(value: unknown): unknown {
  if (typeof value !== 'string') return value;
  const trimmed = value.trim();
  if (!trimmed) return null;
  if (
    (trimmed.startsWith('{') && trimmed.endsWith('}')) ||
    (trimmed.startsWith('[') && trimmed.endsWith(']'))
  ) {
    try {
      return JSON.parse(trimmed);
    } catch {
      return null;
    }
  }
  return trimmed;
}

function isEmptyValue(value: unknown): boolean {
  if (value === null || value === undefined) return true;
  if (typeof value === 'string') return value.trim().length === 0;
  if (Array.isArray(value)) return value.length === 0 || value.every(isEmptyValue);
  if (typeof value === 'object') {
    return Object.entries(value as Record<string, unknown>).every(
      ([k, v]) => HIDDEN_TECHNICAL_KEYS.has(k.toLowerCase()) || isEmptyValue(v),
    );
  }
  return false;
}

function formatScalarText(value: unknown): string {
  if (typeof value === 'boolean') return value ? 'Yes' : 'No';
  return String(value).trim();
}

function isSimpleScalar(value: unknown): value is string | number | boolean {
  return typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean';
}

const ReadableValue: React.FC<{ value: unknown; depth?: number }> = ({ value, depth = 0 }) => {
  const parsed = safeParseValue(value);
  if (isEmptyValue(parsed)) return null;

  if (isSimpleScalar(parsed)) {
    return (
      <p className="text-[13.5px] text-[#24212b] whitespace-pre-wrap break-words leading-[1.7]">
        {formatScalarText(parsed)}
      </p>
    );
  }

  if (Array.isArray(parsed)) {
    const items = parsed.map(safeParseValue).filter((x) => !isEmptyValue(x));
    if (items.length === 0) return null;

    const allObjects = items.every(
      (it) => typeof it === 'object' && it !== null && !Array.isArray(it),
    );
    if (allObjects) {
      return (
        <div className="divide-y divide-[#eee9f6] rounded-xl bg-[#faf9fc]">
          {items.map((obj, idx) => {
            const entries = Object.entries(obj as Record<string, unknown>).filter(
              ([k, v]) => !HIDDEN_TECHNICAL_KEYS.has(k.toLowerCase()) && !isEmptyValue(v),
            );
            return (
              <div key={idx} className="px-3.5 py-3 space-y-1.5">
                {entries.map(([k, v]) => {
                  const parsedV = safeParseValue(v);
                  const isTitleLike =
                    ['name', 'test', 'testname', 'medication', 'drug', 'drugname', 'title'].includes(
                      normalizeKey(k),
                    ) && isSimpleScalar(parsedV);
                  if (isTitleLike) {
                    return (
                      <div key={k} className="text-[13.5px] font-semibold text-[#191c1d]">
                        {formatScalarText(parsedV)}
                      </div>
                    );
                  }
                  return (
                    <div
                      key={k}
                      className="flex flex-col sm:flex-row sm:items-baseline sm:gap-3 text-[13px]"
                    >
                      <span className="text-[11px] font-semibold uppercase tracking-wide text-[#7a7583] sm:w-36 shrink-0">
                        {toDisplayLabel(k)}
                      </span>
                      <div className="min-w-0 flex-1">
                        <ReadableValue value={v} depth={depth + 1} />
                      </div>
                    </div>
                  );
                })}
              </div>
            );
          })}
        </div>
      );
    }

    return (
      <ul className="space-y-1.5 text-[13.5px] text-[#24212b]">
        {items.map((item, idx) => (
          <li key={idx} className="flex items-start gap-2.5 leading-[1.65]">
            <span className="mt-2 h-1.5 w-1.5 rounded-full bg-[#5b14b8]/60 shrink-0" />
            <div className="min-w-0 flex-1">
              <ReadableValue value={item} depth={depth + 1} />
            </div>
          </li>
        ))}
      </ul>
    );
  }

  if (typeof parsed === 'object' && parsed !== null) {
    const entries = Object.entries(parsed as Record<string, unknown>).filter(
      ([k, v]) => !HIDDEN_TECHNICAL_KEYS.has(k.toLowerCase()) && !isEmptyValue(v),
    );
    if (entries.length === 0) return null;
    return (
      <div
        className={
          depth > 0
            ? 'space-y-2 pl-3 border-l-2 border-[#e6dcf8]'
            : 'divide-y divide-[#f1edf7]'
        }
      >
        {entries.map(([k, v]) => (
          <div
            key={k}
            className={
              depth > 0
                ? 'flex flex-col sm:flex-row sm:items-baseline sm:gap-3 text-[13px]'
                : 'py-2 first:pt-0 last:pb-0 flex flex-col sm:flex-row sm:items-baseline sm:gap-3 text-[13px]'
            }
          >
            <span className="text-[11px] font-semibold uppercase tracking-wide text-[#7a7583] sm:w-40 shrink-0">
              {toDisplayLabel(k)}
            </span>
            <div className="min-w-0 flex-1">
              <ReadableValue value={v} depth={depth + 1} />
            </div>
          </div>
        ))}
      </div>
    );
  }

  return null;
};

/** Renders Vital Signs as compact scannable metric tiles when values are scalar. */
const VitalsRenderer: React.FC<{ value: unknown }> = ({ value }) => {
  const parsed = safeParseValue(value);
  if (
    parsed &&
    typeof parsed === 'object' &&
    !Array.isArray(parsed)
  ) {
    const entries = Object.entries(parsed as Record<string, unknown>).filter(
      ([k, v]) => !HIDDEN_TECHNICAL_KEYS.has(k.toLowerCase()) && !isEmptyValue(v),
    );
    const allScalar = entries.every(([, v]) => isSimpleScalar(safeParseValue(v)));
    if (allScalar && entries.length > 0) {
      return (
        <div className="grid grid-cols-2 sm:grid-cols-3 gap-2.5">
          {entries.map(([k, v]) => (
            <div
              key={k}
              className="rounded-xl bg-[#f7f4fc] px-3 py-2.5"
            >
              <div className="text-[10px] font-semibold uppercase tracking-wider text-[#7a7583]">
                {toDisplayLabel(k)}
              </div>
              <div className="mt-0.5 text-[15px] font-bold text-[#191c1d] break-words">
                {formatScalarText(safeParseValue(v))}
              </div>
            </div>
          ))}
        </div>
      );
    }
  }
  return <ReadableValue value={value} />;
};

interface ClinicalSectionConfig {
  id: string;
  title: string;
  keys: string[];
  icon: LucideIcon;
  accentClass?: string;
  renderer?: 'vitals' | 'default';
}

const CLINICAL_SECTIONS: ClinicalSectionConfig[] = [
  {
    id: 'summary',
    title: 'Clinical Summary',
    keys: ['clinicalSummary', 'summary'],
    icon: ClipboardList,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'chief-complaint',
    title: 'Chief Complaint',
    keys: ['chiefComplaint'],
    icon: MessageSquareText,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'diagnosis',
    title: 'Diagnosis',
    keys: ['documentedDiagnosis', 'diagnosis', 'diagnoses'],
    icon: Stethoscope,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'clinical-notes',
    title: 'Clinical Notes',
    keys: ['clinicalNotes', 'notes'],
    icon: FileText,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'symptoms',
    title: 'Symptoms',
    keys: ['symptoms'],
    icon: Activity,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'vitals',
    title: 'Vital Signs',
    keys: ['vitals', 'vitalSigns'],
    icon: HeartPulse,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
    renderer: 'vitals',
  },
  {
    id: 'examination',
    title: 'Clinical Findings & Examination',
    keys: ['clinicalFindings', 'findings', 'examination', 'physicalExamination'],
    icon: FileSearch,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'results',
    title: 'Test Results & Investigations',
    keys: [
      'laboratoryInvestigations',
      'labResults',
      'testResults',
      'advisedInvestigations',
      'investigations',
    ],
    icon: FlaskConical,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'treatment',
    title: 'Treatment & Management Plan',
    keys: ['treatmentPlan', 'managementPlan', 'treatment'],
    icon: ClipboardList,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'medications',
    title: 'Medication Details',
    keys: ['medications', 'medicationDetails', 'prescriptions'],
    icon: Pill,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'recommendations',
    title: 'Recommendations',
    keys: ['recommendations', 'advice'],
    icon: Lightbulb,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
  {
    id: 'followup',
    title: 'Follow-up Information',
    keys: ['followUpInstructions', 'followUp', 'followUpDate'],
    icon: CalendarClock,
    accentClass: 'bg-[#f4eeff] text-[#5b14b8]',
  },
];

const HERO_PRIMARY_KEYS = [
  { key: 'patientName', label: 'Patient Name', icon: UserRound },
  { key: 'documentType', label: 'Document Type', icon: Tag },
  { key: 'documentDate', label: 'Document Date', icon: Calendar },
  { key: 'attendingDoctor', label: 'Attending Doctor', icon: Stethoscope },
  { key: 'facilityName', label: 'Facility / Clinic', icon: Building2 },
];

const HERO_SECONDARY_KEYS = [
  'title',
  'specimenType',
  'vaccineName',
  'doseNumber',
  'administeredBy',
  'batchNumber',
  'procedureName',
  'toothNumber',
  'toothSurface',
];

const StructuredOcrSection: React.FC<{
  ocrText: string | null;
  structuredContent: Record<string, unknown> | null;
  recordCategory?: string;
  recordDate?: string;
  sourceType?: string;
}> = ({ ocrText, structuredContent, recordCategory, recordDate, sourceType }) => {
  const safePlainText =
    ocrText &&
    typeof ocrText === 'string' &&
    !ocrText.trim().startsWith('{') &&
    !ocrText.trim().startsWith('[')
      ? ocrText.trim()
      : null;

  const parsedFromPlain =
    ocrText &&
    typeof ocrText === 'string' &&
    (ocrText.trim().startsWith('{') || ocrText.trim().startsWith('['))
      ? safeParseValue(ocrText)
      : null;

  const merged: Record<string, unknown> = {
    ...(parsedFromPlain && typeof parsedFromPlain === 'object' && !Array.isArray(parsedFromPlain)
      ? (parsedFromPlain as Record<string, unknown>)
      : {}),
    ...(structuredContent || {}),
  };

  // Build normalized lookup map so keys match regardless of casing/underscores
  const mergedByNorm = new Map<string, { rawKey: string; value: unknown }>();
  for (const [k, v] of Object.entries(merged)) {
    if (HIDDEN_TECHNICAL_KEYS.has(k.toLowerCase()) || isEmptyValue(v)) continue;
    const nk = normalizeKey(k);
    if (!mergedByNorm.has(nk)) {
      mergedByNorm.set(nk, { rawKey: k, value: v });
    }
  }

  const consumedNormKeys = new Set<string>();
  const takeByKeys = (keys: string[]) => {
    const found: Array<{ rawKey: string; value: unknown }> = [];
    for (const k of keys) {
      const nk = normalizeKey(k);
      if (consumedNormKeys.has(nk)) continue;
      const hit = mergedByNorm.get(nk);
      if (hit) {
        consumedNormKeys.add(nk);
        found.push(hit);
      }
    }
    return found;
  };

  const heroPrimaryItems = HERO_PRIMARY_KEYS.map((cfg) => {
    const nk = normalizeKey(cfg.key);
    const hit = mergedByNorm.get(nk);
    if (!hit) return null;
    consumedNormKeys.add(nk);
    return { ...cfg, value: hit.value };
  }).filter((item): item is NonNullable<typeof item> => item !== null);

  const heroSecondaryItems = takeByKeys(HERO_SECONDARY_KEYS);

  const renderedSections = CLINICAL_SECTIONS.map((sec) => {
    const items = takeByKeys(sec.keys);
    if (items.length === 0) return null;
    return { config: sec, items };
  }).filter((sec): sec is NonNullable<typeof sec> => sec !== null);

  const otherEntries = Array.from(mergedByNorm.entries())
    .filter(([nk]) => !consumedNormKeys.has(nk))
    .map(([, entry]) => entry);

  const showAiBadge = Boolean(
    sourceType && /ocr/i.test(sourceType),
  );

  const heroDate = (() => {
    const dateItem = heroPrimaryItems.find((i) => i.key === 'documentDate');
    if (dateItem && isSimpleScalar(dateItem.value)) return formatScalarText(dateItem.value);
    return recordDate || null;
  })();

  const hasContent =
    Boolean(safePlainText) ||
    heroPrimaryItems.length > 0 ||
    heroSecondaryItems.length > 0 ||
    renderedSections.length > 0 ||
    otherEntries.length > 0;

  if (!hasContent) {
    return (
      <div className="rounded-2xl border border-[#ebe6f4] bg-white shadow-[0_1px_3px_rgba(25,28,29,0.04)] overflow-hidden">
        <div className="px-5 py-4 border-b border-[#f0ecf7] flex items-center gap-3">
          <div className="h-9 w-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
            <FileText size={18} />
          </div>
          <div className="min-w-0">
            <h3 className="text-[15px] font-bold text-[#191c1d] tracking-tight">
              Extracted Medical Report
            </h3>
            {(recordCategory || recordDate) && (
              <p className="text-xs text-[#7a7583] mt-0.5 truncate">
                {[recordCategory, recordDate].filter(Boolean).join(' • ')}
              </p>
            )}
          </div>
        </div>
        <div className="px-6 py-12 text-center">
          <div className="mx-auto mb-3 h-11 w-11 rounded-2xl bg-[#f7f4fc] text-[#8d7ea8] flex items-center justify-center">
            <FileSearch size={20} />
          </div>
          <p className="text-sm font-medium text-[#494552]">
            No extracted report content available
          </p>
          <p className="mt-1 text-xs text-[#7a7583]">
            This record does not have OCR extracted text stored yet.
          </p>
        </div>
      </div>
    );
  }

  return (
    <div className="rounded-2xl border border-[#ebe6f4] bg-white shadow-[0_1px_3px_rgba(25,28,29,0.04)] overflow-hidden">
      {/* 1. Compact Report Header */}
      <div className="px-5 py-4 border-b border-[#f0ecf7] bg-white flex flex-wrap items-center justify-between gap-2.5">
        <div className="flex items-center gap-3 min-w-0">
          <div className="h-9 w-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
            <FileText size={18} />
          </div>
          <div className="min-w-0">
            <div className="flex flex-wrap items-center gap-2">
              <h3 className="text-[15px] font-bold text-[#191c1d] tracking-tight leading-snug">
                Extracted Medical Report
              </h3>
              {showAiBadge && (
                <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-[#f4eeff] text-[#5b14b8] text-[10.5px] font-semibold tracking-wide">
                  <Sparkles size={11} />
                  AI Extracted
                </span>
              )}
            </div>
            {(recordCategory || heroDate) && (
              <p className="text-[11.5px] text-[#7a7583] mt-0.5 truncate">
                {[recordCategory, heroDate].filter(Boolean).join(' • ')}
              </p>
            )}
          </div>
        </div>
      </div>

      {/* 2. Document Overview / Hero Section */}
      {(heroPrimaryItems.length > 0 || heroSecondaryItems.length > 0) && (
        <div className="px-5 py-4 bg-gradient-to-br from-[#f8f5ff] via-[#faf9fd] to-white border-b border-[#efeaf7]">
          {heroPrimaryItems.length > 0 && (
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-x-6 gap-y-3.5">
              {heroPrimaryItems.map((item) => {
                const Icon = item.icon;
                const isWide = item.key === 'facilityName';
                return (
                  <div
                    key={item.key}
                    className={`min-w-0 ${isWide && heroPrimaryItems.length % 2 === 1 ? 'sm:col-span-2' : ''}`}
                  >
                    <div className="flex items-center gap-1.5 text-[10px] font-semibold uppercase tracking-wider text-[#7a7583]">
                      <Icon size={11} className="text-[#5b14b8]/75 shrink-0" />
                      <span>{item.label}</span>
                    </div>
                    <div className="mt-1 text-[14px] font-semibold text-[#191c1d] break-words leading-snug">
                      {isSimpleScalar(item.value) ? (
                        formatScalarText(item.value)
                      ) : (
                        <ReadableValue value={item.value} />
                      )}
                    </div>
                  </div>
                );
              })}
            </div>
          )}

          {heroSecondaryItems.length > 0 && (
            <div
              className={`${
                heroPrimaryItems.length > 0 ? 'mt-4 pt-3.5 border-t border-[#ebe4f5]' : ''
              } grid grid-cols-1 sm:grid-cols-2 gap-x-6 gap-y-3`}
            >
              {heroSecondaryItems.map(({ rawKey, value }) => (
                <div key={rawKey} className="min-w-0">
                  <div className="text-[10px] font-semibold uppercase tracking-wider text-[#7a7583]">
                    {toDisplayLabel(rawKey)}
                  </div>
                  <div className="mt-0.5 text-[13.5px] font-medium text-[#24212b] break-words leading-snug">
                    {isSimpleScalar(value) ? (
                      formatScalarText(value)
                    ) : (
                      <ReadableValue value={value} />
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* 3. Clinical Information Sections */}
      <div className="divide-y divide-[#f0ecf7]">
        {renderedSections.map(({ config, items }) => {
          const Icon = config.icon;
          const isDiagnosis = config.id === 'diagnosis';
          return (
            <section key={config.id} className="px-5 py-4 space-y-2.5">
              <div className="flex items-center gap-2.5">
                <span
                  className={`h-7 w-7 rounded-lg flex items-center justify-center shrink-0 ${
                    config.accentClass || 'bg-[#f4eeff] text-[#5b14b8]'
                  }`}
                >
                  <Icon size={14} />
                </span>
                <h4 className="text-[12px] font-bold uppercase tracking-wider text-[#3a2f4d]">
                  {config.title}
                </h4>
              </div>

              <div
                className={
                  isDiagnosis
                    ? 'space-y-2.5 pl-3.5 border-l-2 border-[#5b14b8]/60 bg-[#faf8ff] rounded-r-xl py-2.5 pr-3.5'
                    : 'space-y-3 pl-0.5'
                }
              >
                {items.map(({ rawKey, value }) => (
                  <div key={rawKey} className="space-y-1">
                    {items.length > 1 && (
                      <div className="text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
                        {toDisplayLabel(rawKey)}
                      </div>
                    )}
                    {config.renderer === 'vitals' ? (
                      <VitalsRenderer value={value} />
                    ) : (
                      <ReadableValue value={value} />
                    )}
                  </div>
                ))}
              </div>
            </section>
          );
        })}

        {safePlainText && (
          <section className="px-5 py-4 space-y-2.5">
            <div className="flex items-center gap-2.5">
              <span className="h-7 w-7 rounded-lg bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
                <FileText size={14} />
              </span>
              <h4 className="text-[12px] font-bold uppercase tracking-wider text-[#3a2f4d]">
                Extracted Notes
              </h4>
            </div>
            <p className="text-[13.5px] text-[#24212b] whitespace-pre-wrap break-words leading-[1.75] pl-0.5">
              {safePlainText}
            </p>
          </section>
        )}

        {otherEntries.map(({ rawKey, value }) => (
          <section key={rawKey} className="px-5 py-4 space-y-2.5">
            <div className="flex items-center gap-2.5">
              <span className="h-7 w-7 rounded-lg bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
                <ClipboardList size={14} />
              </span>
              <h4 className="text-[12px] font-bold uppercase tracking-wider text-[#3a2f4d]">
                {toDisplayLabel(rawKey)}
              </h4>
            </div>
            <div className="pl-0.5">
              <ReadableValue value={value} />
            </div>
          </section>
        ))}
      </div>
    </div>
  );
};

export const HealthRecordDocumentModal: React.FC<{
  recordId: string;
  subjectType: SubjectType;
  subjectId: string;
  onClose: () => void;
}> = ({ recordId, subjectType, subjectId, onClose }) => {
  const { data: detail, isLoading, error } = useFacilityAdminQuery(
    () => facilityAdminApi.getHealthRecordDetail(recordId, subjectType, subjectId),
    [recordId, subjectType, subjectId],
    { enabled: Boolean(recordId && subjectId) },
  );

  const [selectedAttIdx, setSelectedAttIdx] = useState(0);
  const [fileUrl, setFileUrl] = useState<string | null>(null);
  const [fileMime, setFileMime] = useState<string>('');
  const [fileLoading, setFileLoading] = useState(false);
  const [fileError, setFileError] = useState<string | null>(null);
  const [zoom, setZoom] = useState(1);

  const attachments = detail?.attachments || [];
  const activeAtt = attachments[selectedAttIdx] || attachments[0] || null;

  useEffect(() => {
    setSelectedAttIdx(0);
    setZoom(1);
  }, [recordId]);

  useEffect(() => {
    let active = true;
    let created: string | null = null;

    if (!activeAtt?.url) {
      setFileUrl(null);
      setFileMime('');
      setFileError(null);
      setFileLoading(false);
      return;
    }

    setFileLoading(true);
    setFileError(null);
    fetchProtectedFacilityFileBlob(activeAtt.url)
      .then((res) => {
        if (!active) {
          if (res?.url) URL.revokeObjectURL(res.url);
          return;
        }
        if (!res) {
          setFileUrl(null);
          setFileError('Unable to load the original document.');
          return;
        }
        created = res.url;
        setFileUrl(res.url);
        setFileMime(res.mimeType || activeAtt.mimeType);
      })
      .catch(() => {
        if (active) {
          setFileUrl(null);
          setFileError('Unable to load the original document.');
        }
      })
      .finally(() => {
        if (active) setFileLoading(false);
      });

    return () => {
      active = false;
      if (created) URL.revokeObjectURL(created);
    };
  }, [activeAtt?.url, activeAtt?.mimeType]);

  const isPdf =
    fileMime.toLowerCase().includes('pdf') ||
    (activeAtt?.fileName || '').toLowerCase().endsWith('.pdf');
  const isImage = fileMime.toLowerCase().startsWith('image/');

  return (
    <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-2 sm:p-4">
      <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl w-full max-w-6xl max-h-[94vh] flex flex-col overflow-hidden">
        {/* Header */}
        <div className="px-5 py-4 border-b border-[#f0ecf7] flex items-start justify-between gap-3 bg-[#faf8ff]">
          <div className="min-w-0">
            <h2 className="text-lg font-bold text-[#191c1d] truncate">
              {detail?.title || 'Health Record Document'}
            </h2>
            {detail && (
              <div className="mt-1 flex flex-wrap items-center gap-2 text-xs">
                <span className="px-2 py-0.5 rounded-full bg-[#f3efff] text-[#5b14b8] font-semibold">
                  {detail.category}
                </span>
                {detail.subcategory && (
                  <span className="px-2 py-0.5 rounded-full bg-slate-100 text-[#494552] font-medium">
                    {detail.subcategory === 'LAB_REPORT'
                      ? 'Lab Report'
                      : detail.subcategory === 'PRESCRIPTION'
                      ? 'Prescription'
                      : 'Immunization'}
                  </span>
                )}
                <span className="text-[#7a7583]">{detail.recordDate}</span>
                <span className="text-[#7a7583]">• {detail.status}</span>
              </div>
            )}
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close document viewer"
            className="p-2 rounded-xl hover:bg-[#e8e4ef] text-[#494552]"
          >
            <X size={20} />
          </button>
        </div>

        {/* Body */}
        <div className="flex-1 overflow-y-auto p-4 sm:p-5">
          {isLoading ? (
            <div className="py-16 flex items-center justify-center gap-2 text-sm text-[#7a7583]">
              <Loader2 size={20} className="animate-spin text-[#5b14b8]" />
              Loading record details...
            </div>
          ) : error || !detail ? (
            <div className="p-4 rounded-xl bg-red-50 border border-red-200 text-sm text-red-700 flex items-center gap-2">
              <AlertCircle size={18} />
              {error?.message || 'Unable to load this health record.'}
            </div>
          ) : (
            <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
              {/* A. Original Uploaded Document */}
              <div className="space-y-3">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <h3 className="text-sm font-bold text-[#191c1d] flex items-center gap-1.5">
                    <FileText size={16} className="text-[#5b14b8]" />
                    Original Uploaded Document
                  </h3>
                  {fileUrl && (
                    <div className="flex items-center gap-1.5">
                      {isImage && (
                        <>
                          <button
                            type="button"
                            onClick={() => setZoom((z) => Math.max(0.5, Number((z - 0.25).toFixed(2))))}
                            className="p-1.5 rounded-lg border border-[#e8e4ef] hover:bg-[#f3efff]"
                            aria-label="Zoom out"
                          >
                            <ZoomOut size={14} />
                          </button>
                          <button
                            type="button"
                            onClick={() => setZoom(1)}
                            className="p-1.5 rounded-lg border border-[#e8e4ef] hover:bg-[#f3efff]"
                            aria-label="Reset zoom"
                          >
                            <RotateCcw size={14} />
                          </button>
                          <button
                            type="button"
                            onClick={() => setZoom((z) => Math.min(3, Number((z + 0.25).toFixed(2))))}
                            className="p-1.5 rounded-lg border border-[#e8e4ef] hover:bg-[#f3efff]"
                            aria-label="Zoom in"
                          >
                            <ZoomIn size={14} />
                          </button>
                        </>
                      )}
                      <a
                        href={fileUrl}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="p-1.5 rounded-lg border border-[#e8e4ef] hover:bg-[#f3efff]"
                        aria-label="Open original document"
                      >
                        <ExternalLink size={14} />
                      </a>
                      <a
                        href={fileUrl}
                        download={activeAtt?.fileName || 'document'}
                        className="p-1.5 rounded-lg border border-[#e8e4ef] hover:bg-[#f3efff]"
                        aria-label="Download original document"
                      >
                        <Download size={14} />
                      </a>
                    </div>
                  )}
                </div>

                {attachments.length > 1 && (
                  <div className="flex flex-wrap gap-1.5">
                    {attachments.map((att, idx) => (
                      <button
                        key={att.id}
                        type="button"
                        onClick={() => {
                          setSelectedAttIdx(idx);
                          setZoom(1);
                        }}
                        className={`px-2.5 py-1 rounded-lg text-xs font-medium border truncate max-w-[200px] ${
                          idx === selectedAttIdx
                            ? 'bg-[#f3efff] border-[#5b14b8] text-[#5b14b8]'
                            : 'bg-white border-[#e8e4ef] text-[#494552]'
                        }`}
                      >
                        {att.fileName}
                      </button>
                    ))}
                  </div>
                )}

                <div className="rounded-xl border border-[#e8e4ef] bg-[#faf8ff] min-h-[320px] max-h-[65vh] overflow-auto flex items-center justify-center p-2">
                  {!activeAtt ? (
                    <div className="p-6 text-center text-sm text-[#7a7583]">
                      No original uploaded file attached to this record.
                    </div>
                  ) : fileLoading ? (
                    <div className="flex items-center gap-2 text-sm text-[#7a7583]">
                      <Loader2 size={18} className="animate-spin text-[#5b14b8]" />
                      Loading original document...
                    </div>
                  ) : fileError || !fileUrl ? (
                    <div className="p-6 text-center text-sm text-red-700">
                      {fileError || 'Original document could not be loaded.'}
                    </div>
                  ) : isPdf ? (
                    <iframe
                      src={fileUrl}
                      title={activeAtt.fileName}
                      className="w-full h-[60vh] rounded-lg bg-white"
                    />
                  ) : isImage ? (
                    <img
                      src={fileUrl}
                      alt={activeAtt.fileName}
                      style={{ transform: `scale(${zoom})`, transformOrigin: 'top center' }}
                      className="max-w-full h-auto rounded-lg transition-transform"
                    />
                  ) : (
                    <div className="p-6 text-center text-sm text-[#494552] space-y-2">
                      <p>Preview unavailable for this file type.</p>
                      <a
                        href={fileUrl}
                        download={activeAtt.fileName}
                        className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#5b14b8] text-white text-xs font-semibold"
                      >
                        <Download size={14} /> Download File
                      </a>
                    </div>
                  )}
                </div>
              </div>

              {/* B. OCR Extracted Text (Never raw JSON) */}
              <div className="min-w-0">
                <div className="max-h-[70vh] overflow-y-auto pr-1">
                  <StructuredOcrSection
                    ocrText={detail.ocrText}
                    structuredContent={detail.structuredContent}
                    recordCategory={detail.category}
                    recordDate={detail.recordDate}
                    sourceType={detail.sourceType}
                  />
                </div>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
