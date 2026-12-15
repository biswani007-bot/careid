export interface StructuredOcrDetail {
  label: string;
  value: string;
}

export interface FormattedOcrField {
  kind: 'medication' | 'lab' | 'structured' | 'scalar';
  displayTitle: string;
  summaryValue: string;
  unit: string;
  details: StructuredOcrDetail[];
}

function tryParseJsonObject(raw: unknown): Record<string, unknown> | null {
  if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
    return raw as Record<string, unknown>;
  }
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) return null;
  try {
    const parsed = JSON.parse(trimmed);
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    return null;
  }
  return null;
}

function cleanString(value: unknown): string | null {
  if (value === null || value === undefined) return null;
  if (typeof value === 'boolean') return value ? 'Yes' : 'No';
  if (typeof value === 'number') return Number.isFinite(value) ? String(value) : null;
  if (typeof value === 'string') {
    const trimmed = value.trim();
    return trimmed.length > 0 ? trimmed : null;
  }
  if (Array.isArray(value)) {
    const joined = value.map(cleanString).filter(Boolean).join(', ');
    return joined.length > 0 ? joined : null;
  }
  return null;
}

export function formatOcrExtractedField(
  key: string,
  rawValue: unknown,
): FormattedOcrField {
  const displayTitle = key.replace(/_/g, ' ').toUpperCase();
  const obj = tryParseJsonObject(rawValue);

  if (!obj) {
    const str = cleanString(rawValue) ?? '';
    // Only split into numeric value + unit when it strictly matches a measurement (e.g. "120 mg/dL", "98.6 °F")
    const measurementMatch = str.match(
      /^([<>≤≥~+-]?\d+(?:[.,]\d+)?(?:\s*\/\s*\d+(?:[.,]\d+)?)?)\s+([a-zA-Z%°µμ][a-zA-Z0-9/%°µμ^._-]{0,19})$/,
    );
    if (measurementMatch) {
      return {
        kind: 'scalar',
        displayTitle,
        summaryValue: measurementMatch[1].trim(),
        unit: measurementMatch[2].trim(),
        details: [],
      };
    }
    return {
      kind: 'scalar',
      displayTitle,
      summaryValue: str,
      unit: '',
      details: [],
    };
  }

  const lowerKey = key.toLowerCase();
  const isMedication =
    lowerKey.includes('medication') ||
    lowerKey.includes('medicine') ||
    lowerKey.includes('drug') ||
    ('dosageForm' in obj && 'name' in obj);
  const isLab =
    lowerKey.includes('lab') ||
    lowerKey.includes('investigation') ||
    ('test' in obj && ('referenceRange' in obj || 'abnormalFlag' in obj));

  if (isMedication) {
    const details: StructuredOcrDetail[] = [];
    const push = (label: string, val: unknown) => {
      const s = cleanString(val);
      if (s) details.push({ label, value: s });
    };
    push('Name', obj.name ?? obj.medicationName);
    push('Strength', obj.strength);
    push('Dosage', obj.dose ?? obj.dosage ?? obj.dosageForm);
    push('Frequency', obj.frequency);
    push('Duration', obj.duration);
    push('Route', obj.route);
    push('Instructions', obj.instructions ?? obj.remarks);

    const name = cleanString(obj.name ?? obj.medicationName) || 'Medication';
    const summaryParts = [
      cleanString(obj.strength),
      cleanString(obj.dose ?? obj.dosage),
      cleanString(obj.frequency),
    ].filter(Boolean);
    return {
      kind: 'medication',
      displayTitle,
      summaryValue: summaryParts.length > 0 ? `${name} (${summaryParts.join(', ')})` : name,
      unit: cleanString(obj.dosageForm) || '',
      details,
    };
  }

  if (isLab) {
    const details: StructuredOcrDetail[] = [];
    const push = (label: string, val: unknown) => {
      const s = cleanString(val);
      if (s) details.push({ label, value: s });
    };
    push('Test Name', obj.test ?? obj.testName ?? obj.name);
    push('Result', obj.value ?? obj.result);
    push('Unit', obj.unit);
    push('Reference Range', obj.referenceRange ?? obj.range);
    push('Remarks', obj.remarks ?? obj.abnormalFlag ?? obj.notes);

    const testName = cleanString(obj.test ?? obj.testName ?? obj.name) || 'Lab Test';
    const resultVal = cleanString(obj.value ?? obj.result) || 'Not specified';
    return {
      kind: 'lab',
      displayTitle,
      summaryValue: `${testName}: ${resultVal}`,
      unit: cleanString(obj.unit) || '',
      details,
    };
  }

  const details: StructuredOcrDetail[] = Object.entries(obj)
    .map(([k, v]) => {
      const s = cleanString(v);
      return s
        ? {
            label: k
              .replace(/([A-Z])/g, ' $1')
              .replace(/_/g, ' ')
              .replace(/^\w/, (c) => c.toUpperCase())
              .trim(),
            value: s,
          }
        : null;
    })
    .filter((d): d is StructuredOcrDetail => d !== null);

  return {
    kind: 'structured',
    displayTitle,
    summaryValue: details.map((d) => `${d.label}: ${d.value}`).join(' • ') || 'Not specified',
    unit: '',
    details,
  };
}
