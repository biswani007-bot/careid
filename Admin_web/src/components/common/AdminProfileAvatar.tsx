import React, { useState } from 'react';
import { useAuth } from '../../context/AuthContext';
import { getAdminDisplayIdentity } from '../../utils/adminIdentity';

export interface AdminProfileAvatarProps {
  size?: number | string;
  className?: string;
  imgClassName?: string;
  alt?: string;
  title?: string;
  onClick?: (e: React.MouseEvent) => void;
  style?: React.CSSProperties;
  imgStyle?: React.CSSProperties;
  objectPosition?: string;
}

/**
 * Reusable Global Admin Profile Avatar Component
 * Displays the authenticated administrator's avatar image (when available)
 * or deterministic initials badge derived from the active session.
 */
export const AdminProfileAvatar: React.FC<AdminProfileAvatarProps> = ({
  size = 40,
  className = '',
  imgClassName = '',
  alt,
  title,
  onClick,
  style,
  imgStyle,
  objectPosition = 'center 15%',
}) => {
  const { user } = useAuth();
  const identity = getAdminDisplayIdentity(user);
  const [imgError, setImgError] = useState(false);

  const dimensionStyle: React.CSSProperties =
    typeof size === 'number'
      ? { width: `${size}px`, height: `${size}px`, minWidth: `${size}px`, minHeight: `${size}px` }
      : size === 'full'
      ? { width: '100%', height: '100%' }
      : { width: size, height: size, minWidth: size, minHeight: size };

  const fontSize =
    typeof size === 'number' ? Math.max(10, Math.round(size * 0.36)) : 12;

  const hasValidImage = Boolean(identity.avatarUrl && !imgError);

  return (
    <div
      className={`admin-profile-avatar-root rounded-full overflow-hidden flex-shrink-0 flex items-center justify-center relative select-none bg-[#28006d] text-white font-bold ${className}`}
      style={{
        ...dimensionStyle,
        ...style,
      }}
      onClick={onClick}
      title={title || identity.fullTitle}
      role={onClick ? 'button' : undefined}
      tabIndex={onClick ? 0 : undefined}
    >
      {hasValidImage ? (
        <img
          src={identity.avatarUrl}
          alt={alt || identity.displayName}
          className={`w-full h-full object-cover rounded-full ${imgClassName}`}
          style={{
            objectFit: 'cover',
            objectPosition,
            ...imgStyle,
          }}
          onError={() => setImgError(true)}
        />
      ) : (
        <span
          aria-label={alt || identity.displayName}
          style={{ fontSize: `${fontSize}px`, lineHeight: 1, letterSpacing: '0.02em' }}
        >
          {identity.initials}
        </span>
      )}
    </div>
  );
};

export default AdminProfileAvatar;

