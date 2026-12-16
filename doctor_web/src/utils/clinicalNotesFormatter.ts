export interface ClinicalNoteField {
  label: string;
  value: string;
}

export interface ClinicalNoteSection {
  title: string;
  items: ClinicalNoteField[];
}

export type ClinicalDocumentCategory =
  | 'PRESCRIPTION'
  | 'LAB'
  | 'RADIOLOGY'
  | 'CLINICAL'
  | 'OTHER';

export interface StructuredMedicationItem {
  name: string;
  strength?: string;
  dosage?: string;
  frequency?: string;
  duration?: string;
  instructions?: string;
}

export interface StructuredLabResultItem {
  test: string;
  value?: string;
  unit?: string;
  referenceRange?: string;
  abnormalFlag?: string | null;
}

export interface ParsedClinicalNotes {
  kind: 'empty' | 'plain' | 'structured';
  plainText: string | null;
  sourceLabel: string | null;
  verifiedByClinician: boolean | null;
  isOcrDerived: boolean;
  documentTitle: string | null;
  documentTypeLabel: string | null;
  inferredCategory: ClinicalDocumentCategory | null;
  documentDate: string | null;
  facilityName: string | null;
  attendingDoctor: string | null;
  patientName: string | null;
  medications: StructuredMedicationItem[];
  labResults: StructuredLabResultItem[];
  narrative: string | null;
  sections: ClinicalNoteSection[];
}

const TECHNICAL_METADATA_KEYS = new Set([
  'schemaversion',
  'source',
  'verifiedbyclinician',
  'ocrjobid',
  'attachmentid',
  'extractionengine',
  'confidence',
  'overallconfidence',
  'confidencelevel',
  'isidentitymismatch',
  'targetprofileid',
  'targetpatientname',
  'documentsubjectname',
  'autoapprovalblockedreason',
]);

const HEADER_FIELD_LABELS: Record<string, string> = {
  title: 'Document Title',
  documenttype: 'Document Type',
  documentdate: 'Document Date',
  facilityname: 'Facility / Department',
  providerorfacility: 'Provider / Facility',
  clinicname: 'Clinic',
  prescribingdoctor: 'Clinician',
  attendingdoctor: 'Clinician',
  doctorname: 'Clinician',
  patientname: 'Document Patient Name',
};

const NARRATIVE_FIELD_LABELS: Record<string, string> = {
  findings: 'Findings',
  examination: 'Examination',
  observations: 'Observations',
  documenteddiagnosis: 'Documented Diagnosis',
  clinicalnotes: 'Clinical Notes',
  summarytext: 'Summary',
  treatmentplan: 'Treatment Plan',
  followupinstructions: 'Follow-Up Instructions',
  recommendations: 'Recommendations',
};

