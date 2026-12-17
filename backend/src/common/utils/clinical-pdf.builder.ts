/**
 * Clinical PDF Builder
 * Health Vault 360 / CareID Enterprise Backend
 *
 * Lightweight, zero-dependency, standard PDF 1.4 binary document generator.
 * Produces compliant PDF documents for prescriptions and unified medical records.
 */

export interface PdfTextLine {
  text: string;
  bold?: boolean;
  size?: number;
  indent?: number;
}

export class ClinicalPdfBuilder {
  /**
   * Formats structured JSON or plain-text clinical notes into safe readable PDF lines,
   * omitting technical schema/OCR metadata.
   */
  public static formatClinicalNotesText(raw?: string | null): string | null {
    if (!raw || typeof raw !== 'string') return null;
    const trimmed = raw.trim();
    if (!trimmed) return null;
    if (!trimmed.startsWith('{')) {
      return trimmed.replace(/\[OCR-VERIFIED:[^\]]+\]/g, '').replace(/\s+/g, ' ').trim();
    }
    try {
      const obj = JSON.parse(trimmed);
      if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return trimmed;
      const skip = new Set(['schemaVersion', 'source', 'verifiedByClinician', 'ocrJobId', 'attachmentId']);
      const parts: string[] = [];
      for (const [k, v] of Object.entries(obj)) {
        if (skip.has(k) || v === null || v === undefined) continue;
        if (k === 'additionalFields' && Array.isArray(v)) {
          const list = v
            .filter((x: any) => x?.label && x?.value)
            .slice(0, 6)
            .map((x: any) => `${x.label}: ${x.value}`)
            .join('; ');
          if (list) parts.push(list);
        } else if (k === 'extractedFields' && typeof v === 'object') {
          continue;
        } else if (typeof v === 'string' && v.trim()) {
          parts.push(`${k}: ${v.trim()}`);
        }
      }
      return parts.join(' | ') || null;
    } catch {
      return trimmed;
    }
  }

  /**
   * Word-wraps a single line of text to fit within the printable page width.
   */
  private static wrapText(text: string, maxChars: number): string[] {
    const clean = String(text || '').replace(/\r?\n/g, ' ').trim();
    if (!clean) return [];
    if (clean.length <= maxChars) return [clean];
    const words = clean.split(/\s+/);
    const lines: string[] = [];
    let current = '';
    for (const word of words) {
      if (!current) {
        if (word.length > maxChars) {
          for (let i = 0; i < word.length; i += maxChars) {
            lines.push(word.slice(i, i + maxChars));
          }
        } else {
          current = word;
        }
      } else if (current.length + 1 + word.length <= maxChars) {
        current += ` ${word}`;
      } else {
        lines.push(current);
        if (word.length > maxChars) {
          for (let i = 0; i < word.length; i += maxChars) {
            const chunk = word.slice(i, i + maxChars);
            if (chunk.length === maxChars) lines.push(chunk);
            else current = chunk;
          }
          if (word.length % maxChars === 0) current = '';
        } else {
          current = word;
        }
      }
    }
    if (current) lines.push(current);
    return lines;
  }

  /**
   * Generates a valid multi-page standard PDF 1.4 binary buffer from structured sections.
   */
  public static buildPdf(
    title: string,
    sections: { heading?: string; lines: PdfTextLine[] }[],
    options?: { subtitle?: string; footerPrefix?: string },
  ): Buffer {
    const pageStreams: string[] = [];
    let contentStream = 'BT\n';
    let y = 785;

    const startPage = (isContinuation: boolean) => {
      contentStream = 'BT\n';
      y = 785;
      contentStream += `/F2 ${isContinuation ? 12 : 15} Tf\n`;
      contentStream += `50 ${y} Td\n`;
      contentStream += `(${this.escapePdfText(isContinuation ? `${title} (Continued)` : title)}) Tj\n`;
      contentStream += `-50 -${y} Td\n`;
      y -= isContinuation ? 18 : 24;

      const subtitleText =
        options?.subtitle ||
        `CareID Health Network - Generated: ${new Date().toUTCString()} - Confidential Medical Record`;
      contentStream += '/F1 8 Tf\n';
      contentStream += `50 ${y} Td\n`;
      contentStream += `(${this.escapePdfText(subtitleText)}) Tj\n`;
      contentStream += `-50 -${y} Td\n`;
      y -= 20;
    };

    const finishPage = (pageNum: number) => {
      const footerPrefix =
        options?.footerPrefix ||
        'CareID Digital Clinical System - Confidential Medical Record';
      contentStream += '/F1 8 Tf\n';
      contentStream += '50 38 Td\n';
      contentStream += `(${this.escapePdfText(`${footerPrefix} - Page ${pageNum}`)}) Tj\n`;
      contentStream += '-50 -38 Td\n';
      contentStream += 'ET\n';
      pageStreams.push(contentStream);
    };

    startPage(false);

    for (const section of sections) {
      if (!section) continue;
      if (y < 90) {
        finishPage(pageStreams.length + 1);
        startPage(true);
      }

      if (section.heading) {
        y -= 5;
        contentStream += '/F2 11 Tf\n';
        contentStream += `50 ${y} Td\n`;
        contentStream += `(${this.escapePdfText(section.heading)}) Tj\n`;
        contentStream += `-50 -${y} Td\n`;
        y -= 15;
      }

      for (const line of section.lines || []) {
        const fontName = line.bold ? '/F2' : '/F1';
        const fontSize = line.size || 9;
        const indent = line.indent || 0;
        const xPos = 50 + indent;
        const maxChars = Math.max(42, Math.floor((495 - indent) / (fontSize * 0.53)));
        const wrapped = this.wrapText(line.text, maxChars);

        for (const chunk of wrapped) {
          if (y < 62) {
            finishPage(pageStreams.length + 1);
            startPage(true);
          }
          contentStream += `${fontName} ${fontSize} Tf\n`;
          contentStream += `${xPos} ${y} Td\n`;
          contentStream += `(${this.escapePdfText(chunk)}) Tj\n`;
          contentStream += `-${xPos} -${y} Td\n`;
          y -= fontSize + 5;
        }
      }
      y -= 7;
    }

    finishPage(pageStreams.length + 1);

    // Object layout:
    // 1: Catalog, 2: Pages, 3: Font F1, 4: Font F2
    // For each page i (0..N-1): PageObj = 5 + i*2, ContentObj = 6 + i*2
    const pageObjIds = pageStreams.map((_, i) => 5 + i * 2);
    const body: string[] = [
      '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
      `2 0 obj\n<< /Type /Pages /Kids [${pageObjIds.map((id) => `${id} 0 R`).join(' ')}] /Count ${pageStreams.length} >>\nendobj\n`,
      '3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
      '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n',
    ];

    pageStreams.forEach((streamText, i) => {
      const pageObjId = 5 + i * 2;
      const contentObjId = 6 + i * 2;
      const streamLength = Buffer.byteLength(streamText, 'latin1');
      body.push(
        `${pageObjId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${contentObjId} 0 R >>\nendobj\n`,
      );
      body.push(
        `${contentObjId} 0 obj\n<< /Length ${streamLength} >>\nstream\n${streamText}endstream\nendobj\n`,
      );
    });

    let pdf = '%PDF-1.4\n';
    const offsets: number[] = [0];
    let currentOffset = Buffer.byteLength(pdf, 'latin1');

    for (const obj of body) {
      offsets.push(currentOffset);
      currentOffset += Buffer.byteLength(obj, 'latin1');
      pdf += obj;
    }

    const startxref = currentOffset;
    let xref = `xref\n0 ${body.length + 1}\n0000000000 65535 f \n`;
    for (let i = 1; i <= body.length; i++) {
      xref += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
    }
    pdf += xref;
    pdf += `trailer\n<< /Size ${body.length + 1} /Root 1 0 R >>\nstartxref\n${startxref}\n%%EOF\n`;

    return Buffer.from(pdf, 'latin1');
  }

  /**
   * Builds a formal digital prescription PDF.
   */
  public static generatePrescriptionPdf(data: {
    prescriptionId: string;
    rxNumber: string;
    issuedAt: string;
    patient: {
      patientNumber?: string | null;
      fullName?: string | null;
      phone?: string | null;
      email?: string | null;
      gender?: string | null;
      dateOfBirth?: string | null;
    };
    prescriber: {
      fullName?: string | null;
      specialization?: string | null;
      verifiedBy?: string | null;
    };
    facilityName: string;
    medications: Array<{
      name: string;
      dosage?: string;
      frequency?: string;
      duration?: string;
      instructions?: string;
    }>;
    instructions?: string | null;
    refillCount: number;
    maxRefills?: number | null;
    status: string;
    disclaimer?: string;
  }): Buffer {
    const sections = [
      {
        heading: `PRESCRIPTION: ${data.rxNumber}`,
        lines: [
          { text: `Facility: ${data.facilityName || 'CareID Health Facility'}`, bold: true, size: 10 },
          { text: `Issued Date: ${data.issuedAt} | Status: ${data.status}`, size: 9 },
          { text: `Prescription ID: ${data.prescriptionId}`, size: 8 },
        ],
      },
      {
        heading: 'PATIENT INFORMATION',
        lines: [
          { text: `Name: ${data.patient.fullName || 'Anonymous Patient'}`, bold: true, size: 10 },
          { text: `Patient Number: ${data.patient.patientNumber || 'N/A'} | Gender: ${data.patient.gender || 'N/A'} | DOB: ${data.patient.dateOfBirth ? data.patient.dateOfBirth.substring(0, 10) : 'N/A'}`, size: 9 },
          { text: `Contact: Phone: ${data.patient.phone || 'N/A'} | Email: ${data.patient.email || 'N/A'}`, size: 8 },
        ],
      },
      {
        heading: 'PRESCRIBING PHYSICIAN',
        lines: [
          { text: `Physician: ${data.prescriber.fullName || 'Attending Physician'}`, bold: true, size: 10 },
          { text: `Specialization: ${data.prescriber.specialization || 'General Practice'}`, size: 9 },
          { text: `Verification: Registered & Signed Digital Practitioner`, size: 8 },
        ],
      },
      {
        heading: 'MEDICATIONS & REGIMEN',
        lines: (data.medications || []).flatMap((med, idx) => [
          { text: `${idx + 1}. ${med.name.toUpperCase()} - ${med.dosage || 'Standard Dose'}`, bold: true, size: 10, indent: 5 },
          { text: `   Frequency: ${med.frequency || 'As directed'} | Duration: ${med.duration || 'Standard course'}`, size: 9, indent: 5 },
          ...(med.instructions ? [{ text: `   Instructions: ${med.instructions}`, size: 8, indent: 10 }] : []),
        ]),
      },
      {
        heading: 'REFILL AUTHORIZATION & INSTRUCTIONS',
        lines: [
          { text: `Authorized Refills Completed: ${data.refillCount} of ${data.maxRefills !== null && data.maxRefills !== undefined ? data.maxRefills : 'Unlimited authorized'}`, bold: true, size: 9 },
          ...(data.instructions ? [{ text: `Clinical Notes / Patient Instructions: ${data.instructions}`, size: 8 }] : []),
          { text: data.disclaimer || 'Valid with participating CareID pharmacies. Tamper-evident digital medical record.', size: 8 },
        ],
      },
    ];

    return this.buildPdf('CAREID CLINICAL PRESCRIPTION', sections);
  }

  /**
   * Resolves authoritative patient/clinical subject demographics without leaking uploader identity
   * onto family member or pet records.
   */
  private static resolvePatientDemographics(
    p: any,
    subject?: { recipientType?: string; clinicalSubjectName?: string; clinicalSubjectRelationship?: string | null },
  ) {
    if (subject?.recipientType === 'FAMILY_MEMBER' || subject?.recipientType === 'PET') {
      return {
        fullName: subject.clinicalSubjectName || 'Family Member',
        patientNumber: subject.recipientType === 'PET' ? 'Pet Record' : 'Family Dependent',
        dob: 'Not recorded',
        gender: subject.clinicalSubjectRelationship || 'Not recorded',
        phone: 'Not recorded',
        email: 'Not recorded',
        emergencyContact: 'Not recorded',
      };
    }

    const fullName =
      [p?.firstName, p?.lastName].filter(Boolean).join(' ').trim() ||
      [p?.user?.firstName, p?.user?.lastName].filter(Boolean).join(' ').trim() ||
      p?.fullName ||
      'Not recorded';
    const rawDob = p?.dateOfBirth || p?.user?.dateOfBirth;
    const dob = rawDob ? String(rawDob).substring(0, 10) : 'Not recorded';
    const gender = p?.gender || p?.user?.gender || 'Not recorded';
    const phone = p?.user?.phone || p?.phone || 'Not recorded';
    const email = p?.user?.email || p?.email || 'Not recorded';
    const patientNumber = p?.patientNumber || 'Not recorded';
    const emergencyContact = p?.emergencyContactName
      ? `${p.emergencyContactName}${p?.emergencyContactPhone ? ` (${p.emergencyContactPhone})` : ''}`
      : 'Not recorded';

    return { fullName, patientNumber, dob, gender, phone, email, emergencyContact };
  }

  /**
   * Builds a single Consultation Report or Medical Record PDF.
   */
  public static generateSingleRecordPdf(data: {
    record: any;
    patient: any;
    subject?: { recipientType?: string; clinicalSubjectName?: string; clinicalSubjectRelationship?: string | null };
  }): Buffer {
    const rec = data.record || {};
    const demo = this.resolvePatientDemographics(data.patient, data.subject);
    const enc = Array.isArray(rec.encounters) && rec.encounters.length > 0 ? rec.encounters[0] : null;
    const isConsultation =
      rec.category === 'Consultation' ||
      ['CONSULTATION', 'TELECONSULTATION', 'CLINICAL_VISIT', 'OUTPATIENT'].includes(
        String(enc?.encounterType || '').toUpperCase(),
      ) ||
      String(rec.title || '').toLowerCase().includes('consultation');

    const isVerified = Boolean(rec.isVerified);
    const verificationLabel = isVerified
      ? 'Clinician Verified'
      : rec.sourceType && String(rec.sourceType).toLowerCase().includes('ocr')
        ? 'OCR Reviewed (Patient Upload)'
        : 'Patient Uploaded';
    const docRef = rec.id ? `REC-${String(rec.id).substring(0, 8).toUpperCase()}` : 'CAREID-DOC';
    const recordDate = enc?.encounterDate || rec.createdAt || new Date().toISOString();

    const doctorName =
      enc?.doctorName || rec.doctorName || (isVerified ? 'Attending CareID Clinician' : 'Not recorded (Patient Upload)');
    const facilityName = enc?.facilityName || rec.facilityName || 'Not recorded';
    const encounterType = enc?.encounterType || rec.category || 'Clinical Record';

    const sections: { heading?: string; lines: PdfTextLine[] }[] = [
      {
        heading: isConsultation ? 'CONSULTATION REPORT SUMMARY' : 'CLINICAL RECORD SUMMARY',
        lines: [
          { text: `Title: ${rec.title || 'Clinical Record'} | Document Ref: ${docRef}`, bold: true, size: 10 },
          { text: `Date: ${String(recordDate).substring(0, 10)} | Status: ${rec.status || 'FINAL'} | Verification: ${verificationLabel}`, size: 9 },
        ],
      },
      {
        heading: 'PATIENT INFORMATION',
        lines: [
          { text: `Full Name: ${demo.fullName}`, bold: true, size: 10 },
          { text: `Patient Number / Care ID: ${demo.patientNumber} | DOB: ${demo.dob} | Gender: ${demo.gender}`, size: 9 },
          { text: `Contact: Phone: ${demo.phone} | Email: ${demo.email}`, size: 9 },
        ],
      },
      {
        heading: 'CLINICIAN & ENCOUNTER DETAILS',
        lines: [
          { text: `Attending Clinician: ${doctorName}`, bold: true, size: 9 },
          { text: `Facility / Clinic: ${facilityName} | Encounter Type: ${encounterType}`, size: 9 },
          { text: `Source: ${rec.sourceType || (isVerified ? 'Clinician Authored' : 'Uploaded by Patient')}`, size: 8 },
        ],
      },
      {
        heading: 'CHIEF COMPLAINT / REASON FOR VISIT',
        lines: [{ text: rec.chiefComplaint || 'Not recorded', size: 9, indent: 5 }],
      },
    ];

    if (Array.isArray(rec.vitalSigns) && rec.vitalSigns.length > 0) {
      sections.push({
        heading: 'VITAL SIGNS',
        lines: rec.vitalSigns.map((v: any) => ({
          text: `- ${v.type || v.name || 'Vital'}: ${v.value ?? 'Not recorded'}${v.unit ? ` ${v.unit}` : ''}${v.recordedAt ? ` (${String(v.recordedAt).substring(0, 10)})` : ''}`,
          size: 9,
          indent: 5,
        })),
      });
    }

    const formattedNotes = this.formatClinicalNotesText(rec.clinicalNotes);
    sections.push({
      heading: 'CLINICAL EXAMINATION & OBSERVATIONS',
      lines: [{ text: formattedNotes || 'Not recorded', size: 9, indent: 5 }],
    });

    if (Array.isArray(rec.diagnoses) && rec.diagnoses.length > 0) {
      sections.push({
        heading: 'DIAGNOSES',
        lines: rec.diagnoses.map((d: any, idx: number) => ({
          text: `${idx + 1}. ${d.description || d.name || d.code || 'Diagnosis'}${d.code ? ` [${d.code}]` : ''}${d.status ? ` (${d.status})` : ''}`,
          size: 9,
          indent: 5,
        })),
      });
    }

    if (Array.isArray(rec.procedures) && rec.procedures.length > 0) {
      sections.push({
        heading: 'PROCEDURES PERFORMED',
        lines: rec.procedures.map((proc: any, idx: number) => ({
          text: `${idx + 1}. ${proc.name || 'Procedure'}${proc.code ? ` [${proc.code}]` : ''}${proc.notes ? ` - ${proc.notes}` : ''}`,
          size: 9,
          indent: 5,
        })),
      });
    }

    sections.push({
      heading: 'TREATMENT PLAN & FOLLOW-UP',
      lines: [
        { text: `Treatment Plan: ${rec.treatmentPlan || 'Not recorded'}`, size: 9, indent: 5 },
        { text: `Follow-Up Instructions: ${rec.followUpInstructions || 'Not recorded'}`, size: 9, indent: 5 },
      ],
    });

    if (Array.isArray(rec.addenda) && rec.addenda.length > 0) {
      sections.push({
        heading: 'CLINICAL ADDENDA',
        lines: rec.addenda.map((a: any) => ({
          text: `- ${a.authorName || 'Clinician'} (${String(a.createdAt || '').substring(0, 10)}): ${a.addendumNotes || ''}`,
          size: 8,
          indent: 5,
        })),
      });
    }

    sections.push({
      heading: 'VERIFICATION & PROVENANCE',
      lines: [
        {
          text: isVerified
            ? `Digitally authenticated CareID clinical record (${docRef}).`
            : `Patient-uploaded health document (${docRef}). Not clinician-authored or clinician-signed.`,
          size: 8,
        },
      ],
    });

    return this.buildPdf(
      isConsultation ? 'CAREID CLINICAL CONSULTATION REPORT' : 'CAREID CLINICAL MEDICAL RECORD',
      sections,
    );
  }

  /**
   * Builds a Unified Clinical Medical Record PDF for a patient.
   */
  public static generateUnifiedClinicalRecordPdf(data: {
    patient: any;
    doctor: any;
    prescriptions: any[];
    medicalRecords: any[];
    timeline: any[];
    admissions: any[];
    subject?: { recipientType?: string; clinicalSubjectName?: string; clinicalSubjectRelationship?: string | null };
  }): Buffer {
    const demo = this.resolvePatientDemographics(data.patient, data.subject);

    const sections = [
      {
        heading: 'PATIENT DEMOGRAPHICS & PROFILE',
        lines: [
          { text: `Full Name: ${demo.fullName}`, bold: true, size: 10 },
          { text: `Patient Number: ${demo.patientNumber} | DOB: ${demo.dob} | Gender: ${demo.gender}`, size: 9 },
          { text: `Contact: Phone: ${demo.phone} | Email: ${demo.email}`, size: 9 },
          { text: `Emergency Contact: ${demo.emergencyContact}`, size: 8 },
        ],
      },
      {
        heading: 'ATTENDING CLINICIAN & FACILITY CONTEXT',
        lines: [
          { text: `Exporting Clinician: ${data.doctor?.fullName || 'Authorized Medical Officer'}`, bold: true, size: 10 },
          { text: `Specialization: ${data.doctor?.primarySpecialization || 'Clinical Medicine'}`, size: 9 },
          { text: `Clinical Access Authorization: Confirmed Active Healthcare Professional`, size: 8 },
        ],
      },
      {
        heading: `ACTIVE & HISTORICAL PRESCRIPTIONS (${(data.prescriptions || []).length})`,
        lines: (data.prescriptions || []).slice(0, 5).flatMap((rx, idx) => [
          { text: `${idx + 1}. Rx: ${rx.title || 'Prescription'} [Status: ${rx.status}]`, bold: true, size: 9, indent: 5 },
          { text: `   Prescribed: ${rx.reportDate ? String(rx.reportDate).substring(0, 10) : 'Not recorded'} by ${rx.prescribedBy || rx.doctorName || 'Physician'}`, size: 8, indent: 5 },
          ...(rx.medications && rx.medications.length > 0
            ? rx.medications.map((m: any) => ({ text: `   - ${m.name} (${m.dosage || 'dose'} - ${m.frequency || 'freq'})`, size: 8, indent: 10 }))
            : []),
        ]),
      },
      {
        heading: `CLINICAL ENCOUNTERS & MEDICAL RECORDS (${(data.medicalRecords || []).length})`,
        lines: (data.medicalRecords || []).slice(0, 10).flatMap((rec, idx) => {
          const formattedNotes = ClinicalPdfBuilder.formatClinicalNotesText(rec.clinicalNotes);
          const vLabel = rec.isVerified ? 'Clinician Verified' : 'Patient Uploaded';
          return [
            { text: `${idx + 1}. ${rec.title || 'Clinical Record'} [Date: ${rec.encounterDate ? String(rec.encounterDate).substring(0, 10) : 'Not recorded'} | ${vLabel}]`, bold: true, size: 9, indent: 5 },
            { text: `   Chief Complaint: ${rec.chiefComplaint || 'Not recorded'}`, size: 8, indent: 5 },
            ...(formattedNotes ? [{ text: `   Notes: ${formattedNotes.substring(0, 220)}`, size: 8, indent: 10 }] : []),
          ];
        }),
      },
      {
        heading: `HOSPITAL ADMISSIONS & EPISODES (${(data.admissions || []).length})`,
        lines: (data.admissions || []).length > 0
          ? (data.admissions || []).slice(0, 3).map((adm: any) => ({
              text: `- Admission: ${adm.encounterDate ? String(adm.encounterDate).substring(0, 10) : 'Not recorded'} - Facility: ${adm.facilityName || 'Main Hospital'} [Reason: ${adm.chiefComplaint || 'Clinical evaluation'}]`,
              size: 8,
              indent: 5,
            }))
          : [{ text: 'No prior inpatient hospital admissions documented.', size: 8, indent: 5 }],
      },
    ];

    return this.buildPdf('CAREID UNIFIED PATIENT CLINICAL RECORD', sections);
  }

  /**
   * Builds a Clinical Referral Registry Export PDF.
   */
  public static generateReferralRegistryPdf(data: {
    referrals: any[];
    exportedBy?: string;
    userRole?: string;
  }): Buffer {
    const refs = data.referrals || [];
    const sections = [
      {
        heading: 'REFERRAL REGISTRY SUMMARY & CONTEXT',
        lines: [
          { text: `Total Referrals Exported: ${refs.length}`, bold: true, size: 10 },
          { text: `Exported By: ${data.exportedBy || 'Authorized Healthcare Provider'} [Role: ${data.userRole || 'CLINICIAN'}]`, size: 9 },
          { text: 'Confidentiality: Contains Protected Health Information (PHI) under HIPAA / ISO 27799', size: 8 },
        ],
      },
      {
        heading: `CLINICAL REFERRALS (${refs.length})`,
        lines: refs.length > 0
          ? refs.slice(0, 10).flatMap((r, idx) => [
              {
                text: `${idx + 1}. [${r.status || 'PENDING'}] Ref #${r.referralNumber || (r.id ? r.id.slice(0, 8) : 'REF')} - Priority: ${r.priority || 'ROUTINE'}`,
                bold: true,
                size: 9,
                indent: 5,
              },
              {
                text: `   Patient: ${r.patientName || r.patient?.fullName || r.patientId || 'Patient'} | Reason: ${r.reasonForReferral || r.clinicalSummary || 'Clinical consultation'}`,
                size: 8,
                indent: 10,
              },
              {
                text: `   From: Dr. ${r.referringDoctorName || r.referringDoctorId || 'Referring MD'} (${r.referringFacilityName || 'Source Facility'})`,
                size: 8,
                indent: 10,
              },
              {
                text: `   To: Dr. ${r.receivingDoctorName || r.receivingDoctorId || 'Receiving MD'} (${r.receivingFacilityName || 'Specialist Facility'})`,
                size: 8,
                indent: 10,
              },
            ])
          : [{ text: 'No referrals match the export criteria.', size: 9, indent: 5 }],
      },
    ];

    return this.buildPdf('CAREID CLINICAL REFERRAL REGISTRY', sections);
  }

  /**
   * Builds a single Clinical Referral Dossier PDF.
   */
  public static generateSingleReferralPdf(r: any): Buffer {
    const patientName = r.patient?.fullName || r.patientName || r.patientId || 'Patient';
    const patientNumber = r.patient?.patientNumber || r.patientNumber || 'N/A';
    const refNum = r.referralNumber || (r.id ? r.id.slice(0, 8).toUpperCase() : 'REF');
    const referringDoc = r.referringDoctor?.fullName || r.referringDoctorName || r.referringDoctorId || 'Referring Clinician';
    const receivingDoc = r.receivingDoctor?.fullName || r.receivingDoctorName || r.receivingDoctorId || 'Specialist Clinician';
    const referringFac = r.referringFacility?.name || r.referringFacilityName || 'Source Facility';
    const receivingFac = r.receivingFacility?.name || r.receivingFacilityName || 'Specialist Center';

    const sections = [
      {
        heading: `CLINICAL REFERRAL DOSSIER: #${refNum}`,
        lines: [
          { text: `Referral ID: ${r.id} | Status: ${r.status || 'PENDING'} | Priority: ${r.priority || 'ROUTINE'}`, bold: true, size: 10 },
          { text: `Created Date: ${r.createdAt ? new Date(r.createdAt).toUTCString() : new Date().toUTCString()}`, size: 9 },
          { text: `Clinical Access Scope: ${r.accessScope || 'REFERRAL_ONLY'}`, size: 8 },
        ],
      },
      {
        heading: 'PATIENT INFORMATION',
        lines: [
          { text: `Full Name: ${patientName}`, bold: true, size: 10 },
          { text: `Patient ID / MRN: ${patientNumber} | Gender: ${r.patient?.gender || 'N/A'} | DOB: ${r.patient?.dateOfBirth ? String(r.patient.dateOfBirth).substring(0, 10) : 'N/A'}`, size: 9 },
          { text: `Contact Phone: ${r.patient?.phone || 'N/A'} | Email: ${r.patient?.email || 'N/A'}`, size: 8 },
        ],
      },
      {
        heading: 'REFERRING PROVIDER & FACILITY',
        lines: [
          { text: `Referring Clinician: Dr. ${referringDoc}`, bold: true, size: 9 },
          { text: `Originating Facility: ${referringFac}`, size: 9 },
        ],
      },
      {
        heading: 'RECEIVING SPECIALIST & FACILITY',
        lines: [
          { text: `Consultant Specialist: Dr. ${receivingDoc}`, bold: true, size: 9 },
          { text: `Receiving Facility: ${receivingFac}`, size: 9 },
        ],
      },
      {
        heading: 'CLINICAL INDICATION & SUMMARY',
        lines: [
          { text: `Reason for Referral: ${r.reasonForReferral || 'Specialist Evaluation & Consultation'}`, bold: true, size: 9 },
          ...(r.clinicalSummary ? [{ text: `Clinical Summary: ${r.clinicalSummary}`, size: 8 }] : []),
          ...(r.notes && Array.isArray(r.notes) && r.notes.length > 0
            ? r.notes.map((n: any) => ({ text: `• [${n.authorName || 'Clinician Note'}]: ${n.content || n.noteText || ''}`, size: 8, indent: 5 }))
            : []),
        ],
      },
      {
        heading: 'ATTACHED CLINICAL DOCUMENTS',
        lines: Array.isArray(r.attachments) && r.attachments.length > 0
          ? r.attachments.map((att: any, idx: number) => ({
              text: `${idx + 1}. ${att.originalName || att.fileName || att.attachmentId || 'Document'} (${att.mimeType || 'application/pdf'}${att.fileSize ? ` - ${Math.round(att.fileSize / 1024)} KB` : ''}) - Attached: ${att.createdAt ? String(att.createdAt).substring(0, 10) : 'N/A'}`,
              size: 8,
              indent: 5,
            }))
          : [{ text: 'No clinical documents attached to this referral.', size: 8, indent: 5 }],
      },
      {
        heading: 'ACTIVITY TIMELINE & AUDIT TRAIL',
        lines: [
          ...(Array.isArray(r.statusHistory) && r.statusHistory.length > 0
            ? r.statusHistory.map((h: any) => ({
                text: `• [${h.createdAt ? String(h.createdAt).substring(0, 16).replace('T', ' ') : 'N/A'}] Status: ${h.toStatus}${h.reason ? ` - ${h.reason}` : ''}`,
                size: 8,
                indent: 5,
              }))
            : [{
                text: `• [${r.createdAt ? String(r.createdAt).substring(0, 16).replace('T', ' ') : 'N/A'}] Referral Created & Submitted by Dr. ${referringDoc}`,
                size: 8,
                indent: 5,
              }]),
          { text: 'Confidentiality Notice: Protected Health Information (PHI). Transmission strictly governed by CareID clinical protocols.', size: 8 },
        ],
      },
    ];

    return this.buildPdf('CAREID CLINICAL REFERRAL DOSSIER', sections);
  }

  /**
   * Builds a Diagnostic Medical Reports Summary PDF.
   */
  public static generateDiagnosticReportsPdf(data: {
    reports: any[];
    exportedBy?: string;
    userRole?: string;
    title?: string;
  }): Buffer {
    const list = data.reports || [];
    const sections = [
      {
        heading: 'DIAGNOSTIC REPORT REGISTRY CONTEXT',
        lines: [
          { text: `Total Diagnostic Records: ${list.length}`, bold: true, size: 10 },
          { text: `Exported By: ${data.exportedBy || 'Authorized Healthcare Clinician'} [Role: ${data.userRole || 'CLINICIAN'}]`, size: 9 },
          { text: `Export Date: ${new Date().toUTCString()} • CareID Digital Diagnostics`, size: 8 },
        ],
      },
      {
        heading: `DIAGNOSTIC REPORTS (${list.length})`,
        lines: list.length > 0
          ? list.slice(0, 12).flatMap((rep, idx) => [
              {
                text: `${idx + 1}. [${rep.status || 'FINAL'}] ${rep.title || 'Diagnostic Report'} - Category: ${rep.category || 'CLINICAL'}`,
                bold: true,
                size: 9,
                indent: 5,
              },
              {
                text: `   Date: ${rep.reportDate ? String(rep.reportDate).substring(0, 10) : 'N/A'} | Doctor: ${rep.doctorName || rep.prescribedBy || 'Attending Clinician'} | Facility: ${rep.facilityName || 'CareID Diagnostic Center'}`,
                size: 8,
                indent: 10,
              },
              ...(rep.description ? [{ text: `   Summary: ${rep.description.substring(0, 100)}`, size: 8, indent: 10 }] : []),
            ])
          : [{ text: 'No diagnostic reports found.', size: 9, indent: 5 }],
      },
    ];

    return this.buildPdf(data.title || 'CAREID DIAGNOSTIC REPORTS REGISTRY', sections);
  }

  private static escapePdfText(text: string): string {
    return text
      .replace(/\\/g, '\\\\')
      .replace(/\(/g, '\\(')
      .replace(/\)/g, '\\)')
      .replace(/[^\x20-\x7E]/g, ' '); // Keep standard printable ASCII
  }
}

