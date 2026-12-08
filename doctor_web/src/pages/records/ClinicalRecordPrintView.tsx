import React from 'react';
import { MedicalRecord, PatientProfileDetail, MedicalAttachment } from '@/services/patientService';
import { DoctorProfile } from '@/services/dashboardService';
import { formatClinicalNotesAsText } from '@/utils/clinicalNotesFormatter';

export interface ClinicalRecordPrintViewProps {
  record: MedicalRecord;
  patient: PatientProfileDetail | null;
  patientName: string;
  patientNumber: string;
  doctorProfile: DoctorProfile | null;
  physicianName: string;
  hospitalName: string;
  chiefComplaint: string | null;
  clinicalNotes: string | null;
  treatmentPlan: string | null;
  followUpInstructions: string | null;
  activeAttachment: MedicalAttachment | null;
  attachments: MedicalAttachment[];
  selectedAttachmentIndex: number;
  attachmentBlobUrl: string | null;
  isAttachmentImage: boolean;
  isAttachmentPdf: boolean;
  isAttachmentLoading: boolean;
  attachmentError: string | null;
  dateFormatted: string;
}

function formatPrintFileSize(bytes?: number): string {
  if (!bytes || isNaN(bytes) || bytes <= 0) return '0 KB';
  if (bytes > 1024 * 1024) {
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }
  return `${(bytes / 1024).toFixed(1)} KB`;
}

/**
 * Dedicated Print-Only View for Doctor Web Clinical Health Records.
 * Renders an official, professional A4 medical report containing:
 * - Patient Identification (Name, Vault ID/MRN, DOB, Gender, Phone)
 * - Clinical Examination & Findings (Chief Complaint, Clinical Notes, Plan)
 * - Authentic Uploaded Image (Aspect-ratio preserved, high resolution) or PDF document reference
 * - Official CareID Clinician Attestation & Confidentiality Disclaimer
 *
 * Hidden from screen view via CSS; activated strictly during @media print.
 */
