import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import {
  X,
  Download,
  ZoomIn,
  ZoomOut,
  RotateCw,
  ExternalLink,
  FileText,
  AlertCircle,
  Loader2,
  Eye,
  Shield,
} from 'lucide-react';
import { MedicalRecord, MedicalAttachment } from '@/services/patientService';
import { authService } from '@/services/authService';
import { appendSubjectQueryParams } from '@/utils/clinicalSubject';

interface DocumentPreviewModalProps {
  isOpen: boolean;
  onClose: () => void;
  record: MedicalRecord | null;
  attachment: MedicalAttachment | null;
  patientName?: string;
  patientNumber?: string;
}

export const DocumentPreviewModal: React.FC<DocumentPreviewModalProps> = ({
  isOpen,
  onClose,
  record,
  attachment,
  patientName,
  patientNumber,
}) => {
  const navigate = useNavigate();
  const [loadedUrl, setLoadedUrl] = useState<string | null>(null);
  const [loadedKey, setLoadedKey] = useState<string | null>(null);
  const attachmentKey = `${record?.id ?? ''}:${attachment?.id ?? ''}:${attachment?.fileName ?? ''}:${attachment?.virusScanStatus ?? ''}:${attachment?.checksum ?? ''}`;
  const blobUrl = loadedKey === attachmentKey && attachment?.virusScanStatus === 'CLEAN' ? loadedUrl : null;
  const [isLoading, setIsLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [zoomLevel, setZoomLevel] = useState<number>(100);
  const [rotation, setRotation] = useState<number>(0);
  const [retry, setRetry] = useState(0);

  // Derive attachment type
  const mimeType = (attachment?.mimeType || '').toLowerCase();
  const fileName = attachment?.originalName || attachment?.fileName || 'document';
  const isImage =
    mimeType.startsWith('image/') ||
    /\.(png|jpe?g|webp|gif|bmp|svg)$/i.test(fileName);
  const isPdf =
    mimeType === 'application/pdf' ||
    /\.pdf$/i.test(fileName);

  // Authenticated binary attachment fetch
  useEffect(() => {
    let active = true;
    const controller = new AbortController();
    let createdUrl: string | null = null;

    if (!isOpen || !attachment?.fileName) {
      setLoadedUrl(null);
      setIsLoading(false);
      setError(null);
      setZoomLevel(100);
      setRotation(0);
      return;
    }

    setLoadedUrl(null);
    if (attachment.virusScanStatus !== 'CLEAN') {
      setIsLoading(false);
      setError('Original document unavailable until security scanning succeeds.');
      return;
    }
    const storageUrl = `/api/v1/attachments/file/${encodeURIComponent(attachment.fileName)}`;

    setIsLoading(true);
    setError(null);

    const envUrl =
      (typeof import.meta !== 'undefined' && import.meta.env?.VITE_API_BASE_URL) ||
      'http://localhost:3001/api/v1';
    const baseUrl = envUrl.replace(/\/+$/, '').replace(/\/api\/v1$/, '');
    const fullUrl = storageUrl.startsWith('http')
      ? storageUrl
      : `${baseUrl}/${storageUrl.replace(/^\/+/, '')}`;

    const token = authService.getAccessToken();
    const headers: Record<string, string> = {};
    if (token) {
      headers['Authorization'] = `Bearer ${token}`;
    }

    fetch(fullUrl, { headers, signal: controller.signal, redirect: 'error', cache: 'no-store' })
      .then(async (res) => {
        if (!res.ok) {
          throw new Error(`HTTP ${res.status}: Failed to load authentic document binary`);
        }
        const blob = await res.blob();
        if (attachment.checksum) {
          if (!/^[a-f0-9]{64}$/i.test(attachment.checksum) || !globalThis.crypto?.subtle) {
            throw new Error('Original document integrity could not be verified.');
          }
          const digest = await crypto.subtle.digest('SHA-256', await blob.arrayBuffer());
          const actual = Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, '0')).join('');
          if (actual !== attachment.checksum.toLowerCase()) throw new Error('Original document checksum mismatch.');
        }
        if (active) {
          createdUrl = URL.createObjectURL(blob);
          setLoadedKey(attachmentKey);
          setLoadedUrl(createdUrl);
          setIsLoading(false);
        }
      })
      .catch((err) => {
        if (active) {
          console.warn('[DocumentPreviewModal] Stream error:', err);
          setError(err instanceof Error ? err.message : 'Failed to retrieve document binary from secure storage');
          setIsLoading(false);
        }
      });

    return () => {
      active = false;
      controller.abort();
      if (createdUrl) {
        URL.revokeObjectURL(createdUrl);
      }
    };
  }, [isOpen, attachmentKey, retry]);

  if (!isOpen || !attachment) return null;

  const handleDownload = () => {
    if (!blobUrl) return;
    const link = document.createElement('a');
    link.href = blobUrl;
    link.download = fileName.replace(/[\\/\r\n\0]/g, '_');
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const handleOpenFullRecord = () => {
    if (record?.id) {
      onClose();
      navigate(appendSubjectQueryParams(`/records/${record.id}`, {
        patientProfileId: record.patientProfileId,
        familyMemberId: record.familyMemberId,
        recipientType: record.recipientType,
        clinicalSubjectType: record.clinicalSubjectType,
        clinicalSubjectId: record.clinicalSubjectId,
      }));
    }
  };

  const formattedFileSize =
    attachment.fileSize && attachment.fileSize > 0
      ? attachment.fileSize > 1024 * 1024
        ? `${(attachment.fileSize / (1024 * 1024)).toFixed(2)} MB`
        : `${(attachment.fileSize / 1024).toFixed(1)} KB`
      : 'Size unrecorded';

  return (
    <div
      data-testid="document-preview-modal"
      className="fixed inset-0 z-50 bg-slate-900/70 backdrop-blur-xs flex items-center justify-center p-3 sm:p-6 animate-in fade-in"
      role="dialog"
      aria-labelledby="document-preview-title"
      aria-modal="true"
    >
      <div className="bg-white rounded-2xl w-full max-w-5xl h-[92vh] shadow-2xl border border-slate-200 flex flex-col overflow-hidden animate-in zoom-in-95">
        {/* Top Header */}
        <div className="px-5 py-3.5 bg-white border-b border-slate-200 flex items-center justify-between gap-4 shrink-0">
          <div className="flex items-center gap-3 min-w-0">
            <div className="p-2 rounded-xl bg-[#5b14b8]/10 text-[#5b14b8] shrink-0">
              <Eye className="size-5" />
            </div>
            <div className="min-w-0">
              <h2
                id="document-preview-title"
                className="text-sm sm:text-base font-bold text-[#191c1d] truncate"
                title={fileName}
              >
                {fileName}
              </h2>
              <div className="flex items-center gap-2 text-xs text-[#7a7583] flex-wrap">
                {patientName && (
                  <span className="font-semibold text-[#191c1d]">
                    {patientName} {patientNumber ? `(#${patientNumber})` : ''}
                  </span>
                )}
                {patientName && <span>•</span>}
                <span className="font-mono">{formattedFileSize}</span>
                <span>•</span>
                <span className="uppercase text-[11px] font-semibold px-2 py-0.5 rounded bg-slate-100 text-[#494552]">
                  {attachment.category || 'Clinical Document'}
                </span>
                {attachment.virusScanStatus === 'CLEAN' && (
                  <span className="inline-flex items-center gap-1 text-[11px] font-semibold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded">
                    <Shield className="size-3" />
                    <span>Clean</span>
                  </span>
                )}
              </div>
            </div>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            {/* Image zoom & rotate controls */}
            {isImage && blobUrl && (
              <div className="hidden sm:flex items-center bg-slate-100 rounded-lg p-1 border border-slate-200 text-xs">
                <button
                  type="button"
                  onClick={() => setZoomLevel((z) => Math.max(50, z - 20))}
                  className="p-1.5 hover:bg-white rounded text-slate-700 transition-colors cursor-pointer"
                  title="Zoom Out"
                >
                  <ZoomOut className="size-3.5" />
                </button>
                <span className="px-2 font-mono font-semibold text-slate-800">{zoomLevel}%</span>
                <button
                  type="button"
                  onClick={() => setZoomLevel((z) => Math.min(250, z + 20))}
                  className="p-1.5 hover:bg-white rounded text-slate-700 transition-colors cursor-pointer"
                  title="Zoom In"
                >
                  <ZoomIn className="size-3.5" />
                </button>
                <div className="h-4 w-px bg-slate-300 mx-1" />
                <button
                  type="button"
                  onClick={() => setRotation((r) => (r + 90) % 360)}
                  className="p-1.5 hover:bg-white rounded text-slate-700 transition-colors cursor-pointer"
                  title="Rotate 90 degrees"
                >
                  <RotateCw className="size-3.5" />
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setZoomLevel(100);
                    setRotation(0);
                  }}
                  className="px-2 py-1 hover:bg-white rounded text-slate-700 font-semibold transition-colors cursor-pointer"
                  title="Reset view"
                >
                  Reset
                </button>
              </div>
            )}

            {/* Action Buttons */}
            {blobUrl && (
              <button
                type="button"
                onClick={handleDownload}
                className="h-9 px-3 rounded-lg bg-slate-100 hover:bg-slate-200 border border-slate-300 text-xs font-semibold text-slate-700 transition-colors flex items-center gap-1.5 cursor-pointer shadow-2xs"
                title="Download original file"
              >
                <Download className="size-3.5" />
                <span className="hidden sm:inline">Download</span>
              </button>
            )}

            {record && (
              <button
                type="button"
                onClick={handleOpenFullRecord}
                className="h-9 px-3 rounded-lg bg-[#28006d] hover:bg-[#3f1d8b] text-xs font-semibold text-white transition-colors flex items-center gap-1.5 cursor-pointer shadow-xs"
                title="Open full record details"
              >
                <span>Open Record</span>
                <ExternalLink className="size-3.5" />
              </button>
            )}

            <button
              type="button"
              onClick={onClose}
              className="p-2 text-slate-400 hover:text-slate-700 hover:bg-slate-100 rounded-lg transition-colors cursor-pointer"
              aria-label="Close preview dialog"
            >
              <X className="size-5" />
            </button>
          </div>
        </div>

        {/* Modal Main Body / Canvas Area */}
        <div className="flex-1 bg-slate-100/80 overflow-auto p-4 flex items-center justify-center relative">
          {isLoading ? (
            <div className="flex flex-col items-center justify-center gap-3 text-slate-500">
              <Loader2 className="size-8 animate-spin text-[#28006d]" />
              <p className="text-xs font-semibold">Streaming authentic file from CareID secure storage...</p>
            </div>
          ) : error ? (
            <div className="max-w-md w-full bg-white p-6 rounded-2xl border border-rose-200 text-center space-y-3 shadow-sm">
              <div className="size-12 rounded-full bg-rose-50 text-rose-600 mx-auto flex items-center justify-center">
                <AlertCircle className="size-6" />
              </div>
              <h3 className="text-sm font-bold text-slate-900">Unable to Load Attachment</h3>
              <p className="text-xs text-rose-700 leading-relaxed">{error}</p>
              <p className="text-[11px] text-slate-500">
                The file may be in encrypted cold storage or require elevated doctor authorization.
              </p>
              <button
                type="button"
                onClick={() => {
                  setError(null);
                  setIsLoading(true);
                  // Trigger reload
                  setRetry(value => value + 1);
                }}
                className="px-4 py-2 bg-[#28006d] text-white rounded-lg text-xs font-semibold hover:bg-[#3f1d8b] cursor-pointer inline-flex items-center gap-1.5"
              >
                <RotateCw className="size-3.5" />
                <span>Retry Download</span>
              </button>
            </div>
          ) : isImage && blobUrl ? (
            <div className="size-full flex items-center justify-center overflow-auto p-2">
              <img
                src={blobUrl}
                alt={fileName}
                className="max-w-full max-h-full object-contain transition-transform duration-150 rounded-lg shadow-md bg-white"
                style={{
                  transform: `scale(${zoomLevel / 100}) rotate(${rotation}deg)`,
                  transformOrigin: 'center center',
                }}
              />
            </div>
          ) : isPdf && blobUrl ? (
            <div className="size-full bg-white rounded-xl shadow-md overflow-hidden border border-slate-200 flex flex-col">
              <iframe
                src={blobUrl}
                title={fileName}
                className="w-full h-full border-none"
              />
            </div>
          ) : (
            <div className="max-w-lg w-full bg-white p-8 rounded-2xl border border-slate-200 shadow-sm text-center space-y-4">
              <div className="size-16 rounded-2xl bg-[#5b14b8]/10 text-[#5b14b8] mx-auto flex items-center justify-center">
                <FileText className="size-8" />
              </div>
              <div className="space-y-1">
                <h3 className="text-base font-bold text-slate-900">{fileName}</h3>
                <p className="text-xs text-slate-500">
                  {mimeType || 'Standard Document'} • {formattedFileSize}
                </p>
              </div>
              <div className="p-3 bg-slate-50 rounded-xl border border-slate-200 text-xs text-slate-600 text-left space-y-1.5">
                <div className="flex justify-between">
                  <span className="text-slate-400">Category:</span>
                  <span className="font-semibold">{attachment.category}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-400">File Format:</span>
                  <span className="font-semibold uppercase">{mimeType.split('/')[1] || 'BINARY'}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-400">Virus Scan:</span>
                  <span className={attachment.virusScanStatus === 'CLEAN' ? 'font-semibold text-emerald-700' : 'font-semibold text-amber-700'}>{attachment.virusScanStatus || 'Unknown — not verified'}</span>
                </div>
              </div>
              {blobUrl && (
                <button
                  type="button"
                  onClick={handleDownload}
                  className="w-full py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors flex items-center justify-center gap-2 cursor-pointer shadow-sm"
                >
                  <Download className="size-4" />
                  <span>Download Document</span>
                </button>
              )}
            </div>
          )}
        </div>

        {/* Bottom Metadata Footer */}
        {record && (
          <div className="px-5 py-2.5 bg-slate-50 border-t border-slate-200 flex flex-wrap items-center justify-between gap-3 text-xs text-slate-600 shrink-0">
            <div className="flex items-center gap-4 flex-wrap">
              <span className="font-semibold text-slate-900">
                Record: {record.title}
              </span>
              <span>•</span>
              <span>
                Status:{' '}
                <strong className={record.status === 'FINAL' ? 'text-emerald-700' : 'text-slate-700'}>
                  {record.status}
                </strong>
              </span>
              <span>•</span>
              <span>Date: {new Date(record.createdAt).toLocaleDateString()}</span>
            </div>
            <div className="flex items-center gap-2 text-slate-400 text-[11px]">
              <span>CareID Cryptographic Secure Storage</span>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
