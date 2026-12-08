export interface ClinicalNoteField {
  label: string;
  value: string;
}

export interface ClinicalNoteSection {
  title: string;
  items: ClinicalNoteField[];
}

export interface ParsedClinicalNotes {
  kind: 'empty' | 'plain' | 'structured';
  plainText: string | null;
  sourceLabel: string | null;
  verifiedByClinician: boolean | null;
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

function tryParseJsonString(raw: string): Record<string, unknown> | null {
  let candidate = raw.trim();
  if (!candidate) return null;
  if (!(candidate.startsWith('{') || candidate.startsWith('['))) {
    // Handle double-encoded JSON string like "\"{\\\"schemaVersion\\\":...}\""
    if (candidate.startsWith('"') && candidate.endsWith('"')) {
      try {
        const inner = JSON.parse(candidate);
        if (typeof inner === 'string') {
          candidate = inner.trim();
        }
      } catch {
        return null;
      }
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
          if ('name' in obj) {
            const parts = [obj.name, obj.dosage, obj.frequency, obj.result, obj.value, obj.unit]
              .filter((p) => p !== undefined && p !== null && String(p).trim() !== '')
              .map((p) => String(p).trim());
            return parts.join(' • ');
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

export function escapeHtml(input: string): string {
  return input
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function parseClinicalNotes(raw?: string | null): ParsedClinicalNotes {
  if (!raw || typeof raw !== 'string') {
    return {
      kind: 'empty',
      plainText: null,
      sourceLabel: null,
      verifiedByClinician: null,
      narrative: null,
      sections: [],
    };
  }

  const trimmed = raw.trim();
  if (!trimmed) {
    return {
      kind: 'empty',
      plainText: null,
      sourceLabel: null,
      verifiedByClinician: null,
      narrative: null,
      sections: [],
    };
  }

  const jsonObj = tryParseJsonString(trimmed);
  if (!jsonObj) {
    // Plain text or malformed JSON: strip internal [OCR-VERIFIED:...] marker only for clean display
    const cleanedPlain = trimmed.replace(/\[OCR-VERIFIED:[^\]]+\]/g, '').trim();
    return {
      kind: 'plain',
      plainText: cleanedPlain || trimmed,
      sourceLabel: null,
      verifiedByClinician: null,
      narrative: null,
      sections: [],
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

  const summaryItems: ClinicalNoteField[] = [];
  const findingsItems: ClinicalNoteField[] = [];
  const vitalsItems: ClinicalNoteField[] = [];
  const medsAndLabsItems: ClinicalNoteField[] = [];
  const additionalItems: ClinicalNoteField[] = [];
  const seenAdditionalKeys = new Set<string>();

  const pushAdditional = (label: string, value: string) => {
    const cleanLabel = label.trim();
    const cleanValue = value.trim();
    if (!cleanLabel || !cleanValue) return;
    const norm = cleanLabel.toLowerCase().replace(/[^a-z0-9]/g, '');
    if (TECHNICAL_METADATA_KEYS.has(norm) || seenAdditionalKeys.has(norm)) return;
    seenAdditionalKeys.add(norm);
    additionalItems.push({ label: cleanLabel, value: cleanValue });
  };

  for (const [key, value] of Object.entries(jsonObj)) {
    const normKey = key.toLowerCase().replace(/[^a-z0-9]/g, '');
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

    if (normKey === 'vitals' && value && typeof value === 'object') {
      for (const [vk, vv] of Object.entries(value as Record<string, unknown>)) {
        const formatted = formatValue(vv);
        if (formatted) vitalsItems.push({ label: humanizeKey(vk), value: formatted });
      }
      continue;
    }

    if (normKey === 'medications' || normKey === 'laboratoryinvestigations') {
      const formatted = formatValue(value);
      if (formatted) {
        medsAndLabsItems.push({
          label: normKey === 'medications' ? 'Medications' : 'Laboratory Investigations',
          value: formatted,
        });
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

  const narrative = findingsItems.map((i) => `${i.label}: ${i.value}`).join('\n') || null;

  return {
    kind: 'structured',
    plainText: null,
    sourceLabel,
    verifiedByClinician,
    narrative,
    sections,
  };
}

export function formatClinicalNotesAsText(raw?: string | null): string | null {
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
