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
} from 'lucide-react';
import {
  facilityAdminApi,
  fetchProtectedFacilityImage,
  resolveFacilityAssetUrl,
  useFacilityAdminQuery,
  type FacilityListRow,
  type FacilityPatientSubject,
  type HealthRecordCategory,
  type HealthRecordSubcategory,
  type SubjectType,
} from '@/services/facilityAdminService';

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
  size?: 'sm' | 'md' | 'lg';
}> = ({ src, name, size = 'md' }) => {
  const [failed, setFailed] = useState(false);
  const [blobUrl, setBlobUrl] = useState<string | null>(null);
  const isProtectedFaUrl = Boolean(src && src.includes('/api/v1/facility-admin/'));
  const resolved = isProtectedFaUrl ? blobUrl : resolveFacilityAssetUrl(src);
  const dims =
    size === 'sm' ? 'w-9 h-9 text-xs' : size === 'lg' ? 'w-16 h-16 text-lg' : 'w-11 h-11 text-sm';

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
        className={`${dims} rounded-full object-cover border border-[#e8e4ef] shrink-0 bg-[#f3efff]`}
      />
    );
  }
  return (
    <div
      className={`${dims} rounded-full bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] font-bold flex items-center justify-center shrink-0`}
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

// 1. Dashboard
export const FacilityAdminDashboardPage: React.FC = () => {
  const navigate = useNavigate();
  const { data, isLoading, error } = useFacilityAdminQuery(() => facilityAdminApi.getDashboard(), []);
  if (isLoading) return <LoadingBox text="Loading dashboard..." />;
  if (error || !data) return <ErrorBox message={error?.message} />;
  const st = data.stats || {};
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

        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
          <h2 className="text-base font-bold text-[#191c1d] mb-3">Recent Appointments</h2>
          {(data.recentAppointments || []).length === 0 ? (
            <div className="text-sm text-[#7a7583]">No appointments recorded for this facility yet.</div>
          ) : (
            <div className="divide-y divide-[#f0ecf7]">
              {(data.recentAppointments || []).map((a) => {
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
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold text-[#191c1d]">Doctor Management</h1>
          <p className="text-sm text-[#7a7583]">Doctors mapped to your facility and their read-only schedules</p>
        </div>
        <div className="relative w-full sm:w-72">
          <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#7a7583]" />
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search doctors..."
            className="w-full pl-9 pr-3 py-2 rounded-xl border border-[#cbc4d4] text-sm bg-white focus:outline-none focus:border-[#5b14b8]"
          />
        </div>
      </div>
      {isLoading ? (
        <LoadingBox text="Loading mapped doctors..." />
      ) : error ? (
        <ErrorBox message={error?.message} />
      ) : data.length === 0 ? (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-8 text-center text-sm text-[#7a7583]">
          No mapped doctors found.
        </div>
      ) : (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-[#faf8ff] text-[#494552] text-xs uppercase">
              <tr>
                <th className="px-4 py-3 text-left">Doctor</th>
                <th className="px-4 py-3 text-left">Specialty</th>
                <th className="px-4 py-3 text-left">License</th>
                <th className="px-4 py-3 text-left">Contact</th>
                <th className="px-4 py-3 text-left">Status</th>
                <th className="px-4 py-3 text-right">Patients</th>
                <th className="px-4 py-3 text-right">Appts / Done</th>
                <th className="px-4 py-3 text-right">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#f0ecf7]">
              {data.map((d) => (
                <tr key={d.id} className="hover:bg-[#faf8ff]">
                  <td className="px-4 py-3">
                    <div className="flex items-center gap-3">
                      <ProfileAvatar src={d.profilePhotoUrl} name={d.fullName} size="sm" />
                      <div className="min-w-0">
                        <div className="font-semibold text-[#191c1d] truncate">{d.fullName}</div>
                        <div className="text-xs text-[#7a7583]">{d.providerIdentifier}</div>
                      </div>
                    </div>
                  </td>
                  <td className="px-4 py-3">
                    <div>{d.specialty}</div>
                    {d.subSpecialty && <div className="text-xs text-[#7a7583]">{d.subSpecialty}</div>}
                  </td>
                  <td className="px-4 py-3 font-mono text-xs">{d.licenseNumber}</td>
                  <td className="px-4 py-3 text-xs">
                    <div>{d.email || '—'}</div>
                    <div className="text-[#7a7583]">{d.phone || '—'}</div>
                  </td>
                  <td className="px-4 py-3"><StatusBadge status={d.verificationStatus} /></td>
                  <td className="px-4 py-3 text-right font-semibold">{d.stats?.patientsAttended ?? 0}</td>
                  <td className="px-4 py-3 text-right text-xs">
                    <span className="font-semibold">{d.stats?.totalAppointments ?? 0}</span> /{' '}
                    <span className="text-emerald-700">{d.stats?.completedConsultations ?? 0}</span>
                  </td>
                  <td className="px-4 py-3 text-right">
                    <button
                      type="button"
                      onClick={() => navigate(`/facility-admin/doctors/${d.id}`)}
                      className="px-3 py-1.5 rounded-lg bg-[#f3efff] text-[#5b14b8] text-xs font-semibold hover:bg-[#e5dafc]"
                    >
                      View & Schedule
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
        className="inline-flex items-center gap-1.5 text-sm text-[#5b14b8] font-medium"
      >
        <ArrowLeft size={16} /> Back to Doctor Management
      </button>

      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div className="flex items-center gap-4 min-w-0">
          <ProfileAvatar src={doc.profilePhotoUrl} name={doc.fullName} size="lg" />
          <div className="min-w-0">
            <h1 className="text-xl font-bold text-[#191c1d] truncate">{doc.fullName}</h1>
            <div className="text-sm text-[#494552]">
              {doc.specialty}{doc.subSpecialty ? ` • ${doc.subSpecialty}` : ''} • {doc.providerIdentifier}
            </div>
            <div className="text-xs text-[#7a7583] mt-1">
              License: {doc.licenseNumber} • {doc.facility?.name} ({doc.assignmentType})
            </div>
          </div>
        </div>
        <StatusBadge status={doc.verificationStatus} />
      </div>

      <div className="grid grid-cols-2 lg:grid-cols-5 gap-3">
        <StatCard label="Patients Attended" value={doc.stats?.patientsAttended ?? 0} icon={<Users size={16} />} />
        <StatCard label="Total Appts" value={doc.stats?.totalAppointments ?? 0} icon={<CalendarDays size={16} />} />
        <StatCard label="Completed" value={doc.stats?.completedAppointments ?? 0} icon={<CheckCircle2 size={16} />} tone="bg-emerald-50 text-emerald-700" />
        <StatCard label="Upcoming" value={doc.stats?.upcomingAppointments ?? 0} icon={<Clock size={16} />} tone="bg-blue-50 text-blue-700" />
        <StatCard label="Cancelled" value={doc.stats?.cancelledAppointments ?? 0} icon={<XCircle size={16} />} tone="bg-red-50 text-red-700" />
      </div>

      <div className="flex gap-2 border-b border-[#e8e4ef]">
        {(['profile', 'schedule'] as const).map((t) => (
          <button
            key={t}
            type="button"
            onClick={() => setTab(t)}
            className={`px-4 py-2 text-sm font-semibold border-b-2 transition-colors ${
              tab === t ? 'border-[#5b14b8] text-[#5b14b8]' : 'border-transparent text-[#7a7583]'
            }`}
          >
            {t === 'profile' ? 'Profile & History' : 'Schedule'}
          </button>
        ))}
      </div>

      {tab === 'profile' ? (
        <div className="space-y-5">
          <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 grid grid-cols-1 md:grid-cols-3 gap-4 text-sm">
            <div><div className="text-xs text-[#7a7583]">License</div><div className="font-semibold">{doc.licenseNumber || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Issuing Body</div><div className="font-semibold">{doc.issuingBody || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">License Expiry</div><div className="font-semibold">{doc.licenseExpiryDate || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Email</div><div className="font-semibold">{doc.email || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Phone</div><div className="font-semibold">{doc.phone || '—'}</div></div>
            <div><div className="text-xs text-[#7a7583]">Experience</div><div className="font-semibold">{doc.yearsOfExperience ?? 0} Years</div></div>
          </div>
          <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
            <h2 className="text-base font-bold mb-3">Consultation History</h2>
            {(doc.consultationHistory || []).length === 0 ? (
              <div className="text-sm text-[#7a7583]">No consultations recorded at this facility.</div>
            ) : (
              <div className="divide-y divide-[#f0ecf7] text-sm">
                {(doc.consultationHistory || []).map((c) => (
                  <div key={c.id} className="py-2.5 flex items-center justify-between gap-2">
                    <div>
                      <span className="font-semibold">{c.patientName}</span>
                      <span className="text-xs text-[#7a7583]"> • {c.appointmentDate} {c.startTime}–{c.endTime} • {c.type}</span>
                    </div>
                    <StatusBadge status={c.status} />
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      ) : (
        <div className="space-y-5">
          {/* Weekly Timetable */}
          <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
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

          <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="inline-flex rounded-xl border border-[#e8e4ef] overflow-hidden">
                {(['day', 'week', 'month'] as const).map((v) => (
                  <button
                    key={v}
                    type="button"
                    onClick={() => setView(v)}
                    className={`px-4 py-1.5 text-xs font-semibold capitalize ${
                      view === v ? 'bg-[#5b14b8] text-white' : 'bg-white text-[#494552]'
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
                className="px-3 py-1.5 rounded-xl border border-[#cbc4d4] text-sm"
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
                          <div key={s.id} className="p-2.5 rounded-xl border border-[#e8e4ef] flex items-center justify-between text-xs">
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
                            className="px-3 py-1 rounded border border-[#e8e4ef] disabled:opacity-50"
                          >
                            Prev
                          </button>
                          <button
                            type="button"
                            disabled={safeSlotPage >= totalSlotPages}
                            onClick={() => setSlotPage((p) => Math.min(totalSlotPages, p + 1))}
                            className="px-3 py-1 rounded border border-[#e8e4ef] disabled:opacity-50"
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
                        <div key={a.id} className="p-2.5 rounded-xl border border-[#e8e4ef] flex items-center justify-between text-xs">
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

  useEffect(() => {
    setRecordCategory('ALL');
    setRecordSubcategory('ALL');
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
                        { key: 'MEDICAL', label: 'Medical Record', count: categoryCounts.MEDICAL },
                        { key: 'DENTAL', label: 'Dental Record', count: categoryCounts.DENTAL },
                        { key: 'VISION', label: 'Vision Record', count: categoryCounts.VISION },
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
                              {r.subcategory && r.subcategory !== 'GENERAL' && (
                                <span className="ml-1.5 px-2 py-0.5 rounded-full bg-slate-100 text-[#494552] font-medium">
                                  {r.subcategory.replace('_', ' ')}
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
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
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
export const FacilityAdminFacilityPage: React.FC = () => {
  const { data: fac, isLoading, error, refetch } = useFacilityAdminQuery(
    () => facilityAdminApi.getOwnFacility(),
    [],
  );
  const [form, setForm] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  useEffect(() => {
    if (fac) {
      setForm({
        name: fac.name || '',
        legalName: fac.legalName || '',
        facilityType: fac.facilityType || 'HOSPITAL',
        phone: fac.phone || '',
        emergencyPhone: fac.emergencyPhone || '',
        email: fac.email || '',
        website: fac.website || '',
        streetAddress: fac.streetAddress || '',
        city: fac.city || '',
        state: fac.state || '',
        country: fac.country || '',
        pinCode: fac.pinCode || '',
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

  return (
    <form onSubmit={handleSave} className="space-y-5">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold text-[#191c1d]">Facility Management</h1>
          <p className="text-sm text-[#7a7583]">Manage your assigned facility details (Code: {fac.facilityCode})</p>
        </div>
        <button
          type="submit"
          disabled={saving}
          className="px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold inline-flex items-center gap-2 disabled:opacity-60"
        >
          {saving ? <Loader2 size={16} className="animate-spin" /> : <Save size={16} />}
          Save Changes
        </button>
      </div>
      {msg && <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700">{msg}</div>}
      {err && <div className="p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700">{err}</div>}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 grid grid-cols-1 md:grid-cols-2 gap-4 text-sm">
        <div>
          <label className="block text-xs font-semibold text-[#494552] mb-1">Facility Code (Read-only)</label>
          <input value={fac.facilityCode} disabled readOnly className="w-full px-3 py-2 rounded-xl border border-[#e8e4ef] bg-slate-50" />
        </div>
        <div>
          <label className="block text-xs font-semibold text-[#494552] mb-1">Verification Status (Read-only)</label>
          <input value={fac.verificationStatus || ''} disabled readOnly className="w-full px-3 py-2 rounded-xl border border-[#e8e4ef] bg-slate-50" />
        </div>
        {[
          ['name', 'Facility Name'],
          ['legalName', 'Legal Name'],
          ['phone', 'Phone'],
          ['emergencyPhone', 'Emergency Phone'],
          ['email', 'Facility Email'],
          ['website', 'Website'],
          ['streetAddress', 'Street Address'],
          ['city', 'City'],
          ['state', 'State'],
          ['country', 'Country'],
          ['pinCode', 'Postal Code'],
          ['timezone', 'Operating Timezone'],
          ['billingCurrency', 'Billing Currency'],
        ].map(([key, label]) => (
          <div key={key}>
            <label className="block text-xs font-semibold text-[#494552] mb-1">{label}</label>
            <input
              value={form[key] || ''}
              onChange={(e) => setForm((f) => ({ ...f, [key]: e.target.value }))}
              className="w-full px-3 py-2 rounded-xl border border-[#cbc4d4] focus:outline-none focus:border-[#5b14b8]"
            />
          </div>
        ))}
      </div>
    </form>
  );
};

// 7. Office Chat, Profile, Support
export const FacilityAdminSimplePage: React.FC<{ page: 'chat' | 'profile' | 'support' }> = ({ page }) => {
  const { data: me } = useFacilityAdminQuery(() => facilityAdminApi.getMe(), []);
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
    return (
      <div className="space-y-4">
        <h1 className="text-2xl font-bold text-[#191c1d]">Profile</h1>
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 space-y-2 text-sm">
          <div><span className="text-[#7a7583]">Role:</span> <strong>Facility Admin</strong></div>
          <div><span className="text-[#7a7583]">Login Email:</span> <strong>{me?.user?.email || '—'}</strong></div>
          <div><span className="text-[#7a7583]">Assigned Facility:</span> <strong>{me?.facility?.name || '—'} ({me?.facility?.facilityCode || '—'})</strong></div>
        </div>
      </div>
    );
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
