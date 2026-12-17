/**
 * Patient Export Formatter
 * Converts structured clinical JSON, medication arrays, laboratory results,
 * and OCR metadata into clean, patient-readable text without exposing raw JSON
 * or internal database/OCR identifiers.
 */

const INTERNAL_KEYS = new Set([
  'schemaversion',
  'source',
  'verifiedbyclinician',
  'ocrjobid',
  'attachmentid',
  'selectedsubcategory',
  'subcategory',
  'patientname',
  'title',
  'documenttype',
  'documentdate',
  'attendingdoctor',
  'facilityname',
  'providerorfacility',
  'prescribingdoctor',
  'medicationscount',
  'extractedfields',
  'additionalfields',
  'clinicalmeasurements',
  'confidence',
  'isuncertain',
  'rawtext',
  'summarytext',
]);

export function formatExportDateHuman(val?: Date | string | null): string {
  if (!val) return 'Not recorded';
  const str = val instanceof Date ? val.toISOString() : String(val).trim();
  if (!str) return 'Not recorded';
  const iso = /^(\d{4})-(\d{2})-(\d{2})/.exec(str);
  if (iso) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    const mIdx = Number(iso[2]) - 1;
    const monthName = months[mIdx] || iso[2];
    return `${iso[3]} ${monthName} ${iso[1]}`;
  }
  const parsed = new Date(str);
  if (Number.isNaN(parsed.getTime())) return str;
  return formatExportDateHuman(parsed.toISOString());
}

export function formatMedicationObjectLines(m: any): string[] {
  if (!m || typeof m !== 'object') return [];
  const lines: string[] = [];
  if (m.name || m.medication || m.drugName) {
    lines.push(`Medication Name: ${String(m.name || m.medication || m.drugName).trim()}`);
  }
  if (m.strength) lines.push(`Strength: ${String(m.strength).trim()}`);
  if (m.dosageForm) lines.push(`Dosage Form: ${capitalizeFirst(String(m.dosageForm).trim())}`);
  if (m.dose || m.dosage) lines.push(`Dose: ${String(m.dose || m.dosage).trim()}`);
  if (m.route) lines.push(`Administration Route: ${formatRoute(String(m.route).trim())}`);
  if (m.frequency) lines.push(`Frequency: ${capitalizeFirst(String(m.frequency).trim())}`);
  if (m.duration) lines.push(`Duration: ${String(m.duration).trim()}`);
  if (m.quantity) lines.push(`Quantity: ${String(m.quantity).trim()}`);
  if (m.refills !== undefined && m.refills !== null && String(m.refills).trim() !== '') {
    lines.push(`Refills: ${String(m.refills).trim()}`);
  }
  if (m.instructions) lines.push(`Instructions: ${String(m.instructions).trim()}`);
  return lines;
}

export function formatLabResultObjectLines(l: any): string[] {
  if (!l || typeof l !== 'object') return [];
  const lines: string[] = [];
  const testName = l.test || l.testName || l.name;
  const result = l.value ?? l.result;
  if (testName) lines.push(`Test Name: ${String(testName).trim()}`);
  if (result !== undefined && result !== null && String(result).trim() !== '') {
    lines.push(`Result: ${String(result).trim()}`);
  }
  if (l.unit) lines.push(`Unit: ${String(l.unit).trim()}`);
  if (l.referenceRange) lines.push(`Reference Range: ${String(l.referenceRange).trim()}`);
  if (l.abnormalFlag) lines.push(`Flag: ${String(l.abnormalFlag).trim()}`);
  return lines;
}

function capitalizeFirst(s: string): string {
  if (!s) return s;
  return s[0].toUpperCase() + s.slice(1);
}

function formatRoute(route: string): string {
  const upper = route.toUpperCase();
  if (upper === 'PO' || upper === 'ORAL') return 'By mouth';
  if (upper === 'IV') return 'Intravenous';
  if (upper === 'IM') return 'Intramuscular';
  if (upper === 'SC' || upper === 'SQ') return 'Subcutaneous';
  if (upper === 'TOPICAL') return 'Topical';
  return capitalizeFirst(route);
}

