import React from 'react';
import { MedicalRecord, PatientProfileDetail, MedicalAttachment } from '@/services/patientService';

export interface ImagingRecordPrintViewProps {
  record: MedicalRecord | null;
  patient: PatientProfileDetail | null;
  patientName: string;
  patientNumber: string;
  modality: string;
  studyDate: string;
  activeAttachment: MedicalAttachment | null;
  attachmentBlobUrl: string | null;
  isAttachmentImage: boolean;
  isAttachmentPdf: boolean;
}

/**
 * Dedicated Print-Only View for Doctor Web Diagnostic Imaging.
 * Renders an official, professional A4 medical imaging report containing:
 * - Patient Identification (Name, Vault ID/MRN, DOB, Gender, Phone)
 * - Study Specifications (Title, Modality, Date, Archival Status)
 * - Diagnostic Impressions & Findings (Clinical Notes / Radiologist Notes)
 * - Authentic Uploaded Imaging Scan or Document Reference
 * - Official CareID Clinician Attestation & Confidentiality Disclaimer
 *
 * Hidden from screen view via CSS; activated strictly during @media print.
 */
export const ImagingRecordPrintView: React.FC<ImagingRecordPrintViewProps> = ({
  record,
  patient,
  patientName,
  patientNumber,
  modality,
  studyDate,
  activeAttachment,
  attachmentBlobUrl,
  isAttachmentImage,
  isAttachmentPdf,
}) => {
  if (!record) return null;

  const impressions =
    record.clinicalNotes ||
    record.chiefComplaint ||
    'Diagnostic imaging examination completed. Clinical correlation advised.';

  const isVerified = record.isVerified === true || record.status === 'VERIFIED';

  return (
    <div
      id="imaging-print-view"
      className="hidden print:block fixed inset-0 z-9999 bg-white text-black p-8 font-sans print:m-0 print:p-8"
      style={{ minHeight: '100vh', width: '100%' }}
    >
      <style>{`
        @media print {
          @page {
            size: A4 portrait;
            margin: 12mm 15mm 15mm 15mm;
          }
          body {
            background: white !important;
            color: black !important;
            -webkit-print-color-adjust: exact !important;
            print-color-adjust: exact !important;
          }
          /* Hide all main application containers except this print view */
          aside, nav, header, button, .no-print, [aria-label="CareID Doctor Portal Navigation"] {
            display: none !important;
          }
          #root > div > aside, #root > div > div > header {
            display: none !important;
          }
          #imaging-print-view {
            display: block !important;
            position: static !important;
            width: 100% !important;
            height: auto !important;
            overflow: visible !important;
            background: white !important;
          }
        }
      `}</style>

      {/* Header with Hospital & CareID Branding */}
      <div className="border-b-2 border-slate-900 pb-4 mb-5 flex items-start justify-between">
        <div>
          <div className="flex items-center gap-2">
            <span className="text-xl font-bold tracking-tight text-slate-900">CAREID</span>
            <span className="text-xs px-2 py-0.5 rounded bg-purple-100 text-purple-900 font-bold uppercase tracking-wider">
              Diagnostic Imaging
            </span>
          </div>
          <h1 className="text-lg font-bold text-slate-800 mt-1">Official Clinical Imaging Summary</h1>
          <p className="text-[11px] text-slate-600">Secure Health Vault Diagnostic Telemetry Archive</p>
        </div>
        <div className="text-right text-[11px] text-slate-600 space-y-0.5">
          <div>Report Printed: {new Date().toLocaleDateString()} {new Date().toLocaleTimeString()}</div>
          <div>Record ID: {record.id.slice(0, 13)}...</div>
          <div className="font-semibold text-slate-800">
            Status: {isVerified ? 'VERIFIED CLINICAL RECORD' : record.status || 'FINAL'}
          </div>
        </div>
      </div>

      {/* 2-Column Metadata Bento: Patient Info & Study Info */}
      <div className="grid grid-cols-2 gap-4 mb-5 p-3.5 bg-slate-50 border border-slate-200 rounded-lg text-xs">
        {/* Patient Identification */}
        <div className="space-y-1.5 border-r border-slate-200 pr-3">
          <div className="font-bold text-slate-900 uppercase tracking-wider text-[10px] text-purple-900">
            Patient Demographics
          </div>
          <div>
            <span className="text-slate-500">Full Name: </span>
            <span className="font-bold text-slate-900">{patientName}</span>
          </div>
          <div>
            <span className="text-slate-500">CareID / MRN: </span>
            <span className="font-mono font-semibold text-slate-800">{patientNumber}</span>
          </div>
          <div className="flex gap-4">
            <div>
              <span className="text-slate-500">Gender: </span>
              <span className="font-medium text-slate-800">{patient?.gender || 'Not recorded'}</span>
            </div>
            <div>
              <span className="text-slate-500">DOB: </span>
              <span className="font-medium text-slate-800">
                {patient?.dateOfBirth ? String(patient.dateOfBirth).substring(0, 10) : 'Not recorded'}
              </span>
            </div>
          </div>
          <div>
            <span className="text-slate-500">Contact: </span>
            <span className="font-medium text-slate-800">{patient?.phone || 'Not recorded'}</span>
          </div>
        </div>

        {/* Study Specifications */}
        <div className="space-y-1.5 pl-1">
          <div className="font-bold text-slate-900 uppercase tracking-wider text-[10px] text-purple-900">
            Study Specifications
          </div>
          <div>
            <span className="text-slate-500">Study Title: </span>
            <span className="font-bold text-slate-900">{record.title}</span>
          </div>
          <div>
            <span className="text-slate-500">Clinical Modality: </span>
            <span className="font-semibold text-slate-900">{modality}</span>
          </div>
          <div>
            <span className="text-slate-500">Study Date: </span>
            <span className="font-medium text-slate-800">{studyDate}</span>
          </div>
          <div>
            <span className="text-slate-500">Attachment: </span>
            <span className="font-mono text-[11px] text-slate-700">
              {activeAttachment?.originalName || activeAttachment?.fileName || 'Diagnostic Study Document'}
            </span>
          </div>
        </div>
      </div>

      {/* Clinical Diagnostic Impressions & Findings */}
      <div className="mb-5 space-y-1.5">
        <h2 className="text-xs font-bold uppercase tracking-wider text-slate-900 border-b border-slate-200 pb-1">
          Diagnostic Impressions &amp; Clinical Findings
        </h2>
        <div className="p-3 bg-slate-50 border border-slate-200 rounded text-xs text-slate-800 leading-relaxed whitespace-pre-line">
          {impressions}
        </div>
      </div>

      {/* Treatment Plan / Recommendations if present */}
      {record.treatmentPlan && (
        <div className="mb-5 space-y-1.5">
          <h2 className="text-xs font-bold uppercase tracking-wider text-slate-900 border-b border-slate-200 pb-1">
            Clinical Recommendations &amp; Plan
          </h2>
          <div className="p-3 bg-slate-50 border border-slate-200 rounded text-xs text-slate-800 leading-relaxed whitespace-pre-line">
            {record.treatmentPlan}
          </div>
        </div>
      )}

      {/* Uploaded Clinical Image Preview (Authentic Image) */}
      {isAttachmentImage && attachmentBlobUrl && (
        <div className="mb-5 space-y-1.5 page-break-inside-avoid">
          <h2 className="text-xs font-bold uppercase tracking-wider text-slate-900 border-b border-slate-200 pb-1">
            Uploaded Clinical Diagnostic Image
          </h2>
          <div className="flex justify-center p-3 bg-slate-50 border border-slate-200 rounded max-h-[360px] overflow-hidden">
            <img
              src={attachmentBlobUrl}
              alt={record.title}
              className="max-h-[340px] max-w-full object-contain mx-auto"
            />
          </div>
          <div className="text-[10px] text-slate-500 text-center font-mono">
            {activeAttachment?.originalName || activeAttachment?.fileName} • Authentic Patient Imaging Document
          </div>
        </div>
      )}

      {/* PDF or Non-image Document Notice */}
      {isAttachmentPdf && (
        <div className="mb-5 p-3.5 bg-slate-50 border border-slate-200 rounded text-xs space-y-1">
          <div className="font-semibold text-slate-900">Attached Clinical PDF Document</div>
          <div className="text-slate-600">
            Document: {activeAttachment?.originalName || activeAttachment?.fileName} (
            {activeAttachment?.fileSize ? `${(activeAttachment.fileSize / 1024).toFixed(1)} KB` : 'PDF'}
            )
          </div>
          <div className="text-[11px] text-slate-500 italic">
            Full multipage PDF report is archived in CareID. Use digital download for complete diagnostic sheets.
          </div>
        </div>
      )}

      {/* Official Attestation & Disclaimer */}
      <div className="border-t border-slate-300 pt-3 mt-6 text-[10px] text-slate-500 flex justify-between items-end">
        <div className="space-y-0.5">
          <div>This diagnostic summary is derived from the verified CareID Patient Health Vault.</div>
          <div>Confidential medical record. Protected health information (PHI) under applicable laws.</div>
        </div>
        <div className="text-right">
          <div className="font-semibold text-slate-800">CareID Certified Clinical Telemetry</div>
          <div>Page 1 of 1</div>
        </div>
      </div>
    </div>
  );
};
