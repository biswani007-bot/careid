import React, { useEffect, useState } from 'react';
import { QrCode, X } from 'lucide-react';

/**
 * Global floating Scan QR placeholder button mounted in authenticated Doctor Web layouts.
 * Strictly a UI placeholder: does NOT access the camera, scan QR codes, or call any backend API.
 */
export const FloatingScanQrButton: React.FC = () => {
  const [isOpen, setIsOpen] = useState(false);

  useEffect(() => {
    if (!isOpen) return;
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setIsOpen(false);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [isOpen]);

  return (
    <>
      <button
        type="button"
        onClick={() => setIsOpen(true)}
        title="Scan QR"
        aria-label="Scan QR"
        data-testid="floating-scan-qr-button"
        className="fixed bottom-5 right-5 sm:bottom-6 sm:right-6 z-40 size-12 sm:size-14 rounded-full bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white shadow-[0_8px_24px_rgba(91,20,184,0.38)] hover:shadow-[0_10px_28px_rgba(91,20,184,0.48)] hover:scale-105 active:scale-95 transition-all flex items-center justify-center focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-[#5b14b8]"
      >
        <QrCode className="size-6 sm:size-7" aria-hidden="true" />
      </button>

      {isOpen && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/40 backdrop-blur-[2px]"
          onClick={() => setIsOpen(false)}
          role="dialog"
          aria-modal="true"
          aria-labelledby="scan-qr-modal-title"
          aria-describedby="scan-qr-modal-description"
        >
          <div
            className="relative w-full max-w-sm rounded-2xl bg-white border border-[#e1e3e4] shadow-[0_20px_50px_rgba(25,28,29,0.16)] p-7 sm:p-8 text-center"
            onClick={(e) => e.stopPropagation()}
          >
            <button
              type="button"
              onClick={() => setIsOpen(false)}
              aria-label="Close Scan QR modal"
              className="absolute top-4 right-4 p-1.5 rounded-full text-[#494552] hover:bg-slate-100 hover:text-[#191c1d] transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
            >
              <X className="size-4" aria-hidden="true" />
            </button>

            <div className="mx-auto mb-5 size-16 rounded-full bg-[#f3eeff] text-[#5b14b8] flex items-center justify-center shadow-[0_4px_14px_rgba(91,20,184,0.12)]">
              <QrCode className="size-8" aria-hidden="true" />
            </div>

            <h2
              id="scan-qr-modal-title"
              className="text-xl font-semibold text-[#191c1d] tracking-tight"
            >
              Scan QR
            </h2>

            <p
              id="scan-qr-modal-description"
              className="mt-2.5 text-sm text-[#494552] leading-relaxed"
            >
              Please connect the device with SDK Configured
            </p>

            <button
              type="button"
              onClick={() => setIsOpen(false)}
              className="mt-6 w-full h-11 rounded-full bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-sm font-semibold shadow-sm hover:opacity-95 active:scale-[0.99] transition-all focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-[#5b14b8]"
            >
              OK
            </button>
          </div>
        </div>
      )}
    </>
  );
};
