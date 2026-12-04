import { Injectable, Logger, ServiceUnavailableException, BadRequestException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

export interface GeminiOcrInsuranceResult {
  providerName?: string;
  policyNumber?: string;
  insuranceType?: 'Health' | 'Dental' | 'Vision' | 'Other';
  validUpTo?: string; // YYYY-MM-DD
  groupNumber?: string;
  memberName?: string;
  planName?: string;
  effectiveDate?: string;
  copayDetails?: string;
  rawText?: string;
  confidence: number;
}

export interface GeminiOcrHealthRecordResult {
  title?: string;
  documentType?: string;
  documentDate?: string;
  providerOrFacility?: string;
  testOrReportName?: string;
  prescribingDoctor?: string;
  documentedDiagnosis?: string;
  vitals?: {
    bloodPressure?: string;
    heartRate?: string;
    temperature?: string;
    respiratoryRate?: string;
    oxygenSaturation?: string;
  };
  symptoms?: string[];
  medications?: Array<{
    name: string;
    strength?: string;
    dosageForm?: string;
    frequency?: string;
    duration?: string;
    instructions?: string;
    isUncertain?: boolean;
  }>;
  laboratoryInvestigations?: Array<{
    test: string;
    value: string;
    unit?: string;
    referenceRange?: string;
  }>;
  clinicalMeasurements?: Array<{ test: string; value: string; unit?: string; referenceRange?: string }>;
  advisedInvestigations?: string[];
  personalNotes?: string;
  summaryText?: string;
  confidence: number;
}

export interface GeminiOcrDentalRecordResult {
  title?: string;
  documentDate?: string;
  clinicName?: string;
  dentistName?: string;
  procedureOrTooth?: string;
  summaryText?: string;
  confidence: number;
}

export interface GeminiOcrVisionRecordResult {
  title?: string;
  documentDate?: string;
  clinicOrOptometrist?: string;
  prescribingDoctor?: string;
  rightEyeSphere?: string;
  rightEyeCylinder?: string;
  rightEyeAxis?: string;
  leftEyeSphere?: string;
  leftEyeCylinder?: string;
  leftEyeAxis?: string;
  addPower?: string;
  pupillaryDistance?: string;
  prism?: string;
  summaryText?: string;
  confidence: number;
}

export interface GeminiOcrDynamicResult {
  documentCategory: 'HEALTH_RECORD' | 'INSURANCE' | 'DENTAL' | 'VISION' | 'IDENTITY' | 'TRANSPORT' | 'OTHER';
  documentSubtype?: string;
  issuerOrOrganization?: string;
  documentTitle?: string;
  documentDate?: string;
  fields: Array<{ label: string; value: string; isSensitive?: boolean; confidence?: number }>;
  summaryText?: string;
  confidence: number;
}


@Injectable()
export class GeminiOcrClient {
  private readonly logger = new Logger(GeminiOcrClient.name);
  private readonly apiKey: string | undefined;
  private readonly defaultModel: string;
  private readonly timeoutMs: number = 30000;

  constructor(private readonly configService: ConfigService) {
    this.apiKey =
      process.env.GEMINI_API_KEY ||
      this.configService.get<string>('GEMINI_API_KEY') ||
      undefined;

    this.defaultModel =
      process.env.GEMINI_MODEL ||
      this.configService.get<string>('GEMINI_MODEL') ||
      'gemini-1.5-flash';
  }

  isConfigured(): boolean {
    return Boolean(this.apiKey && this.apiKey.trim().length > 0);
  }

  getModelName(): string {
    return this.defaultModel;
  }

  /**
   * Helper to execute Gemini vision request with structured JSON prompting
   */
  private async callGeminiVision(
    buffer: Buffer,
    mimeType: string,
    systemInstruction: string,
    prompt: string,
  ): Promise<any> {
    if (!this.isConfigured()) {
      throw new ServiceUnavailableException('Gemini AI OCR service is not configured. Please enter details manually.');
    }

    const base64Data = buffer.toString('base64');
    const endpoint = `https://generativelanguage.googleapis.com/v1beta/models/${this.defaultModel}:generateContent?key=${this.apiKey}`;

    const requestBody = {
      systemInstruction: {
        parts: [{ text: systemInstruction }],
      },
      contents: [
        {
          parts: [
            { text: prompt },
            {
              inlineData: {
                mimeType: mimeType || 'image/jpeg',
                data: base64Data,
              },
            },
          ],
        },
      ],
      generationConfig: {
        temperature: 0.1,
        responseMimeType: 'application/json',
      },
    };

    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), this.timeoutMs);

    try {
      const response = await fetch(endpoint, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(requestBody),
        signal: controller.signal,
      });

      if (!response.ok) {
        const errText = await response.text();
        this.logger.error(`Gemini API error status ${response.status}: ${errText.substring(0, 300)}`);
        if (response.status === 429) {
          throw new ServiceUnavailableException('Gemini AI rate limit reached. Please try again shortly or enter details manually.');
        }
        if (response.status === 400 || response.status === 403) {
          throw new ServiceUnavailableException('Gemini AI authentication or configuration error. Please enter details manually.');
        }
        throw new ServiceUnavailableException(`Gemini OCR failed with status ${response.status}. Please enter details manually.`);
      }

      const json = await response.json();
      const rawText = json?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!rawText) {
        throw new BadRequestException('Gemini could not read text from this document.');
      }

      try {
        return JSON.parse(rawText);
      } catch (e) {
        this.logger.warn(`Failed to parse Gemini response as JSON: ${rawText.substring(0, 200)}`);
        return { rawText };
      }
    } catch (err: any) {
      if (err.name === 'AbortError') {
        throw new ServiceUnavailableException('Gemini AI request timed out. Please check image quality or enter details manually.');
      }
      if (err instanceof ServiceUnavailableException || err instanceof BadRequestException) {
        throw err;
      }
      this.logger.error(`Gemini request failed: ${err.message}`);
      throw new ServiceUnavailableException('Gemini AI OCR is currently unavailable. Please enter details manually.');
    } finally {
      clearTimeout(timeoutId);
    }
  }

  /**
   * Extract Insurance Card metadata
   */
  async extractInsuranceCard(buffer: Buffer, mimeType: string): Promise<GeminiOcrInsuranceResult> {
    const systemPrompt = `You are a medical document OCR assistant. Extract text and structured data from insurance cards.
Do not hallucinate, guess, or invent missing information. If a field cannot be identified with high confidence, set it to null.
Valid insuranceType options are: "Health", "Dental", "Vision", "Other".`;

    const userPrompt = `Extract the insurance card details into this exact JSON structure:
{
  "providerName": string or null,
  "policyNumber": string or null,
  "insuranceType": "Health" | "Dental" | "Vision" | "Other" or null,
  "validUpTo": "YYYY-MM-DD" or null,
  "groupNumber": string or null,
  "memberName": string or null,
  "planName": string or null,
  "effectiveDate": "YYYY-MM-DD" or null,
  "copayDetails": string or null,
  "confidence": number between 0.0 and 1.0
}`;

    const parsed = await this.callGeminiVision(buffer, mimeType, systemPrompt, userPrompt);

    return {
      providerName: parsed.providerName || undefined,
      policyNumber: parsed.policyNumber || undefined,
      insuranceType: ['Health', 'Dental', 'Vision', 'Other'].includes(parsed.insuranceType) ? parsed.insuranceType : 'Health',
      validUpTo: parsed.validUpTo || undefined,
      groupNumber: parsed.groupNumber || undefined,
      memberName: parsed.memberName || undefined,
      planName: parsed.planName || undefined,
      effectiveDate: parsed.effectiveDate || undefined,
      copayDetails: parsed.copayDetails || undefined,
      confidence: typeof parsed.confidence === 'number' ? parsed.confidence : 0.95,
    };
  }

  /**
   * Extract General Health Record metadata (Prescriptions, Laboratory Reports, Clinical Summaries)
   */
  async extractHealthRecord(buffer: Buffer, mimeType: string): Promise<GeminiOcrHealthRecordResult> {
    const systemPrompt = `You are an expert medical document OCR and extraction assistant.
Extract ONLY explicitly written text and values from medical prescriptions, clinical consultation notes, and laboratory reports.
CRITICAL SAFETY & MEDICAL INTEGRITY INSTRUCTIONS:
1. NEVER generate or assume diagnoses, clinical opinions, or medical advice. Only extract diagnosis if it is explicitly written on the prescription/document (e.g., "Type 2 Diabetes Mellitus").
2. NEVER invent or default vitals (BP, Heart Rate, Temperature, Respiratory Rate). Only extract vitals if explicitly documented on the paper. If a vital is not written, leave it null.
3. NEVER invent symptoms (do not assume Headache, Fever, etc.). Extract only explicitly documented chief complaints or symptoms.
4. FAITHFULLY extract medication names, strengths, dosages, frequencies, and durations. If any medication detail is unclear or handwritten illegibly, set isUncertain: true.
5. Extract laboratory investigation results with test names, measured values, units, and reference ranges if present.
6. Extract advised future tests, investigations, or follow-up instructions if written.
7. If any field is absent from the document, set it to null or empty list. NEVER fabricate or insert placeholder data.`;

    const userPrompt = `Extract medical document information into this exact JSON structure:
{
  "title": string or null,
  "documentType": "Prescription" | "Laboratory Report" | "Clinical Consultation" | "Discharge Summary" | "Medical Report" | null,
  "documentDate": "YYYY-MM-DD" or null,
  "providerOrFacility": string or null,
  "testOrReportName": string or null,
  "prescribingDoctor": string or null,
  "documentedDiagnosis": string or null,
  "vitals": {
    "bloodPressure": string or null,
    "heartRate": string or null,
    "temperature": string or null,
    "respiratoryRate": string or null,
    "oxygenSaturation": string or null
  },
  "symptoms": string[],
  "medications": [
    {
      "name": string,
      "strength": string or null,
      "dosageForm": string or null,
      "frequency": string or null,
      "duration": string or null,
      "instructions": string or null,
      "isUncertain": boolean
    }
  ],
  "laboratoryInvestigations": [
    { "test": string, "value": string, "unit": string or null, "referenceRange": string or null }
  ],
  "advisedInvestigations": string[],
  "personalNotes": string or null,
  "summaryText": string or null,
  "confidence": number between 0.0 and 1.0
}`;

    const parsed = await this.callGeminiVision(buffer, mimeType, systemPrompt, userPrompt);

    const vitals = parsed.vitals || {};
    const labResults = Array.isArray(parsed.laboratoryInvestigations)
      ? parsed.laboratoryInvestigations
      : Array.isArray(parsed.clinicalMeasurements)
          ? parsed.clinicalMeasurements
          : [];

    return {
      title: parsed.title || parsed.testOrReportName || (parsed.documentType ? `${parsed.documentType} Document` : 'Medical Record'),
      documentType: parsed.documentType || 'Medical Report',
      documentDate: parsed.documentDate || undefined,
      providerOrFacility: parsed.providerOrFacility || undefined,
      testOrReportName: parsed.testOrReportName || undefined,
      prescribingDoctor: parsed.prescribingDoctor || undefined,
      documentedDiagnosis: parsed.documentedDiagnosis || undefined,
      vitals: (vitals.bloodPressure || vitals.heartRate || vitals.temperature || vitals.respiratoryRate || vitals.oxygenSaturation)
        ? {
            bloodPressure: vitals.bloodPressure || undefined,
            heartRate: vitals.heartRate || undefined,
            temperature: vitals.temperature || undefined,
            respiratoryRate: vitals.respiratoryRate || undefined,
            oxygenSaturation: vitals.oxygenSaturation || undefined,
          }
        : undefined,
      symptoms: Array.isArray(parsed.symptoms) && parsed.symptoms.length > 0 ? parsed.symptoms : undefined,
      medications: Array.isArray(parsed.medications) ? parsed.medications : [],
      laboratoryInvestigations: labResults,
      clinicalMeasurements: labResults,
      advisedInvestigations: Array.isArray(parsed.advisedInvestigations) ? parsed.advisedInvestigations : [],
      personalNotes: parsed.personalNotes || undefined,
      summaryText: parsed.summaryText || undefined,
      confidence: typeof parsed.confidence === 'number' ? parsed.confidence : 0.95,
    };
  }

  /**
   * Extract Dental Record metadata
   */
  async extractDentalRecord(buffer: Buffer, mimeType: string): Promise<GeminiOcrDentalRecordResult> {
    const systemPrompt = `You are a dental document OCR assistant. Extract text and metadata from dental checkup records, bills, prescriptions, and clinic summaries.
Do not diagnose dental conditions from images. Extract only written text. If a field is not present, set it to null.`;

    const userPrompt = `Extract dental document information into this exact JSON structure:
{
  "title": string or null,
  "documentDate": "YYYY-MM-DD" or null,
  "clinicName": string or null,
  "dentistName": string or null,
  "procedureOrTooth": string or null,
  "summaryText": string or null,
  "confidence": number between 0.0 and 1.0
}`;

    const parsed = await this.callGeminiVision(buffer, mimeType, systemPrompt, userPrompt);

    return {
      title: parsed.title || (parsed.procedureOrTooth ? `Dental: ${parsed.procedureOrTooth}` : 'Dental Record'),
      documentDate: parsed.documentDate || undefined,
      clinicName: parsed.clinicName || undefined,
      dentistName: parsed.dentistName || undefined,
      procedureOrTooth: parsed.procedureOrTooth || undefined,
      summaryText: parsed.summaryText || undefined,
      confidence: typeof parsed.confidence === 'number' ? parsed.confidence : 0.93,
    };
  }

  /**
   * Extract Vision / Optometry Record metadata
   */
  async extractVisionRecord(buffer: Buffer, mimeType: string): Promise<GeminiOcrVisionRecordResult> {
    const systemPrompt = `You are an optometry and vision document OCR assistant. Extract text, refraction values, and prescription metadata from eye examination records, optical prescriptions, and retinal scan reports.
Preserve OD (Right Eye) and OS (Left Eye) distinctions strictly. Extract only explicitly written values. Do not guess, calculate, or hallucinate missing refraction powers. If a field is not present, set it to null.`;

    const userPrompt = `Extract optical/vision prescription details into this exact JSON structure:
{
  "title": string or null,
  "documentDate": "YYYY-MM-DD" or null,
  "clinicOrOptometrist": string or null,
  "prescribingDoctor": string or null,
  "rightEyeSphere": string or null,
  "rightEyeCylinder": string or null,
  "rightEyeAxis": string or null,
  "leftEyeSphere": string or null,
  "leftEyeCylinder": string or null,
  "leftEyeAxis": string or null,
  "addPower": string or null,
  "pupillaryDistance": string or null,
  "prism": string or null,
  "summaryText": string or null,
  "confidence": number between 0.0 and 1.0
}`;

    const parsed = await this.callGeminiVision(buffer, mimeType, systemPrompt, userPrompt);

    return {
      title: parsed.title || (parsed.clinicOrOptometrist ? `Vision Rx - ${parsed.clinicOrOptometrist}` : 'Vision Prescription'),
      documentDate: parsed.documentDate || undefined,
      clinicOrOptometrist: parsed.clinicOrOptometrist || undefined,
      prescribingDoctor: parsed.prescribingDoctor || undefined,
      rightEyeSphere: parsed.rightEyeSphere || undefined,
      rightEyeCylinder: parsed.rightEyeCylinder || undefined,
      rightEyeAxis: parsed.rightEyeAxis || undefined,
      leftEyeSphere: parsed.leftEyeSphere || undefined,
      leftEyeCylinder: parsed.leftEyeCylinder || undefined,
      leftEyeAxis: parsed.leftEyeAxis || undefined,
      addPower: parsed.addPower || undefined,
      pupillaryDistance: parsed.pupillaryDistance || undefined,
      prism: parsed.prism || undefined,
      summaryText: parsed.summaryText || undefined,
      confidence: typeof parsed.confidence === 'number' ? parsed.confidence : 0.94,
    };
  }

  /**
   * Extract Dynamic Document metadata (Supports Health, Insurance, Dental, Vision, Aadhaar, Train Ticket, etc.)
   */
  async extractDynamicDocument(buffer: Buffer, mimeType: string): Promise<GeminiOcrDynamicResult> {
    const systemPrompt = `You are an expert document analysis and OCR assistant.
Analyze the visible document image and classify it into one of these categories:
- HEALTH_RECORD (medical reports, lab tests, prescriptions, discharge summaries)
- INSURANCE (health, dental, life, motor insurance cards or policy papers)
- DENTAL (dental clinic summaries, teeth charts, dental bills)
- VISION (spectacle/lens prescriptions, optometrist reports)
- IDENTITY (government IDs such as Aadhaar, Passport, Driver's License)
- TRANSPORT (train tickets, flight boarding passes, bus tickets)
- OTHER (miscellaneous documents)

CRITICAL SECURITY & PRIVACY RULES:
1. For IDENTITY documents (e.g. Aadhaar): Mask the full identification number showing only the last 4 digits (e.g. "XXXX-XXXX-1234"). Mark isSensitive: true. Never extract or output full biometric or unmasked national IDs.
2. For TRANSPORT documents (e.g. Train ticket): Extract train number, name, origin, destination, travel date, departure time, coach, seat, booking reference/PNR, passenger name.
3. For medical images: Never generate medical diagnoses or infer conditions. Extract only explicitly printed or visible text.
4. Do not invent missing values. If a field is not present, omit or set to null.`;

    const userPrompt = `Classify this document and extract its structured details into this exact JSON format:
{
  "documentCategory": "HEALTH_RECORD" | "INSURANCE" | "DENTAL" | "VISION" | "IDENTITY" | "TRANSPORT" | "OTHER",
  "documentSubtype": string or null,
  "issuerOrOrganization": string or null,
  "documentTitle": string or null,
  "documentDate": "YYYY-MM-DD" or null,
  "summaryText": string or null,
  "fields": [
    { "label": string, "value": string, "isSensitive": boolean, "confidence": number }
  ],
  "confidence": number between 0.0 and 1.0
}`;

    const parsed = await this.callGeminiVision(buffer, mimeType, systemPrompt, userPrompt);

    return {
      documentCategory: parsed.documentCategory || 'OTHER',
      documentSubtype: parsed.documentSubtype || undefined,
      issuerOrOrganization: parsed.issuerOrOrganization || undefined,
      documentTitle: parsed.documentTitle || undefined,
      documentDate: parsed.documentDate || undefined,
      summaryText: parsed.summaryText || undefined,
      fields: Array.isArray(parsed.fields) ? parsed.fields : [],
      confidence: typeof parsed.confidence === 'number' ? parsed.confidence : 0.95,
    };
  }
}


