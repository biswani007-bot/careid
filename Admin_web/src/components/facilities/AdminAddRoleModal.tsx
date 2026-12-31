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
  addFacilityMemberApi,
  getFacilityRolesApi,
  type FacilityCustomRoleItem,
  type FacilityMemberRole,
} from '../../services/facilityService';

export interface AdminAddRoleModalProps {
  isOpen: boolean;
  facilityId: string;
  facilityName: string;
  onClose: () => void;
  onSuccess?: (message: string) => void;
}

export const AdminAddRoleModal: React.FC<AdminAddRoleModalProps> = ({
  isOpen,
  facilityId,
  facilityName,
  onClose,
  onSuccess,
}) => {
  const [step, setStep] = useState<'role' | 'form'>('role');
  const [roles, setRoles] = useState<FacilityCustomRoleItem[]>([]);
  const [rolesLoading, setRolesLoading] = useState(false);
  const [rolesError, setRolesError] = useState('');
  const [roleSearch, setRoleSearch] = useState('');
  const [selectedRoleObj, setSelectedRoleObj] = useState<FacilityCustomRoleItem | null>(null);
  const [selectedRole, setSelectedRole] = useState<FacilityMemberRole | null>(null);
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
    if (!isOpen || !facilityId) return;
    let active = true;
    setRolesLoading(true);
    setRolesError('');
    getFacilityRolesApi(facilityId)
      .then((res) => {
        if (!active) return;
        setRoles(Array.isArray(res?.roles) ? res.roles.filter((r) => r.isActive) : []);
      })
      .catch((e: unknown) => {
        if (!active) return;
        setRoles([]);
        setRolesError(
          e instanceof Error ? e.message : 'Unable to load active roles for this facility.',
        );
      })
      .finally(() => {
        if (active) setRolesLoading(false);
      });
    return () => {
      active = false;
    };
  }, [isOpen, facilityId]);

  const filteredSortedRoles = React.useMemo(() => {
    const q = roleSearch.trim().toLowerCase();
    const activeOnly = roles.filter((r) => r.isActive);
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
  }, [roles, roleSearch]);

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
    setSelectedRoleObj(null);
    setRoleSearch('');
    setFullName('');
    setPhone('');
    setEmail('');
    setErr('');
    setOk('');
    setSubmitting(false);
    onClose();
  };

  const selectedMeta = selectedRoleObj
    ? { title: selectedRoleObj.name }
    : null;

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
      await addFacilityMemberApi(
        facilityId,
        {
          fullName: cleanName,
          phone: cleanPhone,
          email: cleanEmail,
          facilityRole: selectedRole,
          customRoleId: selectedRoleObj?.id || null,
        },
        photoFile,
      );
      const successMessage = `${selectedMeta?.title || 'Account'} added to ${facilityName} (${cleanEmail}). They can now log in via Email OTP.`;
      setOk(successMessage);
      onSuccess?.(successMessage);
      setTimeout(() => {
        resetAndClose();
      }, 900);
    } catch (error: unknown) {
      const apiMsg =
        (error as { response?: { data?: { message?: string | string[] } }; message?: string })
          ?.response?.data?.message ||
        (error instanceof Error ? error.message : 'Failed to create facility role account.');
      setErr(Array.isArray(apiMsg) ? apiMsg.join(', ') : String(apiMsg));
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 1000,
        backgroundColor: 'rgba(15, 23, 42, 0.5)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 16,
      }}
    >
      <div
        style={{
          backgroundColor: '#ffffff',
          borderRadius: 16,
          width: '100%',
          maxWidth: step === 'role' ? 660 : 520,
          maxHeight: '90vh',
          display: 'flex',
          flexDirection: 'column',
          boxShadow: '0 20px 50px rgba(15, 23, 42, 0.2)',
          overflow: 'hidden',
          border: '1px solid #e5e7eb',
        }}
      >
        <style>{`
          .careid-admin-role-grid {
            display: grid;
            grid-template-columns: repeat(2, minmax(0, 1fr));
            gap: 10px;
          }
          @media (max-width: 560px) {
            .careid-admin-role-grid {
              grid-template-columns: minmax(0, 1fr);
            }
          }
        `}</style>
        {/* Header */}
        <div
          style={{
            padding: '18px 22px',
            borderBottom: '1px solid #f1f5f9',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            backgroundColor: '#faf8ff',
          }}
        >
          <div>
            <h2 style={{ margin: 0, fontSize: 18, fontWeight: 700, color: '#191c1d' }}>
              {step === 'role' ? 'Add Role — Select Role' : 'Create Facility Account'}
            </h2>
            <p style={{ margin: '3px 0 0', fontSize: 12, color: '#64748b', display: 'flex', alignItems: 'center', gap: 5 }}>
              <Building2 size={13} />
              <span>{facilityName}</span>
            </p>
          </div>
          <button
            type="button"
            onClick={resetAndClose}
            aria-label="Close Add Role dialog"
            style={{
              border: 'none',
              background: 'transparent',
              cursor: 'pointer',
              padding: 6,
              borderRadius: 8,
              color: '#475569',
            }}
          >
            <X size={18} />
          </button>
        </div>

        {/* Body */}
        <div style={{ padding: 22, overflow: 'hidden', display: 'flex', flexDirection: 'column', flex: 1, minHeight: 0 }}>
          {step === 'role' ? (
            <div style={{ display: 'flex', flexDirection: 'column', gap: 12, minHeight: 0, flex: 1 }}>
              <p style={{ margin: 0, fontSize: 13, color: '#475569' }}>
                Choose the facility role to assign for <strong>{facilityName}</strong>:
              </p>

              {/* Search input */}
              <div style={{ position: 'relative' }}>
                <Search
                  size={15}
                  style={{
                    position: 'absolute',
                    left: 12,
                    top: '50%',
                    transform: 'translateY(-50%)',
                    color: '#94a3b8',
                    pointerEvents: 'none',
                  }}
                />
                <input
                  type="text"
                  value={roleSearch}
                  onChange={(e) => setRoleSearch(e.target.value)}
                  placeholder="Search roles..."
                  aria-label="Search roles"
                  style={{
                    width: '100%',
                    boxSizing: 'border-box',
                    padding: '9px 12px 9px 36px',
                    borderRadius: 10,
                    border: '1px solid #e2e8f0',
                    backgroundColor: '#ffffff',
                    fontSize: 13,
                    color: '#191c1d',
                    outline: 'none',
                  }}
                />
              </div>

              {rolesLoading ? (
                <div style={{ padding: '24px 0', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, fontSize: 13, color: '#64748b' }}>
                  <Loader2 size={16} className="animate-spin" />
                  <span>Loading facility roles...</span>
                </div>
              ) : rolesError ? (
                <div style={{ padding: 12, borderRadius: 10, backgroundColor: '#fef2f2', border: '1px solid #fecaca', color: '#b91c1c', fontSize: 12 }}>
                  {rolesError}
                </div>
              ) : roles.length === 0 ? (
                <div style={{ padding: '20px 0', textAlign: 'center', fontSize: 13, color: '#64748b' }}>
                  No active roles found for this facility.
                </div>
              ) : filteredSortedRoles.length === 0 ? (
                <div style={{ padding: '20px 0', textAlign: 'center', fontSize: 13, color: '#64748b' }}>
                  No roles match &ldquo;{roleSearch.trim()}&rdquo;.
                </div>
              ) : (
                <div
                  className="careid-admin-role-grid"
                  style={{
                    maxHeight: 460,
                    overflowY: 'auto',
                    paddingRight: 2,
                    alignContent: 'start',
                  }}
                >
                  {filteredSortedRoles.map((r) => {
                    const isMain = r.code === 'MAIN_FACILITY_ADMIN' || r.isProtected;
                    const Icon = isMain ? ShieldCheck : UserCog;
                    const isSelected = selectedRoleObj?.id === r.id;
                    return (
                      <button
                        key={r.id}
                        type="button"
                        onClick={() => {
                          setSelectedRole(isMain ? 'MAIN_FACILITY_ADMIN' : 'FACILITY_MANAGER');
                          setSelectedRoleObj(r);
                          setErr('');
                          setStep('form');
                        }}
                        style={{
                          display: 'flex',
                          alignItems: 'flex-start',
                          gap: 12,
                          textAlign: 'left',
                          width: '100%',
                          height: '100%',
                          minHeight: 82,
                          padding: 13,
                          borderRadius: 12,
                          border: isSelected ? '2px solid #5b14b8' : '1px solid #e2e8f0',
                          backgroundColor: isSelected ? '#f5f0ff' : '#ffffff',
                          cursor: 'pointer',
                          boxSizing: 'border-box',
                        }}
                      >
                        <span
                          style={{
                            width: 36,
                            height: 36,
                            borderRadius: 10,
                            backgroundColor: '#f3efff',
                            color: '#5b14b8',
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            flexShrink: 0,
                          }}
                        >
                          <Icon size={18} />
                        </span>
                        <span style={{ minWidth: 0, flex: 1 }}>
                          <span style={{ display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: 6, fontSize: 13.5, fontWeight: 700, color: '#191c1d' }}>
                            <span style={{ overflowWrap: 'anywhere' }}>{r.name}</span>
                            {isMain && (
                              <span style={{ fontSize: 10, fontWeight: 600, padding: '2px 7px', borderRadius: 999, backgroundColor: '#f3efff', color: '#5b14b8', border: '1px solid #e5dafc' }}>
                                Protected
                              </span>
                            )}
                          </span>
                          <span style={{ display: 'block', marginTop: 3, fontSize: 11.5, lineHeight: 1.4, color: '#64748b' }}>
                            {isMain
                              ? 'Full unrestricted access to all facility modules and role management.'
                              : r.description || 'Custom facility role with configurable permissions.'}
                          </span>
                        </span>
                      </button>
                    );
                  })}
                </div>
              )}

              <div style={{ display: 'flex', justifyContent: 'flex-end', marginTop: 4, flexShrink: 0 }}>
                <button
                  type="button"
                  onClick={resetAndClose}
                  style={{
                    padding: '9px 16px',
                    borderRadius: 10,
                    border: '1px solid #cbd5e1',
                    backgroundColor: '#ffffff',
                    color: '#334155',
                    fontSize: 13,
                    fontWeight: 600,
                    cursor: 'pointer',
                  }}
                >
                  Cancel
                </button>
              </div>
            </div>
          ) : (
            <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
              <button
                type="button"
                onClick={() => {
                  setStep('role');
                  setErr('');
                }}
                style={{
                  alignSelf: 'flex-start',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 5,
                  border: 'none',
                  background: 'transparent',
                  color: '#5b14b8',
                  fontSize: 12,
                  fontWeight: 600,
                  cursor: 'pointer',
                  padding: 0,
                }}
              >
                <ArrowLeft size={14} /> Change role
              </button>

              {err && (
                <div
                  style={{
                    padding: '10px 12px',
                    borderRadius: 10,
                    backgroundColor: '#fef2f2',
                    border: '1px solid #fecaca',
                    color: '#b91c1c',
                    fontSize: 12,
                    display: 'flex',
                    alignItems: 'center',
                    gap: 8,
                  }}
                >
                  <AlertCircle size={15} />
                  <span>{err}</span>
                </div>
              )}
              {ok && (
                <div
                  style={{
                    padding: '10px 12px',
                    borderRadius: 10,
                    backgroundColor: '#ecfdf5',
                    border: '1px solid #a7f3d0',
                    color: '#047857',
                    fontSize: 12,
                    display: 'flex',
                    alignItems: 'center',
                    gap: 8,
                  }}
                >
                  <CheckCircle2 size={15} />
                  <span>{ok}</span>
                </div>
              )}

              <div>
                <label style={{ display: 'block', fontSize: 12, fontWeight: 600, color: '#334155', marginBottom: 5 }}>
                  Selected Facility (Read-only)
                </label>
                <input
                  value={facilityName}
                  readOnly
                  disabled
                  style={{
                    width: '100%',
                    padding: '10px 12px',
                    borderRadius: 10,
                    border: '1px solid #e2e8f0',
                    backgroundColor: '#f8fafc',
                    color: '#475569',
                    fontSize: 13,
                    boxSizing: 'border-box',
                  }}
                />
              </div>

              <div>
                <label style={{ display: 'block', fontSize: 12, fontWeight: 600, color: '#334155', marginBottom: 5 }}>
                  Selected Role (Read-only)
                </label>
                <input
                  value={selectedMeta?.title || ''}
                  readOnly
                  disabled
                  style={{
                    width: '100%',
                    padding: '10px 12px',
                    borderRadius: 10,
                    border: '1px solid #e2e8f0',
                    backgroundColor: '#f5f0ff',
                    color: '#5b14b8',
                    fontWeight: 600,
                    fontSize: 13,
                    boxSizing: 'border-box',
                  }}
                />
              </div>

              <div>
                <label style={{ display: 'block', fontSize: 12, fontWeight: 600, color: '#334155', marginBottom: 6 }}>
                  Profile Picture (Optional)
                </label>
                <div style={{ display: 'flex', alignItems: 'center', gap: 14, padding: 12, borderRadius: 12, border: '1px solid #e2e8f0', backgroundColor: '#faf8ff' }}>
                  <div
                    style={{
                      width: 56,
                      height: 56,
                      borderRadius: '50%',
                      overflow: 'hidden',
                      backgroundColor: '#f3efff',
                      border: '1px solid #e5dafc',
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      flexShrink: 0,
                      color: '#5b14b8',
                    }}
                  >
                    {photoPreview ? (
                      <img src={photoPreview} alt="Profile preview" style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                    ) : (
                      <UserRound size={24} />
                    )}
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                      <button
                        type="button"
                        disabled={submitting}
                        onClick={() => photoInputRef.current?.click()}
                        style={{
                          display: 'inline-flex',
                          alignItems: 'center',
                          gap: 5,
                          padding: '6px 12px',
                          borderRadius: 8,
                          border: '1px solid #d6cfe3',
                          backgroundColor: '#ffffff',
                          color: '#5b14b8',
                          fontSize: 12,
                          fontWeight: 600,
                          cursor: 'pointer',
                        }}
                      >
                        <Upload size={13} />
                        {photoFile ? 'Change Image' : 'Select Image'}
                      </button>
                      {photoFile && (
                        <button
                          type="button"
                          disabled={submitting}
                          onClick={clearPhoto}
                          style={{
                            display: 'inline-flex',
                            alignItems: 'center',
                            gap: 4,
                            padding: '6px 10px',
                            borderRadius: 8,
                            border: '1px solid #fecaca',
                            backgroundColor: '#fef2f2',
                            color: '#b91c1c',
                            fontSize: 12,
                            fontWeight: 600,
                            cursor: 'pointer',
                          }}
                        >
                          <Trash2 size={13} />
                          Remove
                        </button>
                      )}
                    </div>
                    <div style={{ fontSize: 11, color: '#64748b', marginTop: 4 }}>
                      {photoFile ? `${photoFile.name} (${(photoFile.size / 1024).toFixed(0)} KB)` : 'JPG, JPEG, PNG or WebP • Max 5 MB'}
                    </div>
                  </div>
                  <input
                    ref={photoInputRef}
                    type="file"
                    accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
                    style={{ display: 'none' }}
                    onChange={(e) => handlePhotoSelect(e.target.files?.[0] || null)}
                  />
                </div>
              </div>

              <div>
                <label htmlFor="add-role-fullname" style={{ display: 'block', fontSize: 12, fontWeight: 600, color: '#334155', marginBottom: 5 }}>
                  Full Name *
                </label>
                <input
                  id="add-role-fullname"
                  value={fullName}
                  onChange={(e) => setFullName(e.target.value)}
                  maxLength={150}
                  required
                  placeholder="Enter full name"
                  style={{
                    width: '100%',
                    padding: '10px 12px',
                    borderRadius: 10,
                    border: '1px solid #cbd5e1',
                    fontSize: 13,
                    boxSizing: 'border-box',
                  }}
                />
              </div>

              <div>
                <label htmlFor="add-role-phone" style={{ display: 'block', fontSize: 12, fontWeight: 600, color: '#334155', marginBottom: 5 }}>
                  Phone Number *
                </label>
                <input
                  id="add-role-phone"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  required
                  placeholder="+1 (555) 000-0000"
                  style={{
                    width: '100%',
                    padding: '10px 12px',
                    borderRadius: 10,
                    border: '1px solid #cbd5e1',
                    fontSize: 13,
                    boxSizing: 'border-box',
                  }}
                />
              </div>

              <div>
                <label htmlFor="add-role-email" style={{ display: 'block', fontSize: 12, fontWeight: 600, color: '#334155', marginBottom: 5 }}>
                  Login Email *
                </label>
                <input
                  id="add-role-email"
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  required
                  placeholder="user@facility.org"
                  style={{
                    width: '100%',
                    padding: '10px 12px',
                    borderRadius: 10,
                    border: '1px solid #cbd5e1',
                    fontSize: 13,
                    boxSizing: 'border-box',
                  }}
                />
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 10, marginTop: 6 }}>
                <button
                  type="button"
                  disabled={submitting}
                  onClick={resetAndClose}
                  style={{
                    padding: '9px 16px',
                    borderRadius: 10,
                    border: '1px solid #cbd5e1',
                    backgroundColor: '#ffffff',
                    color: '#334155',
                    fontSize: 13,
                    fontWeight: 600,
                    cursor: 'pointer',
                  }}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={submitting}
                  style={{
                    padding: '9px 18px',
                    borderRadius: 10,
                    border: 'none',
                    backgroundColor: '#5b14b8',
                    color: '#ffffff',
                    fontSize: 13,
                    fontWeight: 600,
                    cursor: 'pointer',
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: 6,
                    opacity: submitting ? 0.7 : 1,
                  }}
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
