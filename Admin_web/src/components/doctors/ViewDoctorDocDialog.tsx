import React, { useEffect, useState } from 'react';
import { useTranslation } from 'react-i18next';
import { X, FileText, Download, AlertCircle, Loader2 } from 'lucide-react';
import { getApiBaseUrl, getStoredAccessToken } from '../../services/apiClient';
import '../patients/PatientActionDialogs.css';

export interface DoctorDocumentItem {
  id: string;
  documentType?: string;
  verificationStatus?: string;
  fileName?: string;
  mimeType?: string;
  fileSize?: number;
  createdAt?: string;
}

export interface ViewDoctorDocDialogProps {
  isOpen: boolean;
  doctorId: string;
  doc: DoctorDocumentItem | null;
  doctorName: string;
  onClose: () => void;
}

export const ViewDoctorDocDialog: React.FC<ViewDoctorDocDialogProps> = ({
  isOpen,
  doctorId,
  doc,
  doctorName,
  onClose,
}) => {
  const { t } = useTranslation();
  const [blobUrl, setBlobUrl] = useState<string | null>(null);
  const [resolvedMime, setResolvedMime] = useState<string>('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const docTitle = doc?.documentType
    ? doc.documentType.replace(/_/g, ' ')
    : 'Credential Document';

  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    if (isOpen) {
      document.addEventListener('keydown', handleKeyDown);
      document.body.style.overflow = 'hidden';
    }
    return () => {
      document.removeEventListener('keydown', handleKeyDown);
      document.body.style.overflow = '';
    };
  }, [isOpen, onClose]);

  useEffect(() => {
    let active = true;
    let currentObjectUrl: string | null = null;

    const loadDocument = async () => {
      if (!isOpen || !doctorId || !doc?.id) return;
      setLoading(true);
      setError(null);
      setBlobUrl(null);
      try {
        const token = getStoredAccessToken();
        const url = `${getApiBaseUrl()}/api/v1/doctors/${encodeURIComponent(doctorId)}/documents/${encodeURIComponent(doc.id)}/file`;
        const res = await fetch(url, {
          headers: token ? { Authorization: `Bearer ${token}` } : {},
        });
        if (!res.ok) {
          throw new Error(
            res.status === 404
              ? 'Document file is missing from storage.'
              : `Unable to load document (HTTP ${res.status}).`,
          );
        }
        const blob = await res.blob();
        if (!active) return;
        currentObjectUrl = URL.createObjectURL(blob);
        setBlobUrl(currentObjectUrl);
        setResolvedMime(blob.type || doc.mimeType || '');
      } catch (err: any) {
        if (!active) return;
        setError(err?.message || 'Failed to load credential document.');
      } finally {
        if (active) setLoading(false);
      }
    };

    loadDocument();
    return () => {
      active = false;
      if (currentObjectUrl) URL.revokeObjectURL(currentObjectUrl);
    };
  }, [isOpen, doctorId, doc?.id, doc?.mimeType]);

  if (!isOpen || !doc) return null;

  const handleDownload = async () => {
    if (!blobUrl) return;
    const link = document.createElement('a');
    link.href = blobUrl;
    link.download = doc.fileName || `${docTitle.toLowerCase().replace(/\s+/g, '_')}`;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const isPdf = resolvedMime.toLowerCase().includes('pdf') || (doc.fileName || '').toLowerCase().endsWith('.pdf');

  return (
    <div
      className="patient-dialog-backdrop"
      onClick={onClose}
      role="presentation"
    >
      <div
        className="patient-dialog-card view-doc"
        role="dialog"
        aria-modal="true"
        aria-labelledby="view-doc-title"
        onClick={(e) => e.stopPropagation()}
        style={{ maxWidth: '640px', width: '100%' }}
      >
        <div className="flex items-center justify-between pb-3 border-b border-[#e1e2e4]">
          <div className="flex items-center gap-2">
            <div className="size-8 rounded-full bg-[#28006d]/10 flex items-center justify-center text-[#28006d]">
              <FileText size={16} />
            </div>
            <div>
              <h3 id="view-doc-title" className="text-base font-bold text-[#191c1e] font-['Plus_Jakarta_Sans']">
                {docTitle}
              </h3>
              <p className="text-xs text-[#494552]">
                {doctorName}{doc.fileName ? ` • ${doc.fileName}` : ''}{doc.verificationStatus ? ` • ${doc.verificationStatus}` : ''}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="text-[#494552] hover:text-[#191c1e] transition-colors p-1 rounded-md"
            aria-label="Close"
          >
            <X size={18} />
          </button>
        </div>

        <div className="my-4 p-4 bg-[#f8f9fb] border border-[#e1e2e4] rounded-xl flex flex-col items-center justify-center min-h-[240px]">
          {loading ? (
            <div className="flex flex-col items-center gap-2 text-xs text-[#494552]">
              <Loader2 size={24} className="animate-spin text-[#28006d]" />
              <span>Loading authorized document...</span>
            </div>
          ) : error ? (
            <div className="flex flex-col items-center gap-2 text-center text-xs text-[#ba1a1a]">
              <AlertCircle size={28} />
              <span className="font-semibold">{error}</span>
            </div>
          ) : blobUrl ? (
            isPdf ? (
              <iframe
                src={blobUrl}
                title={docTitle}
                className="w-full h-[380px] rounded-lg border border-[#e1e2e4] bg-white"
              />
            ) : (
              <img
                src={blobUrl}
                alt={docTitle}
                className="max-h-[380px] w-auto mx-auto rounded-lg object-contain"
              />
            )
          ) : null}
        </div>

        <div className="flex justify-end gap-3 pt-3 border-t border-[#e1e2e4]">
          <button
            type="button"
            className="px-4 py-2 text-xs font-medium text-[#494552] border border-[#e1e2e4] rounded-full hover:bg-[#f8f9fb]"
            onClick={onClose}
          >
            {t('doctors.profile.dialogs.close', 'Close')}
          </button>
          <button
            type="button"
            disabled={!blobUrl || loading || Boolean(error)}
            className="inline-flex items-center gap-1.5 px-4 py-2 text-xs font-medium text-white bg-[#28006d] rounded-full hover:bg-[#200057] transition-colors disabled:opacity-50"
            onClick={handleDownload}
          >
            <Download size={13} />
            <span>Download</span>
          </button>
        </div>
      </div>
    </div>
  );
};

export default ViewDoctorDocDialog;
