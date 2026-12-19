import React, { useEffect, useState } from 'react';
import { getStoredAccessToken, refreshAccessToken } from '../../services/apiClient';

const avatarBlobCache = new Map<string, string>();
const avatarInFlight = new Map<string, Promise<string | null>>();

async function fetchAuthenticatedImageBlobUrl(src: string): Promise<string | null> {
  const cached = avatarBlobCache.get(src);
  if (cached) return cached;

  const existing = avatarInFlight.get(src);
  if (existing) return existing;

  const task = (async (): Promise<string | null> => {
    try {
      let token = getStoredAccessToken();
      let res = await fetch(src, {
        headers: token ? { Authorization: `Bearer ${token}` } : {},
      });

      if (res.status === 401 && token) {
        const refreshed = await refreshAccessToken();
        if (refreshed) {
          token = refreshed;
          res = await fetch(src, {
            headers: { Authorization: `Bearer ${token}` },
          });
        }
      }

      if (!res.ok) return null;
      const blob = await res.blob();
      if (!blob || blob.size === 0 || (blob.type && !blob.type.startsWith('image/'))) {
        return null;
      }

      const objectUrl = URL.createObjectURL(blob);
      const prev = avatarBlobCache.get(src);
      if (prev && prev !== objectUrl && prev.startsWith('blob:')) {
        try {
          URL.revokeObjectURL(prev);
        } catch {
          // ignore revoke errors
        }
      }
      avatarBlobCache.set(src, objectUrl);
      return objectUrl;
    } catch {
      return null;
    } finally {
      avatarInFlight.delete(src);
    }
  })();

  avatarInFlight.set(src, task);
  return task;
}

export interface AuthenticatedDoctorAvatarProps {
  src?: string;
  alt: string;
  initials: string;
  bg?: string;
  color?: string;
  imgClassName?: string;
  imgStyle?: React.CSSProperties;
  initialsClassName?: string;
  dataNodeId?: string;
}

/**
 * Renders a doctor's avatar image with Bearer authentication (and 401 token
 * refresh) when loading protected `/api/v1/` backend photo URLs, falling back
 * to initials if empty, loading, or unreachable.
 */
export const AuthenticatedDoctorAvatar: React.FC<AuthenticatedDoctorAvatarProps> = ({
  src,
  alt,
  initials,
  bg = '#edeef0',
  color = '#28006d',
  imgClassName,
  imgStyle,
  initialsClassName,
  dataNodeId,
}) => {
  const [resolvedUrl, setResolvedUrl] = useState<string | null>(() => {
    if (!src) return null;
    if (!src.includes('/api/v1/')) return src;
    return avatarBlobCache.get(src) || null;
  });
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    setFailed(false);

    if (!src) {
      setResolvedUrl(null);
      return;
    }

    if (!src.includes('/api/v1/')) {
      setResolvedUrl(src);
      return;
    }

    const cached = avatarBlobCache.get(src);
    if (cached) {
      setResolvedUrl(cached);
      return;
    }

    setResolvedUrl(null);
    fetchAuthenticatedImageBlobUrl(src).then((url) => {
      if (!active) return;
      if (url) {
        setResolvedUrl(url);
      } else {
        setFailed(true);
        setResolvedUrl(null);
      }
    });

    return () => {
      active = false;
    };
  }, [src]);

  if (resolvedUrl && !failed) {
    return (
      <img
        src={resolvedUrl}
        alt={alt}
        className={imgClassName}
        style={imgStyle}
        onError={() => {
          if (src && avatarBlobCache.has(src)) {
            const old = avatarBlobCache.get(src);
            avatarBlobCache.delete(src);
            if (old && old.startsWith('blob:')) {
              try {
                URL.revokeObjectURL(old);
              } catch {
                // ignore
              }
            }
          }
          setFailed(true);
        }}
        data-node-id={dataNodeId}
      />
    );
  }

  return (
    <div
      className={initialsClassName}
      style={{
        backgroundColor: bg,
        color,
      }}
    >
      {initials || 'DR'}
    </div>
  );
};

export default AuthenticatedDoctorAvatar;