function humanizeKey(raw: string): string {
  return raw
    .replace(/([a-z])([A-Z])/g, '$1 $2')
    .replace(/[_-]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

function normalizeKey(raw: string): string {
  return raw.toLowerCase().replace(/[^a-z0-9]/g, '');
}

function tryParseJsonInput(raw: unknown): Record<string, unknown> | null {
  if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
    return raw as Record<string, unknown>;
  }
  if (typeof raw !== 'string') return null;

  let candidate = raw.trim();
  if (!candidate) return null;

  // Handle double-encoded JSON string like "\"{\\\"schemaVersion\\\":...}\""
  if (candidate.startsWith('"') && candidate.endsWith('"')) {
    try {
      const inner = JSON.parse(candidate);
      if (typeof inner === 'string') {
        candidate = inner.trim();
      } else if (inner && typeof inner === 'object' && !Array.isArray(inner)) {
        return inner as Record<string, unknown>;
      }
    } catch {
      return null;
    }
  }

  if (!candidate.startsWith('{')) return null;
  try {
    const parsed = JSON.parse(candidate);
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    return null;
  }
  return null;
}

function asCleanString(val: unknown): string | undefined {
  if (val === null || val === undefined) return undefined;
  const str = String(val).trim();
  return str.length > 0 ? str : undefined;
}

function formatMedicationEntry(obj: Record<string, unknown>): StructuredMedicationItem | null {
  const name =
    asCleanString(obj.name) ||
    asCleanString(obj.medicationName) ||
    asCleanString(obj.drugName) ||
    asCleanString(obj.medication);
  if (!name) return null;

  return {
    name,
    strength: asCleanString(obj.strength) || asCleanString(obj.doseStrength),
    dosage: asCleanString(obj.dosage) || asCleanString(obj.dose),
    frequency: asCleanString(obj.frequency) || asCleanString(obj.schedule),
    duration: asCleanString(obj.duration),
    instructions: asCleanString(obj.instructions) || asCleanString(obj.notes),
  };
}

function formatLabEntry(obj: Record<string, unknown>): StructuredLabResultItem | null {
  const test =
    asCleanString(obj.test) ||
    asCleanString(obj.testName) ||
    asCleanString(obj.name) ||
    asCleanString(obj.parameter);
  if (!test) return null;

  return {
    test,
    value: asCleanString(obj.value) || asCleanString(obj.result),
    unit: asCleanString(obj.unit) || asCleanString(obj.units),
    referenceRange:
      asCleanString(obj.referenceRange) ||
      asCleanString(obj.normalRange) ||
      asCleanString(obj.range),
    abnormalFlag: asCleanString(obj.abnormalFlag) || asCleanString(obj.flag) || null,
  };
}

function formatValue(val: unknown): string {
  if (val === null || val === undefined) return '';
  if (typeof val === 'string') return val.trim();
  if (typeof val === 'number' || typeof val === 'boolean') return String(val);
  if (Array.isArray(val)) {
    return val
      .map((item) => {
        if (item && typeof item === 'object') {
          const obj = item as Record<string, unknown>;
          if ('label' in obj && 'value' in obj) {
            return `${String(obj.label)}: ${String(obj.value)}`;
          }
          if ('test' in obj || 'testName' in obj || 'parameter' in obj) {
            const lab = formatLabEntry(obj);
            if (lab) {
              const valWithUnit = [lab.value, lab.unit].filter(Boolean).join(' ');
              const rangePart = lab.referenceRange ? `(Ref: ${lab.referenceRange})` : '';
              const flagPart = lab.abnormalFlag ? `[${lab.abnormalFlag}]` : '';
              return [lab.test, valWithUnit, rangePart, flagPart].filter(Boolean).join(' • ');
            }
          }
          if ('name' in obj || 'medicationName' in obj || 'drugName' in obj) {
            const med = formatMedicationEntry(obj);
            if (med) {
              return [med.name, med.strength, med.dosage, med.frequency, med.duration, med.instructions]
                .filter(Boolean)
                .join(' • ');
            }
          }
          return Object.entries(obj)
            .filter(([, v]) => v !== null && v !== undefined && String(v).trim() !== '')
            .map(([k, v]) => `${humanizeKey(k)}: ${String(v)}`)
            .join(', ');
        }
        return String(item);
      })
      .filter(Boolean)
      .join('\n');
  }
  if (typeof val === 'object') {
    return Object.entries(val as Record<string, unknown>)
      .filter(([, v]) => v !== null && v !== undefined && String(v).trim() !== '')
      .map(([k, v]) => `${humanizeKey(k)}: ${String(v)}`)
      .join(' • ');
  }
  return String(val);
}

export function classifyDocumentType(
  rawType?: string | null,
  title?: string | null
): ClinicalDocumentCategory | null {
  const combined = `${rawType || ''} ${title || ''}`
    .toLowerCase()
    .replace(/[_-]+/g, ' ');
  if (!combined.trim()) return null;

  if (/\b(prescription|rx|medication order)\b/.test(combined)) {
    return 'PRESCRIPTION';
  }
  if (/\b(lab|laboratory|pathology|blood|cbc|cmp|panel|a1c|urinalysis|diagnostics)\b/.test(combined)) {
    return 'LAB';
  }
  if (/\b(imaging|radiology|x-ray|xray|mri|ct\b|ultrasound|scan|mammogram|fluoroscopy)\b/.test(combined)) {
    return 'RADIOLOGY';
  }
  if (/\b(clinical|consultation|discharge|progress note|encounter|visit|summary)\b/.test(combined)) {
    return 'CLINICAL';
  }
  return 'OTHER';
}

export function formatCategoryDisplayName(category?: string | null): string {
  const upper = (category || '').toUpperCase();
  switch (upper) {
    case 'PRESCRIPTION':
      return 'Prescription';
    case 'LAB':
    case 'LAB_REPORT':
    case 'LAB_RESULT':
      return 'Laboratory Report';
    case 'RADIOLOGY':
    case 'IMAGING':
      return 'Imaging Report';
    case 'CLINICAL':
    case 'CLINICAL_REPORT':
    case 'CLINICAL_NOTE':
      return 'Clinical Report';
    case 'PATHOLOGY':
      return 'Pathology Report';
    default:
      return category ? humanizeKey(category) : 'Medical Document';
  }
}

export function detectClassificationMismatch(
  backendCategoryOrType?: string | null,
  ocrDocumentTypeLabel?: string | null,
  ocrTitle?: string | null
): string | null {
  if (!ocrDocumentTypeLabel && !ocrTitle) return null;
  const ocrCat = classifyDocumentType(ocrDocumentTypeLabel, ocrTitle);
  const backendCat = classifyDocumentType(backendCategoryOrType, undefined);
  if (!ocrCat || !backendCat || ocrCat === 'OTHER' || backendCat === 'OTHER') return null;
  if (ocrCat === backendCat) return null;

  const expectedLabel = ocrDocumentTypeLabel || formatCategoryDisplayName(ocrCat);
  const storedLabel = formatCategoryDisplayName(backendCategoryOrType);
  return `Classification mismatch: Stored under ${storedLabel}, but OCR document metadata identifies this as a ${expectedLabel}.`;
}

export function escapeHtml(input: string): string {
  return input
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function looksLikeMalformedJson(text: string): boolean {
  const t = text.trim();
  return (t.startsWith('{') || t.startsWith('[')) && !tryParseJsonInput(t);
}

export function parseClinicalNotes(raw?: unknown): ParsedClinicalNotes {
  const emptyResult: ParsedClinicalNotes = {
    kind: 'empty',
    plainText: null,
    sourceLabel: null,
    verifiedByClinician: null,
    isOcrDerived: false,
    documentTitle: null,
    documentTypeLabel: null,
    inferredCategory: null,
    documentDate: null,
    facilityName: null,
    attendingDoctor: null,
    patientName: null,
    medications: [],
    labResults: [],
    narrative: null,
    sections: [],
  };

  if (raw === null || raw === undefined) return emptyResult;
  if (typeof raw === 'string' && !raw.trim()) return emptyResult;

  const jsonObj = tryParseJsonInput(raw);
  if (!jsonObj) {
    const rawStr = typeof raw === 'string' ? raw.trim() : '';
    if (!rawStr) return emptyResult;
    if (looksLikeMalformedJson(rawStr)) {
      return {
        ...emptyResult,
        kind: 'plain',
        plainText: 'Structured clinical document data could not be fully parsed. Please inspect the original attached document.',
      };
    }
    if (/^Document field:\s*label:/im.test(rawStr)) {
      const lines = rawStr.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
      const parsedFields = new Map<string, string>();
      for (const line of lines) {
        const m = line.match(/^Document field:\s*label:\s*([^;]+);\s*value:\s*(.*)$/i);
        if (!m) continue;
        const rawLabel = m[1].replace(/^data\s+/i, '').trim();
        const val = m[2].trim();
        if (!rawLabel || !val) continue;
        parsedFields.set(normalizeKey(rawLabel), val);
      }
      const docType = parsedFields.get('documenttype') || null;
      const docTitle = parsedFields.get('title') || null;
      const isNonClinicalScreenshot = (text: string) =>
        /mobile app interface|screenshot|placeholder|upload birth certificate|max \d+\s*mb/i.test(text);

      const narrativeKeys = ['clinicalnotes', 'summarytext', 'findings', 'impression', 'diagnosis', 'conclusion'];
      const validFindings: ClinicalNoteField[] = [];
      for (const nk of narrativeKeys) {
        const val = parsedFields.get(nk);
        if (val && !isNonClinicalScreenshot(val)) {
          validFindings.push({
            label: NARRATIVE_FIELD_LABELS[nk] || humanizeKey(nk),
            value: val,
          });
        }
      }

      const sections: ClinicalNoteSection[] = [];
      if (validFindings.length > 0) {
        sections.push({ title: 'Clinical Findings', items: validFindings });
      }

      return {
        ...emptyResult,
        kind: 'structured',
        isOcrDerived: true,
        verifiedByClinician: false,
        sourceLabel: 'Patient-Submitted Document (OCR Extracted)',
        documentTypeLabel: docType ? formatCategoryDisplayName(docType) : null,
        documentTitle: docTitle,
        sections,
      };
    }

    // Plain text: strip internal [OCR-VERIFIED:...] marker only for clean display
    const cleanedPlain = rawStr.replace(/\[OCR-VERIFIED:[^\]]+\]/g, '').trim();
    return {
      ...emptyResult,
      kind: 'plain',
      plainText: cleanedPlain || rawStr,
    };
  }

  const sourceRaw = typeof jsonObj.source === 'string' ? jsonObj.source : null;
  const sourceLabel =
    sourceRaw === 'PATIENT_OCR_CONFIRMED'
      ? 'Patient-Submitted Document (OCR Extracted)'
      : sourceRaw
      ? humanizeKey(sourceRaw)
      : null;
  const verifiedByClinician =
    typeof jsonObj.verifiedByClinician === 'boolean' ? jsonObj.verifiedByClinician : null;
  const schemaVersion = typeof jsonObj.schemaVersion === 'string' ? jsonObj.schemaVersion : '';
  const isOcrDerived = Boolean(
    sourceRaw?.toUpperCase().includes('OCR') ||
      schemaVersion.toLowerCase().includes('ocr') ||
      'ocrJobId' in jsonObj ||
      verifiedByClinician === false
  );

  const summaryItems: ClinicalNoteField[] = [];
  const findingsItems: ClinicalNoteField[] = [];
  const vitalsItems: ClinicalNoteField[] = [];
  const medsAndLabsItems: ClinicalNoteField[] = [];
  const additionalItems: ClinicalNoteField[] = [];
  const medications: StructuredMedicationItem[] = [];
  const labResults: StructuredLabResultItem[] = [];
  const seenAdditionalKeys = new Set<string>();

  const pushAdditional = (label: string, value: string) => {
    const cleanLabel = label.trim();
    const cleanValue = value.trim();
    if (!cleanLabel || !cleanValue) return;
    const norm = normalizeKey(cleanLabel);
    if (TECHNICAL_METADATA_KEYS.has(norm) || seenAdditionalKeys.has(norm)) return;
    seenAdditionalKeys.add(norm);
    additionalItems.push({ label: cleanLabel, value: cleanValue });
  };

  for (const [key, value] of Object.entries(jsonObj)) {
    const normKey = normalizeKey(key);
    if (TECHNICAL_METADATA_KEYS.has(normKey)) continue;

    if (HEADER_FIELD_LABELS[normKey]) {
      const formatted = formatValue(value);
      if (formatted) {
        summaryItems.push({ label: HEADER_FIELD_LABELS[normKey], value: formatted });
      }
      continue;
    }

    if (NARRATIVE_FIELD_LABELS[normKey]) {
      const formatted = formatValue(value);
      if (formatted) {
        findingsItems.push({ label: NARRATIVE_FIELD_LABELS[normKey], value: formatted });
      }
      continue;
    }

    if (normKey === 'vitals' && value && typeof value === 'object' && !Array.isArray(value)) {
      for (const [vk, vv] of Object.entries(value as Record<string, unknown>)) {
        const formatted = formatValue(vv);
        if (formatted) vitalsItems.push({ label: humanizeKey(vk), value: formatted });
      }
      continue;
    }

    if (normKey === 'medications' && Array.isArray(value)) {
      for (const item of value) {
        if (item && typeof item === 'object') {
          const med = formatMedicationEntry(item as Record<string, unknown>);
          if (med) medications.push(med);
        }
      }
      const formatted = formatValue(value);
      if (formatted) {
        medsAndLabsItems.push({ label: 'Medications', value: formatted });
      }
      continue;
    }

    if (
      (normKey === 'laboratoryinvestigations' || normKey === 'labresults' || normKey === 'tests') &&
      Array.isArray(value)
    ) {
      for (const item of value) {
        if (item && typeof item === 'object') {
          const lab = formatLabEntry(item as Record<string, unknown>);
          if (lab) labResults.push(lab);
        }
      }
      const formatted = formatValue(value);
      if (formatted) {
        medsAndLabsItems.push({ label: 'Laboratory Investigations', value: formatted });
      }
      continue;
    }

    if (normKey === 'additionalfields' && Array.isArray(value)) {
      for (const entry of value) {
        if (entry && typeof entry === 'object') {
          const obj = entry as Record<string, unknown>;
          const lbl = String(obj.label || obj.name || '').trim();
          const val = formatValue(obj.value);
          if (lbl && val) pushAdditional(lbl, val);
        }
      }
      continue;
    }

    if (normKey === 'extractedfields' && value && typeof value === 'object' && !Array.isArray(value)) {
      for (const [ek, ev] of Object.entries(value as Record<string, unknown>)) {
        const ekNorm = normalizeKey(ek);
        if (ekNorm === 'medications' && Array.isArray(ev)) {
          for (const item of ev) {
            if (item && typeof item === 'object') {
              const med = formatMedicationEntry(item as Record<string, unknown>);
              if (med) medications.push(med);
            }
          }
        }
        if (
          (ekNorm === 'laboratoryinvestigations' || ekNorm === 'labresults' || ekNorm === 'tests') &&
          Array.isArray(ev)
        ) {
          for (const item of ev) {
            if (item && typeof item === 'object') {
              const lab = formatLabEntry(item as Record<string, unknown>);
              if (lab) labResults.push(lab);
            }
          }
        }
        pushAdditional(humanizeKey(ek), formatValue(ev));
      }
      continue;
    }

    const fallbackFormatted = formatValue(value);
    if (fallbackFormatted) {
      pushAdditional(humanizeKey(key), fallbackFormatted);
    }
  }

  const sections: ClinicalNoteSection[] = [];
  if (findingsItems.length > 0) sections.push({ title: 'Clinical Findings & Observations', items: findingsItems });
  if (vitalsItems.length > 0) sections.push({ title: 'Documented Vitals', items: vitalsItems });
  if (medsAndLabsItems.length > 0) sections.push({ title: 'Medications & Investigations', items: medsAndLabsItems });
  if (summaryItems.length > 0) sections.push({ title: 'Document Summary', items: summaryItems });
  if (additionalItems.length > 0) sections.push({ title: 'Extracted Document Details', items: additionalItems });

  const documentTitle = asCleanString(jsonObj.title) || null;
  const documentTypeLabel = asCleanString(jsonObj.documentType) || null;
  const documentDate = asCleanString(jsonObj.documentDate) || null;
  const facilityName =
    asCleanString(jsonObj.facilityName) ||
    asCleanString(jsonObj.providerOrFacility) ||
    asCleanString(jsonObj.clinicName) ||
    null;
  const attendingDoctor =
    asCleanString(jsonObj.attendingDoctor) ||
    asCleanString(jsonObj.prescribingDoctor) ||
    asCleanString(jsonObj.doctorName) ||
    null;
  const patientName = asCleanString(jsonObj.patientName) || null;
  const inferredCategory = classifyDocumentType(documentTypeLabel, documentTitle);
  const narrative = findingsItems.map((i) => `${i.label}: ${i.value}`).join('\n') || null;

  return {
    kind: 'structured',
    plainText: null,
    sourceLabel,
    verifiedByClinician,
    isOcrDerived,
    documentTitle,
    documentTypeLabel,
    inferredCategory,
    documentDate,
    facilityName,
    attendingDoctor,
    patientName,
    medications,
    labResults,
    narrative,
    sections,
  };
}

export function formatClinicalNotesAsText(raw?: unknown): string | null {
  const parsed = parseClinicalNotes(raw);
  if (parsed.kind === 'empty') return null;
  if (parsed.kind === 'plain') return parsed.plainText;

  const lines: string[] = [];
  if (parsed.sourceLabel) {
    lines.push(`Source: ${parsed.sourceLabel}`);
  }
  for (const section of parsed.sections) {
    lines.push(`${section.title}:`);
    for (const item of section.items) {
      lines.push(`  • ${item.label}: ${item.value}`);
    }
  }
  return lines.join('\n').trim() || null;
}

export function formatClinicalSummarySnippet(
  raw?: unknown,
  fallback = 'Diagnostic report available.',
  maxLength = 140
): string {
  const parsed = parseClinicalNotes(raw);
  if (parsed.kind === 'empty') return fallback;

  let text = '';
  if (parsed.kind === 'plain') {
    text = parsed.plainText || fallback;
  } else {
    const parts: string[] = [];
    if (parsed.documentTypeLabel) parts.push(parsed.documentTypeLabel);
    if (parsed.facilityName) parts.push(parsed.facilityName);
    if (parsed.labResults.length > 0) {
      const firstLab = parsed.labResults[0];
      const labStr = [firstLab.test, firstLab.value, firstLab.unit].filter(Boolean).join(' ');
      if (labStr) parts.push(labStr);
    } else if (parsed.medications.length > 0) {
      const firstMed = parsed.medications[0];
      const medStr = [firstMed.name, firstMed.strength, firstMed.frequency].filter(Boolean).join(' ');
      if (medStr) parts.push(medStr);
    }
    if (parsed.narrative) {
      parts.push(parsed.narrative.replace(/\n+/g, ' • '));
    }
    text = parts.filter(Boolean).join(' • ') || fallback;
  }

  const singleLine = text.replace(/\s+/g, ' ').trim();
  if (singleLine.length <= maxLength) return singleLine;
  return `${singleLine.slice(0, maxLength - 3).trimEnd()}...`;
}
