import React, { useState, useEffect } from 'react';
import { useParams, useNavigate, useLocation } from 'react-router-dom';
import {
  Users,
  Stethoscope,
  CalendarDays,
  CheckCircle2,
  Clock,
  XCircle,
  Search,
  ArrowLeft,
  Save,
  Loader2,
  AlertCircle,
  Mail,
  Phone,
  Building2,
  ShieldCheck,
  Award,
  FileText,
  ChevronLeft,
  ChevronRight,
  Calendar,
  Briefcase,
  Globe,
  MapPin,
  Upload,
  Trash2,
  Image as ImageIcon,
  X,
  ZoomIn,
} from 'lucide-react';
import {
  facilityAdminApi,
  fetchProtectedFacilityImage,
  resolveFacilityAssetUrl,
  useFacilityAdminQuery,
  type FacilityListRow,
  type FacilityPatientSubject,
  type FacilityImageItem,
  type HealthRecordCategory,
  type HealthRecordSubcategory,
  type SubjectType,
} from '@/services/facilityAdminService';
import { HealthRecordDocumentModal } from './HealthRecordDocumentModal';
import { useFacilityAdminAccess } from './FacilityAdminAccessContext';

const getErrorMessage = (err: unknown, fallback: string): string =>
  err instanceof Error ? err.message : fallback;

const getInitials = (name: string): string =>
  String(name || '')
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map((p) => p[0]?.toUpperCase() || '')
    .join('') || '?';

const ProfileAvatar: React.FC<{
  src?: string | null;
  name: string;
  size?: 'sm' | 'md' | 'lg' | 'xl';
}> = ({ src, name, size = 'md' }) => {
  const [failed, setFailed] = useState(false);
  const [blobUrl, setBlobUrl] = useState<string | null>(null);
  const isProtectedFaUrl = Boolean(src && src.includes('/api/v1/facility-admin/'));
  const resolved = isProtectedFaUrl ? blobUrl : resolveFacilityAssetUrl(src);
  const dims =
    size === 'sm'
      ? 'w-10 h-10 text-xs'
      : size === 'xl'
      ? 'w-20 h-20 text-xl'
      : size === 'lg'
      ? 'w-16 h-16 text-lg'
      : 'w-11 h-11 text-sm';

  useEffect(() => {
    setFailed(false);
    let active = true;
    let created: string | null = null;

    if (!src || !src.includes('/api/v1/facility-admin/')) {
      setBlobUrl(null);
      return;
    }

    fetchProtectedFacilityImage(src)
      .then((url) => {
        if (!active) {
          if (url) URL.revokeObjectURL(url);
          return;
        }
        created = url;
        setBlobUrl(url);
        if (!url) setFailed(true);
      })
      .catch(() => {
        if (active) {
          setBlobUrl(null);
          setFailed(true);
        }
      });

    return () => {
      active = false;
      if (created) URL.revokeObjectURL(created);
    };
  }, [src]);

  if (resolved && !failed) {
    return (
      <img
        src={resolved}
        alt={name}
        onError={() => setFailed(true)}
        className={`${dims} rounded-full object-cover border border-[#e5dafc] ring-2 ring-white shadow-sm shrink-0 bg-[#f3efff]`}
      />
    );
  }
  return (
    <div
      className={`${dims} rounded-full bg-gradient-to-br from-[#f3efff] to-[#e9e0ff] text-[#5b14b8] border border-[#e5dafc] ring-2 ring-white shadow-sm font-bold flex items-center justify-center shrink-0`}
      aria-label={name}
    >
      {getInitials(name)}
    </div>
  );
};

const RelationshipBadge: React.FC<{ label: string; type: SubjectType }> = ({ label, type }) => {
  const cls =
    type === 'PET'
      ? 'bg-teal-50 text-teal-700 border-teal-200'
      : type === 'FAMILY_MEMBER'
      ? 'bg-amber-50 text-amber-800 border-amber-200'
      : 'bg-[#f3efff] text-[#5b14b8] border-[#e5dafc]';
  return (
    <span className={`inline-flex items-center px-2.5 py-0.5 rounded-full text-[11px] font-semibold border ${cls}`}>
      {label}
    </span>
  );
};

const calcAge = (dob?: string | null): string | null => {
  if (!dob) return null;
  const dt = new Date(dob);
  if (Number.isNaN(dt.getTime())) return null;
  const today = new Date();
  let age = today.getFullYear() - dt.getFullYear();
  const m = today.getMonth() - dt.getMonth();
  if (m < 0 || (m === 0 && today.getDate() < dt.getDate())) age--;
  return age >= 0 ? `${age} yrs` : null;
};

const StatCard: React.FC<{ label: string; value: number | string; icon: React.ReactNode; tone?: string }> = ({
  label,
  value,
  icon,
  tone = 'bg-[#f3efff] text-[#5b14b8]',
}) => (
  <div className="bg-white rounded-2xl border border-[#e8e4ef] p-4 flex items-center gap-3">
    <div className={`w-10 h-10 rounded-xl flex items-center justify-center shrink-0 ${tone}`}>
      {icon}
    </div>
    <div className="min-w-0">
      <div className="text-xs text-[#7a7583] truncate">{label}</div>
      <div className="text-xl font-bold text-[#191c1d]">{value}</div>
    </div>
  </div>
);

const StatusBadge: React.FC<{ status: string }> = ({ status }) => {
  const s = String(status || '').toUpperCase();
  const cls = s.includes('COMPLET') || s === 'VERIFIED' || s === 'ACTIVE'
    ? 'bg-emerald-50 text-emerald-700'
    : s.includes('CANCEL') || s === 'REJECTED' || s === 'NO_SHOW'
    ? 'bg-red-50 text-red-700'
    : 'bg-purple-50 text-[#5b14b8]';
  return (
    <span className={`px-2.5 py-0.5 rounded-full text-[11px] font-semibold ${cls}`}>
      {s.replace(/_/g, ' ')}
    </span>
  );
};

const LoadingBox: React.FC<{ text?: string }> = ({ text = 'Loading...' }) => (
  <div className="p-10 flex items-center justify-center gap-2 text-sm text-[#7a7583]">
    <Loader2 size={18} className="animate-spin text-[#5b14b8]" /> {text}
  </div>
);

const ErrorBox: React.FC<{ message?: string }> = ({ message }) => (
  <div className="p-4 rounded-xl bg-red-50 border border-red-200 text-sm text-red-700 flex items-center gap-2">
    <AlertCircle size={16} /> {message || 'Unable to load facility data.'}
  </div>
);

const RECENT_APPOINTMENTS_PAGE_SIZE = 10;

const buildPageItems = (current: number, totalPages: number): Array<number | 'ellipsis'> => {
  if (totalPages <= 7) {
    return Array.from({ length: totalPages }, (_, i) => i + 1);
  }
  const items: Array<number | 'ellipsis'> = [1];
  const start = Math.max(2, current - 1);
  const end = Math.min(totalPages - 1, current + 1);
  if (start > 2) items.push('ellipsis');
  for (let p = start; p <= end; p++) items.push(p);
  if (end < totalPages - 1) items.push('ellipsis');
  items.push(totalPages);
  return items;
};

