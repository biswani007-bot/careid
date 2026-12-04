import React, { useState, useEffect } from 'react';
import { cn } from '@/lib/utils';
import { loadAuthenticatedPhotoUrl, resolvePatientPhotoUrl } from '@/services/patientService';

export interface PatientAvatarProps {
  photoUrl?: string | null;
  name?: string | null;
  firstName?: string | null;
  lastName?: string | null;
  className?: string;
  textClassName?: string;
}

export const PatientAvatar: React.FC<PatientAvatarProps> = ({
  photoUrl,
  name,
  firstName,
  lastName,
  className = 'size-8',
  textClassName = 'text-xs font-bold',
}) => {
  const [blobSrc, setBlobSrc] = useState<string | null>(null);
  const [loadFailed, setLoadFailed] = useState(false);

  useEffect(() => {
    let active = true;
    setLoadFailed(false);

    if (!photoUrl) {
      setBlobSrc(null);
      return;
    }

    if (photoUrl.startsWith('blob:') || photoUrl.startsWith('data:')) {
      setBlobSrc(photoUrl);
      return;
    }

    const resolved = resolvePatientPhotoUrl(photoUrl);
    if (!resolved) {
      setBlobSrc(null);
      return;
    }

    loadAuthenticatedPhotoUrl(resolved)
      .then((loaded) => {
        if (active) {
          if (loaded) {
            setBlobSrc(loaded);
          } else {
            setLoadFailed(true);
          }
        }
      })
      .catch(() => {
        if (active) setLoadFailed(true);
      });

    return () => {
      active = false;
    };
  }, [photoUrl]);

  // Compute clean fallback initials
  const initials = (() => {
    if (firstName || lastName) {
      return `${firstName?.[0] || ''}${lastName?.[0] || ''}`.toUpperCase() || 'P';
    }
    if (name) {
      const parts = name.trim().split(/\s+/);
      if (parts.length >= 2) {
        return `${parts[0][0]}${parts[parts.length - 1][0]}`.toUpperCase();
      }
      return (parts[0]?.[0] || 'P').toUpperCase();
    }
    return 'P';
  })();

  return (
    <div
      className={cn(
        'relative rounded-full overflow-hidden flex items-center justify-center shrink-0 select-none bg-slate-100',
        className
      )}
    >
      {!loadFailed && blobSrc ? (
        <img
          src={blobSrc}
          alt={name || 'Patient'}
          className="size-full object-cover"
          onError={() => setLoadFailed(true)}
        />
      ) : (
        <div
          className={cn(
            'size-full bg-gradient-to-br from-[#28006d] to-[#5b14b8] text-white flex items-center justify-center font-bold',
            textClassName
          )}
        >
          {initials}
        </div>
      )}
    </div>
  );
};

export default PatientAvatar;