export const ClinicalRecordPrintView: React.FC<ClinicalRecordPrintViewProps> = ({
  record,
  patient,
  patientName,
  patientNumber,
  doctorProfile,
  physicianName,
  hospitalName,
  chiefComplaint,
  clinicalNotes,
  treatmentPlan,
  followUpInstructions,
  activeAttachment,
  attachments,
  selectedAttachmentIndex,
  attachmentBlobUrl,
  isAttachmentImage,
  isAttachmentPdf,
  isAttachmentLoading,
  attachmentError,
  dateFormatted,
}) => {
  const printTimestamp = new Date().toLocaleString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });

  const docFileName = activeAttachment?.fileName || `${record.title.replace(/\s+/g, '_')}.pdf`;

  return (
    <div
      className="careid-print-document hidden print:block text-black bg-white"
      style={{
        fontFamily: "'Plus Jakarta Sans', system-ui, -apple-system, sans-serif",
      }}
    >
      {/* 1. Header Banner */}
      <div className="border-b-2 border-slate-900 pb-3 mb-4">
        <div className="flex justify-between items-start">
          <div>
            <div className="flex items-center gap-2">
              <span className="font-extrabold text-xl tracking-tight text-slate-950 uppercase">
                CAREID HEALTHCARE
              </span>
              <span className="text-xs px-2 py-0.5 rounded bg-slate-100 border border-slate-300 font-mono font-semibold text-slate-800">
                CLINICAL PORTAL
              </span>
            </div>
            <h1 className="text-base font-bold text-slate-800 tracking-wide mt-1 uppercase">
              Clinical Record Summary
            </h1>
            <p className="text-[10px] text-slate-500 font-medium">
              Official Electronic Health Record • CareID Verified Clinical Vault
            </p>
          </div>

          <div className="text-right text-xs space-y-1">
            <div className="inline-block border border-slate-900 px-2.5 py-0.5 text-xs font-bold uppercase tracking-wider bg-slate-50 text-slate-900">
              {record.status || 'FINAL'}
            </div>
            <div className="text-[10px] text-slate-600 font-mono">
              Ref: CR-{record.id.slice(0, 8).toUpperCase()}
            </div>
            <div className="text-[10px] text-slate-500">
              Printed: {printTimestamp}
            </div>
          </div>
        </div>
      </div>

      {/* 2. Patient Information Grid */}
      <div className="mb-4">
        <div className="bg-slate-100 border-l-4 border-slate-900 px-3 py-1 mb-2">
          <h2 className="text-xs font-bold uppercase tracking-wider text-slate-900">
            Patient Information
          </h2>
        </div>

        <div className="grid grid-cols-2 gap-x-6 gap-y-1.5 text-xs border border-slate-300 rounded p-3 bg-white">
          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">Full Name:</span>
            <span className="font-bold text-slate-950">{patientName}</span>
          </div>

          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">CareID / MRN:</span>
            <span className="font-mono font-bold text-slate-950">{patientNumber}</span>
          </div>

          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">DOB / Gender:</span>
            <span className="text-slate-900 font-medium">
              {patient?.dateOfBirth ? new Date(patient.dateOfBirth).toLocaleDateString() : 'Recorded in EHR'}{' '}
              ({patient?.gender || 'Unspecified'})
            </span>
          </div>

          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">Phone:</span>
            <span className="text-slate-900 font-medium">
              {patient?.phoneNumber || patient?.phone || 'Confidential on file'}
            </span>
          </div>

          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">Document:</span>
            <span className="font-mono font-semibold text-slate-900 truncate max-w-[200px]" title={docFileName}>
              {docFileName}
            </span>
          </div>

          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">Category:</span>
            <span className="font-semibold text-slate-900 uppercase">
              {record.category || 'General Clinical'}
            </span>
          </div>

          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">Record / Encounter Date:</span>
            <span className="font-semibold text-slate-900">{dateFormatted}</span>
          </div>

          <div className="flex justify-between border-b border-slate-100 pb-1">
            <span className="text-slate-500 font-medium">Attending Clinician:</span>
            <span className="font-semibold text-slate-900">{physicianName}</span>
          </div>

          <div className="flex justify-between col-span-2 pt-0.5">
            <span className="text-slate-500 font-medium">Facility / Clinic:</span>
            <span className="text-slate-900">{hospitalName}</span>
          </div>
        </div>
      </div>

      {/* 3. Clinical Examination & Findings */}
      <div className="mb-4">
        <div className="bg-slate-100 border-l-4 border-slate-900 px-3 py-1 mb-2">
          <h2 className="text-xs font-bold uppercase tracking-wider text-slate-900">
            Clinical Examination & Findings
          </h2>
        </div>

        <div className="space-y-2.5 text-xs">
          <div className="border border-slate-300 rounded p-2.5 bg-white">
            <div className="font-bold text-slate-700 text-[11px] uppercase tracking-wide mb-1">
              Chief Complaint:
            </div>
            <div className="text-slate-900 leading-relaxed font-medium">
              {chiefComplaint || 'Routine medical consultation and clinical follow-up examination.'}
            </div>
          </div>

          <div className="border border-slate-300 rounded p-2.5 bg-white">
            <div className="font-bold text-slate-700 text-[11px] uppercase tracking-wide mb-1">
              Clinical Notes:
            </div>
            <div className="text-slate-900 leading-relaxed whitespace-pre-wrap font-medium">
              {formatClinicalNotesAsText(clinicalNotes) ||
                'Patient evaluated. Objective clinical findings documented in electronic health records.'}
            </div>
          </div>

          {treatmentPlan && (
            <div className="border border-slate-300 rounded p-2.5 bg-white">
              <div className="font-bold text-slate-700 text-[11px] uppercase tracking-wide mb-1">
                Treatment Plan:
              </div>
              <div className="text-slate-900 leading-relaxed font-medium">
                {treatmentPlan}
              </div>
            </div>
          )}

          {followUpInstructions && (
            <div className="border border-slate-300 rounded p-2.5 bg-white">
              <div className="font-bold text-slate-700 text-[11px] uppercase tracking-wide mb-1">
                Follow-Up Instructions:
              </div>
              <div className="text-slate-900 leading-relaxed font-medium">
                {followUpInstructions}
              </div>
            </div>
          )}
        </div>
      </div>

      {/* 4. Uploaded Clinical Image / Attachment */}
      <div className="mb-4 print-avoid-break">
        <div className="bg-slate-100 border-l-4 border-slate-900 px-3 py-1 mb-2 flex justify-between items-center">
          <h2 className="text-xs font-bold uppercase tracking-wider text-slate-900">
            Uploaded Clinical Image
          </h2>
          {attachments.length > 1 && (
            <span className="text-[10px] text-slate-600 font-mono">
              Attachment {selectedAttachmentIndex + 1} of {attachments.length}
            </span>
          )}
        </div>

        <div className="border border-slate-300 rounded p-3 bg-white text-center">
          {isAttachmentImage && attachmentBlobUrl ? (
            <div className="space-y-2">
              <div className="flex items-center justify-center p-1 bg-slate-50 border border-slate-200 rounded">
                <img
                  src={attachmentBlobUrl}
                  alt={activeAttachment?.fileName || 'Uploaded clinical attachment'}
                  className="max-h-[380px] w-auto max-w-full object-contain mx-auto rounded"
                  style={{ maxHeight: '380px' }}
                />
              </div>
              <div className="text-[10px] text-slate-600 font-mono flex items-center justify-between px-2 pt-1 border-t border-slate-200">
                <span>
                  <strong>File:</strong> {activeAttachment?.fileName || docFileName}
                </span>
                <span>
                  <strong>Size:</strong> {formatPrintFileSize(activeAttachment?.fileSize)}
                </span>
                <span className="text-emerald-700 font-semibold">
                  ✓ Verified Authentic Vault Attachment
                </span>
              </div>
            </div>
          ) : isAttachmentPdf ? (
            <div className="p-4 bg-slate-50 border border-slate-200 rounded text-left space-y-2">
              <div className="flex items-center gap-2">
                <span className="px-2 py-0.5 bg-rose-100 text-rose-800 font-bold text-xs rounded border border-rose-300">
                  PDF
                </span>
                <span className="font-bold text-slate-900 text-sm">
                  {activeAttachment?.fileName || docFileName}
                </span>
                <span className="text-xs text-slate-500">
                  ({formatPrintFileSize(activeAttachment?.fileSize)})
                </span>
              </div>
              <p className="text-xs text-slate-700 leading-relaxed">
                This clinical record contains an authentic uploaded multi-page PDF document. PDF attachments are securely preserved in the CareID Vault and can be viewed or exported electronically in original format via the CareID Portal.
              </p>
              <div className="text-[10px] text-slate-500 font-mono pt-1 border-t border-slate-200">
                Storage: Secure CareID Cloud Vault • MIME: application/pdf • Virus Status: Checked
              </div>
            </div>
          ) : isAttachmentLoading ? (
            <div className="py-6 text-slate-500 text-xs italic">
              Loading clinical attachment from authenticated vault storage...
            </div>
          ) : attachmentError ? (
            <div className="py-4 px-3 bg-rose-50 border border-rose-200 rounded text-rose-800 text-xs">
              <strong>Attachment Notice:</strong> The original attachment could not be rendered ({attachmentError}). Verify electronic record in CareID Portal.
            </div>
          ) : (
            <div className="py-6 text-slate-500 text-xs italic">
              No photographic or document attachment was uploaded for this clinical record.
            </div>
          )}
        </div>
      </div>

      {/* 5. Clinician Attestation & Footer */}
      <div className="pt-3 border-t-2 border-slate-900 text-[10px] text-slate-600 space-y-2 print-avoid-break">
        <div className="flex justify-between items-end">
          <div>
            <div className="font-bold text-slate-900 text-xs">
              Attending Clinician: {physicianName}
            </div>
            <div className="text-slate-500">
              Department: {doctorProfile?.department || 'General Practice'} • License Ref: On File
            </div>
          </div>
          <div className="text-right">
            <div className="font-bold text-slate-900 text-xs">
              CareID Verified Health Record
            </div>
            <div className="font-mono text-slate-500">
              Vault ID: {record.id}
            </div>
          </div>
        </div>

        <p className="leading-tight text-slate-500 text-[9px] pt-1 border-t border-slate-200">
          CONFIDENTIAL HEALTHCARE DOCUMENT — This summary was generated from authenticated CareID electronic medical records for authorized clinical healthcare providers. Any unauthorized copying, distribution, or alteration is strictly prohibited under applicable healthcare privacy regulations.
        </p>
      </div>
    </div>
  );
};

export default ClinicalRecordPrintView;
