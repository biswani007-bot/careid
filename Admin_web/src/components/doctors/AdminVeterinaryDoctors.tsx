import React, { useState, useMemo } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import {
  Stethoscope,
  Plus,
  Search,
  CheckCircle2,
  XCircle,
  Clock,
  ShieldCheck,
  Building2,
  Edit3,
  History,
  Power,
  X,
  RefreshCw,
  AlertCircle,
  Award,
  Phone,
  Mail,
} from 'lucide-react';

import '../dashboard/AdminDashboard.css';
import '../patients/AdminPatientDirectory.css';
import AdminSidebar from '../common/AdminSidebar';
import AdminHeader from '../common/AdminHeader';
import { apiClient } from '../../services/apiClient';
import { useLiveFacilitiesQuery } from '../../services/facilityService';

export interface AdminVeterinaryDoctorsProps {
  onNavigate?: (path: string) => void;
  onLogout?: () => void;
}

interface VetDoctorRecord {
  id: string;
  userId?: string;
  fullName: string;
  email?: string | null;
  phone?: string | null;
  primarySpecialization?: string;
  medicalCouncil?: string;
  registrationNumber?: string;
  licenseNumber?: string;
  department?: string;
  professionalSummary?: string | null;
  verificationStatus: 'PENDING' | 'VERIFIED' | 'REJECTED' | 'SUSPENDED' | string;
  status: 'ACTIVE' | 'INACTIVE' | 'BLOCKED' | string;
  clinicalPracticeType?: string;
  facilities?: Array<{ id: string; name?: string; type?: string; assignmentType?: string }>;
  qualifications?: Array<{ id: string; degreeTitle?: string; degree?: string; institutionName?: string }>;
  createdAt?: string;
}

function generateSecureInviteToken(): string {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789!@#$%^&*';
  const arr = new Uint32Array(18);
  if (typeof window !== 'undefined' && window.crypto?.getRandomValues) {
    window.crypto.getRandomValues(arr);
  } else {
    for (let i = 0; i < arr.length; i++) arr[i] = Math.floor(Math.random() * 1e9);
  }
  return Array.from(arr, (n) => chars[n % chars.length]).join('');
}

const VET_SPECIALIZATIONS = [
  'Veterinary Medicine',
  'Small Animal Medicine',
  'Veterinary Surgery',
  'Veterinary Cardiology',
  'Veterinary Dermatology',
  'Exotic & Avian Medicine',
  'Equine Medicine',
  'Emergency & Critical Care (Vet)',
];

