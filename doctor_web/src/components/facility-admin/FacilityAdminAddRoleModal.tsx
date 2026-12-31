import React, { useState } from 'react';
import {
  X,
  ShieldCheck,
  UserCog,
  ArrowLeft,
  Loader2,
  CheckCircle2,
  AlertCircle,
  Building2,
  Upload,
  Trash2,
  UserRound,
  Search,
} from 'lucide-react';
import {
  facilityAdminApi,
  type FacilityCustomRoleItem,
  type FacilityMemberRole,
} from '@/services/facilityAdminService';

export interface FacilityAdminAddRoleModalProps {
  isOpen: boolean;
  facilityName: string;
  onClose: () => void;
  onSuccess?: (message: string) => void;
}

export const FacilityAdminAddRoleModal: React.FC<FacilityAdminAddRoleModalProps> = ({
  isOpen,
  facilityName,
  onClose,
  onSuccess,
}) => {
  const [step, setStep] = useState<'role' | 'form'>('role');
  const [selectedRole, setSelectedRole] = useState<FacilityMemberRole | null>(null);
  const [selectedRoleMeta, setSelectedRoleMeta] = useState<{
    title: string;
    customRoleId: string | null;
  } | null>(null);
  const [dynamicRoles, setDynamicRoles] = useState<FacilityCustomRoleItem[]>([]);
  const [rolesLoading, setRolesLoading] = useState(false);
  const [roleSearch, setRoleSearch] = useState('');
  const [fullName, setFullName] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [photoFile, setPhotoFile] = useState<File | null>(null);
  const [photoPreview, setPhotoPreview] = useState<string | null>(null);
  const photoInputRef = React.useRef<HTMLInputElement | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [err, setErr] = useState('');
  const [ok, setOk] = useState('');

  React.useEffect(() => {
    return () => {
      if (photoPreview) URL.revokeObjectURL(photoPreview);
    };
  }, [photoPreview]);

  React.useEffect(() => {
    if (!isOpen) return;
    let active = true;
    setRolesLoading(true);
    facilityAdminApi
      .getRbacRoles()
      .then((res) => {
        if (active && Array.isArray(res?.roles)) {
          setDynamicRoles(res.roles);
        }
      })
      .catch(() => {
        if (active) setDynamicRoles([]);
      })
      .finally(() => {
        if (active) setRolesLoading(false);
      });
    return () => {
      active = false;
    };
  }, [isOpen]);

  const filteredSortedRoles = React.useMemo(() => {
    const q = roleSearch.trim().toLowerCase();
    const activeOnly = dynamicRoles.filter((r) => r.isActive);
    const filtered = q
      ? activeOnly.filter((r) => r.name.toLowerCase().includes(q))
      : activeOnly;
    return [...filtered].sort((a, b) => {
      const aMain = a.code === 'MAIN_FACILITY_ADMIN' || a.isProtected;
      const bMain = b.code === 'MAIN_FACILITY_ADMIN' || b.isProtected;
      if (aMain && !bMain) return -1;
      if (!aMain && bMain) return 1;
      return a.name.localeCompare(b.name, undefined, { sensitivity: 'base' });
    });
  }, [dynamicRoles, roleSearch]);

  if (!isOpen) return null;

  const clearPhoto = () => {
    if (photoPreview) URL.revokeObjectURL(photoPreview);
    setPhotoFile(null);
    setPhotoPreview(null);
    if (photoInputRef.current) photoInputRef.current.value = '';
  };

  const handlePhotoSelect = (file: File | null) => {
    if (!file) return;
    setErr('');
    const allowed = new Set(['image/jpeg', 'image/jpg', 'image/png', 'image/webp']);
    if (!allowed.has(file.type.toLowerCase()) || !/\.(jpg|jpeg|png|webp)$/i.test(file.name)) {
      setErr('Profile picture must be a JPG, JPEG, PNG, or WebP image.');
      if (photoInputRef.current) photoInputRef.current.value = '';
      return;
    }
    if (file.size === 0 || file.size > 5 * 1024 * 1024) {
      setErr('Profile picture must be 5 MB or smaller.');
      if (photoInputRef.current) photoInputRef.current.value = '';
      return;
    }
    if (photoPreview) URL.revokeObjectURL(photoPreview);
    setPhotoFile(file);
    setPhotoPreview(URL.createObjectURL(file));
  };

  const resetAndClose = () => {
    clearPhoto();
    setStep('role');
    setSelectedRole(null);
    setSelectedRoleMeta(null);
    setRoleSearch('');
    setFullName('');
    setPhone('');
    setEmail('');
    setErr('');
    setOk('');
    setSubmitting(false);
    onClose();
  };

  const selectedMeta = selectedRoleMeta;

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedRole || submitting) return;
    setErr('');
    setOk('');

    const cleanName = fullName.trim();
    const cleanPhone = phone.trim();
    const cleanEmail = email.trim().toLowerCase();

    if (!cleanName) {
      setErr('Full Name is required.');
      return;
    }
    if (!cleanPhone || !/^[+0-9()\s-]{6,25}$/.test(cleanPhone)) {
      setErr('Please enter a valid Phone Number.');
      return;
    }
    if (!cleanEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(cleanEmail)) {
      setErr('Please enter a valid Login Email address.');
      return;
    }

    setSubmitting(true);
    try {
      await facilityAdminApi.addFacilityMember(
        {
          fullName: cleanName,
          phone: cleanPhone,
          email: cleanEmail,
          facilityRole: selectedRole,
          ...(selectedRoleMeta?.customRoleId
            ? { customRoleId: selectedRoleMeta.customRoleId }
            : {}),
        },
        photoFile,
      );
      const successMessage = `${selectedMeta?.title || 'Account'} added to ${facilityName} (${cleanEmail}). They can now log in via Email OTP.`;
      setOk(successMessage);
      onSuccess?.(successMessage);
      window.setTimeout(() => {
        resetAndClose();
      }, 900);
    } catch (error: unknown) {
      setErr(error instanceof Error ? error.message : 'Failed to create facility account.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
      <div
        className={`bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl w-full max-h-[90vh] flex flex-col overflow-hidden ${
          step === 'role' ? 'max-w-2xl' : 'max-w-lg'
        }`}
      >
        <div className="px-5 py-4 border-b border-[#f1edf7] bg-[#faf8ff] flex items-center justify-between gap-3">
          <div>
            <h2 className="text-base sm:text-lg font-bold text-[#191c1d]">
              {step === 'role' ? 'Add Role — Select Role' : 'Create Facility Account'}
            </h2>
            <p className="text-xs text-[#60596c] flex items-center gap-1.5 mt-0.5">
              <Building2 size={13} className="text-[#5b14b8]" />
              <span>{facilityName}</span>
            </p>
          </div>
          <button
            type="button"
            onClick={resetAndClose}
            aria-label="Close Add Role dialog"
            className="p-2 rounded-xl hover:bg-[#ebe4f5] text-[#494552]"
          >
            <X size={18} />
          </button>
        </div>

        <div className="p-5 flex-1 min-h-0 flex flex-col overflow-hidden">
          {step === 'role' ? (
            <div className="flex flex-col gap-3 flex-1 min-h-0">
              <p className="text-xs sm:text-sm text-[#494552]">
                Select the role to assign for <strong>{facilityName}</strong>:
              </p>

              {/* Search input */}
              <div className="relative">
                <Search
                  size={15}
                  className="absolute left-3 top-1/2 -translate-y-1/2 text-[#9c95a8] pointer-events-none"
                />
                <input
                  type="text"
                  value={roleSearch}
                  onChange={(e) => setRoleSearch(e.target.value)}
                  placeholder="Search roles..."
                  aria-label="Search roles"
                  className="w-full pl-9 pr-3 py-2 rounded-xl border border-[#d6cfe3] bg-white text-xs sm:text-sm text-[#191c1d] placeholder:text-[#9c95a8] focus:outline-none focus:border-[#5b14b8] focus:ring-2 focus:ring-[#5b14b8]/10"
                />
              </div>

              {rolesLoading ? (
                <div className="py-6 flex items-center justify-center gap-2 text-xs text-[#7a7583]">
                  <Loader2 size={15} className="animate-spin text-[#5b14b8]" />
                  Loading available facility roles...
                </div>
              ) : dynamicRoles.length === 0 ? (
                <div className="py-6 text-center text-xs text-[#7a7583]">
                  No active facility roles found. Create a role in Role-Based Access first.
                </div>
              ) : filteredSortedRoles.length === 0 ? (
                <div className="py-6 text-center text-xs text-[#7a7583]">
                  No roles match &ldquo;{roleSearch.trim()}&rdquo;.
                </div>
              ) : (
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5 max-h-[460px] overflow-y-auto pr-1 content-start">
                  {filteredSortedRoles.map((r) => {
                    const isMain = r.code === 'MAIN_FACILITY_ADMIN' || r.isProtected;
                    const Icon = isMain ? ShieldCheck : UserCog;
                    return (
                      <button
                        key={r.id}
                        type="button"
                        onClick={() => {
                          setSelectedRole(isMain ? 'MAIN_FACILITY_ADMIN' : 'FACILITY_MANAGER');
                          setSelectedRoleMeta({ title: r.name, customRoleId: r.id });
                          setErr('');
                          setStep('form');
                        }}
                        className="w-full h-full min-h-[82px] text-left flex items-start gap-3 p-3.5 rounded-xl border border-[#e5dafc] bg-white hover:bg-[#faf8ff] hover:border-[#5b14b8] transition-all"
                      >
                        <span className="w-9 h-9 rounded-xl bg-[#f3efff] text-[#5b14b8] flex items-center justify-center shrink-0">
                          <Icon size={18} />
                        </span>
                        <div className="min-w-0 flex-1">
                          <div className="text-sm font-bold text-[#191c1d] flex flex-wrap items-center gap-1.5">
                            <span className="break-words">{r.name}</span>
                            {isMain && (
                              <span className="text-[10px] font-semibold px-2 py-0.5 rounded-full bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc]">
                                Protected
                              </span>
                            )}
                          </div>
                          <div className="text-xs text-[#60596c] mt-0.5 leading-snug">
                            {isMain
                              ? 'Full facility administration permissions equal to your account.'
                              : r.description || 'Custom facility role with configurable permissions.'}
                          </div>
                        </div>
                      </button>
                    );
                  })}
                </div>
              )}

              <div className="flex justify-end pt-1 shrink-0">
                <button
                  type="button"
                  onClick={resetAndClose}
                  className="px-4 py-2 rounded-xl border border-[#ddd7e8] text-xs font-semibold text-[#494552] hover:bg-slate-50"
                >
                  Cancel
                </button>
              </div>
            </div>
          ) : (
            <form onSubmit={handleSubmit} className="space-y-3.5">
              <button
                type="button"
                onClick={() => {
                  setStep('role');
                  setErr('');
                }}
                className="inline-flex items-center gap-1 text-xs font-semibold text-[#5b14b8] hover:underline"
              >
                <ArrowLeft size={13} /> Change role
              </button>

              {err && (
                <div className="p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 flex items-center gap-2">
                  <AlertCircle size={15} className="shrink-0" />
                  <span>{err}</span>
                </div>
              )}
              {ok && (
                <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 flex items-center gap-2">
                  <CheckCircle2 size={15} className="shrink-0" />
                  <span>{ok}</span>
                </div>
              )}

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Selected Facility (Read-only)
                </label>
                <input
                  value={facilityName}
                  readOnly
                  disabled
                  className="w-full px-3.5 py-2 rounded-xl border border-[#e8e4ef] bg-[#f6f4fa] text-sm text-[#494552] cursor-not-allowed"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Selected Role (Read-only)
                </label>
                <input
                  value={selectedMeta?.title || ''}
                  readOnly
                  disabled
                  className="w-full px-3.5 py-2 rounded-xl border border-[#e5dafc] bg-[#f5f0ff] text-sm font-semibold text-[#5b14b8] cursor-not-allowed"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1.5">
                  Profile Picture (Optional)
                </label>
                <div className="flex items-center gap-3.5 p-3 rounded-xl border border-[#e5dafc] bg-[#faf8ff]">
                  <div className="w-14 h-14 rounded-full overflow-hidden bg-[#f3efff] border border-[#e5dafc] flex items-center justify-center shrink-0 text-[#5b14b8]">
                    {photoPreview ? (
                      <img src={photoPreview} alt="Profile preview" className="w-full h-full object-cover" />
                    ) : (
                      <UserRound size={24} />
                    )}
                  </div>
                  <div className="flex-1 min-w-0">
                    <div className="flex flex-wrap gap-2">
                      <button
                        type="button"
                        disabled={submitting}
                        onClick={() => photoInputRef.current?.click()}
                        className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-[#d6cfe3] bg-white text-[#5b14b8] text-xs font-semibold hover:bg-[#f3efff] disabled:opacity-50"
                      >
                        <Upload size={13} />
                        {photoFile ? 'Change Image' : 'Select Image'}
                      </button>
                      {photoFile && (
                        <button
                          type="button"
                          disabled={submitting}
                          onClick={clearPhoto}
                          className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-red-200 bg-red-50 text-red-700 text-xs font-semibold hover:bg-red-100 disabled:opacity-50"
                        >
                          <Trash2 size={13} />
                          Remove
                        </button>
                      )}
                    </div>
                    <div className="text-[11px] text-[#7a7583] mt-1 truncate">
                      {photoFile ? `${photoFile.name} (${(photoFile.size / 1024).toFixed(0)} KB)` : 'JPG, JPEG, PNG or WebP • Max 5 MB'}
                    </div>
                  </div>
                  <input
                    ref={photoInputRef}
                    type="file"
                    accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
                    className="hidden"
                    onChange={(e) => handlePhotoSelect(e.target.files?.[0] || null)}
                  />
                </div>
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Full Name *
                </label>
                <input
                  value={fullName}
                  onChange={(e) => setFullName(e.target.value)}
                  maxLength={150}
                  required
                  placeholder="Enter full name"
                  className="w-full px-3.5 py-2 rounded-xl border border-[#d6cfe3] text-sm focus:outline-none focus:border-[#5b14b8]"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Phone Number *
                </label>
                <input
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  required
                  placeholder="+1 (555) 000-0000"
                  className="w-full px-3.5 py-2 rounded-xl border border-[#d6cfe3] text-sm focus:outline-none focus:border-[#5b14b8]"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Login Email *
                </label>
                <input
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  required
                  placeholder="user@facility.org"
                  className="w-full px-3.5 py-2 rounded-xl border border-[#d6cfe3] text-sm focus:outline-none focus:border-[#5b14b8]"
                />
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  disabled={submitting}
                  onClick={resetAndClose}
                  className="px-4 py-2 rounded-xl border border-[#ddd7e8] text-xs font-semibold text-[#494552] hover:bg-slate-50"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={submitting}
                  className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] disabled:opacity-60"
                >
                  {submitting && <Loader2 size={14} className="animate-spin" />}
                  {submitting ? 'Creating...' : 'Create Account'}
                </button>
              </div>
            </form>
          )}
        </div>
      </div>
    </div>
  );
};

export default FacilityAdminAddRoleModal;
