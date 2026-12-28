import React, { useState, useEffect } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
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
  useFacilityAdminDashboardQuery,
  useFacilityAdminDoctorsQuery,
  useFacilityAdminDoctorDetailQuery,
  useFacilityAdminDoctorScheduleQuery,
  useFacilityAdminAppointmentsQuery,
  useFacilityAdminPatientsQuery,
  useFacilityAdminHealthRecordsQuery,
  useFacilityAdminConsultationsQuery,
  useFacilityAdminPrescriptionsQuery,
  useFacilityAdminOwnFacilityQuery,
  useFacilityAdminUpdateFacilityMutation,
  useFacilityAdminMeQuery,
  useFacilityAdminChatConversationsQuery,
  useFacilityAdminChatMessagesQuery,
  useFacilityAdminSendChatMessageMutation,
  useFacilityAdminSupportTicketsQuery,
  useFacilityAdminCreateSupportTicketMutation,
  useFacilityAdminReplySupportTicketMutation,
} from '../../services/facilityAdminService';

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
  const { data, isLoading, error } = useFacilityAdminDashboardQuery();
  if (isLoading) return <LoadingBox text="Loading dashboard..." />;
  if (error || !data) return <ErrorBox message={(error as Error)?.message} />;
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
        <StatCard label="Cancelled" value={st.cancelledAppointments ?? 0} icon={<XCircle size={18} />} tone="bg-red-50 text-red-700" />
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
          <h2 className="text-base font-bold text-[#191c1d] mb-3">Doctor Activity</h2>
          {(data.doctorActivity || []).length === 0 ? (
            <div className="text-sm text-[#7a7583]">No doctors mapped to this facility yet.</div>
          ) : (
            <div className="divide-y divide-[#f0ecf7]">
              {data.doctorActivity.map((d: any) => (
                <button
                  key={d.doctorId}
                  type="button"
                  onClick={() => navigate(`/facility-admin/doctors/${d.doctorId}`)}
                  className="w-full py-3 flex items-center justify-between text-left hover:bg-[#faf8ff] px-2 rounded-lg"
                >
                  <div>
                    <div className="text-sm font-semibold text-[#191c1d]">{d.fullName}</div>
                    <div className="text-xs text-[#7a7583]">{d.specialty} • {d.providerIdentifier}</div>
                  </div>
                  <div className="text-right text-xs">
                    <div className="font-semibold text-[#5b14b8]">{d.totalAppointments} total</div>
                    <div className="text-emerald-700">{d.completedAppointments} completed</div>
                  </div>
                </button>
              ))}
            </div>
          )}
        </div>

        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5">
          <h2 className="text-base font-bold text-[#191c1d] mb-3">Recent Appointments</h2>
          {(data.recentAppointments || []).length === 0 ? (
            <div className="text-sm text-[#7a7583]">No appointments recorded for this facility yet.</div>
          ) : (
            <div className="divide-y divide-[#f0ecf7]">
              {data.recentAppointments.map((a: any) => (
                <div key={a.id} className="py-3 flex items-center justify-between gap-2">
                  <div className="min-w-0">
                    <div className="text-sm font-semibold text-[#191c1d] truncate">{a.patientName}</div>
                    <div className="text-xs text-[#7a7583] truncate">
                      {a.doctorName} • {a.appointmentDate} {a.startTime}
                    </div>
                  </div>
                  <StatusBadge status={a.status} />
                </div>
              ))}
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
  const { data = [], isLoading, error } = useFacilityAdminDoctorsQuery(search);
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
        <ErrorBox message={(error as Error)?.message} />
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
              {data.map((d: any) => (
                <tr key={d.id} className="hover:bg-[#faf8ff]">
                  <td className="px-4 py-3">
                    <div className="font-semibold text-[#191c1d]">{d.fullName}</div>
                    <div className="text-xs text-[#7a7583]">{d.providerIdentifier}</div>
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

  const { data: doc, isLoading, error } = useFacilityAdminDoctorDetailQuery(doctorId);
  const { data: sched, isLoading: schedLoading } = useFacilityAdminDoctorScheduleQuery(doctorId, view, date);

  if (isLoading) return <LoadingBox text="Loading doctor profile..." />;
  if (error || !doc) return <ErrorBox message={(error as Error)?.message} />;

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
        <div>
          <h1 className="text-xl font-bold text-[#191c1d]">{doc.fullName}</h1>
          <div className="text-sm text-[#494552]">
            {doc.specialty}{doc.subSpecialty ? ` • ${doc.subSpecialty}` : ''} • {doc.providerIdentifier}
          </div>
          <div className="text-xs text-[#7a7583] mt-1">
            License: {doc.licenseNumber} • {doc.facility?.name} ({doc.assignmentType})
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
            {t === 'profile' ? 'Profile & History' : 'Schedule (Read-Only)'}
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
                {doc.consultationHistory.map((c: any) => (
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
                <h3 className="text-sm font-bold mb-2">Consultation Slots ({sched?.rangeStart} to {sched?.rangeEnd})</h3>
                {(sched?.slots || []).length === 0 ? (
                  <div className="text-xs text-[#7a7583]">No schedule slots in this range.</div>
                ) : (
                  <div className="space-y-2">
                    {sched.slots.map((s: any) => (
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
                )}
                {(sched?.unavailablePeriods || []).length > 0 && (
                  <div className="mt-4">
                    <h4 className="text-xs font-bold uppercase text-[#7a7583] mb-2">Unavailable Periods</h4>
                    <div className="space-y-1.5">
                      {sched.unavailablePeriods.map((u: any) => (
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
                    {sched.appointments.map((a: any) => (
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

  const { data: doctors = [] } = useFacilityAdminDoctorsQuery();
  const { data, isLoading, error } = useFacilityAdminAppointmentsQuery({
    doctorId,
    status,
    startDate,
    endDate,
    search,
    page,
    limit: 20,
  });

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
          {doctors.map((d: any) => <option key={d.id} value={d.id}>{d.fullName}</option>)}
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
        <ErrorBox message={(error as Error)?.message} />
      ) : (data?.items || []).length === 0 ? (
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
              {data.items.map((a: any) => (
                <tr key={a.id} className="hover:bg-[#faf8ff]">
                  <td className="px-4 py-3">
                    <div className="font-semibold text-[#191c1d]">{a.patientName}</div>
                    <div className="text-xs text-[#7a7583] font-mono">{a.patientId.slice(0, 8)}</div>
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

// 5. Patients Subpages
export const FacilityAdminPatientsPage: React.FC<{ section: 'details' | 'records' | 'consultations' | 'prescriptions' }> = ({ section }) => {
  const [search, setSearch] = useState('');
  const patientsQ = useFacilityAdminPatientsQuery(search);
  const recordsQ = useFacilityAdminHealthRecordsQuery();
  const consultQ = useFacilityAdminConsultationsQuery();
  const rxQ = useFacilityAdminPrescriptionsQuery();

  const titles = {
    details: 'Patient Details',
    records: 'Health Records',
    consultations: 'Consultations',
    prescriptions: 'Prescriptions',
  };

  const active = section === 'details' ? patientsQ : section === 'records' ? recordsQ : section === 'consultations' ? consultQ : rxQ;
  const rows = (active.data || []) as any[];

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
            placeholder="Search patients..."
            className="w-full sm:w-64 px-3 py-2 rounded-xl border border-[#cbc4d4] text-sm bg-white"
          />
        )}
      </div>
      {active.isLoading ? (
        <LoadingBox />
      ) : active.error ? (
        <ErrorBox message={(active.error as Error)?.message} />
      ) : rows.length === 0 ? (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-8 text-center text-sm text-[#7a7583]">No records found for this facility.</div>
      ) : (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] overflow-x-auto">
          <table className="w-full text-sm">
            <tbody className="divide-y divide-[#f0ecf7]">
              {rows.map((r: any) => (
                <tr key={r.id} className="hover:bg-[#faf8ff]">
                  <td className="px-4 py-3 font-semibold">{r.fullName || r.title || r.patientName || r.prescriptionNumber}</td>
                  <td className="px-4 py-3 text-xs text-[#7a7583]">
                    {section === 'details' && `${r.gender || '—'} • ${r.dateOfBirth || '—'} • ${r.bloodGroup || '—'}`}
                    {section === 'records' && `${r.patientName} • ${r.recordType} • ${r.recordDate || '—'}`}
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
  const { data: fac, isLoading, error } = useFacilityAdminOwnFacilityQuery();
  const updateMut = useFacilityAdminUpdateFacilityMutation();
  const [form, setForm] = useState<Record<string, string>>({});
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
  if (error || !fac) return <ErrorBox message={(error as Error)?.message} />;

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    setMsg('');
    setErr('');
    try {
      await updateMut.mutateAsync(form);
      setMsg('Facility details updated successfully.');
    } catch (e: any) {
      setErr(e?.message || 'Failed to update facility.');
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
          disabled={updateMut.isPending}
          className="px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold inline-flex items-center gap-2 disabled:opacity-60"
        >
          {updateMut.isPending ? <Loader2 size={16} className="animate-spin" /> : <Save size={16} />}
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
          <input value={fac.verificationStatus} disabled readOnly className="w-full px-3 py-2 rounded-xl border border-[#e8e4ef] bg-slate-50" />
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

// 7. Office Chat (real Conversation & DirectMessage), Profile, Support (real SupportService tickets)
export const FacilityAdminSimplePage: React.FC<{ page: 'chat' | 'profile' | 'support' }> = ({ page }) => {
  const { data: me } = useFacilityAdminMeQuery();
  const [selectedConvId, setSelectedConvId] = useState<string>('');
  const [msgText, setMsgText] = useState('');
  const [chatErr, setChatErr] = useState('');

  const [subject, setSubject] = useState('');
  const [description, setDescription] = useState('');
  const [ticketErr, setTicketErr] = useState('');
  const [ticketOk, setTicketOk] = useState('');
  const [replyText, setReplyText] = useState<Record<string, string>>({});

  const convsQ = useFacilityAdminChatConversationsQuery();
  const msgsQ = useFacilityAdminChatMessagesQuery(selectedConvId || undefined);
  const sendMut = useFacilityAdminSendChatMessageMutation();

  const ticketsQ = useFacilityAdminSupportTicketsQuery();
  const createTicketMut = useFacilityAdminCreateSupportTicketMutation();
  const replyMut = useFacilityAdminReplySupportTicketMutation();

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
    const convs = (convsQ.data || []) as any[];
    const messages = (msgsQ.data?.messages || []) as any[];
    const handleSend = async (e: React.FormEvent) => {
      e.preventDefault();
      if (!selectedConvId || !msgText.trim()) return;
      setChatErr('');
      try {
        await sendMut.mutateAsync({ conversationId: selectedConvId, content: msgText.trim() });
        setMsgText('');
      } catch (err: any) {
        setChatErr(err?.message || 'Failed to send message.');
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
          <ErrorBox message={(convsQ.error as Error)?.message} />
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
                  {convs.map((c: any) => (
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
                        {c.unreadCount > 0 && (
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
                      messages.map((m: any) => (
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
                      disabled={sendMut.isPending || !msgText.trim()}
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
  const tickets = (ticketsQ.data || []) as any[];
  const handleCreateTicket = async (e: React.FormEvent) => {
    e.preventDefault();
    setTicketErr('');
    setTicketOk('');
    try {
      await createTicketMut.mutateAsync({ subject, description, category: 'GENERAL', priority: 'MEDIUM' });
      setSubject('');
      setDescription('');
      setTicketOk('Support ticket submitted successfully.');
    } catch (err: any) {
      setTicketErr(err?.message || 'Failed to submit support ticket.');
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
          disabled={createTicketMut.isPending}
          className="px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold disabled:opacity-60"
        >
          {createTicketMut.isPending ? 'Submitting...' : 'Submit Ticket'}
        </button>
      </form>

      <div className="bg-white rounded-2xl border border-[#e8e4ef] p-5 space-y-4">
        <h2 className="text-sm font-bold text-[#191c1d]">Your Facility Tickets ({tickets.length})</h2>
        {ticketsQ.isLoading ? (
          <LoadingBox text="Loading support tickets..." />
        ) : ticketsQ.error ? (
          <ErrorBox message={(ticketsQ.error as Error)?.message} />
        ) : tickets.length === 0 ? (
          <div className="text-xs text-[#7a7583]">No support tickets submitted yet.</div>
        ) : (
          <div className="space-y-4">
            {tickets.map((t: any) => (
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
                    {t.replies.map((rep: any) => (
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
                    disabled={!(replyText[t.id] || '').trim() || replyMut.isPending}
                    onClick={async () => {
                      const message = (replyText[t.id] || '').trim();
                      if (!message) return;
                      await replyMut.mutateAsync({ ticketId: t.id, message });
                      setReplyText((prev) => ({ ...prev, [t.id]: '' }));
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