export const AdminVeterinaryDoctors: React.FC<AdminVeterinaryDoctorsProps> = ({
  onNavigate,
  onLogout,
}) => {
  const queryClient = useQueryClient();
  const [isDrawerOpen, setIsDrawerOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [verificationFilter, setVerificationFilter] = useState<string>('ALL');
  const [toast, setToast] = useState<{ type: 'success' | 'error'; message: string } | null>(null);

  // Modals
  const [isAddOpen, setIsAddOpen] = useState(false);
  const [editingVet, setEditingVet] = useState<VetDoctorRecord | null>(null);
  const [historyVet, setHistoryVet] = useState<VetDoctorRecord | null>(null);
  const [submitting, setSubmitting] = useState(false);

  // Add Form State
  const [fullName, setFullName] = useState('');
  const [email, setEmail] = useState('');
  const [phone, setPhone] = useState('');
  const [licenseNumber, setLicenseNumber] = useState('');
  const [specialization, setSpecialization] = useState('Veterinary Medicine');
  const [facilityId, setFacilityId] = useState('');
  const [clinicName, setClinicName] = useState('');
  const [qualifications, setQualifications] = useState('');
  const [initialVerification, setInitialVerification] = useState<'PENDING' | 'VERIFIED'>('VERIFIED');
  const [initialAccountStatus, setInitialAccountStatus] = useState<'ACTIVE' | 'INACTIVE'>('ACTIVE');

  // Edit Form State
  const [editFullName, setEditFullName] = useState('');
  const [editLicense, setEditLicense] = useState('');
  const [editSpec, setEditSpec] = useState('');
  const [editClinic, setEditClinic] = useState('');
  const [editQualifications, setEditQualifications] = useState('');

  const showToast = (type: 'success' | 'error', message: string) => {
    setToast({ type, message });
    setTimeout(() => setToast(null), 4000);
  };

  const { data: facilities = [] } = useLiveFacilitiesQuery();

  const {
    data: vets = [],
    isLoading,
    isFetching,
    refetch,
  } = useQuery<VetDoctorRecord[]>({
    queryKey: ['veterinary-doctors', searchQuery],
    queryFn: async () => {
      const params = new URLSearchParams({
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        limit: '100',
      });
      if (searchQuery.trim()) params.set('search', searchQuery.trim());
      const res = await apiClient.get<any>(`/api/v1/admin/doctors?${params.toString()}`);
      const list = Array.isArray(res.data)
        ? res.data
        : Array.isArray(res.data?.data)
        ? res.data.data
        : [];
      return list;
    },
  });

  const { data: historyEntries = [], isLoading: isHistoryLoading } = useQuery<any[]>({
    queryKey: ['vet-doctor-history', historyVet?.id],
    enabled: Boolean(historyVet?.id),
    queryFn: async () => {
      if (!historyVet?.id) return [];
      const res = await apiClient.get<any[]>(`/api/v1/doctors/${historyVet.id}/history`);
      return Array.isArray(res.data) ? res.data : [];
    },
  });

  const filteredVets = useMemo(() => {
    return vets.filter((v) => {
      if (verificationFilter !== 'ALL' && v.verificationStatus !== verificationFilter) {
        return false;
      }
      return true;
    });
  }, [vets, verificationFilter]);

  const kpis = useMemo(() => {
    return {
      total: vets.length,
      verified: vets.filter((v) => v.verificationStatus === 'VERIFIED').length,
      pending: vets.filter((v) => v.verificationStatus === 'PENDING').length,
      active: vets.filter((v) => v.status === 'ACTIVE').length,
    };
  }, [vets]);

  const resetAddForm = () => {
    setFullName('');
    setEmail('');
    setPhone('');
    setLicenseNumber('');
    setSpecialization('Veterinary Medicine');
    setFacilityId('');
    setClinicName('');
    setQualifications('');
    setInitialVerification('VERIFIED');
    setInitialAccountStatus('ACTIVE');
  };

  const handleCreateVeterinarian = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!fullName.trim() || !phone.trim() || !licenseNumber.trim() || !specialization.trim()) {
      showToast('error', 'Full name, phone number, veterinary license number, and specialization are required.');
      return;
    }

    setSubmitting(true);
    try {
      const normalizedName = fullName.trim().startsWith('Dr.') ? fullName.trim() : `Dr. ${fullName.trim()}`;
      const regNum = licenseNumber.trim().toUpperCase();
      const createRes = await apiClient.post<any>('/api/v1/admin/users', {
        role: 'VETERINARIAN',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        fullName: normalizedName,
        email: email.trim() || undefined,
        phone: phone.trim(),
        password: generateSecureInviteToken(),
        primarySpecialization: specialization.trim(),
        medicalCouncil: 'Veterinary Medical Board',
        registrationNumber: regNum,
        licenseNumber: regNum,
        department: clinicName.trim() || 'Veterinary Care Clinic',
        facilityId: facilityId || undefined,
      });

      if (!createRes.success || !createRes.data) {
        throw new Error(
          Array.isArray(createRes.message)
            ? createRes.message.join('; ')
            : createRes.message || createRes.error || 'Failed to register veterinarian.',
        );
      }

      const createdUser = createRes.data;
      const createdDoctorId = createdUser.doctorProfile?.id || createdUser.doctorId;
      const createdUserId = createdUser.id || createdUser.userId;

      if (createdDoctorId && qualifications.trim()) {
        await apiClient.put(`/api/v1/doctors/${createdDoctorId}`, {
          professionalSummary: qualifications.trim(),
        }).catch(() => undefined);
      }

      if (createdDoctorId && facilityId) {
        await apiClient.post(`/api/v1/facilities/${facilityId}/assign-doctor`, {
          doctorId: createdDoctorId,
          assignmentType: 'PRIMARY',
        }).catch(() => undefined);
      }

      if (createdDoctorId && initialVerification === 'VERIFIED') {
        await apiClient.post(`/api/v1/doctors/${createdDoctorId}/verify`, {
          reason: 'Veterinary license verified during admin onboarding',
        });
      }

      if (createdUserId && initialAccountStatus === 'INACTIVE') {
        await apiClient.put(`/api/v1/admin/users/${createdUserId}/status`, {
          status: 'INACTIVE',
        });
      }

      await queryClient.invalidateQueries({ queryKey: ['veterinary-doctors'] });
      await queryClient.invalidateQueries({ queryKey: ['doctors'] });
      setIsAddOpen(false);
      resetAddForm();
      showToast('success', `${normalizedName} registered in Veterinary Doctors registry (OTP onboarding enabled).`);
    } catch (err: any) {
      showToast('error', err?.message || 'Unable to register veterinary doctor.');
    } finally {
      setSubmitting(false);
    }
  };

  const openEditModal = (vet: VetDoctorRecord) => {
    setEditingVet(vet);
    setEditFullName(vet.fullName || '');
    setEditLicense(vet.licenseNumber || vet.registrationNumber || '');
    setEditSpec(vet.primarySpecialization || 'Veterinary Medicine');
    setEditClinic(vet.facilities?.[0]?.name || vet.department || '');
    setEditQualifications(vet.professionalSummary || '');
  };

  const handleSaveEdit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingVet) return;
    setSubmitting(true);
    try {
      const res = await apiClient.put(`/api/v1/doctors/${editingVet.id}`, {
        fullName: editFullName.trim(),
        licenseNumber: editLicense.trim(),
        registrationNumber: editLicense.trim(),
        primarySpecialization: editSpec.trim(),
        department: editClinic.trim(),
        professionalSummary: editQualifications.trim(),
      });
      if (!res.success) {
        throw new Error(res.message || 'Failed to update veterinarian profile.');
      }
      await queryClient.invalidateQueries({ queryKey: ['veterinary-doctors'] });
      setEditingVet(null);
      showToast('success', 'Veterinarian profile updated.');
    } catch (err: any) {
      showToast('error', err?.message || 'Unable to update profile.');
    } finally {
      setSubmitting(false);
    }
  };

  const handleVerifyLicense = async (vet: VetDoctorRecord, approve: boolean) => {
    try {
      const endpoint = approve
        ? `/api/v1/doctors/${vet.id}/verify`
        : `/api/v1/doctors/${vet.id}/reject`;
      const res = await apiClient.post(endpoint, {
        reason: approve
          ? 'Veterinary license verified by Admin'
          : 'Veterinary license verification rejected by Admin',
      });
      if (!res.success) throw new Error(res.message || 'Verification update failed');
      await queryClient.invalidateQueries({ queryKey: ['veterinary-doctors'] });
      showToast('success', approve ? `${vet.fullName} license verified.` : `${vet.fullName} verification rejected.`);
    } catch (err: any) {
      showToast('error', err?.message || 'Unable to update license verification.');
    }
  };

  const handleToggleAccountStatus = async (vet: VetDoctorRecord) => {
    if (!vet.userId) {
      showToast('error', 'Missing linked user account ID.');
      return;
    }
    const nextStatus = vet.status === 'ACTIVE' ? 'INACTIVE' : 'ACTIVE';
    try {
      const res = await apiClient.put(`/api/v1/admin/users/${vet.userId}/status`, {
        status: nextStatus,
      });
      if (!res.success) throw new Error(res.message || 'Account status update failed');
      await queryClient.invalidateQueries({ queryKey: ['veterinary-doctors'] });
      showToast('success', `${vet.fullName} account ${nextStatus === 'ACTIVE' ? 'activated' : 'deactivated'}.`);
    } catch (err: any) {
      showToast('error', err?.message || 'Unable to change account status.');
    }
  };

  return (
    <div className="careid-dashboard-shell">
      {toast && (
        <div
          className={`fixed top-5 right-5 z-50 px-4 py-3 rounded-xl shadow-lg border text-sm font-semibold flex items-center gap-2 ${
            toast.type === 'success'
              ? 'bg-emerald-950 text-emerald-50 border-emerald-700'
              : 'bg-rose-950 text-rose-50 border-rose-700'
          }`}
        >
          {toast.type === 'success' ? <CheckCircle2 size={16} /> : <AlertCircle size={16} />}
          <span>{toast.message}</span>
        </div>
      )}

      <AdminSidebar
        activeNav="veterinary-doctors"
        isDrawerOpen={isDrawerOpen}
        onCloseDrawer={() => setIsDrawerOpen(false)}
        onNavigate={onNavigate}
        onLogout={onLogout}
        ctaLabel="+ Add Veterinarian"
        onCtaClick={() => setIsAddOpen(true)}
      />

      <div className="careid-main-wrapper flex flex-col flex-1 min-w-0">
        <AdminHeader
          onOpenDrawer={() => setIsDrawerOpen(true)}
          searchValue={searchQuery}
          onSearchChange={setSearchQuery}
          onNavigate={onNavigate}
        />

        <main className="flex-1 overflow-y-auto px-4 py-5 sm:px-6 lg:px-8">
          <div className="max-w-[1440px] w-full mx-auto space-y-6">
          {/* Page Header */}
          <div className="flex flex-wrap items-center justify-between gap-4">
            <div className="min-w-0">
              <div className="flex items-center gap-2 text-xs font-bold uppercase tracking-wider text-[#006a60]">
                <Stethoscope size={14} />
                <span>Isolated Veterinary Practice Registry</span>
              </div>
              <h1 className="text-2xl font-extrabold text-[#191c1e] mt-1 tracking-tight">Veterinary Doctors</h1>
              <p className="text-sm text-[#494552] mt-1">
                Onboard, license-verify, and manage isolated VETERINARIAN accounts for Doctor Web and Doctor App.
              </p>
            </div>

            <div className="flex flex-wrap items-center gap-3">
              <button
                type="button"
                onClick={() => refetch()}
                className="px-4 py-2.5 rounded-full border border-[#cbc4d4] bg-white text-sm font-semibold text-[#494552] hover:bg-slate-50 inline-flex items-center gap-2 cursor-pointer transition-colors"
              >
                <RefreshCw size={15} className={isFetching ? 'animate-spin text-[#28006d]' : ''} />
                <span>Refresh</span>
              </button>
              <button
                type="button"
                id="add-veterinarian-btn"
                onClick={() => setIsAddOpen(true)}
                className="px-5 py-2.5 rounded-full bg-[#28006d] text-white text-sm font-bold hover:bg-[#3f1d8b] inline-flex items-center gap-2 shadow-sm cursor-pointer transition-colors"
              >
                <Plus size={16} />
                <span>Add Veterinary Doctor</span>
              </button>
            </div>
          </div>

          {/* KPI Strip */}
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
            <div className="bg-white rounded-2xl border border-[#e2e8f0] p-5 shadow-2xs">
              <div className="text-xs font-semibold uppercase tracking-wide text-[#494552]">Total Veterinarians</div>
              <div className="text-2xl font-extrabold text-[#191c1e] mt-1.5">{kpis.total}</div>
            </div>
            <div className="bg-white rounded-2xl border border-[#e2e8f0] p-5 shadow-2xs">
              <div className="text-xs font-semibold uppercase tracking-wide text-[#006a60]">Verified Licenses</div>
              <div className="text-2xl font-extrabold text-[#006a60] mt-1.5">{kpis.verified}</div>
            </div>
            <div className="bg-white rounded-2xl border border-[#e2e8f0] p-5 shadow-2xs">
              <div className="text-xs font-semibold uppercase tracking-wide text-amber-700">Pending Verification</div>
              <div className="text-2xl font-extrabold text-amber-700 mt-1.5">{kpis.pending}</div>
            </div>
            <div className="bg-white rounded-2xl border border-[#e2e8f0] p-5 shadow-2xs">
              <div className="text-xs font-semibold uppercase tracking-wide text-[#28006d]">Active Accounts</div>
              <div className="text-2xl font-extrabold text-[#28006d] mt-1.5">{kpis.active}</div>
            </div>
          </div>

          {/* Filters */}
          <div className="bg-white rounded-2xl border border-[#e2e8f0] p-4 sm:p-5 flex flex-wrap items-center justify-between gap-3 shadow-2xs">
            <div className="relative flex-1 min-w-[240px]">
              <Search size={16} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-[#7a7583]" />
              <input
                type="text"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Search by veterinarian name, license number, or clinic..."
                className="w-full pl-10 pr-4 py-2.5 rounded-xl border border-[#cbc4d4] text-sm text-[#191c1e] focus:outline-none focus:border-[#28006d]"
              />
            </div>

            <div className="flex items-center gap-2 flex-wrap">
              {['ALL', 'VERIFIED', 'PENDING', 'REJECTED'].map((st) => (
                <button
                  key={st}
                  type="button"
                  onClick={() => setVerificationFilter(st)}
                  className={`px-3.5 py-2 rounded-full text-xs font-bold cursor-pointer transition-colors ${
                    verificationFilter === st
                      ? 'bg-[#28006d] text-white'
                      : 'bg-[#f8f9fb] text-[#494552] border border-[#e2e8f0] hover:bg-slate-100'
                  }`}
                >
                  {st === 'ALL' ? 'All Licenses' : st}
                </button>
              ))}
            </div>
          </div>

          {/* Table */}
          <div className="bg-white rounded-2xl border border-[#e2e8f0] overflow-hidden shadow-xs">
            <div className="w-full overflow-x-auto">
              <table className="w-full min-w-[960px] text-left border-collapse">
                <thead>
                  <tr className="bg-[#f8f9fb] border-b border-[#e2e8f0] text-[11px] font-bold uppercase tracking-wider text-[#494552]">
                    <th className="py-3.5 px-3.5 w-[210px]">Veterinarian</th>
                    <th className="py-3.5 px-3.5 w-[135px] whitespace-nowrap">License / Reg No</th>
                    <th className="py-3.5 px-3.5 w-[180px]">Specialization & Qualifications</th>
                    <th className="py-3.5 px-3.5 w-[155px]">Veterinary Clinic</th>
                    <th className="py-3.5 px-3.5 w-[115px] whitespace-nowrap">License Status</th>
                    <th className="py-3.5 px-3.5 w-[90px] whitespace-nowrap">Account</th>
                    <th className="py-3.5 px-3.5 w-[165px] text-right whitespace-nowrap">Actions</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#edf0f4] text-sm">
                  {isLoading ? (
                    <tr>
                      <td colSpan={7} className="py-12 text-center text-[#7a7583]">
                        Loading veterinary doctors...
                      </td>
                    </tr>
                  ) : filteredVets.length === 0 ? (
                    <tr>
                      <td colSpan={7} className="py-12 text-center">
                        <Stethoscope size={28} className="mx-auto text-[#7a7583] mb-2" />
                        <div className="font-bold text-[#191c1e]">No veterinary doctors found</div>
                        <p className="text-xs text-[#7a7583] mt-1">
                          Add a veterinary doctor to grant isolated veterinary portal access.
                        </p>
                      </td>
                    </tr>
                  ) : (
                    filteredVets.map((vet) => {
                      const clinicDisplay =
                        vet.facilities?.map((f) => f.name).filter(Boolean).join(', ') ||
                        vet.department ||
                        'Unassigned Clinic';
                      const qualDisplay =
                        vet.professionalSummary ||
                        vet.qualifications?.map((q) => q.degreeTitle || q.degree).filter(Boolean).join(', ') ||
                        'DVM';

                      return (
                        <tr key={vet.id} className="hover:bg-[#fbf9ff] transition-colors">
                          <td className="py-4 px-3.5 align-middle max-w-[210px]">
                            <div className="font-bold text-sm text-[#191c1e] leading-snug">{vet.fullName}</div>
                            <div className="text-xs text-[#64748b] flex flex-col gap-0.5 mt-1">
                              {vet.phone && (
                                <span className="inline-flex items-center gap-1.5 whitespace-nowrap">
                                  <Phone size={12} className="text-[#7a7583] shrink-0" /> {vet.phone}
                                </span>
                              )}
                              {vet.email && (
                                <span className="inline-flex items-center gap-1.5 min-w-0" title={vet.email}>
                                  <Mail size={12} className="text-[#7a7583] shrink-0" />
                                  <span className="truncate">{vet.email}</span>
                                </span>
                              )}
                            </div>
                          </td>
                          <td className="py-4 px-3.5 align-middle whitespace-nowrap">
                            <span className="inline-flex items-center px-2.5 py-1 rounded-lg bg-[#f4f0ff] border border-[#e3d7ff] font-mono text-xs font-semibold text-[#28006d]">
                              {vet.licenseNumber || vet.registrationNumber || '—'}
                            </span>
                          </td>
                          <td className="py-4 px-3.5 align-middle max-w-[180px]">
                            <div className="font-semibold text-sm text-[#191c1e] leading-snug">
                              {vet.primarySpecialization || 'Veterinary Medicine'}
                            </div>
                            <div className="text-xs text-[#64748b] inline-flex items-center gap-1.5 mt-1">
                              <Award size={12} className="text-[#7a7583] shrink-0" />
                              <span className="truncate" title={qualDisplay}>{qualDisplay}</span>
                            </div>
                          </td>
                          <td className="py-4 px-3.5 align-middle max-w-[155px] text-xs font-medium text-[#334155]">
                            <span className="inline-flex items-center gap-1.5">
                              <Building2 size={14} className="text-[#006a60] shrink-0" />
                              <span className="leading-snug">{clinicDisplay}</span>
                            </span>
                          </td>
                          <td className="py-4 px-3.5 align-middle whitespace-nowrap">
                            <span
                              className={`inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-xs font-bold ${
                                vet.verificationStatus === 'VERIFIED'
                                  ? 'bg-emerald-50 text-emerald-800 border border-emerald-200'
                                  : vet.verificationStatus === 'PENDING'
                                  ? 'bg-amber-50 text-amber-800 border border-amber-200'
                                  : 'bg-rose-50 text-rose-800 border border-rose-200'
                              }`}
                            >
                              {vet.verificationStatus === 'VERIFIED' ? (
                                <ShieldCheck size={12} />
                              ) : (
                                <Clock size={12} />
                              )}
                              {vet.verificationStatus}
                            </span>
                          </td>
                          <td className="py-4 px-3.5 align-middle whitespace-nowrap">
                            <span
                              className={`inline-flex items-center px-2.5 py-1 rounded-full text-xs font-bold ${
                                vet.status === 'ACTIVE'
                                  ? 'bg-[#e8ddff] text-[#28006d]'
                                  : 'bg-slate-100 text-slate-600'
                              }`}
                            >
                              {vet.status}
                            </span>
                          </td>
                          <td className="py-4 px-3.5 align-middle text-right whitespace-nowrap">
                            <div className="inline-flex items-center justify-end gap-1.5">
                              <button
                                type="button"
                                title="View / Edit Profile"
                                onClick={() => openEditModal(vet)}
                                className="p-2 rounded-lg border border-[#e2e8f0] text-[#494552] hover:text-[#28006d] hover:bg-slate-50 cursor-pointer transition-colors"
                              >
                                <Edit3 size={15} />
                              </button>
                              {vet.verificationStatus !== 'VERIFIED' ? (
                                <button
                                  type="button"
                                  title="Verify License"
                                  onClick={() => handleVerifyLicense(vet, true)}
                                  className="px-3 py-1.5 rounded-lg bg-[#006a60] text-white text-xs font-bold hover:bg-[#00554d] cursor-pointer transition-colors"
                                >
                                  Verify
                                </button>
                              ) : (
                                <button
                                  type="button"
                                  title="Reject / Revoke License"
                                  onClick={() => handleVerifyLicense(vet, false)}
                                  className="p-2 rounded-lg border border-rose-200 text-rose-700 hover:bg-rose-50 cursor-pointer transition-colors"
                                >
                                  <XCircle size={15} />
                                </button>
                              )}
                              <button
                                type="button"
                                title={vet.status === 'ACTIVE' ? 'Deactivate Account' : 'Activate Account'}
                                onClick={() => handleToggleAccountStatus(vet)}
                                className={`p-2 rounded-lg border cursor-pointer transition-colors ${
                                  vet.status === 'ACTIVE'
                                    ? 'border-amber-200 text-amber-700 hover:bg-amber-50'
                                    : 'border-emerald-200 text-emerald-700 hover:bg-emerald-50'
                                }`}
                              >
                                <Power size={15} />
                              </button>
                              <button
                                type="button"
                                title="Audit History"
                                onClick={() => setHistoryVet(vet)}
                                className="p-2 rounded-lg border border-[#e2e8f0] text-[#494552] hover:text-[#28006d] hover:bg-slate-50 cursor-pointer transition-colors"
                              >
                                <History size={15} />
                              </button>
                            </div>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>
          </div>
          </div>
        </main>
      </div>

      {/* Add Veterinary Doctor Modal */}
      {isAddOpen && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl max-w-xl w-full max-h-[90vh] overflow-y-auto shadow-2xl border border-[#e2e8f0]">
            <div className="flex items-center justify-between px-6 py-4 border-b border-[#e2e8f0]">
              <div>
                <h2 className="text-lg font-extrabold text-[#191c1e]">Add Veterinary Doctor</h2>
                <p className="text-xs text-[#7a7583]">
                  Creates an isolated VETERINARIAN account using OTP / secure onboarding (no hardcoded passwords).
                </p>
              </div>
              <button type="button" onClick={() => setIsAddOpen(false)} className="p-1.5 rounded-lg hover:bg-slate-100 cursor-pointer">
                <X size={18} />
              </button>
            </div>

            <form onSubmit={handleCreateVeterinarian} className="p-6 space-y-4 text-sm">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="sm:col-span-2">
                  <label className="block text-xs font-bold text-[#494552] mb-1">Full Name *</label>
                  <input
                    required
                    value={fullName}
                    onChange={(e) => setFullName(e.target.value)}
                    placeholder="Dr. Elena Vance, DVM"
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">Phone Number *</label>
                  <input
                    required
                    value={phone}
                    onChange={(e) => setPhone(e.target.value)}
                    placeholder="+16505559901"
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">Email</label>
                  <input
                    type="email"
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                    placeholder="dr.vance@vetcare.example"
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">Veterinary License / Reg No *</label>
                  <input
                    required
                    value={licenseNumber}
                    onChange={(e) => setLicenseNumber(e.target.value)}
                    placeholder="VET-REG-2026-4410"
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">Veterinary Specialization *</label>
                  <select
                    value={specialization}
                    onChange={(e) => setSpecialization(e.target.value)}
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4] bg-white"
                  >
                    {VET_SPECIALIZATIONS.map((s) => (
                      <option key={s} value={s}>{s}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">Assigned Facility</label>
                  <select
                    value={facilityId}
                    onChange={(e) => setFacilityId(e.target.value)}
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4] bg-white"
                  >
                    <option value="">Select facility (optional)</option>
                    {facilities.map((f: any) => (
                      <option key={f.id} value={f.id}>{f.name}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">Veterinary Clinic / Hospital</label>
                  <input
                    value={clinicName}
                    onChange={(e) => setClinicName(e.target.value)}
                    placeholder="CareID Pet & Animal Hospital"
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]"
                  />
                </div>
                <div className="sm:col-span-2">
                  <label className="block text-xs font-bold text-[#494552] mb-1">Professional Qualifications</label>
                  <input
                    value={qualifications}
                    onChange={(e) => setQualifications(e.target.value)}
                    placeholder="DVM, MVSc (Small Animal Internal Medicine)"
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">License Verification Status</label>
                  <select
                    value={initialVerification}
                    onChange={(e) => setInitialVerification(e.target.value as any)}
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4] bg-white"
                  >
                    <option value="VERIFIED">Verified</option>
                    <option value="PENDING">Pending Review</option>
                  </select>
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#494552] mb-1">Account Activation Status</label>
                  <select
                    value={initialAccountStatus}
                    onChange={(e) => setInitialAccountStatus(e.target.value as any)}
                    className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4] bg-white"
                  >
                    <option value="ACTIVE">Active</option>
                    <option value="INACTIVE">Inactive</option>
                  </select>
                </div>
              </div>

              <div className="flex items-center justify-end gap-3 pt-4 border-t border-[#e2e8f0]">
                <button
                  type="button"
                  onClick={() => setIsAddOpen(false)}
                  className="px-4 py-2 rounded-full border border-[#cbc4d4] font-semibold text-[#494552] cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={submitting}
                  className="px-5 py-2 rounded-full bg-[#28006d] text-white font-bold hover:bg-[#3f1d8b] disabled:opacity-50 cursor-pointer"
                >
                  {submitting ? 'Registering...' : 'Register Veterinarian'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Edit Veterinarian Profile Modal */}
      {editingVet && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl max-w-lg w-full shadow-2xl border border-[#e2e8f0]">
            <div className="flex items-center justify-between px-6 py-4 border-b border-[#e2e8f0]">
              <h2 className="text-lg font-extrabold text-[#191c1e]">Edit Veterinarian Profile</h2>
              <button type="button" onClick={() => setEditingVet(null)} className="p-1.5 rounded-lg hover:bg-slate-100 cursor-pointer">
                <X size={18} />
              </button>
            </div>
            <form onSubmit={handleSaveEdit} className="p-6 space-y-4 text-sm">
              <div>
                <label className="block text-xs font-bold text-[#494552] mb-1">Full Name</label>
                <input value={editFullName} onChange={(e) => setEditFullName(e.target.value)} className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]" />
              </div>
              <div>
                <label className="block text-xs font-bold text-[#494552] mb-1">License / Registration No</label>
                <input value={editLicense} onChange={(e) => setEditLicense(e.target.value)} className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]" />
              </div>
              <div>
                <label className="block text-xs font-bold text-[#494552] mb-1">Veterinary Specialization</label>
                <input value={editSpec} onChange={(e) => setEditSpec(e.target.value)} className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]" />
              </div>
              <div>
                <label className="block text-xs font-bold text-[#494552] mb-1">Veterinary Clinic / Hospital</label>
                <input value={editClinic} onChange={(e) => setEditClinic(e.target.value)} className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]" />
              </div>
              <div>
                <label className="block text-xs font-bold text-[#494552] mb-1">Professional Qualifications</label>
                <input value={editQualifications} onChange={(e) => setEditQualifications(e.target.value)} className="w-full px-3.5 py-2 rounded-xl border border-[#cbc4d4]" />
              </div>
              <div className="flex justify-end gap-3 pt-4 border-t border-[#e2e8f0]">
                <button type="button" onClick={() => setEditingVet(null)} className="px-4 py-2 rounded-full border border-[#cbc4d4] font-semibold cursor-pointer">
                  Cancel
                </button>
                <button type="submit" disabled={submitting} className="px-5 py-2 rounded-full bg-[#28006d] text-white font-bold cursor-pointer">
                  {submitting ? 'Saving...' : 'Save Changes'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Audit History Modal */}
      {historyVet && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl max-w-lg w-full max-h-[85vh] overflow-y-auto shadow-2xl border border-[#e2e8f0]">
            <div className="flex items-center justify-between px-6 py-4 border-b border-[#e2e8f0]">
              <div>
                <h2 className="text-lg font-extrabold text-[#191c1e]">Account & License Audit History</h2>
                <p className="text-xs text-[#7a7583]">{historyVet.fullName}</p>
              </div>
              <button type="button" onClick={() => setHistoryVet(null)} className="p-1.5 rounded-lg hover:bg-slate-100 cursor-pointer">
                <X size={18} />
              </button>
            </div>
            <div className="p-6 space-y-3">
              {isHistoryLoading ? (
                <div className="text-sm text-[#7a7583]">Loading audit history...</div>
              ) : historyEntries.length === 0 ? (
                <div className="text-sm text-[#7a7583]">No audit events recorded yet.</div>
              ) : (
                historyEntries.map((entry: any, idx: number) => (
                  <div key={entry.id || idx} className="p-3 rounded-xl bg-[#f8f9fb] border border-[#e2e8f0] text-xs space-y-1">
                    <div className="flex items-center justify-between font-bold text-[#191c1e]">
                      <span>{entry.action}</span>
                      <span className="text-[#7a7583]">
                        {entry.createdAt ? new Date(entry.createdAt).toLocaleString() : ''}
                      </span>
                    </div>
                    {entry.reason && <div className="text-[#494552]">{entry.reason}</div>}
                    {(entry.previousStatus || entry.newStatus) && (
                      <div className="text-[#28006d] font-semibold">
                        {entry.previousStatus || '—'} → {entry.newStatus || '—'}
                      </div>
                    )}
                  </div>
                ))
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default AdminVeterinaryDoctors;
