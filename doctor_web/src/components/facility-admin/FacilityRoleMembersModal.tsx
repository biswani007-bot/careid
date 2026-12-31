import React, { useEffect, useState } from 'react';
import { AlertCircle, Loader2, Mail, Phone, Users, X } from 'lucide-react';
import {
  facilityAdminApi,
  fetchProtectedFacilityImage,
  type FacilityCustomRoleItem,
  type RbacRoleMemberItem,
} from '@/services/facilityAdminService';

const MemberProfileAvatar: React.FC<{
  name: string;
  avatarUrl?: string | null;
}> = ({ name, avatarUrl }) => {
  const [blobUrl, setBlobUrl] = useState<string | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    let created: string | null = null;
    setBlobUrl(null);
    setFailed(false);
    if (!avatarUrl) return undefined;
    if (/^https?:\/\//i.test(avatarUrl) && !avatarUrl.includes('/api/v1/facility-admin/')) {
      setBlobUrl(avatarUrl);
      return undefined;
    }
    fetchProtectedFacilityImage(avatarUrl)
      .then((url) => {
        if (!active) {
          if (url) URL.revokeObjectURL(url);
          return;
        }
        if (!url) {
          setFailed(true);
          return;
        }
        created = url;
        setBlobUrl(url);
      })
      .catch(() => {
        if (active) setFailed(true);
      });
    return () => {
      active = false;
      if (created) URL.revokeObjectURL(created);
    };
  }, [avatarUrl]);

  const initials = (name || 'FM')
    .split(/\s+/)
    .filter(Boolean)
    .map((p) => p[0])
    .join('')
    .slice(0, 2)
    .toUpperCase();

  if (blobUrl && !failed) {
    return (
      <img
        src={blobUrl}
        alt={name}
        onError={() => setFailed(true)}
        className="w-11 h-11 rounded-full object-cover border border-[#e5dafc] shrink-0"
      />
    );
  }
  return (
    <div className="w-11 h-11 rounded-full bg-[#f3efff] border border-[#e5dafc] text-[#5b14b8] font-bold text-sm flex items-center justify-center shrink-0">
      {initials}
    </div>
  );
};

export interface FacilityRoleMembersModalProps {
  role: FacilityCustomRoleItem | null;
  onClose: () => void;
}

export const FacilityRoleMembersModal: React.FC<FacilityRoleMembersModalProps> = ({
  role,
  onClose,
}) => {
  const [members, setMembers] = useState<RbacRoleMemberItem[]>([]);
  const [totalCount, setTotalCount] = useState<number>(0);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    if (!role) return;
    let active = true;
    setLoading(true);
    setError('');
    setMembers([]);
    setTotalCount(role.memberCount ?? 0);

    facilityAdminApi
      .getRbacRoleMembers(role.id)
      .then((res) => {
        if (!active) return;
        const rows = Array.isArray(res?.members) ? res.members : [];
        setMembers(rows);
        setTotalCount(typeof res?.totalCount === 'number' ? res.totalCount : rows.length);
      })
      .catch((err) => {
        if (!active) return;
        setError(
          err instanceof Error ? err.message : 'Unable to load role members.',
        );
      })
      .finally(() => {
        if (active) setLoading(false);
      });

    return () => {
      active = false;
    };
  }, [role]);

  if (!role) return null;

  return (
    <div
      className="fixed inset-0 z-50 bg-black/45 flex items-center justify-center p-4"
      onClick={onClose}
    >
      <div
        className="bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl w-full max-w-lg max-h-[90vh] flex flex-col overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="px-5 py-4 border-b border-[#f1edf7] bg-[#faf8ff] flex items-center justify-between gap-3 shrink-0">
          <div className="min-w-0">
            <h3 className="text-base font-bold text-[#191c1d] flex flex-wrap items-center gap-2">
              <span className="break-words">Members — {role.name}</span>
              <span className="inline-flex items-center px-2 py-0.5 rounded-full text-[11px] font-semibold bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc]">
                {totalCount} {totalCount === 1 ? 'Member' : 'Members'}
              </span>
            </h3>
            <p className="text-xs text-[#60596c] mt-0.5">
              Active facility accounts assigned to this role.
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close members dialog"
            className="p-1.5 rounded-lg text-[#7a7583] hover:bg-[#ebe4f5] hover:text-[#28006d] shrink-0"
          >
            <X size={18} />
          </button>
        </div>

        {/* Body */}
        <div className="p-5 overflow-y-auto flex-1 min-h-0 space-y-3">
          {loading ? (
            <div className="py-10 flex items-center justify-center gap-2 text-sm text-[#7a7583]">
              <Loader2 size={16} className="animate-spin text-[#5b14b8]" />
              Loading members...
            </div>
          ) : error ? (
            <div className="p-3.5 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center gap-2">
              <AlertCircle size={15} className="shrink-0" />
              <span>{error}</span>
            </div>
          ) : members.length === 0 ? (
            <div className="py-10 text-center space-y-2">
              <div className="w-11 h-11 mx-auto rounded-full bg-[#f4f1f9] text-[#7a7583] flex items-center justify-center">
                <Users size={20} />
              </div>
              <p className="text-sm font-medium text-[#494552]">
                No members assigned to this role yet.
              </p>
            </div>
          ) : (
            members.map((member) => {
              const displayName =
                member.fullName?.trim() || member.email || 'Facility Member';
              const isActive =
                member.isActive &&
                String(member.status || 'ACTIVE').toUpperCase() === 'ACTIVE';
              return (
                <div
                  key={member.id}
                  className="p-3.5 rounded-xl border border-[#eceaf2] bg-[#faf9fc] flex items-start gap-3"
                >
                  <MemberProfileAvatar
                    name={displayName}
                    avatarUrl={member.avatarUrl}
                  />
                  <div className="min-w-0 flex-1 space-y-1.5">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <span className="text-sm font-bold text-[#191c1d] break-words">
                        {displayName}
                      </span>
                      <span
                        className={`inline-flex items-center px-2 py-0.5 rounded-full text-[10px] font-semibold border ${
                          isActive
                            ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                            : 'bg-slate-100 text-slate-600 border-slate-200'
                        }`}
                      >
                        {isActive ? 'Active' : 'Inactive'}
                      </span>
                    </div>

                    <div>
                      <span className="inline-flex items-center px-2 py-0.5 rounded-full text-[10px] font-semibold bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc]">
                        {member.customRoleName || role.name}
                      </span>
                    </div>

                    <div className="space-y-0.5 text-xs text-[#494552]">
                      <div className="flex items-center gap-1.5 break-all">
                        <Mail size={12} className="text-[#5b14b8] shrink-0" />
                        <span>{member.email || '—'}</span>
                      </div>
                      <div className="flex items-center gap-1.5">
                        <Phone size={12} className="text-[#047857] shrink-0" />
                        <span>{member.phone || '—'}</span>
                      </div>
                    </div>
                  </div>
                </div>
              );
            })
          )}
        </div>

        {/* Footer */}
        <div className="px-5 py-3.5 border-t border-[#f1edf7] bg-[#faf8ff] flex justify-end shrink-0">
          <button
            type="button"
            onClick={onClose}
            className="px-4 py-2 rounded-xl border border-[#d6cfe3] bg-white text-xs font-semibold text-[#494552] hover:bg-[#f3efff] transition-colors"
          >
            Close
          </button>
        </div>
      </div>
    </div>
  );
};

export default FacilityRoleMembersModal;
