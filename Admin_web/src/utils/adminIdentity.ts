import type { UserSession } from '../services/authService';

export interface AdminDisplayIdentity {
  displayName: string;
  roleLabel: string;
  initials: string;
  email: string;
  phone: string;
  fullTitle: string;
  avatarUrl?: string;
}

const ROLE_LABELS: Record<string, string> = {
  SUPER_ADMIN: 'Super Admin',
  FACILITY_ADMIN: 'Facility Admin',
  ADMIN: 'Admin',
};

export function getAdminRoleLabel(roles?: string[] | null): string {
  if (!Array.isArray(roles) || roles.length === 0) {
    return 'Administrator';
  }

  for (const role of roles) {
    const normalized = String(role).trim().toUpperCase();
    if (ROLE_LABELS[normalized]) {
      return ROLE_LABELS[normalized];
    }
  }

  const first = String(roles[0]).trim();
  if (!first) return 'Administrator';
  return first
    .toLowerCase()
    .split('_')
    .filter(Boolean)
    .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
    .join(' ');
}

export function getAdminInitials(displayName: string): string {
  const trimmed = displayName.trim();
  if (!trimmed) return 'AD';

  if (trimmed.includes('@')) {
    const local = trimmed.split('@')[0] || '';
    const parts = local.split(/[._-]+/).filter(Boolean);
    if (parts.length >= 2) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return local.slice(0, 2).toUpperCase() || 'AD';
  }

  const words = trimmed.split(/\s+/).filter(Boolean);
  if (words.length >= 2) {
    return (words[0][0] + words[words.length - 1][0]).toUpperCase();
  }
  return trimmed.slice(0, 2).toUpperCase();
}

export function getAdminDisplayIdentity(
  user?: (UserSession & { fullName?: string; avatarUrl?: string }) | null
): AdminDisplayIdentity {
  const email = user?.email?.trim() || '';
  const phone = user?.phone?.trim() || '';
  const displayName = user?.fullName?.trim() || email || phone || 'Administrator';
  const roleLabel = getAdminRoleLabel(user?.roles);
  const initials = getAdminInitials(displayName);

  return {
    displayName,
    roleLabel,
    initials,
    email,
    phone,
    fullTitle: `${displayName} (${roleLabel})`,
    avatarUrl: user?.avatarUrl,
  };
}