function humanizeKey(key: string): string {
  const map: Record<string, string> = {
    documenteddiagnosis: 'Diagnosis',
    diagnosis: 'Diagnosis',
    clinicalnotes: 'Clinical Notes',
    recommendations: 'Recommendations',
    bloodpressure: 'Blood Pressure',
    heartrate: 'Heart Rate',
    temperature: 'Temperature',
    respiratoryrate: 'Respiratory Rate',
    oxygensaturation: 'Oxygen Saturation',
    chiefcomplaint: 'Chief Complaint',
    procedureortooth: 'Procedure / Tooth',
  };
  const lower = key.toLowerCase();
  if (map[lower]) return map[lower];
  return key
    .replace(/([a-z])([A-Z])/g, '$1 $2')
    .replace(/[_-]+/g, ' ')
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

export interface FormattedClinicalDetails {
  diagnosis?: string;
  clinicalLines: string[];
  medications: string[][];
  labs: string[][];
}

export function formatStructuredClinicalDetails(
  rawNotes?: string | null,
  chiefComplaint?: string | null,
): FormattedClinicalDetails {
  const out: FormattedClinicalDetails = {
    diagnosis: chiefComplaint && chiefComplaint.trim() ? chiefComplaint.trim() : undefined,
    clinicalLines: [],
    medications: [],
    labs: [],
  };

  if (!rawNotes || typeof rawNotes !== 'string') return out;
  const trimmed = rawNotes
    .replace(/\[OCR-VERIFIED:[^\]]+\]/g, '')
    .trim();
  if (!trimmed) return out;

  // Case 1: Whole string is a JSON object
  if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
    try {
      const obj = JSON.parse(trimmed);
      extractFromObject(obj, out);
      return out;
    } catch {
      // Fall through to line-by-line parsing
    }
  }

  // Case 2: Pipe-separated or newline-separated text that may contain key: value or key: {json}
  const segments = trimmed.includes('\n') ? trimmed.split(/\r?\n/) : trimmed.split(/\s*\|\s*/);
  for (const seg of segments) {
    const line = seg.trim();
    if (!line || line === 'Extracted Fields:') continue;
    if (line.startsWith('[OCR-VERIFIED:')) continue;

    // Embedded JSON line: e.g. medication_1: {"name":...} or lab_1: {"test":...}
    const kvMatch = /^([a-zA-Z0-9_ ]+):\s*(.+)$/.exec(line);
    if (kvMatch) {
      const key = kvMatch[1].trim();
      const val = kvMatch[2].trim();
      const lowerKey = key.toLowerCase();

      if (INTERNAL_KEYS.has(lowerKey)) continue;

      if (val.startsWith('{') && val.endsWith('}')) {
        try {
          const parsed = JSON.parse(val);
          if (/^medication/i.test(lowerKey)) {
            const medLines = formatMedicationObjectLines(parsed);
            if (medLines.length > 0) out.medications.push(medLines);
            continue;
          }
          if (/^lab/i.test(lowerKey)) {
            const labLines = formatLabResultObjectLines(parsed);
            if (labLines.length > 0) out.labs.push(labLines);
            continue;
          }
          extractFromObject(parsed, out);
          continue;
        } catch {
          continue;
        }
      }

      if (val.startsWith('[') && val.endsWith(']')) {
        try {
          const arr = JSON.parse(val);
          if (Array.isArray(arr)) {
            for (const item of arr) {
              if (/^medication/i.test(lowerKey)) {
                const ml = formatMedicationObjectLines(item);
                if (ml.length > 0) out.medications.push(ml);
              } else if (/^lab/i.test(lowerKey)) {
                const ll = formatLabResultObjectLines(item);
                if (ll.length > 0) out.labs.push(ll);
              } else if (typeof item === 'string' && item.trim()) {
                out.clinicalLines.push(`${humanizeKey(key)}: ${item.trim()}`);
              }
            }
          }
          continue;
        } catch {
          continue;
        }
      }

      if (lowerKey === 'documenteddiagnosis' || lowerKey === 'diagnosis') {
        if (!out.diagnosis) out.diagnosis = val;
        continue;
      }

      if (val.toLowerCase() === 'null' || val === '') continue;
      out.clinicalLines.push(`${humanizeKey(key)}: ${val}`);
      continue;
    }

    if ((line.startsWith('{') && line.endsWith('}')) || (line.startsWith('[') && line.endsWith(']'))) {
      try {
        const parsed = JSON.parse(line);
        extractFromObject(parsed, out);
      } catch {
        // Ignore unparseable raw JSON fragment
      }
      continue;
    }

    out.clinicalLines.push(line);
  }

  return out;
}