// 1. Dashboard
export const FacilityAdminDashboardPage: React.FC = () => {
  const navigate = useNavigate();
  const { hasAccess } = useFacilityAdminAccess();
  const canQueryAppointments = hasAccess('APPOINTMENTS');
  const { data, isLoading, error } = useFacilityAdminQuery(() => facilityAdminApi.getDashboard(), []);

  const [recentPage, setRecentPage] = useState(1);
  const [recentItems, setRecentItems] = useState<Array<{
    id: string;
    patientName: string;
    petName?: string | null;
    doctorName: string;
    doctorPracticeType?: string;
    appointmentDate: string;
    startTime: string;
    status: string;
  }> | null>(null);
  const [recentTotal, setRecentTotal] = useState(0);
  const [recentTotalPages, setRecentTotalPages] = useState(1);
  const [recentLoading, setRecentLoading] = useState(false);
  const [recentError, setRecentError] = useState<string | null>(null);
  const [recentRetryTick, setRecentRetryTick] = useState(0);

  const facilityId = data?.facility?.id;

  // Reset to page 1 when facility context changes
  useEffect(() => {
    setRecentPage(1);
  }, [facilityId]);

  useEffect(() => {
    if (!facilityId || !canQueryAppointments) return;
    let cancelled = false;
    setRecentLoading(true);
    setRecentError(null);

    facilityAdminApi
      .getAppointments({ page: recentPage, limit: RECENT_APPOINTMENTS_PAGE_SIZE })
      .then((res) => {
        if (cancelled) return;
        const rows = Array.isArray(res?.items) ? res.items : [];
        const total = Number(res?.pagination?.total ?? rows.length);
        const totalPages = Math.max(
          1,
          Number(res?.pagination?.totalPages ?? Math.ceil(total / RECENT_APPOINTMENTS_PAGE_SIZE)),
        );
        setRecentItems(rows);
        setRecentTotal(total);
        setRecentTotalPages(totalPages);
        if (recentPage > totalPages) {
          setRecentPage(totalPages);
        }
      })
      .catch((err) => {
        if (cancelled) return;
        setRecentError(err instanceof Error ? err.message : 'Unable to load appointments.');
      })
      .finally(() => {
        if (!cancelled) setRecentLoading(false);
      });

    return () => {
      cancelled = true;
    };
  }, [facilityId, canQueryAppointments, recentPage, recentRetryTick]);

  if (isLoading) return <LoadingBox text="Loading dashboard..." />;
  if (error || !data) return <ErrorBox message={error?.message} />;
  const st = data.stats || {};

  const displayedAppointments =
    canQueryAppointments && recentItems !== null ? recentItems : data.recentAppointments || [];
  const totalCount = canQueryAppointments && recentItems !== null
    ? recentTotal
    : Number(st.totalAppointments ?? displayedAppointments.length);
  const totalPages = canQueryAppointments
    ? Math.max(1, recentTotalPages)
    : 1;
  const pageStart = totalCount === 0 ? 0 : (recentPage - 1) * RECENT_APPOINTMENTS_PAGE_SIZE + 1;
  const pageEnd = Math.min(totalCount, recentPage * RECENT_APPOINTMENTS_PAGE_SIZE);
  const pageButtons = buildPageItems(recentPage, totalPages);

  const goToPage = (target: number) => {
    if (recentLoading) return;
    const clamped = Math.min(totalPages, Math.max(1, target));
    if (clamped !== recentPage) setRecentPage(clamped);
  };

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-bold text-[#191c1d]">Dashboard</h1>
        <p className="text-sm text-[#7a7583]">
          {data.facility?.name} ({data.facility?.facilityCode}) — Facility-scoped live metrics
        </p>
      </div>
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <StatCard label="Mapped Doctors" value={st.totalMappedDoctors ?? 0} icon={<Stethoscope size={18} />} />
        <StatCard label="Associated Patients" value={st.totalPatients ?? 0} icon={<Users size={18} />} />
        <StatCard label="Today's Appointments" value={st.todaysAppointments ?? 0} icon={<CalendarDays size={18} />} />
        <StatCard label="Total Appointments" value={st.totalAppointments ?? 0} icon={<CalendarDays size={18} />} />
        <StatCard label="Completed" value={st.completedAppointments ?? 0} icon={<CheckCircle2 size={18} />} tone="bg-emerald-50 text-emerald-700" />
        <StatCard label="Upcoming" value={st.upcomingAppointments ?? 0} icon={<Clock size={18} />} tone="bg-blue-50 text-blue-700" />
        <StatCard label="In Progress" value={st.inProgressAppointments ?? 0} icon={<Clock size={18} />} tone="bg-amber-50 text-amber-700" />
        <StatCard label="Cancelled" value={st.cancelledAppointments ?? 0} icon={<XCircle size={18} />} tone="bg-red-50 text-red-700" />
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
          <h2 className="text-base font-bold text-[#191c1d] mb-3">Doctor Activity</h2>
          {(data.doctorActivity || []).length === 0 ? (
            <div className="text-sm text-[#7a7583]">No doctors mapped to this facility yet.</div>
          ) : (
            <div className="divide-y divide-[#f0ecf7]">
              {(data.doctorActivity || []).map((d) => {
                const isVet = String(d.clinicalPracticeType || '').toUpperCase().includes('VET');
                return (
                  <button
                    key={d.doctorId}
                    type="button"
                    onClick={() => navigate(`/facility-admin/doctors/${d.doctorId}`)}
                    className="w-full py-3 flex items-center justify-between text-left hover:bg-[#faf8ff] px-2 rounded-lg gap-3"
                  >
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="text-sm font-semibold text-[#191c1d] truncate">{d.fullName}</span>
                        <span
                          className={`px-2 py-0.5 rounded-full text-[10px] font-semibold shrink-0 ${
                            isVet ? 'bg-teal-50 text-teal-700' : 'bg-[#f3efff] text-[#5b14b8]'
                          }`}
                        >
                          {isVet ? 'Veterinary' : 'Human'}
                        </span>
                      </div>
                      <div className="text-xs text-[#7a7583] truncate">
                        {d.specialty} • {d.providerIdentifier}
                      </div>
                    </div>
                    <div className="text-right text-xs shrink-0">
                      <div className="font-semibold text-[#5b14b8]">{d.totalAppointments} total</div>
                      <div className="text-emerald-700">{d.completedAppointments} completed</div>
                    </div>
                  </button>
                );
              })}
            </div>
          )}
        </div>

        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 flex flex-col">
          <div className="flex items-center justify-between gap-2 mb-3">
            <h2 className="text-base font-bold text-[#191c1d]">Recent Appointments</h2>
            {canQueryAppointments && totalCount > 0 && (
              <span className="text-xs font-medium text-[#7a7583] whitespace-nowrap">
                {pageStart}–{pageEnd} of {totalCount}
              </span>
            )}
          </div>

          {recentError ? (
            <div className="p-3.5 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 flex items-center justify-between gap-2">
              <div className="flex items-center gap-2 min-w-0">
                <AlertCircle size={15} className="shrink-0" />
                <span className="break-words">{recentError}</span>
              </div>
              <button
                type="button"
                onClick={() => setRecentRetryTick((t) => t + 1)}
                className="px-2.5 py-1 rounded-lg border border-red-300 bg-white text-red-700 font-semibold hover:bg-red-50 shrink-0 cursor-pointer"
              >
                Retry
              </button>
            </div>
          ) : recentLoading && recentItems === null ? (
            <div className="py-10 flex items-center justify-center gap-2 text-sm text-[#7a7583]">
              <Loader2 size={16} className="animate-spin text-[#5b14b8]" />
              Loading appointments...
            </div>
          ) : displayedAppointments.length === 0 ? (
            <div className="text-sm text-[#7a7583] py-6 text-center">
              No appointments recorded for this facility yet.
            </div>
          ) : (
            <div className={`divide-y divide-[#f0ecf7] transition-opacity ${recentLoading ? 'opacity-60 pointer-events-none' : ''}`}>
              {displayedAppointments.map((a) => {
                const isVet = String(a.doctorPracticeType || '').toUpperCase().includes('VET');
                return (
                  <div key={a.id} className="py-3 flex items-center justify-between gap-2">
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="text-sm font-semibold text-[#191c1d] truncate">
                          {a.petName ? `${a.petName} (${a.patientName})` : a.patientName}
                        </span>
                        <span
                          className={`px-2 py-0.5 rounded-full text-[10px] font-semibold shrink-0 ${
                            isVet ? 'bg-teal-50 text-teal-700' : 'bg-[#f3efff] text-[#5b14b8]'
                          }`}
                        >
                          {isVet ? 'Vet' : 'Human'}
                        </span>
                      </div>
                      <div className="text-xs text-[#7a7583] truncate">
                        {a.doctorName} • {a.appointmentDate} {a.startTime}
                      </div>
                    </div>
                    <StatusBadge status={a.status} />
                  </div>
                );
              })}
            </div>
          )}

          {canQueryAppointments && totalCount > 0 && totalPages > 1 && (
            <div className="mt-4 pt-3 border-t border-[#f0ecf7] flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div className="text-xs text-[#7a7583] flex items-center gap-2">
                {recentLoading && <Loader2 size={13} className="animate-spin text-[#5b14b8]" />}
                <span>
                  Page <span className="font-semibold text-[#191c1d]">{recentPage}</span> of{' '}
                  <span className="font-semibold text-[#191c1d]">{totalPages}</span>
                </span>
              </div>

              <div className="flex flex-wrap items-center gap-1.5">
                <button
                  type="button"
                  disabled={recentPage <= 1 || recentLoading}
                  onClick={() => goToPage(recentPage - 1)}
                  className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-[#d6cfe3] bg-white text-xs font-medium text-[#494552] hover:bg-[#f3efff] hover:border-[#b9a0ec] hover:text-[#5b14b8] disabled:opacity-45 disabled:pointer-events-none cursor-pointer transition-colors"
                >
                  <ChevronLeft size={14} />
                  Previous
                </button>

                {pageButtons.map((item, idx) =>
                  item === 'ellipsis' ? (
                    <span
                      key={`ellipsis-${idx}`}
                      className="px-1.5 text-xs text-[#7a7583] select-none"
                    >
                      …
                    </span>
                  ) : (
                    <button
                      key={item}
                      type="button"
                      disabled={recentLoading}
                      onClick={() => goToPage(item)}
                      aria-current={item === recentPage ? 'page' : undefined}
                      className={`min-w-[30px] h-[30px] px-2 rounded-lg text-xs font-semibold transition-colors cursor-pointer disabled:pointer-events-none ${
                        item === recentPage
                          ? 'bg-[#5b14b8] text-white border border-[#5b14b8] shadow-sm'
                          : 'bg-white text-[#494552] border border-[#d6cfe3] hover:bg-[#f3efff] hover:border-[#b9a0ec] hover:text-[#5b14b8]'
                      }`}
                    >
                      {item}
                    </button>
                  ),
                )}

                <button
                  type="button"
                  disabled={recentPage >= totalPages || recentLoading}
                  onClick={() => goToPage(recentPage + 1)}
                  className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-[#d6cfe3] bg-white text-xs font-medium text-[#494552] hover:bg-[#f3efff] hover:border-[#b9a0ec] hover:text-[#5b14b8] disabled:opacity-45 disabled:pointer-events-none cursor-pointer transition-colors"
                >
                  Next
                  <ChevronRight size={14} />
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};

// 2. Doctor Management List
export const FacilityAdminDoctorsPage: React.FC = () => {
  const navigate = useNavigate();
  const [search, setSearch] = useState('');
  const { data = [], isLoading, error } = useFacilityAdminQuery(
    () => facilityAdminApi.getDoctors(search),
    [search],
  );
  return (
    <div className="space-y-5">
      <div className="flex flex-col sm:flex-row sm:items-end justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2.5">
            <h1 className="text-2xl font-bold tracking-tight text-[#191c1d]">
              Doctor Management
            </h1>
            {!isLoading && !error && (
              <span className="inline-flex items-center px-2.5 py-0.5 rounded-full bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] text-xs font-semibold">
                {data.length} {data.length === 1 ? 'Doctor' : 'Doctors'}
              </span>
            )}
          </div>
          <p className="text-sm text-[#7a7583] mt-0.5">
            Doctors mapped to your facility and their read-only schedules
          </p>
        </div>
        <div className="relative w-full sm:w-80">
          <Search size={16} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-[#7a7583]" />
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search by name, specialty, ID or license..."
            className="w-full pl-10 pr-3.5 py-2.5 rounded-xl border border-[#ddd7e8] text-sm bg-white shadow-[0_1px_2px_rgba(25,28,29,0.04)] placeholder:text-[#9690a0] focus:outline-none focus:border-[#5b14b8] focus:ring-2 focus:ring-[#5b14b8]/10 transition"
          />
        </div>
      </div>

      {isLoading ? (
        <LoadingBox text="Loading mapped doctors..." />
      ) : error ? (
        <ErrorBox message={error?.message} />
      ) : data.length === 0 ? (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-10 text-center space-y-2 shadow-[0_1px_3px_rgba(25,28,29,0.03)]">
          <div className="mx-auto w-11 h-11 rounded-2xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center">
            <Stethoscope size={20} />
          </div>
          <p className="text-sm font-semibold text-[#191c1d]">No mapped doctors found</p>
          <p className="text-xs text-[#7a7583]">
            {search.trim()
              ? 'Try adjusting your search query.'
              : 'Doctors assigned to this facility will appear here.'}
          </p>
        </div>
      ) : (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.04)] overflow-x-auto">
          <table className="w-full text-sm min-w-[820px]">
            <thead className="bg-[#f9f7fc] border-b border-[#ebe6f4] text-[#60596c] text-[11px] font-semibold uppercase tracking-wider">
              <tr>
                <th className="px-5 py-3.5 text-left">Doctor</th>
                <th className="px-4 py-3.5 text-left">Specialty</th>
                <th className="px-4 py-3.5 text-left">License</th>
                <th className="px-4 py-3.5 text-left">Contact</th>
                <th className="px-4 py-3.5 text-left">Status</th>
                <th className="px-4 py-3.5 text-right">Patients</th>
                <th className="px-4 py-3.5 text-right">Appts / Done</th>
                <th className="px-5 py-3.5 text-right">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#f1edf7]">
              {data.map((d) => (
                <tr
                  key={d.id}
                  className="group hover:bg-[#faf8ff] transition-colors"
                >
                  <td className="px-5 py-3.5">
                    <div className="flex items-center gap-3.5">
                      <ProfileAvatar src={d.profilePhotoUrl} name={d.fullName} size="sm" />
                      <div className="min-w-0 max-w-[220px]">
                        <div className="font-semibold text-[#191c1d] truncate group-hover:text-[#5b14b8] transition-colors">
                          {d.fullName}
                        </div>
                        <div className="mt-0.5 inline-flex items-center px-1.5 py-0.5 rounded bg-[#f4f1f9] text-[10.5px] font-mono font-medium text-[#60596c]">
                          {d.providerIdentifier || '—'}
                        </div>
                      </div>
                    </div>
                  </td>
                  <td className="px-4 py-3.5">
                    <div className="font-medium text-[#24212b] leading-snug">
                      {d.specialty || '—'}
                    </div>
                    {d.subSpecialty && (
                      <div className="text-xs text-[#7a7583] mt-0.5 leading-snug">
                        {d.subSpecialty}
                      </div>
                    )}
                  </td>
                  <td className="px-4 py-3.5">
                    <span className="inline-flex items-center px-2 py-0.5 rounded-md bg-slate-50 border border-slate-200/80 font-mono text-[11.5px] text-[#3a3542]">
                      {d.licenseNumber || '—'}
                    </span>
                  </td>
                  <td className="px-4 py-3.5 text-xs space-y-1">
                    <div className="flex items-center gap-1.5 text-[#24212b]">
                      <Mail size={12} className="text-[#8a8298] shrink-0" />
                      <span className="truncate max-w-[200px]">{d.email || '—'}</span>
                    </div>
                    <div className="flex items-center gap-1.5 text-[#7a7583]">
                      <Phone size={12} className="text-[#8a8298] shrink-0" />
                      <span>{d.phone || '—'}</span>
                    </div>
                  </td>
                  <td className="px-4 py-3.5">
                    <StatusBadge status={d.verificationStatus} />
                  </td>
                  <td className="px-4 py-3.5 text-right tabular-nums">
                    <span className="font-bold text-[#191c1d]">
                      {d.stats?.patientsAttended ?? 0}
                    </span>
                  </td>
                  <td className="px-4 py-3.5 text-right tabular-nums whitespace-nowrap">
                    <span className="text-xs font-bold text-[#191c1d]">
                      {d.stats?.totalAppointments ?? 0}
                    </span>
                    <span className="mx-1 text-[#b7b0c4]">/</span>
                    <span className="inline-flex items-center px-1.5 py-0.5 rounded-md bg-emerald-50 text-emerald-700 text-[11px] font-semibold">
                      {d.stats?.completedConsultations ?? 0}
                    </span>
                  </td>
                  <td className="px-5 py-3.5 text-right">
                    <button
                      type="button"
                      onClick={() => navigate(`/facility-admin/doctors/${d.id}`)}
                      className="inline-flex items-center gap-1 px-3 py-1.5 rounded-xl bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] text-xs font-semibold hover:bg-[#5b14b8] hover:text-white hover:border-[#5b14b8] transition-all whitespace-nowrap"
                    >
                      <span>View & Schedule</span>
                      <ChevronRight size={13} />
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
};

// 3. Doctor Detail + Integrated Read-Only Schedule (Day / Week / Month)
export const FacilityAdminDoctorDetailPage: React.FC = () => {
  const { doctorId } = useParams();
  const navigate = useNavigate();
  const [tab, setTab] = useState<'profile' | 'schedule'>('profile');
  const [view, setView] = useState<'day' | 'week' | 'month'>('week');
  const [date, setDate] = useState(() => new Date().toISOString().split('T')[0]);
  const [slotPage, setSlotPage] = useState(1);
  const SLOTS_PER_PAGE = 10;

  useEffect(() => {
    setSlotPage(1);
  }, [view, date, doctorId]);

  const { data: doc, isLoading, error } = useFacilityAdminQuery(
    () => facilityAdminApi.getDoctorDetail(doctorId!),
    [doctorId],
    { enabled: Boolean(doctorId) },
  );
  const { data: sched, isLoading: schedLoading } = useFacilityAdminQuery(
    () => facilityAdminApi.getDoctorSchedule(doctorId!, view, date),
    [doctorId, view, date],
    { enabled: Boolean(doctorId) },
  );

  if (isLoading) return <LoadingBox text="Loading doctor profile..." />;
  if (error || !doc) return <ErrorBox message={error?.message} />;

  const allSlots = sched?.slots || [];
  const totalSlotPages = Math.max(1, Math.ceil(allSlots.length / SLOTS_PER_PAGE));
  const safeSlotPage = Math.min(slotPage, totalSlotPages);
  const pagedSlots = allSlots.slice(
    (safeSlotPage - 1) * SLOTS_PER_PAGE,
    safeSlotPage * SLOTS_PER_PAGE,
  );

  return (
    <div className="space-y-5">
      <button
        type="button"
        onClick={() => navigate('/facility-admin/doctors')}
        className="inline-flex items-center gap-1.5 text-sm text-[#5b14b8] font-semibold hover:text-[#430d8a] transition-colors"
      >
        <ArrowLeft size={16} /> Back to Doctor Management
      </button>

      {/* Doctor Profile Hero Header */}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_4px_rgba(25,28,29,0.04)] overflow-hidden">
        <div className="h-2 bg-gradient-to-r from-[#5b14b8] via-[#7c3aed] to-[#a78bfa]" />
        <div className="p-5 sm:p-6 bg-gradient-to-br from-[#faf8ff] via-white to-white flex flex-col lg:flex-row lg:items-center justify-between gap-5">
          <div className="flex flex-col sm:flex-row sm:items-center gap-4 sm:gap-5 min-w-0">
            <ProfileAvatar src={doc.profilePhotoUrl} name={doc.fullName} size="xl" />
            <div className="min-w-0 space-y-1.5">
              <div className="flex flex-wrap items-center gap-2.5">
                <h1 className="text-xl sm:text-2xl font-bold tracking-tight text-[#191c1d] break-words">
                  {doc.fullName}
                </h1>
                <StatusBadge status={doc.verificationStatus} />
              </div>

              <div className="flex flex-wrap items-center gap-2 text-sm text-[#494552]">
                <span className="inline-flex items-center gap-1.5 font-semibold text-[#5b14b8]">
                  <Stethoscope size={14} />
                  {doc.specialty}
                  {doc.subSpecialty ? ` • ${doc.subSpecialty}` : ''}
                </span>
                {doc.providerIdentifier && (
                  <span className="inline-flex items-center px-2 py-0.5 rounded-md bg-[#f4f1f9] border border-[#e5dafc] font-mono text-[11px] font-semibold text-[#494552]">
                    {doc.providerIdentifier}
                  </span>
                )}
              </div>

              <div className="flex flex-wrap items-center gap-x-4 gap-y-1.5 text-xs text-[#60596c] pt-0.5">
                <span className="inline-flex items-center gap-1.5">
                  <ShieldCheck size={13} className="text-[#5b14b8]/75 shrink-0" />
                  License:{' '}
                  <strong className="font-mono text-[#24212b]">
                    {doc.licenseNumber || '—'}
                  </strong>
                </span>
                {doc.facility?.name && (
                  <span className="inline-flex items-center gap-1.5">
                    <Building2 size={13} className="text-[#5b14b8]/75 shrink-0" />
                    <span className="font-medium text-[#24212b]">{doc.facility.name}</span>
                    {doc.assignmentType && (
                      <span className="px-1.5 py-0.5 rounded bg-[#f3efff] text-[#5b14b8] text-[10px] font-semibold uppercase tracking-wide">
                        {doc.assignmentType}
                      </span>
                    )}
                  </span>
                )}
              </div>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2 shrink-0">
            <div className="px-3.5 py-2 rounded-xl bg-white border border-[#e8e4ef] text-xs">
              <div className="text-[10px] font-semibold uppercase tracking-wider text-[#7a7583]">
                Experience
              </div>
              <div className="font-bold text-[#191c1d] mt-0.5">
                {doc.yearsOfExperience ?? 0} Years
              </div>
            </div>
            {doc.department && (
              <div className="px-3.5 py-2 rounded-xl bg-white border border-[#e8e4ef] text-xs">
                <div className="text-[10px] font-semibold uppercase tracking-wider text-[#7a7583]">
                  Department
                </div>
                <div className="font-bold text-[#191c1d] mt-0.5">
                  {doc.department}
                </div>
              </div>
            )}
          </div>
        </div>
      </div>

      {/* Dashboard Statistics */}
      <div className="grid grid-cols-2 md:grid-cols-3 lg:grid-cols-5 gap-3">
        <StatCard label="Patients Attended" value={doc.stats?.patientsAttended ?? 0} icon={<Users size={16} />} />
        <StatCard label="Total Appts" value={doc.stats?.totalAppointments ?? 0} icon={<CalendarDays size={16} />} />
        <StatCard label="Completed" value={doc.stats?.completedAppointments ?? 0} icon={<CheckCircle2 size={16} />} tone="bg-emerald-50 text-emerald-700" />
        <StatCard label="Upcoming" value={doc.stats?.upcomingAppointments ?? 0} icon={<Clock size={16} />} tone="bg-blue-50 text-blue-700" />
        <StatCard label="Cancelled" value={doc.stats?.cancelledAppointments ?? 0} icon={<XCircle size={16} />} tone="bg-red-50 text-red-700" />
      </div>

      {/* Tabs */}
      <div className="flex gap-1 border-b border-[#e8e4ef]">
        {([
          { id: 'profile' as const, label: 'Profile & History', icon: FileText },
          { id: 'schedule' as const, label: 'Schedule', icon: CalendarDays },
        ]).map((t) => {
          const Icon = t.icon;
          const active = tab === t.id;
          return (
            <button
              key={t.id}
              type="button"
              onClick={() => setTab(t.id)}
              className={`inline-flex items-center gap-2 px-4 py-2.5 text-sm font-semibold border-b-2 transition-colors ${
                active
                  ? 'border-[#5b14b8] text-[#5b14b8]'
                  : 'border-transparent text-[#7a7583] hover:text-[#24212b]'
              }`}
            >
              <Icon size={15} />
              <span>{t.label}</span>
            </button>
          );
        })}
      </div>

      {tab === 'profile' ? (
        <div className="space-y-5">
          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] p-5 sm:p-6 space-y-5">
            <div className="flex items-center gap-2.5 pb-3 border-b border-[#f1edf7]">
              <span className="w-8 h-8 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
                <Award size={16} />
              </span>
              <div>
                <h2 className="text-sm font-bold text-[#191c1d]">
                  Professional & Contact Details
                </h2>
                <p className="text-xs text-[#7a7583]">
                  Credentials and facility contact information on file
                </p>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-x-6 gap-y-5 text-sm">
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
                  <ShieldCheck size={12} className="text-[#5b14b8]/70" /> License
                </div>
                <div className="mt-1 font-mono font-semibold text-[#191c1d] break-words">
                  {doc.licenseNumber || '—'}
                </div>
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
                  <Building2 size={12} className="text-[#5b14b8]/70" /> Issuing Body
                </div>
                <div className="mt-1 font-semibold text-[#191c1d] break-words">
                  {doc.issuingBody || '—'}
                </div>
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
                  <Calendar size={12} className="text-[#5b14b8]/70" /> License Expiry
                </div>
                <div className="mt-1 font-semibold text-[#191c1d]">
                  {doc.licenseExpiryDate || '—'}
                </div>
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
                  <Mail size={12} className="text-[#5b14b8]/70" /> Email
                </div>
                <div className="mt-1 font-semibold text-[#191c1d] break-all">
                  {doc.email || '—'}
                </div>
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
                  <Phone size={12} className="text-[#5b14b8]/70" /> Phone
                </div>
                <div className="mt-1 font-semibold text-[#191c1d]">
                  {doc.phone || '—'}
                </div>
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
                  <Briefcase size={12} className="text-[#5b14b8]/70" /> Experience
                </div>
                <div className="mt-1 font-semibold text-[#191c1d]">
                  {doc.yearsOfExperience ?? 0} Years
                </div>
              </div>
            </div>
          </div>

          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] p-5 sm:p-6">
            <div className="flex flex-wrap items-center justify-between gap-2 pb-3 mb-2 border-b border-[#f1edf7]">
              <div className="flex items-center gap-2.5">
                <span className="w-8 h-8 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
                  <Clock size={16} />
                </span>
                <div>
                  <h2 className="text-sm font-bold text-[#191c1d]">Consultation History</h2>
                  <p className="text-xs text-[#7a7583]">
                    Recent consultations recorded at this facility
                  </p>
                </div>
              </div>
              {(doc.consultationHistory || []).length > 0 && (
                <span className="px-2.5 py-0.5 rounded-full bg-[#f4f1f9] text-[#494552] text-[11px] font-semibold">
                  {(doc.consultationHistory || []).length} records
                </span>
              )}
            </div>

            {(doc.consultationHistory || []).length === 0 ? (
              <div className="py-8 text-center text-sm text-[#7a7583]">
                No consultations recorded at this facility.
              </div>
            ) : (
              <div className="divide-y divide-[#f1edf7] text-sm">
                {(doc.consultationHistory || []).map((c) => (
                  <div
                    key={c.id}
                    className="py-3 px-2 -mx-2 rounded-xl hover:bg-[#faf8ff] transition-colors flex flex-col sm:flex-row sm:items-center justify-between gap-2"
                  >
                    <div className="min-w-0">
                      <div className="font-semibold text-[#191c1d] truncate">
                        {c.patientName}
                      </div>
                      <div className="text-xs text-[#7a7583] mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-0.5">
                        <span className="font-medium text-[#494552]">
                          {c.appointmentDate}
                        </span>
                        <span>•</span>
                        <span className="tabular-nums">
                          {c.startTime}–{c.endTime}
                        </span>
                        {c.type && (
                          <>
                            <span>•</span>
                            <span className="px-1.5 py-0.5 rounded bg-[#f4f1f9] text-[10.5px] font-medium text-[#494552]">
                              {c.type}
                            </span>
                          </>
                        )}
                      </div>
                    </div>
                    <div className="shrink-0">
                      <StatusBadge status={c.status} />
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      ) : (
        <div className="space-y-5">
          {/* Weekly Timetable */}
          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] p-5">
            <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
              <h2 className="text-base font-bold text-[#191c1d]">Weekly Timetable</h2>
              <span className="text-xs text-[#7a7583]">
                Timezone: <strong>{sched?.timezone || 'UTC'}</strong>
              </span>
            </div>
            {(sched?.weeklyTimetable || []).length === 0 ? (
              <div className="text-xs text-[#7a7583]">No recurring weekly availability configured.</div>
            ) : (
              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 xl:grid-cols-7 gap-2.5">
                {(sched?.weeklyTimetable || []).map((day) => (
                  <div
                    key={day.dayOfWeek}
                    className={`p-3 rounded-xl border text-xs ${
                      day.isAvailable
                        ? 'bg-[#faf8ff] border-[#e5dafc]'
                        : 'bg-slate-50 border-[#e8e4ef] text-[#7a7583]'
                    }`}
                  >
                    <div className="flex items-center justify-between mb-1.5">
                      <span className="font-bold text-[#191c1d]">{day.dayName}</span>
                      <span
                        className={`px-1.5 py-0.5 rounded text-[10px] font-semibold ${
                          day.isAvailable
                            ? 'bg-emerald-50 text-emerald-700'
                            : 'bg-slate-200 text-slate-600'
                        }`}
                      >
                        {day.isAvailable ? 'Open' : 'Off'}
                      </span>
                    </div>
                    {day.isAvailable ? (
                      <div className="space-y-1.5">
                        {day.periods.map((p) => (
                          <div key={p.id} className="bg-white rounded-lg p-1.5 border border-[#e8e4ef]">
                            <div className="font-semibold text-[#5b14b8]">
                              {p.startTime} – {p.endTime}
                            </div>
                            <div className="text-[10px] text-[#7a7583]">{p.sessionType}</div>
                            {p.breakStart && p.breakEnd && (
                              <div className="text-[10px] text-amber-700">
                                Break: {p.breakStart}–{p.breakEnd}
                              </div>
                            )}
                          </div>
                        ))}
                      </div>
                    ) : (
                      <div className="text-[11px] italic">Unavailable</div>
                    )}
                  </div>
                ))}
              </div>
            )}
          </div>

          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] p-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="inline-flex rounded-xl border border-[#e8e4ef] overflow-hidden">
                {(['day', 'week', 'month'] as const).map((v) => (
                  <button
                    key={v}
                    type="button"
                    onClick={() => setView(v)}
                    className={`px-4 py-1.5 text-xs font-semibold capitalize transition-colors ${
                      view === v ? 'bg-[#5b14b8] text-white' : 'bg-white text-[#494552] hover:bg-[#faf8ff]'
                    }`}
                  >
                    {v}
                  </button>
                ))}
              </div>
              <input
                type="date"
                value={date}
                onChange={(e) => setDate(e.target.value)}
                className="px-3 py-1.5 rounded-xl border border-[#cbc4d4] text-sm focus:outline-none focus:border-[#5b14b8]"
              />
            </div>
            {schedLoading ? (
              <LoadingBox text="Loading schedule..." />
            ) : (
              <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
                <div>
                  <h3 className="text-sm font-bold mb-2">
                    Consultation Slots ({sched?.rangeStart} to {sched?.rangeEnd}) — {allSlots.length} total
                  </h3>
                  {allSlots.length === 0 ? (
                    <div className="text-xs text-[#7a7583]">No schedule slots in this range.</div>
                  ) : (
                    <>
                      <div className="space-y-2">
                        {pagedSlots.map((s) => (
                          <div key={s.id} className="p-2.5 rounded-xl border border-[#e8e4ef] hover:bg-[#faf8ff] transition-colors flex items-center justify-between text-xs">
                            <div>
                              <div className="font-semibold text-[#191c1d]">
                                {s.slotDate ? `${s.slotDate} • ` : ''}{s.startTime} – {s.endTime}
                              </div>
                              <div className="text-[#7a7583]">
                                {s.slotMode || 'FIXED_SLOT'} • {s.bookedCount ?? 0}/{s.maxCapacity ?? 1} booked
                              </div>
                            </div>
                            <StatusBadge status={s.status} />
                          </div>
                        ))}
                      </div>
                      <div className="mt-3 flex items-center justify-between text-xs text-[#7a7583]">
                        <span>
                          Page {safeSlotPage} of {totalSlotPages} ({allSlots.length} records, 10/page)
                        </span>
                        <div className="flex gap-2">
                          <button
                            type="button"
                            disabled={safeSlotPage <= 1}
                            onClick={() => setSlotPage((p) => Math.max(1, p - 1))}
                            className="px-3 py-1 rounded border border-[#e8e4ef] disabled:opacity-50 hover:bg-[#faf8ff]"
                          >
                            Prev
                          </button>
                          <button
                            type="button"
                            disabled={safeSlotPage >= totalSlotPages}
                            onClick={() => setSlotPage((p) => Math.min(totalSlotPages, p + 1))}
                            className="px-3 py-1 rounded border border-[#e8e4ef] disabled:opacity-50 hover:bg-[#faf8ff]"
                          >
                            Next
                          </button>
                        </div>
                      </div>
                    </>
                  )}
                  {(sched?.unavailablePeriods || []).length > 0 && (
                    <div className="mt-4">
                      <h4 className="text-xs font-bold uppercase text-[#7a7583] mb-2">Unavailable Periods</h4>
                      <div className="space-y-1.5">
                        {(sched?.unavailablePeriods || []).map((u) => (
                          <div key={u.id} className="p-2 rounded-lg bg-amber-50 border border-amber-200 text-xs text-amber-800">
                            <strong>{u.label}</strong>: {String(u.start).slice(0, 10)} – {String(u.end).slice(0, 10)}
                            {u.reason ? ` (${u.reason})` : ''}
                          </div>
                        ))}
                      </div>
                    </div>
                  )}
                </div>
                <div>
                  <h3 className="text-sm font-bold mb-2">Booked Appointments</h3>
                  {(sched?.appointments || []).length === 0 ? (
                    <div className="text-xs text-[#7a7583]">No appointments in this range.</div>
                  ) : (
                    <div className="space-y-2">
                      {(sched?.appointments || []).map((a) => (
                        <div key={a.id} className="p-2.5 rounded-xl border border-[#e8e4ef] hover:bg-[#faf8ff] transition-colors flex items-center justify-between text-xs">
                          <div>
                            <div className="font-semibold text-[#191c1d]">{a.patientName}</div>
                            <div className="text-[#7a7583]">{a.appointmentDate} {a.startTime}–{a.endTime} • {a.type}</div>
                          </div>
                          <StatusBadge status={a.status} />
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
};

// 4. Appointments Module
export const FacilityAdminAppointmentsPage: React.FC = () => {
  const [doctorId, setDoctorId] = useState('');
  const [status, setStatus] = useState('ALL');
  const [startDate, setStartDate] = useState('');
  const [endDate, setEndDate] = useState('');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);

  const { data: doctors = [] } = useFacilityAdminQuery(() => facilityAdminApi.getDoctors(), []);
  const { data, isLoading, error } = useFacilityAdminQuery(
    () =>
      facilityAdminApi.getAppointments({
        doctorId,
        status,
        startDate,
        endDate,
        search,
        page,
        limit: 20,
      }),
    [doctorId, status, startDate, endDate, search, page],
  );

  const st = data?.stats || {};
  return (
    <div className="space-y-5">
      <div>
        <h1 className="text-2xl font-bold text-[#191c1d]">Appointments</h1>
        <p className="text-sm text-[#7a7583]">Facility-wide appointments across all mapped doctors</p>
      </div>
      <div className="grid grid-cols-2 lg:grid-cols-6 gap-3">
        <StatCard label="Total" value={st.totalAppointments ?? 0} icon={<CalendarDays size={16} />} />
        <StatCard label="Today" value={st.todaysAppointments ?? 0} icon={<CalendarDays size={16} />} />
        <StatCard label="Upcoming" value={st.upcomingAppointments ?? 0} icon={<Clock size={16} />} tone="bg-blue-50 text-blue-700" />
        <StatCard label="Completed" value={st.completedAppointments ?? 0} icon={<CheckCircle2 size={16} />} tone="bg-emerald-50 text-emerald-700" />
        <StatCard label="Cancelled" value={st.cancelledAppointments ?? 0} icon={<XCircle size={16} />} tone="bg-red-50 text-red-700" />
        <StatCard label="No-show" value={st.noShowAppointments ?? 0} icon={<AlertCircle size={16} />} tone="bg-amber-50 text-amber-700" />
      </div>

      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-4 grid grid-cols-1 md:grid-cols-5 gap-3">
        <input
          type="text"
          value={search}
          onChange={(e) => { setSearch(e.target.value); setPage(1); }}
          placeholder="Search patient / doctor / ID"
          className="px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm"
        />
        <select
          value={doctorId}
          onChange={(e) => { setDoctorId(e.target.value); setPage(1); }}
          className="px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm bg-white"
        >
          <option value="">All Doctors</option>
          {doctors.map((d) => <option key={d.id} value={d.id}>{d.fullName}</option>)}
        </select>
        <select
          value={status}
          onChange={(e) => { setStatus(e.target.value); setPage(1); }}
          className="px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm bg-white"
        >
          <option value="ALL">All Statuses</option>
          <option value="CONFIRMED">Confirmed</option>
          <option value="PENDING">Pending</option>
          <option value="COMPLETED">Completed</option>
          <option value="CANCELLED">Cancelled</option>
          <option value="NO_SHOW">No-show</option>
        </select>
        <input type="date" value={startDate} onChange={(e) => { setStartDate(e.target.value); setPage(1); }} className="px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm" />
        <input type="date" value={endDate} onChange={(e) => { setEndDate(e.target.value); setPage(1); }} className="px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm" />
      </div>

      {isLoading ? (
        <LoadingBox text="Loading appointments..." />
      ) : error ? (
        <ErrorBox message={error?.message} />
      ) : !data || data.items.length === 0 ? (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-8 text-center text-sm text-[#7a7583]">
          No appointments match the selected filters.
        </div>
      ) : (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-[#faf8ff] text-[#494552] text-xs uppercase">
              <tr>
                <th className="px-4 py-3 text-left">Patient</th>
                <th className="px-4 py-3 text-left">Doctor</th>
                <th className="px-4 py-3 text-left">Specialty</th>
                <th className="px-4 py-3 text-left">Date / Time</th>
                <th className="px-4 py-3 text-left">Type</th>
                <th className="px-4 py-3 text-left">Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#f0ecf7]">
              {data.items.map((a) => (
                <tr key={a.id} className="hover:bg-[#faf8ff]">
                  <td className="px-4 py-3">
                    <div className="font-semibold text-[#191c1d]">{a.patientName}</div>
                    <div className="text-xs text-[#7a7583] font-mono">{String(a.patientId || '').slice(0, 8)}</div>
                  </td>
                  <td className="px-4 py-3">
                    <div className="font-semibold text-[#191c1d]">{a.doctorName}</div>
                    <div className="text-xs text-[#7a7583]">{a.doctorIdentifier}</div>
                  </td>
                  <td className="px-4 py-3 text-xs">{a.doctorSpecialty}</td>
                  <td className="px-4 py-3 text-xs">{a.appointmentDate} • {a.startTime}</td>
                  <td className="px-4 py-3 text-xs">{a.type}</td>
                  <td className="px-4 py-3"><StatusBadge status={a.status} /></td>
                </tr>
              ))}
            </tbody>
          </table>
          <div className="px-4 py-3 border-t border-[#f0ecf7] flex items-center justify-between text-xs text-[#7a7583]">
            <span>Page {data.pagination.page} of {data.pagination.totalPages} ({data.pagination.total} total)</span>
            <div className="flex gap-2">
              <button disabled={page <= 1} onClick={() => setPage((p) => p - 1)} className="px-3 py-1 rounded border border-[#e8e4ef] disabled:opacity-50">Prev</button>
              <button disabled={page >= data.pagination.totalPages} onClick={() => setPage((p) => p + 1)} className="px-3 py-1 rounded border border-[#e8e4ef] disabled:opacity-50">Next</button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

// 5A. Complete Patient / Family Member / Pet Profile Page
export const FacilityAdminPatientProfilePage: React.FC = () => {
  const { subjectType: rawType, patientId } = useParams();
  const navigate = useNavigate();
  const subjectType: SubjectType =
    rawType === 'FAMILY_MEMBER' || rawType === 'PET' ? rawType : 'MAIN_PATIENT';

  const { data: profile, isLoading, error } = useFacilityAdminQuery(
    () => facilityAdminApi.getPatientDetail(patientId!, subjectType),
    [patientId, subjectType],
    { enabled: Boolean(patientId) },
  );

  if (isLoading) return <LoadingBox text="Loading profile..." />;
  if (error || !profile) return <ErrorBox message={error?.message} />;

  const ageStr =
    profile.entityType === 'PET' && profile.age !== null && profile.age !== undefined
      ? `${profile.age} yrs`
      : calcAge(profile.dateOfBirth);

  return (
    <div className="space-y-5">
      <button
        type="button"
        onClick={() => navigate('/facility-admin/patients')}
        className="inline-flex items-center gap-1.5 text-sm text-[#5b14b8] font-medium"
      >
        <ArrowLeft size={16} /> Back to Patient Details
      </button>

      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div className="flex items-center gap-4 min-w-0">
          <ProfileAvatar src={profile.photoUrl} name={profile.fullName} size="lg" />
          <div className="min-w-0 space-y-1">
            <div className="flex flex-wrap items-center gap-2">
              <h1 className="text-xl font-bold text-[#191c1d] truncate">{profile.fullName}</h1>
              <RelationshipBadge label={profile.relationshipLabel} type={profile.entityType} />
            </div>
            <div className="text-xs text-[#7a7583]">
              ID: <span className="font-mono">{profile.patientNumber || profile.id}</span>
              {profile.relationship && profile.entityType === 'FAMILY_MEMBER'
                ? ` • Relationship: ${profile.relationship}`
                : ''}
            </div>
            {profile.mainPatient && profile.entityType !== 'MAIN_PATIENT' && (
              <button
                type="button"
                onClick={() =>
                  navigate(`/facility-admin/patients/MAIN_PATIENT/${profile.mainPatient!.id}`)
                }
                className="text-xs font-semibold text-[#5b14b8] hover:underline"
              >
                View Main Patient: {profile.mainPatient.fullName}
              </button>
            )}
          </div>
        </div>
        <button
          type="button"
          onClick={() =>
            navigate('/facility-admin/patients/health-records', {
              state: {
                preselectedSubject: {
                  subjectType: profile.entityType,
                  id: profile.id,
                  displayName: profile.fullName,
                  relationshipLabel: profile.relationshipLabel,
                  identifier: profile.patientNumber || profile.id.slice(0, 8),
                  mainPatientId: profile.mainPatient?.id || profile.id,
                  mainPatientName: profile.mainPatient?.fullName || profile.fullName,
                  photoUrl: profile.photoUrl || null,
                  key: `${profile.entityType}:${profile.id}`,
                },
              },
            })
          }
          className="px-4 py-2 rounded-xl bg-[#f3efff] text-[#5b14b8] text-xs font-semibold hover:bg-[#e5dafc] shrink-0"
        >
          View Health Records
        </button>
      </div>

      {/* Profile Details Grid */}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4 text-sm">
        {profile.entityType === 'PET' ? (
          <>
            <div><div className="text-xs text-[#7a7583]">Species</div><div className="font-semibold">{profile.species || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Breed</div><div className="font-semibold">{profile.breed || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Gender</div><div className="font-semibold">{profile.gender || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Date of Birth / Age</div><div className="font-semibold">{profile.dateOfBirth || '—'}{ageStr ? ` (${ageStr})` : ''}</div></div>
            <div><div className="text-xs text-[#7a7583]">Weight</div><div className="font-semibold">{profile.weight != null ? `${profile.weight} kg` : '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Microchip ID</div><div className="font-semibold font-mono text-xs">{profile.microchipId || '—'}</div></div>
            <div className="sm:col-span-2 lg:col-span-3"><div className="text-xs text-[#7a7583]">Owner / Main Patient</div><div className="font-semibold">{profile.mainPatient?.fullName || '—'}</div></div>
            {profile.notes && <div className="sm:col-span-2 lg:col-span-3"><div className="text-xs text-[#7a7583]">Notes</div><div className="text-xs">{profile.notes}</div></div>}
          </>
        ) : profile.entityType === 'FAMILY_MEMBER' ? (
          <>
            <div><div className="text-xs text-[#7a7583]">Relationship</div><div className="font-semibold">{profile.relationship || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Date of Birth / Age</div><div className="font-semibold">{profile.dateOfBirth || '—'}{ageStr ? ` (${ageStr})` : ''}</div></div>
            <div><div className="text-xs text-[#7a7583]">Phone</div><div className="font-semibold">{profile.phone || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Status</div><div className="font-semibold">{profile.status || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Main Patient</div><div className="font-semibold">{profile.mainPatient?.fullName || '—'}</div></div>
            {profile.notes && <div className="sm:col-span-2 lg:col-span-3"><div className="text-xs text-[#7a7583]">Notes</div><div className="text-xs">{profile.notes}</div></div>}
          </>
        ) : (
          <>
            <div><div className="text-xs text-[#7a7583]">Date of Birth / Age</div><div className="font-semibold">{profile.dateOfBirth || '—'}{ageStr ? ` (${ageStr})` : ''}</div></div>
            <div><div className="text-xs text-[#7a7583]">Gender</div><div className="font-semibold">{profile.gender || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Blood Group</div><div className="font-semibold">{profile.bloodGroup || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Email</div><div className="font-semibold break-all">{profile.email || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Phone</div><div className="font-semibold">{profile.phone || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Height / Weight</div><div className="font-semibold">{profile.heightCm ? `${profile.heightCm} cm` : '—'} / {profile.weightKg ? `${profile.weightKg} kg` : '—'}</div></div>
            <div className="sm:col-span-2 lg:col-span-3"><div className="text-xs text-[#7a7583]">Address</div><div className="font-semibold">{profile.address || '—'}</div></div>
            {(profile.knownAllergies || []).length > 0 && (
              <div className="sm:col-span-2 lg:col-span-3"><div className="text-xs text-[#7a7583]">Known Allergies</div><div className="text-xs font-medium">{profile.knownAllergies!.join(', ')}</div></div>
            )}
            {(profile.chronicConditions || []).length > 0 && (
              <div className="sm:col-span-2 lg:col-span-3"><div className="text-xs text-[#7a7583]">Chronic Conditions</div><div className="text-xs font-medium">{profile.chronicConditions!.join(', ')}</div></div>
            )}
          </>
        )}
      </div>

      {/* Associated Family Members & Pets on Main Patient Profile */}
      {profile.entityType === 'MAIN_PATIENT' && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
          <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
            <h2 className="text-base font-bold text-[#191c1d] mb-3">
              Family Members ({(profile.familyMembers || []).length})
            </h2>
            {(profile.familyMembers || []).length === 0 ? (
              <div className="text-xs text-[#7a7583]">No family members registered.</div>
            ) : (
              <div className="space-y-2.5">
                {(profile.familyMembers || []).map((fm) => (
                  <div key={fm.id} className="p-3 rounded-xl border border-[#e8e4ef] flex items-center justify-between gap-3">
                    <div className="flex items-center gap-3 min-w-0">
                      <ProfileAvatar src={fm.photoUrl} name={fm.fullName} size="sm" />
                      <div className="min-w-0">
                        <div className="text-sm font-semibold text-[#191c1d] truncate">{fm.fullName}</div>
                        <div className="text-xs text-[#7a7583]">{fm.relationship} • {fm.phone || '—'}</div>
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => navigate(`/facility-admin/patients/FAMILY_MEMBER/${fm.id}`)}
                      className="px-3 py-1.5 rounded-lg bg-[#f3efff] text-[#5b14b8] text-xs font-semibold shrink-0"
                    >
                      View Profile
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>

          <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
            <h2 className="text-base font-bold text-[#191c1d] mb-3">
              Pets ({(profile.pets || []).length})
            </h2>
            {(profile.pets || []).length === 0 ? (
              <div className="text-xs text-[#7a7583]">No pets registered.</div>
            ) : (
              <div className="space-y-2.5">
                {(profile.pets || []).map((pt) => (
                  <div key={pt.id} className="p-3 rounded-xl border border-[#e8e4ef] flex items-center justify-between gap-3">
                    <div className="flex items-center gap-3 min-w-0">
                      <ProfileAvatar src={pt.photoUrl} name={pt.name} size="sm" />
                      <div className="min-w-0">
                        <div className="text-sm font-semibold text-[#191c1d] truncate">{pt.name}</div>
                        <div className="text-xs text-[#7a7583]">{pt.species}{pt.breed ? ` • ${pt.breed}` : ''}</div>
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => navigate(`/facility-admin/patients/PET/${pt.id}`)}
                      className="px-3 py-1.5 rounded-lg bg-teal-50 text-teal-700 text-xs font-semibold shrink-0"
                    >
                      View Profile
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      )}

      {/* Appointments */}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
        <h2 className="text-base font-bold text-[#191c1d] mb-3">
          Appointments ({(profile.appointments || []).length})
        </h2>
        {(profile.appointments || []).length === 0 ? (
          <div className="text-xs text-[#7a7583]">No appointments recorded at this facility.</div>
        ) : (
          <div className="divide-y divide-[#f0ecf7] text-sm">
            {(profile.appointments || []).map((a) => (
              <div key={a.id} className="py-2.5 flex items-center justify-between gap-2">
                <div>
                  <span className="font-semibold">{a.doctorName}</span>
                  <span className="text-xs text-[#7a7583]">
                    {a.doctorSpecialty ? ` (${a.doctorSpecialty})` : ''} • {a.appointmentDate} {a.startTime}
                  </span>
                </div>
                <StatusBadge status={a.status} />
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};

// 5B. Patients Subpages (Details with View Profile, Patient-First Health Records, Consultations, Prescriptions)
export const FacilityAdminPatientsPage: React.FC<{ section: 'details' | 'records' | 'consultations' | 'prescriptions' }> = ({ section }) => {
  const navigate = useNavigate();
  const location = useLocation();
  const [search, setSearch] = useState('');
  const [subjectSearch, setSubjectSearch] = useState('');
  const [selectedSubject, setSelectedSubject] = useState<FacilityPatientSubject | null>(() => {
    const st = location.state as { preselectedSubject?: FacilityPatientSubject } | null;
    return st?.preselectedSubject || null;
  });
  const [recordCategory, setRecordCategory] = useState<HealthRecordCategory>('ALL');
  const [recordSubcategory, setRecordSubcategory] = useState<HealthRecordSubcategory>('ALL');
  const [viewingRecordId, setViewingRecordId] = useState<string | null>(null);

  useEffect(() => {
    setRecordCategory('ALL');
    setRecordSubcategory('ALL');
    setViewingRecordId(null);
  }, [selectedSubject?.key]);

  const patientsQ = useFacilityAdminQuery(
    () => facilityAdminApi.getPatients(search),
    [search],
    { enabled: section === 'details' },
  );
  const subjectsQ = useFacilityAdminQuery(
    () => facilityAdminApi.getPatientSubjects(subjectSearch),
    [subjectSearch],
    { enabled: section === 'records' && !selectedSubject },
  );
  const recordsQ = useFacilityAdminQuery(
    () => facilityAdminApi.getHealthRecords(selectedSubject!.subjectType, selectedSubject!.id),
    [selectedSubject?.subjectType, selectedSubject?.id],
    { enabled: section === 'records' && Boolean(selectedSubject) },
  );
  const consultQ = useFacilityAdminQuery(() => facilityAdminApi.getConsultations(), [], {
    enabled: section === 'consultations',
  });
  const rxQ = useFacilityAdminQuery(() => facilityAdminApi.getPrescriptions(), [], {
    enabled: section === 'prescriptions',
  });

  if (section === 'records') {
    const subjects = subjectsQ.data || [];
    const allRecords = recordsQ.data || [];
    const categoryCounts = {
      ALL: allRecords.length,
      MEDICAL: allRecords.filter((r) => (r.category || 'MEDICAL') === 'MEDICAL').length,
      DENTAL: allRecords.filter((r) => r.category === 'DENTAL').length,
      VISION: allRecords.filter((r) => r.category === 'VISION').length,
    };
    const categoryFiltered =
      recordCategory === 'ALL'
        ? allRecords
        : allRecords.filter((r) => (r.category || 'MEDICAL') === recordCategory);
    const subcategoryCounts = {
      ALL: categoryFiltered.length,
      LAB_REPORT: categoryFiltered.filter((r) => r.subcategory === 'LAB_REPORT').length,
      PRESCRIPTION: categoryFiltered.filter((r) => r.subcategory === 'PRESCRIPTION').length,
      IMMUNIZATION: categoryFiltered.filter((r) => r.subcategory === 'IMMUNIZATION').length,
    };
    const filteredRecords =
      recordCategory === 'ALL' || recordSubcategory === 'ALL'
        ? categoryFiltered
        : categoryFiltered.filter((r) => r.subcategory === recordSubcategory);

    return (
      <div className="space-y-5">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div>
            <h1 className="text-2xl font-bold text-[#191c1d]">Health Records</h1>
            <p className="text-sm text-[#7a7583]">
              Select a patient, family member, or pet to view only their health records
            </p>
          </div>
          {selectedSubject && (
            <button
              type="button"
              onClick={() => setSelectedSubject(null)}
              className="px-4 py-2 rounded-xl border border-[#cbc4d4] bg-white text-xs font-semibold text-[#5b14b8] hover:bg-[#f3efff]"
            >
              Change Patient
            </button>
          )}
        </div>

        {!selectedSubject ? (
          <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 space-y-4">
            <div className="relative">
              <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#7a7583]" />
              <input
                type="text"
                value={subjectSearch}
                onChange={(e) => setSubjectSearch(e.target.value)}
                placeholder="Search by patient name or ID (includes main patients, family members & pets)..."
                className="w-full pl-9 pr-3 py-2.5 rounded-xl border border-[#cbc4d4] text-sm bg-white focus:outline-none focus:border-[#5b14b8]"
              />
            </div>

            {subjectsQ.isLoading ? (
              <LoadingBox text="Loading patients..." />
            ) : subjectsQ.error ? (
              <ErrorBox message={subjectsQ.error?.message} />
            ) : subjects.length === 0 ? (
              <div className="p-8 text-center text-sm text-[#7a7583]">
                No matching patients, family members, or pets found.
              </div>
            ) : (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-3 max-h-[540px] overflow-y-auto pr-1">
                {subjects.map((s) => (
                  <button
                    key={s.key}
                    type="button"
                    onClick={() => setSelectedSubject(s)}
                    className="p-3.5 rounded-xl border border-[#e8e4ef] hover:border-[#5b14b8] hover:bg-[#faf8ff] text-left flex items-center gap-3 transition-colors"
                  >
                    <ProfileAvatar src={s.photoUrl} name={s.displayName} size="sm" />
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="text-sm font-semibold text-[#191c1d] truncate">
                          {s.displayName}
                        </span>
                        <RelationshipBadge label={s.relationshipLabel} type={s.subjectType} />
                      </div>
                      <div className="text-xs text-[#7a7583] font-mono mt-0.5">
                        ID: {s.identifier}{s.species ? ` • ${s.species}` : ''}
                      </div>
                    </div>
                  </button>
                ))}
              </div>
            )}
          </div>
        ) : (
          <div className="space-y-4">
            <div className="bg-white rounded-2xl border border-[#e8e4ef] p-4 flex items-center justify-between gap-3">
              <div className="flex items-center gap-3 min-w-0">
                <ProfileAvatar src={selectedSubject.photoUrl} name={selectedSubject.displayName} size="md" />
                <div className="min-w-0">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="text-base font-bold text-[#191c1d] truncate">
                      {selectedSubject.displayName}
                    </span>
                    <RelationshipBadge
                      label={selectedSubject.relationshipLabel}
                      type={selectedSubject.subjectType}
                    />
                  </div>
                  <div className="text-xs text-[#7a7583] font-mono">
                    ID: {selectedSubject.identifier}
                  </div>
                </div>
              </div>
            </div>

            {/* Show loading or error state without fake zero counts */}
            {recordsQ.isLoading ? (
              <LoadingBox text="Loading health records..." />
            ) : recordsQ.error ? (
              <ErrorBox message={recordsQ.error?.message || 'Unable to load health records.'} />
            ) : (
              <>
                {/* Hierarchical Main Categories (only rendered after successful fetch) */}
                <div className="bg-white rounded-2xl border border-[#e8e4ef] p-3 space-y-3">
                  <div className="flex flex-wrap gap-2">
                    {(
                      [
                        { key: 'ALL', label: 'All Records', count: categoryCounts.ALL },
                        { key: 'MEDICAL', label: 'Medical Records', count: categoryCounts.MEDICAL },
                        { key: 'DENTAL', label: 'Dental Records', count: categoryCounts.DENTAL },
                        { key: 'VISION', label: 'Vision Records', count: categoryCounts.VISION },
                      ] as const
                    ).map((cat) => (
                      <button
                        key={cat.key}
                        type="button"
                        onClick={() => {
                          setRecordCategory(cat.key);
                          setRecordSubcategory('ALL');
                        }}
                        className={`px-3.5 py-2 rounded-xl text-xs font-semibold transition-colors inline-flex items-center gap-2 ${
                          recordCategory === cat.key
                            ? 'bg-[#5b14b8] text-white shadow-sm'
                            : 'bg-[#faf8ff] text-[#494552] hover:bg-[#f3efff] hover:text-[#28006d]'
                        }`}
                      >
                        <span>{cat.label}</span>
                        <span
                          className={`px-1.5 py-0.5 rounded-full text-[10px] font-bold ${
                            recordCategory === cat.key
                              ? 'bg-white/20 text-white'
                              : 'bg-[#e8e4ef] text-[#494552]'
                          }`}
                        >
                          {cat.count}
                        </span>
                      </button>
                    ))}
                  </div>

                  {/* Subcategories under Medical / Dental / Vision */}
                  {recordCategory !== 'ALL' && (
                    <div className="flex flex-wrap gap-2 pt-2 border-t border-[#f0ecf7]">
                      {(
                        [
                          { key: 'ALL', label: 'All', count: subcategoryCounts.ALL },
                          { key: 'LAB_REPORT', label: 'Lab Report', count: subcategoryCounts.LAB_REPORT },
                          { key: 'PRESCRIPTION', label: 'Prescription', count: subcategoryCounts.PRESCRIPTION },
                          { key: 'IMMUNIZATION', label: 'Immunization', count: subcategoryCounts.IMMUNIZATION },
                        ] as const
                      ).map((sub) => (
                        <button
                          key={sub.key}
                          type="button"
                          onClick={() => setRecordSubcategory(sub.key)}
                          className={`px-3 py-1.5 rounded-lg text-xs font-semibold border transition-colors inline-flex items-center gap-1.5 ${
                            recordSubcategory === sub.key
                              ? 'bg-[#f3efff] border-[#5b14b8] text-[#5b14b8]'
                              : 'bg-white border-[#e8e4ef] text-[#494552] hover:bg-[#faf8ff]'
                          }`}
                        >
                          <span>{sub.label}</span>
                          <span className="text-[10px] opacity-80">({sub.count})</span>
                        </button>
                      ))}
                    </div>
                  )}
                </div>

                {filteredRecords.length === 0 ? (
                  <div className="bg-white rounded-2xl border border-[#e8e4ef] p-8 text-center text-sm text-[#7a7583]">
                    No matching records found for {selectedSubject.displayName}.
                  </div>
                ) : (
                  <div className="bg-white rounded-2xl border border-[#e8e4ef] overflow-x-auto">
                    <table className="w-full text-sm">
                      <thead className="bg-[#faf8ff] text-[#494552] text-xs uppercase">
                        <tr>
                          <th className="px-4 py-3 text-left">Record Title</th>
                          <th className="px-4 py-3 text-left">Category</th>
                          <th className="px-4 py-3 text-left">Type / Source</th>
                          <th className="px-4 py-3 text-left">Date</th>
                          <th className="px-4 py-3 text-right">Status</th>
                          <th className="px-4 py-3 text-right">Action</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-[#f0ecf7]">
                        {filteredRecords.map((r) => (
                          <tr key={r.id} className="hover:bg-[#faf8ff]">
                            <td className="px-4 py-3 font-semibold text-[#191c1d]">{r.title}</td>
                            <td className="px-4 py-3 text-xs">
                              <span className="px-2 py-0.5 rounded-full bg-[#f3efff] text-[#5b14b8] font-semibold">
                                {r.category || 'MEDICAL'}
                              </span>
                              {r.subcategory && (
                                <span className="ml-1.5 px-2 py-0.5 rounded-full bg-slate-100 text-[#494552] font-medium">
                                  {r.subcategory === 'LAB_REPORT'
                                    ? 'Lab Report'
                                    : r.subcategory === 'PRESCRIPTION'
                                    ? 'Prescription'
                                    : 'Immunization'}
                                </span>
                              )}
                            </td>
                            <td className="px-4 py-3 text-xs text-[#7a7583]">
                              {r.recordType || '—'}
                              {r.sourceType && r.sourceType !== r.recordType ? ` • ${r.sourceType}` : ''}
                            </td>
                            <td className="px-4 py-3 text-xs text-[#7a7583]">{r.recordDate || '—'}</td>
                            <td className="px-4 py-3 text-right">
                              {r.status ? <StatusBadge status={r.status} /> : null}
                            </td>
                            <td className="px-4 py-3 text-right">
                              <button
                                type="button"
                                onClick={() => setViewingRecordId(r.id)}
                                className="px-3 py-1.5 rounded-lg bg-[#f3efff] text-[#5b14b8] text-xs font-semibold hover:bg-[#e5dafc]"
                              >
                                View
                              </button>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
                {viewingRecordId && selectedSubject && (
                  <HealthRecordDocumentModal
                    recordId={viewingRecordId}
                    subjectType={selectedSubject.subjectType}
                    subjectId={selectedSubject.id}
                    onClose={() => setViewingRecordId(null)}
                  />
                )}
              </>
            )}
          </div>
        )}
      </div>
    );
  }

  const titles = {
    details: 'Patient Details',
    consultations: 'Consultations',
    prescriptions: 'Prescriptions',
  };

  const active =
    section === 'details' ? patientsQ : section === 'consultations' ? consultQ : rxQ;
  const rows: FacilityListRow[] = active.data || [];

  return (
    <div className="space-y-5">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold text-[#191c1d]">{titles[section]}</h1>
          <p className="text-sm text-[#7a7583]">Facility-scoped records only</p>
        </div>
        {section === 'details' && (
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search patients by name or ID..."
            className="w-full sm:w-72 px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm bg-white"
          />
        )}
      </div>
      {active.isLoading ? (
        <LoadingBox />
      ) : active.error ? (
        <ErrorBox message={active.error?.message} />
      ) : rows.length === 0 ? (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-8 text-center text-sm text-[#7a7583]">
          No records found for this facility.
        </div>
      ) : section === 'details' ? (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-[#faf8ff] text-[#494552] text-xs uppercase">
              <tr>
                <th className="px-4 py-3 text-left">Patient</th>
                <th className="px-4 py-3 text-left">Demographics</th>
                <th className="px-4 py-3 text-left">Contact</th>
                <th className="px-4 py-3 text-left">Family / Pets</th>
                <th className="px-4 py-3 text-right">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#f0ecf7]">
              {rows.map((r) => (
                <tr key={r.id} className="hover:bg-[#faf8ff]">
                  <td className="px-4 py-3">
                    <div className="flex items-center gap-3">
                      <ProfileAvatar src={r.photoUrl} name={r.fullName || 'Patient'} size="sm" />
                      <div>
                        <div className="font-semibold text-[#191c1d]">{r.fullName}</div>
                        <div className="text-xs text-[#7a7583] font-mono">
                          {r.patientNumber || r.id.slice(0, 8)}
                        </div>
                      </div>
                    </div>
                  </td>
                  <td className="px-4 py-3 text-xs text-[#494552]">
                    {r.gender || '—'} • {r.dateOfBirth || '—'} • {r.bloodGroup || '—'}
                  </td>
                  <td className="px-4 py-3 text-xs text-[#7a7583]">
                    <div>{r.email || '—'}</div>
                    <div>{r.phone || '—'}</div>
                  </td>
                  <td className="px-4 py-3 text-xs">
                    <div className="flex flex-wrap gap-1.5">
                      {(r.familyMembersCount ?? 0) > 0 && (
                        <span className="px-2 py-0.5 rounded-full bg-amber-50 text-amber-800 border border-amber-200 font-semibold">
                          {r.familyMembersCount} Family
                        </span>
                      )}
                      {(r.petsCount ?? 0) > 0 && (
                        <span className="px-2 py-0.5 rounded-full bg-teal-50 text-teal-700 border border-teal-200 font-semibold">
                          {r.petsCount} Pet{(r.petsCount ?? 0) > 1 ? 's' : ''}
                        </span>
                      )}
                      {(r.familyMembersCount ?? 0) === 0 && (r.petsCount ?? 0) === 0 && (
                        <span className="text-[#7a7583]">—</span>
                      )}
                    </div>
                  </td>
                  <td className="px-4 py-3 text-right">
                    <button
                      type="button"
                      onClick={() => navigate(`/facility-admin/patients/MAIN_PATIENT/${r.id}`)}
                      className="px-3 py-1.5 rounded-lg bg-[#f3efff] text-[#5b14b8] text-xs font-semibold hover:bg-[#e5dafc]"
                    >
                      View Profile
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] overflow-x-auto">
          <table className="w-full text-sm">
            <tbody className="divide-y divide-[#f0ecf7]">
              {rows.map((r) => (
                <tr key={r.id} className="hover:bg-[#faf8ff]">
                  <td className="px-4 py-3 font-semibold">{r.fullName || r.title || r.patientName || r.prescriptionNumber}</td>
                  <td className="px-4 py-3 text-xs text-[#7a7583]">
                    {section === 'consultations' && `${r.doctorName} (${r.specialty}) • ${r.date} ${r.startTime}`}
                    {section === 'prescriptions' && `${r.patientName} • ${r.doctorName} • ${r.diagnosis || '—'}`}
                  </td>
                  <td className="px-4 py-3 text-right">{r.status ? <StatusBadge status={r.status} /> : null}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
};

// 6. Facility Management (Own facility only; governance fields read-only)
const ALLOWED_FACILITY_IMAGE_TYPES = new Set([
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
]);
const MAX_FACILITY_IMAGE_BYTES = 5 * 1024 * 1024;

function formatBytes(bytes: number): string {
  if (!bytes || bytes < 1024) return `${bytes || 0} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
}

const FacilityGalleryThumbnail: React.FC<{
  item: FacilityImageItem;
  onPreview: (url: string, item: FacilityImageItem) => void;
  onDeleteRequest: (item: FacilityImageItem) => void;
  deleting: boolean;
}> = ({ item, onPreview, onDeleteRequest, deleting }) => {
  const [blobUrl, setBlobUrl] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    let created: string | null = null;
    setLoading(true);
    setFailed(false);

    fetchProtectedFacilityImage(item.url)
      .then((url) => {
        if (!active) {
          if (url) URL.revokeObjectURL(url);
          return;
        }
        created = url;
        setBlobUrl(url);
        if (!url) setFailed(true);
      })
      .catch(() => {
        if (active) {
          setBlobUrl(null);
          setFailed(true);
        }
      })
      .finally(() => {
        if (active) setLoading(false);
      });

    return () => {
      active = false;
      if (created) URL.revokeObjectURL(created);
    };
  }, [item.url]);

  return (
    <div className="group relative rounded-2xl border border-[#e8e4ef] bg-white overflow-hidden shadow-[0_1px_2px_rgba(25,28,29,0.03)] hover:border-[#cfc0ee] transition-all">
      <button
        type="button"
        disabled={!blobUrl || failed}
        onClick={() => blobUrl && onPreview(blobUrl, item)}
        className="w-full aspect-[4/3] bg-[#faf8ff] flex items-center justify-center overflow-hidden relative focus:outline-none"
        aria-label={`Preview ${item.originalName}`}
      >
        {loading ? (
          <Loader2 size={20} className="animate-spin text-[#5b14b8]/60" />
        ) : failed || !blobUrl ? (
          <div className="flex flex-col items-center gap-1 text-[#8a8298] text-xs px-3 text-center">
            <ImageIcon size={22} />
            <span>Preview unavailable</span>
          </div>
        ) : (
          <>
            <img
              src={blobUrl}
              alt={item.caption || item.originalName}
              className="w-full h-full object-cover group-hover:scale-[1.03] transition-transform duration-300"
            />
            <span className="absolute inset-0 bg-black/0 group-hover:bg-black/25 transition-colors flex items-center justify-center">
              <span className="opacity-0 group-hover:opacity-100 transition-opacity rounded-full bg-white/95 text-[#191c1d] p-2 shadow">
                <ZoomIn size={16} />
              </span>
            </span>
          </>
        )}
      </button>

      <button
        type="button"
        disabled={deleting}
        onClick={() => onDeleteRequest(item)}
        aria-label={`Delete ${item.originalName}`}
        className="absolute top-2.5 right-2.5 p-1.5 rounded-lg bg-white/95 text-red-600 border border-red-100 shadow-sm hover:bg-red-600 hover:text-white transition-colors disabled:opacity-50"
      >
        {deleting ? <Loader2 size={14} className="animate-spin" /> : <Trash2 size={14} />}
      </button>

      <div className="px-3 py-2.5 border-t border-[#f1edf7]">
        <div className="text-xs font-semibold text-[#191c1d] truncate" title={item.originalName}>
          {item.caption || item.originalName}
        </div>
        <div className="text-[10.5px] text-[#7a7583] mt-0.5 flex items-center justify-between gap-2">
          <span className="truncate">{item.caption ? item.originalName : formatBytes(item.sizeBytes)}</span>
          {item.caption && <span className="shrink-0">{formatBytes(item.sizeBytes)}</span>}
        </div>
      </div>
    </div>
  );
};

interface PendingUploadFile {
  id: string;
  file: File;
  previewUrl: string;
}

const FacilityImagesGalleryCard: React.FC = () => {
  const fileInputRef = React.useRef<HTMLInputElement | null>(null);
  const { data: rawImages, isLoading, error, refetch } = useFacilityAdminQuery(
    () => facilityAdminApi.getFacilityImages(),
    [],
  );
  const images = Array.isArray(rawImages) ? rawImages : [];

  const [pending, setPending] = useState<PendingUploadFile[]>([]);
  const [caption, setCaption] = useState('');
  const [dragging, setDragging] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [uploadMsg, setUploadMsg] = useState('');
  const [uploadErr, setUploadErr] = useState('');
  const [deletingId, setDeletingId] = useState<string | null>(null);
  const [confirmDelete, setConfirmDelete] = useState<FacilityImageItem | null>(null);
  const [lightbox, setLightbox] = useState<{ url: string; item: FacilityImageItem } | null>(null);

  // Clean up all pending preview blob URLs on unmount
  const pendingRef = React.useRef<PendingUploadFile[]>([]);
  useEffect(() => {
    pendingRef.current = pending;
  }, [pending]);
  useEffect(() => {
    return () => {
      pendingRef.current.forEach((p) => URL.revokeObjectURL(p.previewUrl));
    };
  }, []);

  const addFiles = (fileList: FileList | null) => {
    if (!fileList || fileList.length === 0) return;
    setUploadErr('');
    setUploadMsg('');
    const rejected: string[] = [];
    const added: PendingUploadFile[] = [];

    Array.from(fileList).forEach((file) => {
      const extOk = /\.(jpg|jpeg|png|webp)$/i.test(file.name);
      if (!ALLOWED_FACILITY_IMAGE_TYPES.has(file.type.toLowerCase()) || !extOk) {
        rejected.push(`${file.name} (only JPG, JPEG, PNG, WebP allowed)`);
        return;
      }
      if (file.size === 0 || file.size > MAX_FACILITY_IMAGE_BYTES) {
        rejected.push(`${file.name} (must be under 5 MB)`);
        return;
      }
      added.push({
        id: `${file.name}-${file.size}-${Date.now()}-${Math.random().toString(36).slice(2)}`,
        file,
        previewUrl: URL.createObjectURL(file),
      });
    });

    if (added.length > 0) {
      setPending((prev) => [...prev, ...added]);
    }
    if (rejected.length > 0) {
      setUploadErr(`Skipped invalid file(s): ${rejected.join('; ')}`);
    }
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  const removePending = (id: string) => {
    setPending((prev) => {
      const target = prev.find((p) => p.id === id);
      if (target) URL.revokeObjectURL(target.previewUrl);
      return prev.filter((p) => p.id !== id);
    });
  };

  const clearPending = () => {
    setPending((prev) => {
      prev.forEach((p) => URL.revokeObjectURL(p.previewUrl));
      return [];
    });
  };

  const handleUpload = async () => {
    if (pending.length === 0 || uploading) return;
    setUploading(true);
    setUploadErr('');
    setUploadMsg('');
    try {
      const res = await facilityAdminApi.uploadFacilityImages(
        pending.map((p) => p.file),
        caption,
      );
      const uploaded = Array.isArray(res?.uploaded) ? res.uploaded : [];
      const failed = Array.isArray(res?.failed) ? res.failed : [];
      if (uploaded.length > 0) {
        setUploadMsg(
          `Uploaded ${uploaded.length} image${uploaded.length === 1 ? '' : 's'} to the facility gallery.`,
        );
        if (failed.length === 0) {
          clearPending();
          setCaption('');
        }
        await refetch();
      }
      if (failed.length > 0) {
        setUploadErr(
          `Some images could not be uploaded: ${failed.map((f) => `${f.fileName} (${f.reason})`).join('; ')}`,
        );
      } else if (uploaded.length === 0) {
        setUploadErr('Upload completed without saving any images. Please try again.');
      }
    } catch (e: unknown) {
      setUploadErr(getErrorMessage(e, 'Failed to upload facility images.'));
    } finally {
      setUploading(false);
    }
  };

  const handleDeleteConfirmed = async () => {
    if (!confirmDelete || deletingId) return;
    const target = confirmDelete;
    setDeletingId(target.id);
    setUploadErr('');
    setUploadMsg('');
    try {
      await facilityAdminApi.deleteFacilityImage(target.id);
      setConfirmDelete(null);
      setUploadMsg('Facility image deleted successfully.');
      await refetch();
    } catch (e: unknown) {
      setUploadErr(getErrorMessage(e, 'Failed to delete facility image.'));
    } finally {
      setDeletingId(null);
    }
  };

  return (
    <section className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
      <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <span className="w-9 h-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
            <ImageIcon size={18} />
          </span>
          <div>
            <div className="flex items-center gap-2">
              <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
                Facility Images Gallery
              </h2>
              <span className="px-2 py-0.5 rounded-full bg-[#f3efff] text-[#5b14b8] text-[11px] font-semibold">
                {images.length} {images.length === 1 ? 'image' : 'images'}
              </span>
            </div>
            <p className="text-xs text-[#7a7583]">
              Upload photos of your facility interior, exterior, departments, or reception (JPG, PNG, WebP • max 5 MB each)
            </p>
          </div>
        </div>
        <button
          type="button"
          onClick={() => fileInputRef.current?.click()}
          disabled={uploading}
          className="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] text-xs font-semibold hover:bg-[#5b14b8] hover:text-white transition-colors disabled:opacity-50"
        >
          <Upload size={14} />
          Upload Images
        </button>
        <input
          ref={fileInputRef}
          type="file"
          multiple
          accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
          className="hidden"
          onChange={(e) => addFiles(e.target.files)}
        />
      </div>

      <div className="p-5 sm:p-6 space-y-5">
        {uploadMsg && (
          <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 font-medium flex items-center gap-2">
            <CheckCircle2 size={15} className="shrink-0" />
            <span>{uploadMsg}</span>
          </div>
        )}
        {uploadErr && (
          <div className="p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center gap-2">
            <AlertCircle size={15} className="shrink-0" />
            <span>{uploadErr}</span>
          </div>
        )}

        {/* Dropzone */}
        <div
          onDragOver={(e) => {
            e.preventDefault();
            setDragging(true);
          }}
          onDragLeave={() => setDragging(false)}
          onDrop={(e) => {
            e.preventDefault();
            setDragging(false);
            addFiles(e.dataTransfer.files);
          }}
          onClick={() => !uploading && fileInputRef.current?.click()}
          role="button"
          tabIndex={0}
          onKeyDown={(e) => {
            if ((e.key === 'Enter' || e.key === ' ') && !uploading) {
              e.preventDefault();
              fileInputRef.current?.click();
            }
          }}
          className={`rounded-2xl border-2 border-dashed p-6 text-center cursor-pointer transition-all ${
            dragging
              ? 'border-[#5b14b8] bg-[#f4eeff]'
              : 'border-[#ddd6ec] bg-[#faf8ff]/60 hover:border-[#b9a0e6] hover:bg-[#f7f3ff]'
          }`}
        >
          <div className="mx-auto w-11 h-11 rounded-2xl bg-white border border-[#e5dafc] text-[#5b14b8] flex items-center justify-center shadow-sm">
            <Upload size={19} />
          </div>
          <p className="mt-2.5 text-sm font-semibold text-[#191c1d]">
            Drag & drop images here, or <span className="text-[#5b14b8]">browse files</span>
          </p>
          <p className="mt-0.5 text-xs text-[#7a7583]">
            Select one or multiple images • JPG, JPEG, PNG or WebP • Up to 5 MB per file
          </p>
        </div>

        {/* Pending Selection Previews */}
        {pending.length > 0 && (
          <div className="rounded-2xl border border-[#e5dafc] bg-[#faf8ff] p-4 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="text-xs font-bold uppercase tracking-wider text-[#5b14b8]">
                Selected for Upload ({pending.length})
              </div>
              <button
                type="button"
                disabled={uploading}
                onClick={clearPending}
                className="text-xs font-medium text-[#7a7583] hover:text-red-600 disabled:opacity-50"
              >
                Clear selection
              </button>
            </div>

            <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-3">
              {pending.map((p) => (
                <div
                  key={p.id}
                  className="relative rounded-xl border border-[#e8e4ef] bg-white overflow-hidden"
                >
                  <div className="aspect-[4/3] bg-slate-50 overflow-hidden">
                    <img
                      src={p.previewUrl}
                      alt={p.file.name}
                      className="w-full h-full object-cover"
                    />
                  </div>
                  <button
                    type="button"
                    disabled={uploading}
                    onClick={() => removePending(p.id)}
                    aria-label={`Remove ${p.file.name}`}
                    className="absolute top-1.5 right-1.5 p-1 rounded-full bg-white/95 text-[#494552] hover:bg-red-600 hover:text-white shadow transition-colors disabled:opacity-50"
                  >
                    <X size={13} />
                  </button>
                  <div className="px-2.5 py-1.5 border-t border-[#f1edf7]">
                    <div className="text-[11px] font-medium text-[#191c1d] truncate">
                      {p.file.name}
                    </div>
                    <div className="text-[10px] text-[#7a7583]">
                      {formatBytes(p.file.size)}
                    </div>
                  </div>
                </div>
              ))}
            </div>

            <div className="flex flex-col sm:flex-row sm:items-center gap-3 pt-1">
              <input
                type="text"
                value={caption}
                disabled={uploading}
                onChange={(e) => setCaption(e.target.value)}
                maxLength={200}
                placeholder="Optional caption for this batch (e.g. Main Reception, Cardiology Wing)..."
                className="flex-1 px-3.5 py-2 rounded-xl border border-[#d6cfe3] bg-white text-xs focus:outline-none focus:border-[#5b14b8]"
              />
              <button
                type="button"
                disabled={uploading}
                onClick={handleUpload}
                className="inline-flex items-center justify-center gap-2 px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] transition-colors disabled:opacity-60 shrink-0"
              >
                {uploading ? (
                  <>
                    <Loader2 size={14} className="animate-spin" />
                    Uploading...
                  </>
                ) : (
                  <>
                    <Upload size={14} />
                    Upload {pending.length} {pending.length === 1 ? 'Image' : 'Images'}
                  </>
                )}
              </button>
            </div>
          </div>
        )}

        {/* Saved Gallery Grid */}
        {isLoading ? (
          <LoadingBox text="Loading facility gallery..." />
        ) : error ? (
          <ErrorBox message={error?.message} />
        ) : images.length === 0 ? (
          <div className="rounded-2xl border border-dashed border-[#e2dcee] bg-[#fcfbfe] py-10 px-4 text-center">
            <div className="mx-auto w-11 h-11 rounded-2xl bg-[#f3efff] text-[#8d7ea8] flex items-center justify-center mb-2.5">
              <ImageIcon size={20} />
            </div>
            <p className="text-sm font-semibold text-[#494552]">No facility images uploaded yet</p>
            <p className="text-xs text-[#7a7583] mt-0.5">
              Add photos above to showcase your facility in the gallery.
            </p>
          </div>
        ) : (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
            {images.map((img) => (
              <FacilityGalleryThumbnail
                key={img.id}
                item={img}
                deleting={deletingId === img.id}
                onPreview={(url, item) => setLightbox({ url, item })}
                onDeleteRequest={(item) => setConfirmDelete(item)}
              />
            ))}
          </div>
        )}
      </div>

      {/* Delete Confirmation Modal */}
      {confirmDelete && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl max-w-sm w-full p-5 space-y-4">
            <div className="flex items-start gap-3">
              <span className="w-10 h-10 rounded-xl bg-red-50 text-red-600 flex items-center justify-center shrink-0">
                <Trash2 size={18} />
              </span>
              <div>
                <h3 className="text-base font-bold text-[#191c1d]">Delete Facility Image?</h3>
                <p className="text-xs text-[#60596c] mt-1 break-words">
                  Remove <strong>{confirmDelete.caption || confirmDelete.originalName}</strong> from your facility gallery? This cannot be undone.
                </p>
              </div>
            </div>
            <div className="flex justify-end gap-2">
              <button
                type="button"
                disabled={Boolean(deletingId)}
                onClick={() => setConfirmDelete(null)}
                className="px-3.5 py-2 rounded-xl border border-[#ddd7e8] text-xs font-semibold text-[#494552] hover:bg-slate-50"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={Boolean(deletingId)}
                onClick={handleDeleteConfirmed}
                className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-red-600 text-white text-xs font-semibold hover:bg-red-700 disabled:opacity-60"
              >
                {deletingId && <Loader2 size={13} className="animate-spin" />}
                Delete Image
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Lightbox Preview Modal */}
      {lightbox && (
        <div
          className="fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4"
          onClick={() => setLightbox(null)}
        >
          <div
            className="relative max-w-4xl w-full bg-white rounded-2xl overflow-hidden shadow-2xl"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="px-4 py-3 border-b border-[#f0ecf7] flex items-center justify-between gap-3">
              <div className="min-w-0">
                <div className="text-sm font-bold text-[#191c1d] truncate">
                  {lightbox.item.caption || lightbox.item.originalName}
                </div>
                <div className="text-xs text-[#7a7583]">
                  {lightbox.item.originalName} • {formatBytes(lightbox.item.sizeBytes)}
                </div>
              </div>
              <button
                type="button"
                onClick={() => setLightbox(null)}
                aria-label="Close image preview"
                className="p-1.5 rounded-xl hover:bg-[#f3efff] text-[#494552]"
              >
                <X size={18} />
              </button>
            </div>
            <div className="bg-[#0f0e13] flex items-center justify-center max-h-[75vh] overflow-auto p-3">
              <img
                src={lightbox.url}
                alt={lightbox.item.caption || lightbox.item.originalName}
                className="max-w-full max-h-[72vh] object-contain rounded-lg"
              />
            </div>
          </div>
        </div>
      )}
    </section>
  );
};

export const FacilityAdminFacilityPage: React.FC = () => {
  const { data: fac, isLoading, error, refetch } = useFacilityAdminQuery(
    () => facilityAdminApi.getOwnFacility(),
    [],
  );
  const logoInputRef = React.useRef<HTMLInputElement | null>(null);
  const [form, setForm] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);
  const [uploadingLogo, setUploadingLogo] = useState(false);
  const [logoVersion, setLogoVersion] = useState(0);
  const [logoMsg, setLogoMsg] = useState('');
  const [logoErr, setLogoErr] = useState('');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  useEffect(() => {
    if (fac) {
      setForm({
        name: fac.name || '',
        legalName: fac.legalName || '',
        registrationNumber: fac.registrationNumber || '',
        facilityType: fac.facilityType || 'HOSPITAL',
        ownershipType: fac.ownershipType || 'PRIVATE',
        phone: fac.phone || '',
        emergencyPhone: fac.emergencyPhone || '',
        email: fac.email || '',
        website: fac.website || '',
        buildingName: fac.buildingName || '',
        streetAddress: fac.streetAddress || '',
        city: fac.city || '',
        district: fac.district || '',
        state: fac.state || '',
        country: fac.country || '',
        pinCode: fac.pinCode || '',
        latitude: fac.latitude !== null && fac.latitude !== undefined ? String(fac.latitude) : '',
        longitude: fac.longitude !== null && fac.longitude !== undefined ? String(fac.longitude) : '',
        timezone: fac.timezone || 'UTC',
        billingCurrency: fac.billingCurrency || 'USD',
      });
    }
  }, [fac]);

  if (isLoading) return <LoadingBox text="Loading facility details..." />;
  if (error || !fac) return <ErrorBox message={error?.message} />;

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    setMsg('');
    setErr('');
    setSaving(true);
    try {
      await facilityAdminApi.updateOwnFacility(form);
      await refetch();
      setMsg('Facility details updated successfully.');
    } catch (saveErr: unknown) {
      setErr(getErrorMessage(saveErr, 'Failed to update facility.'));
    } finally {
      setSaving(false);
    }
  };

  const handleLogoFile = async (file: File | null) => {
    if (!file || uploadingLogo) return;
    setLogoMsg('');
    setLogoErr('');
    if (!ALLOWED_FACILITY_IMAGE_TYPES.has(file.type.toLowerCase()) || !/\.(jpg|jpeg|png|webp)$/i.test(file.name)) {
      setLogoErr('Only JPG, JPEG, PNG, or WebP images are allowed.');
      return;
    }
    if (file.size === 0 || file.size > MAX_FACILITY_IMAGE_BYTES) {
      setLogoErr('Facility logo must be 5 MB or smaller.');
      return;
    }
    setUploadingLogo(true);
    try {
      await facilityAdminApi.uploadFacilityLogo(file);
      setLogoVersion((v) => v + 1);
      await refetch();
      setLogoMsg('Facility logo updated successfully.');
    } catch (e: unknown) {
      setLogoErr(getErrorMessage(e, 'Failed to upload facility logo.'));
    } finally {
      setUploadingLogo(false);
      if (logoInputRef.current) logoInputRef.current.value = '';
    }
  };

  const logoSrc = fac.profilePhotoUrl
    ? `${fac.profilePhotoUrl}${fac.profilePhotoUrl.includes('?') ? '&' : '?'}v=${logoVersion}`
    : null;

  const inputCls =
    'w-full px-3.5 py-2.5 rounded-xl border border-[#d6cfe3] bg-white text-sm text-[#191c1d] placeholder:text-[#9c95a8] focus:outline-none focus:border-[#5b14b8] focus:ring-2 focus:ring-[#5b14b8]/10 transition';
  const labelCls = 'block text-xs font-semibold text-[#494552] mb-1.5';

  return (
    <div className="space-y-6">
      <form onSubmit={handleSave} className="space-y-5">
        {/* Page Header */}
        <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_4px_rgba(25,28,29,0.04)] overflow-hidden">
          <div className="h-1.5 bg-gradient-to-r from-[#5b14b8] via-[#7c3aed] to-[#a78bfa]" />
          <div className="p-5 sm:p-6 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
            <div className="min-w-0 space-y-1.5">
              <div className="flex flex-wrap items-center gap-2.5">
                <h1 className="text-2xl font-bold tracking-tight text-[#191c1d]">
                  Facility Management
                </h1>
                <StatusBadge status={fac.verificationStatus || 'PENDING'} />
              </div>
              <div className="flex flex-wrap items-center gap-2 text-xs text-[#60596c]">
                <span className="font-semibold text-[#24212b]">{fac.name}</span>
                <span>•</span>
                <span className="inline-flex items-center px-2 py-0.5 rounded-md bg-[#f4f1f9] border border-[#e5dafc] font-mono font-semibold text-[#494552]">
                  {fac.facilityCode}
                </span>
              </div>
            </div>
            <div className="flex flex-wrap items-center gap-2 shrink-0">
              <button
                type="submit"
                disabled={saving}
                className="px-5 py-2.5 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold inline-flex items-center justify-center gap-2 shadow-sm hover:bg-[#491096] transition-colors disabled:opacity-60 shrink-0"
              >
                {saving ? <Loader2 size={16} className="animate-spin" /> : <Save size={16} />}
                {saving ? 'Saving...' : 'Save Changes'}
              </button>
            </div>
          </div>
        </div>

        {msg && (
          <div className="p-3.5 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 font-medium flex items-center gap-2">
            <CheckCircle2 size={16} className="shrink-0" />
            <span>{msg}</span>
          </div>
        )}
        {err && (
          <div className="p-3.5 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center gap-2">
            <AlertCircle size={16} className="shrink-0" />
            <span>{err}</span>
          </div>
        )}

        {/* A. Facility Information */}
        <section className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
          <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex items-center gap-3">
            <span className="w-9 h-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
              <Building2 size={18} />
            </span>
            <div>
              <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
                Facility Information
              </h2>
              <p className="text-xs text-[#7a7583]">
                Identity details and read-only verification status
              </p>
            </div>
          </div>
          <div className="p-5 sm:p-6 grid grid-cols-1 md:grid-cols-2 gap-4">
            <div>
              <label className={labelCls}>Facility Code (Read-only)</label>
              <input
                value={fac.facilityCode}
                disabled
                readOnly
                className="w-full px-3.5 py-2.5 rounded-xl border border-[#e8e4ef] bg-[#f6f4fa] text-sm font-mono font-semibold text-[#494552] cursor-not-allowed"
              />
            </div>
            <div>
              <label className={labelCls}>Verification Status (Read-only)</label>
              <div className="w-full px-3.5 py-2 rounded-xl border border-[#e8e4ef] bg-[#f6f4fa] flex items-center justify-between min-h-[42px]">
                <StatusBadge status={fac.verificationStatus || 'PENDING'} />
                <span className="text-[11px] text-[#8a8298]">Managed by Super Admin</span>
              </div>
            </div>
            <div>
              <label className={labelCls}>Facility Name</label>
              <input
                value={form.name || ''}
                onChange={(e) => setForm((f) => ({ ...f, name: e.target.value }))}
                className={inputCls}
                placeholder="Enter facility name"
              />
            </div>
            <div>
              <label className={labelCls}>Legal Name</label>
              <input
                value={form.legalName || ''}
                onChange={(e) => setForm((f) => ({ ...f, legalName: e.target.value }))}
                className={inputCls}
                placeholder="Enter registered legal name"
              />
            </div>
            <div>
              <label className={labelCls}>Registration Number</label>
              <input
                value={form.registrationNumber || ''}
                onChange={(e) => setForm((f) => ({ ...f, registrationNumber: e.target.value }))}
                className={inputCls}
                placeholder="Official registration number"
              />
            </div>
            <div>
              <label className={labelCls}>Facility Type</label>
              <select
                value={form.facilityType || 'HOSPITAL'}
                onChange={(e) => setForm((f) => ({ ...f, facilityType: e.target.value }))}
                className={inputCls}
              >
                <option value="HOSPITAL">Hospital</option>
                <option value="CLINIC">Clinic</option>
                <option value="DIAGNOSTIC_CENTER">Diagnostic Center</option>
                <option value="PHARMACY">Pharmacy</option>
                <option value="VETERINARY_CLINIC">Veterinary Clinic</option>
                <option value="OTHER">Other</option>
              </select>
            </div>
            <div className="md:col-span-2">
              <label className={labelCls}>Ownership Type</label>
              <select
                value={form.ownershipType || 'PRIVATE'}
                onChange={(e) => setForm((f) => ({ ...f, ownershipType: e.target.value }))}
                className={inputCls}
              >
                <option value="PRIVATE">Private</option>
                <option value="PUBLIC">Public / Government</option>
                <option value="TRUST">Trust / Non-Profit</option>
                <option value="CORPORATE">Corporate</option>
                <option value="OTHER">Other</option>
              </select>
            </div>
          </div>
        </section>

        {/* Facility Branding (Logo — separate from multi-image gallery) */}
        <section className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
          <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex flex-wrap items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <span className="w-9 h-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
                <Building2 size={18} />
              </span>
              <div>
                <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
                  Facility Branding (Logo)
                </h2>
                <p className="text-xs text-[#7a7583]">
                  Official hospital/clinic logo — separate from the Facility Images Gallery and Admin Profile photo
                </p>
              </div>
            </div>
            <button
              type="button"
              disabled={uploadingLogo}
              onClick={() => logoInputRef.current?.click()}
              className="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] text-xs font-semibold hover:bg-[#5b14b8] hover:text-white transition-colors disabled:opacity-50"
            >
              {uploadingLogo ? <Loader2 size={14} className="animate-spin" /> : <Upload size={14} />}
              {fac.profilePhotoUrl ? 'Replace Logo' : 'Upload Logo'}
            </button>
            <input
              ref={logoInputRef}
              type="file"
              accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
              className="hidden"
              onChange={(e) => handleLogoFile(e.target.files?.[0] || null)}
            />
          </div>
          <div className="p-5 sm:p-6 space-y-3">
            {logoMsg && (
              <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 font-medium flex items-center gap-2">
                <CheckCircle2 size={15} /> {logoMsg}
              </div>
            )}
            {logoErr && (
              <div className="p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center gap-2">
                <AlertCircle size={15} /> {logoErr}
              </div>
            )}
            <div className="flex items-center gap-4">
              <ProfileAvatar src={logoSrc} name={fac.name} size="xl" />
              <div className="text-xs text-[#60596c] space-y-1">
                <div className="font-semibold text-[#191c1d]">
                  {fac.profilePhotoUrl ? 'Current facility logo uploaded' : 'No facility logo uploaded yet'}
                </div>
                <div>Supports JPG, JPEG, PNG, or WebP • Max 5 MB.</div>
              </div>
            </div>
          </div>
        </section>

        {/* B. Contact Information */}
        <section className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
          <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex items-center gap-3">
            <span className="w-9 h-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
              <Phone size={18} />
            </span>
            <div>
              <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
                Contact Information
              </h2>
              <p className="text-xs text-[#7a7583]">
                Phone numbers, official email, and public website
              </p>
            </div>
          </div>
          <div className="p-5 sm:p-6 grid grid-cols-1 md:grid-cols-2 gap-4">
            <div>
              <label className={labelCls}>Phone</label>
              <input
                value={form.phone || ''}
                onChange={(e) => setForm((f) => ({ ...f, phone: e.target.value }))}
                className={inputCls}
                placeholder="+1 (555) 000-0000"
              />
            </div>
            <div>
              <label className={labelCls}>Emergency Phone</label>
              <input
                value={form.emergencyPhone || ''}
                onChange={(e) => setForm((f) => ({ ...f, emergencyPhone: e.target.value }))}
                className={inputCls}
                placeholder="+1 (555) 000-0911"
              />
            </div>
            <div>
              <label className={labelCls}>Facility Email</label>
              <input
                type="email"
                value={form.email || ''}
                onChange={(e) => setForm((f) => ({ ...f, email: e.target.value }))}
                className={inputCls}
                placeholder="contact@facility.com"
              />
            </div>
            <div>
              <label className={labelCls}>Website</label>
              <input
                value={form.website || ''}
                onChange={(e) => setForm((f) => ({ ...f, website: e.target.value }))}
                className={inputCls}
                placeholder="https://facility.com"
              />
            </div>
          </div>
        </section>

        {/* C. Location Information */}
        <section className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
          <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex items-center gap-3">
            <span className="w-9 h-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
              <MapPin size={18} />
            </span>
            <div>
              <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
                Location Information
              </h2>
              <p className="text-xs text-[#7a7583]">
                Physical address and postal details
              </p>
            </div>
          </div>
          <div className="p-5 sm:p-6 grid grid-cols-1 md:grid-cols-2 gap-4">
            <div>
              <label className={labelCls}>Building Name</label>
              <input
                value={form.buildingName || ''}
                onChange={(e) => setForm((f) => ({ ...f, buildingName: e.target.value }))}
                className={inputCls}
                placeholder="Building / Wing"
              />
            </div>
            <div>
              <label className={labelCls}>District</label>
              <input
                value={form.district || ''}
                onChange={(e) => setForm((f) => ({ ...f, district: e.target.value }))}
                className={inputCls}
                placeholder="District"
              />
            </div>
            <div className="md:col-span-2">
              <label className={labelCls}>Street Address</label>
              <input
                value={form.streetAddress || ''}
                onChange={(e) => setForm((f) => ({ ...f, streetAddress: e.target.value }))}
                className={inputCls}
                placeholder="Street address"
              />
            </div>
            <div>
              <label className={labelCls}>City</label>
              <input
                value={form.city || ''}
                onChange={(e) => setForm((f) => ({ ...f, city: e.target.value }))}
                className={inputCls}
                placeholder="City"
              />
            </div>
            <div>
              <label className={labelCls}>State</label>
              <input
                value={form.state || ''}
                onChange={(e) => setForm((f) => ({ ...f, state: e.target.value }))}
                className={inputCls}
                placeholder="State / Province"
              />
            </div>
            <div>
              <label className={labelCls}>Country</label>
              <input
                value={form.country || ''}
                onChange={(e) => setForm((f) => ({ ...f, country: e.target.value }))}
                className={inputCls}
                placeholder="Country"
              />
            </div>
            <div>
              <label className={labelCls}>PIN / Postal Code</label>
              <input
                value={form.pinCode || ''}
                onChange={(e) => setForm((f) => ({ ...f, pinCode: e.target.value }))}
                className={inputCls}
                placeholder="Postal / ZIP code"
              />
            </div>
            <div>
              <label className={labelCls}>Latitude</label>
              <input
                type="number"
                step="any"
                value={form.latitude || ''}
                onChange={(e) => setForm((f) => ({ ...f, latitude: e.target.value }))}
                className={inputCls}
                placeholder="e.g. 40.7128"
              />
            </div>
            <div>
              <label className={labelCls}>Longitude</label>
              <input
                type="number"
                step="any"
                value={form.longitude || ''}
                onChange={(e) => setForm((f) => ({ ...f, longitude: e.target.value }))}
                className={inputCls}
                placeholder="e.g. -74.0060"
              />
            </div>
          </div>
        </section>

        {/* D. Regional Settings */}
        <section className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
          <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex items-center gap-3">
            <span className="w-9 h-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
              <Globe size={18} />
            </span>
            <div>
              <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
                Regional Settings
              </h2>
              <p className="text-xs text-[#7a7583]">
                Operating timezone and default billing currency
              </p>
            </div>
          </div>
          <div className="p-5 sm:p-6 grid grid-cols-1 md:grid-cols-2 gap-4">
            <div>
              <label className={labelCls}>Operating Timezone</label>
              <input
                value={form.timezone || ''}
                onChange={(e) => setForm((f) => ({ ...f, timezone: e.target.value }))}
                className={inputCls}
                placeholder="e.g. America/New_York"
              />
            </div>
            <div>
              <label className={labelCls}>Billing Currency</label>
              <input
                value={form.billingCurrency || ''}
                onChange={(e) => setForm((f) => ({ ...f, billingCurrency: e.target.value }))}
                className={inputCls}
                placeholder="e.g. USD"
              />
            </div>
          </div>
        </section>
      </form>

      {/* E. Facility Images Gallery */}
      <FacilityImagesGalleryCard />
    </div>
  );
};

const FacilityAdminProfilePage: React.FC = () => {
  const navigate = useNavigate();
  const avatarInputRef = React.useRef<HTMLInputElement | null>(null);
  const { data: me, isLoading, error, refetch } = useFacilityAdminQuery(
    () => facilityAdminApi.getMe(),
    [],
  );
  const [fullName, setFullName] = useState('');
  const [phone, setPhone] = useState('');
  const [saving, setSaving] = useState(false);
  const [uploadingAvatar, setUploadingAvatar] = useState(false);
  const [avatarVersion, setAvatarVersion] = useState(0);
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  useEffect(() => {
    if (me?.user) {
      setFullName(me.user.fullName || '');
      setPhone(me.user.phone || '');
    }
  }, [me]);

  if (isLoading) return <LoadingBox text="Loading admin profile..." />;
  if (error || !me) return <ErrorBox message={error?.message} />;

  const handleSaveProfile = async (e: React.FormEvent) => {
    e.preventDefault();
    setMsg('');
    setErr('');
    if (!phone.trim()) {
      setErr('Phone number cannot be empty.');
      return;
    }
    setSaving(true);
    try {
      await facilityAdminApi.updateMe({
        fullName: fullName.trim(),
        phone: phone.trim(),
      });
      await refetch();
      setMsg('Personal profile updated successfully.');
    } catch (saveErr: unknown) {
      setErr(getErrorMessage(saveErr, 'Failed to update profile.'));
    } finally {
      setSaving(false);
    }
  };

  const handleAvatarUpload = async (file: File | null) => {
    if (!file || uploadingAvatar) return;
    setMsg('');
    setErr('');
    if (!ALLOWED_FACILITY_IMAGE_TYPES.has(file.type.toLowerCase()) || !/\.(jpg|jpeg|png|webp)$/i.test(file.name)) {
      setErr('Profile photo must be a JPG, JPEG, PNG, or WebP image.');
      return;
    }
    if (file.size === 0 || file.size > MAX_FACILITY_IMAGE_BYTES) {
      setErr('Profile photo must be 5 MB or smaller.');
      return;
    }
    setUploadingAvatar(true);
    try {
      await facilityAdminApi.uploadMyAvatar(file);
      setAvatarVersion((v) => v + 1);
      await refetch();
      setMsg('Profile photo updated successfully.');
    } catch (upErr: unknown) {
      setErr(getErrorMessage(upErr, 'Failed to upload profile photo.'));
    } finally {
      setUploadingAvatar(false);
      if (avatarInputRef.current) avatarInputRef.current.value = '';
    }
  };

  const avatarSrc = me.user.avatarUrl
    ? `${me.user.avatarUrl}${me.user.avatarUrl.includes('?') ? '&' : '?'}v=${avatarVersion}`
    : null;
  const inputCls =
    'w-full px-3.5 py-2.5 rounded-xl border border-[#d6cfe3] bg-white text-sm text-[#191c1d] placeholder:text-[#9c95a8] focus:outline-none focus:border-[#5b14b8] focus:ring-2 focus:ring-[#5b14b8]/10 transition';
  const labelCls = 'block text-xs font-semibold text-[#494552] mb-1.5';

  return (
    <div className="space-y-5 max-w-4xl">
      <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_4px_rgba(25,28,29,0.04)] overflow-hidden">
        <div className="h-1.5 bg-gradient-to-r from-[#5b14b8] via-[#7c3aed] to-[#a78bfa]" />
        <div className="p-5 sm:p-6 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div className="flex items-center gap-4 min-w-0">
            <ProfileAvatar
              src={avatarSrc}
              name={me.user.fullName || me.user.email || 'Admin'}
              size="xl"
            />
            <div className="min-w-0 space-y-1">
              <div className="flex flex-wrap items-center gap-2">
                <h1 className="text-xl sm:text-2xl font-bold text-[#191c1d] truncate">
                  {me.user.fullName || 'Facility Admin Profile'}
                </h1>
                <StatusBadge status={me.user.status || 'ACTIVE'} />
              </div>
              <div className="text-xs text-[#60596c]">
                Personal account information for the logged-in Facility Admin
              </div>
              <div className="pt-1">
                <button
                  type="button"
                  disabled={uploadingAvatar}
                  onClick={() => avatarInputRef.current?.click()}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] text-xs font-semibold hover:bg-[#5b14b8] hover:text-white transition-colors disabled:opacity-50"
                >
                  {uploadingAvatar ? <Loader2 size={13} className="animate-spin" /> : <Upload size={13} />}
                  {me.user.avatarUrl ? 'Change Photo' : 'Upload Photo'}
                </button>
                <input
                  ref={avatarInputRef}
                  type="file"
                  accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
                  className="hidden"
                  onChange={(e) => handleAvatarUpload(e.target.files?.[0] || null)}
                />
              </div>
            </div>
          </div>
        </div>
      </div>

      {msg && (
        <div className="p-3.5 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 font-medium flex items-center gap-2">
          <CheckCircle2 size={16} /> {msg}
        </div>
      )}
      {err && (
        <div className="p-3.5 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center gap-2">
          <AlertCircle size={16} /> {err}
        </div>
      )}

      <form onSubmit={handleSaveProfile} className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
        <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">Personal Information</h2>
            <p className="text-xs text-[#7a7583]">
              Saved only to your personal admin account (separate from facility details)
            </p>
          </div>
          <button
            type="submit"
            disabled={saving}
            className="inline-flex items-center gap-2 px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] disabled:opacity-60"
          >
            {saving ? <Loader2 size={14} className="animate-spin" /> : <Save size={14} />}
            {saving ? 'Saving...' : 'Save Profile'}
          </button>
        </div>

        <div className="p-5 sm:p-6 grid grid-cols-1 md:grid-cols-2 gap-4">
          <div>
            <label className={labelCls}>Full Name</label>
            <input
              value={fullName}
              onChange={(e) => setFullName(e.target.value)}
              maxLength={150}
              className={inputCls}
              placeholder="Enter your full name"
            />
          </div>
          <div>
            <label className={labelCls}>Personal Phone Number</label>
            <input
              value={phone}
              onChange={(e) => setPhone(e.target.value)}
              className={inputCls}
              placeholder="+1 (555) 000-0000"
            />
          </div>
          <div>
            <label className={labelCls}>Login Email (Read-only)</label>
            <input
              value={me.user.email || ''}
              disabled
              readOnly
              className="w-full px-3.5 py-2.5 rounded-xl border border-[#e8e4ef] bg-[#f6f4fa] text-sm text-[#494552] cursor-not-allowed"
            />
          </div>
          <div>
            <label className={labelCls}>Account Status (Read-only)</label>
            <div className="w-full px-3.5 py-2 rounded-xl border border-[#e8e4ef] bg-[#f6f4fa] flex items-center justify-between min-h-[42px]">
              <StatusBadge status={me.user.status || 'ACTIVE'} />
              <span className="text-[11px] text-[#8a8298]">Role: Facility Admin</span>
            </div>
          </div>
        </div>
      </form>

      {/* Assigned Facility Reference (Read-only) */}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] p-5 sm:p-6 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div className="space-y-1">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583]">
            Assigned Facility (Read-only Reference)
          </div>
          <div className="text-base font-bold text-[#191c1d]">
            {me.facility?.name || '—'}
          </div>
          <div className="text-xs text-[#60596c]">
            Facility Code:{' '}
            <span className="font-mono font-semibold text-[#494552]">
              {me.facility?.facilityCode || '—'}
            </span>
          </div>
        </div>
        <button
          type="button"
          onClick={() => navigate('/facility-admin/facility')}
          className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] text-xs font-semibold hover:bg-[#e7ddff] shrink-0"
        >
          Manage Facility
          <ChevronRight size={14} />
        </button>
      </div>
    </div>
  );
};

// 7. Office Chat, Profile, Support
export const FacilityAdminSimplePage: React.FC<{ page: 'chat' | 'profile' | 'support' }> = ({ page }) => {
  const [selectedConvId, setSelectedConvId] = useState<string>('');
  const [msgText, setMsgText] = useState('');
  const [sendingMsg, setSendingMsg] = useState(false);
  const [chatErr, setChatErr] = useState('');

  const [subject, setSubject] = useState('');
  const [description, setDescription] = useState('');
  const [submittingTicket, setSubmittingTicket] = useState(false);
  const [ticketErr, setTicketErr] = useState('');
  const [ticketOk, setTicketOk] = useState('');
  const [replyText, setReplyText] = useState<Record<string, string>>({});
  const [replyingId, setReplyingId] = useState<string>('');

  const convsQ = useFacilityAdminQuery(() => facilityAdminApi.getChatConversations(), [], {
    enabled: page === 'chat',
    pollMs: 15000,
  });
  const msgsQ = useFacilityAdminQuery(
    () => facilityAdminApi.getChatMessages(selectedConvId),
    [selectedConvId],
    {
      enabled: page === 'chat' && Boolean(selectedConvId),
      pollMs: 8000,
    },
  );
  const ticketsQ = useFacilityAdminQuery(() => facilityAdminApi.getSupportTickets(), [], {
    enabled: page === 'support',
  });

  if (page === 'profile') {
    return <FacilityAdminProfilePage />;
  }

  if (page === 'chat') {
    const convs = convsQ.data || [];
    const messages = msgsQ.data?.messages || [];
    const handleSend = async (e: React.FormEvent) => {
      e.preventDefault();
      if (!selectedConvId || !msgText.trim() || sendingMsg) return;
      setChatErr('');
      setSendingMsg(true);
      try {
        await facilityAdminApi.sendChatMessage(selectedConvId, msgText.trim());
        setMsgText('');
        await Promise.all([msgsQ.refetch(), convsQ.refetch()]);
      } catch (err: unknown) {
        setChatErr(getErrorMessage(err, 'Failed to send message.'));
      } finally {
        setSendingMsg(false);
      }
    };

    return (
      <div className="space-y-4">
        <div>
          <h1 className="text-2xl font-bold text-[#191c1d]">Office Chat</h1>
          <p className="text-sm text-[#7a7583]">Facility-scoped conversations with mapped doctors and patients</p>
        </div>
        {convsQ.isLoading ? (
          <LoadingBox text="Loading conversations..." />
        ) : convsQ.error ? (
          <ErrorBox message={convsQ.error?.message} />
        ) : (
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-4 min-h-[420px]">
            <div className="bg-white rounded-2xl border border-[#e8e4ef] overflow-hidden">
              <div className="px-4 py-3 border-b border-[#f0ecf7] text-xs font-bold uppercase text-[#7a7583]">
                Conversations ({convs.length})
              </div>
              {convs.length === 0 ? (
                <div className="p-6 text-xs text-[#7a7583]">No facility conversations yet.</div>
              ) : (
                <div className="divide-y divide-[#f0ecf7] max-h-[480px] overflow-y-auto">
                  {convs.map((c) => (
                    <button
                      key={c.id}
                      type="button"
                      onClick={() => setSelectedConvId(c.id)}
                      className={`w-full p-3.5 text-left hover:bg-[#faf8ff] ${
                        selectedConvId === c.id ? 'bg-[#f3efff]' : ''
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-sm font-semibold text-[#191c1d] truncate">{c.patientName}</span>
                        {(c.unreadCount ?? 0) > 0 && (
                          <span className="px-2 py-0.5 rounded-full bg-[#5b14b8] text-white text-[10px] font-bold">
                            {c.unreadCount}
                          </span>
                        )}
                      </div>
                      <div className="text-xs text-[#7a7583] truncate">{c.doctorName}</div>
                      {c.lastMessage && (
                        <div className="text-xs text-[#494552] truncate mt-1">{c.lastMessage.content}</div>
                      )}
                    </button>
                  ))}
                </div>
              )}
            </div>

            <div className="lg:col-span-2 bg-white rounded-2xl border border-[#e8e4ef] flex flex-col">
              {!selectedConvId ? (
                <div className="flex-1 flex items-center justify-center p-8 text-sm text-[#7a7583]">
                  Select a conversation to view and send messages.
                </div>
              ) : (
                <>
                  <div className="px-4 py-3 border-b border-[#f0ecf7]">
                    <div className="text-sm font-bold text-[#191c1d]">
                      {msgsQ.data?.conversation?.patientName || 'Conversation'}
                    </div>
                    <div className="text-xs text-[#7a7583]">
                      {msgsQ.data?.conversation?.doctorName || ''}
                    </div>
                  </div>
                  <div className="flex-1 p-4 space-y-2.5 max-h-[380px] overflow-y-auto">
                    {msgsQ.isLoading ? (
                      <LoadingBox text="Loading messages..." />
                    ) : messages.length === 0 ? (
                      <div className="text-xs text-[#7a7583]">No messages yet.</div>
                    ) : (
                      messages.map((m) => (
                        <div
                          key={m.id}
                          className={`max-w-[80%] p-3 rounded-xl text-xs ${
                            m.isMine
                              ? 'ml-auto bg-[#5b14b8] text-white'
                              : 'bg-[#f3efff] text-[#191c1d]'
                          }`}
                        >
                          <div className="font-semibold opacity-80 mb-0.5">{m.senderRole}</div>
                          <div className="whitespace-pre-wrap">{m.content}</div>
                          <div className="text-[10px] opacity-70 mt-1">
                            {new Date(m.createdAt).toLocaleString()}
                          </div>
                        </div>
                      ))
                    )}
                  </div>
                  {chatErr && <div className="px-4 text-xs text-red-600">{chatErr}</div>}
                  <form onSubmit={handleSend} className="p-3 border-t border-[#f0ecf7] flex gap-2">
                    <input
                      value={msgText}
                      onChange={(e) => setMsgText(e.target.value)}
                      placeholder="Type a message..."
                      className="flex-1 px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm focus:outline-none focus:border-[#5b14b8]"
                    />
                    <button
                      type="submit"
                      disabled={sendingMsg || !msgText.trim()}
                      className="px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold disabled:opacity-50"
                    >
                      Send
                    </button>
                  </form>
                </>
              )}
            </div>
          </div>
        )}
      </div>
    );
  }

  // Support Tickets
  const tickets = ticketsQ.data || [];
  const handleCreateTicket = async (e: React.FormEvent) => {
    e.preventDefault();
    setTicketErr('');
    setTicketOk('');
    setSubmittingTicket(true);
    try {
      await facilityAdminApi.createSupportTicket({
        subject,
        description,
        category: 'GENERAL',
        priority: 'MEDIUM',
      });
      setSubject('');
      setDescription('');
      setTicketOk('Support ticket submitted successfully.');
      await ticketsQ.refetch();
    } catch (err: unknown) {
      setTicketErr(getErrorMessage(err, 'Failed to submit support ticket.'));
    } finally {
      setSubmittingTicket(false);
    }
  };

  return (
    <div className="space-y-5">
      <div>
        <h1 className="text-2xl font-bold text-[#191c1d]">Support</h1>
        <p className="text-sm text-[#7a7583]">Submit and track support requests for your facility</p>
      </div>

      <form onSubmit={handleCreateTicket} className="bg-white rounded-2xl border border-[#e8e4ef] p-5 space-y-3">
        <h2 className="text-sm font-bold text-[#191c1d]">New Support Request</h2>
        {ticketOk && <div className="p-2.5 rounded-lg bg-emerald-50 text-emerald-700 text-xs">{ticketOk}</div>}
        {ticketErr && <div className="p-2.5 rounded-lg bg-red-50 text-red-700 text-xs">{ticketErr}</div>}
        <input
          value={subject}
          onChange={(e) => setSubject(e.target.value)}
          required
          placeholder="Subject"
          className="w-full px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm"
        />
        <textarea
          value={description}
          onChange={(e) => setDescription(e.target.value)}
          required
          rows={3}
          placeholder="Describe your issue or request..."
          className="w-full px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm"
        />
        <button
          type="submit"
          disabled={submittingTicket}
          className="px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold disabled:opacity-60"
        >
          {submittingTicket ? 'Submitting...' : 'Submit Ticket'}
        </button>
      </form>

      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 space-y-4">
        <h2 className="text-sm font-bold text-[#191c1d]">Your Facility Tickets ({tickets.length})</h2>
        {ticketsQ.isLoading ? (
          <LoadingBox text="Loading support tickets..." />
        ) : ticketsQ.error ? (
          <ErrorBox message={ticketsQ.error?.message} />
        ) : tickets.length === 0 ? (
          <div className="text-xs text-[#7a7583]">No support tickets submitted yet.</div>
        ) : (
          <div className="space-y-4">
            {tickets.map((t) => (
              <div key={t.id} className="p-4 rounded-xl border border-[#e8e4ef] space-y-2">
                <div className="flex items-start justify-between gap-2">
                  <div>
                    <div className="text-sm font-bold text-[#191c1d]">{t.subject}</div>
                    <div className="text-xs text-[#7a7583]">
                      {t.ticketNumber} • {new Date(t.createdAt).toLocaleString()}
                    </div>
                  </div>
                  <StatusBadge status={t.status} />
                </div>
                <p className="text-xs text-[#494552] whitespace-pre-wrap">{t.description}</p>
                {(t.replies || []).length > 0 && (
                  <div className="pt-2 border-t border-[#f0ecf7] space-y-1.5">
                    {(t.replies || []).map((rep) => (
                      <div key={rep.id} className="p-2 rounded-lg bg-[#faf8ff] text-xs">
                        <span className="font-semibold text-[#5b14b8]">{rep.senderRole}:</span> {rep.message}
                      </div>
                    ))}
                  </div>
                )}
                <div className="flex gap-2 pt-1">
                  <input
                    value={replyText[t.id] || ''}
                    onChange={(e) => setReplyText((prev) => ({ ...prev, [t.id]: e.target.value }))}
                    placeholder="Add a reply..."
                    className="flex-1 px-3 py-1.5 rounded-lg border border-[#cbc4d4] text-xs"
                  />
                  <button
                    type="button"
                    disabled={!(replyText[t.id] || '').trim() || replyingId === t.id}
                    onClick={async () => {
                      const message = (replyText[t.id] || '').trim();
                      if (!message) return;
                      setReplyingId(t.id);
                      try {
                        await facilityAdminApi.replySupportTicket(t.id, message);
                        setReplyText((prev) => ({ ...prev, [t.id]: '' }));
                        await ticketsQ.refetch();
                      } finally {
                        setReplyingId('');
                      }
                    }}
                    className="px-3 py-1.5 rounded-lg bg-[#f3efff] text-[#5b14b8] text-xs font-semibold disabled:opacity-50"
                  >
                    Reply
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};