function extractFromObject(obj: any, out: FormattedClinicalDetails): void {
  if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return;
  for (const [k, v] of Object.entries(obj)) {
    const lower = k.toLowerCase();
    if (INTERNAL_KEYS.has(lower) || v === null || v === undefined) continue;

    if (lower === 'medications' && Array.isArray(v)) {
      for (const m of v) {
        const ml = formatMedicationObjectLines(m);
        if (ml.length > 0) out.medications.push(ml);
      }
      continue;
    }
    if ((lower === 'laboratoryinvestigations' || lower === 'labs') && Array.isArray(v)) {
      for (const l of v) {
        const ll = formatLabResultObjectLines(l);
        if (ll.length > 0) out.labs.push(ll);
      }
      continue;
    }
    if (lower === 'vitals' && typeof v === 'object' && !Array.isArray(v)) {
      for (const [vk, vv] of Object.entries(v as Record<string, any>)) {
        if (vv !== null && vv !== undefined && String(vv).trim() !== '') {
          out.clinicalLines.push(`${humanizeKey(vk)}: ${String(vv).trim()}`);
        }
      }
      continue;
    }
    if (lower === 'documenteddiagnosis' || lower === 'diagnosis') {
      if (!out.diagnosis && typeof v === 'string' && v.trim()) {
        out.diagnosis = v.trim();
      }
      continue;
    }
    if (Array.isArray(v)) {
      const strs = v.filter((x) => typeof x === 'string' && x.trim()).map((x) => String(x).trim());
      if (strs.length > 0) {
        out.clinicalLines.push(`${humanizeKey(k)}: ${strs.join('; ')}`);
      }
      continue;
    }
    if (typeof v === 'string' && v.trim()) {
      out.clinicalLines.push(`${humanizeKey(k)}: ${v.trim()}`);
    } else if (typeof v === 'number' || typeof v === 'boolean') {
      out.clinicalLines.push(`${humanizeKey(k)}: ${String(v)}`);
    }
  }
}

export function classifyClinicalRecordForExport(r: any): {
  isVeterinary: boolean;
  isInsurance: boolean;
} {
  if (r?.petId) return { isVeterinary: true, isInsurance: false };

  const attachments: any[] = Array.isArray(r?.attachments) ? r.attachments : [];
  const encounters: any[] = Array.isArray(r?.encounters) ? r.encounters : [];

  const isInsuranceAtt = attachments.some((a) =>
    String(a?.category || '').toUpperCase().includes('INSURANCE'),
  );
  const isInsuranceTitle =
    /\bINSURANCE\s*(CARD|POLICY|PLAN)\b/i.test(String(r?.title || '')) &&
    encounters.every((e) => !e?.providerName);

  const isVetAtt = attachments.some((a) => {
    const c = String(a?.category || '').toUpperCase();
    return c === 'PET' || c.startsWith('PET_') || c.includes('VETERINAR');
  });
  const isVetEnc = encounters.some((e) => {
    const et = String(e?.encounterType || '').toUpperCase();
    const fn = String(e?.facilityName || '').toUpperCase();
    return (
      et === 'PET' ||
      et.startsWith('PET_') ||
      et.includes('VETERINAR') ||
      fn.includes('VETERINARY') ||
      fn.includes('ANIMAL CLINIC') ||
      fn.includes('PET CLINIC')
    );
  });
  const titleUpper = String(r?.title || '').toUpperCase();
  const isVetTitle =
    titleUpper.includes('VETERINARY') ||
    titleUpper.includes('ANIMAL CLINIC') ||
    titleUpper.includes('PET CLINIC');

  return {
    isVeterinary: isVetAtt || isVetEnc || isVetTitle,
    isInsurance: isInsuranceAtt || isInsuranceTitle,
  };
}
