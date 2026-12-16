import { useEffect, useMemo, useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { Calendar, Search } from 'lucide-react';
import { apiClient } from '@/services/apiClient';
import { doctorPetService, type VeterinaryAppointment } from '@/services/doctorPetService';

type VetAppointmentFilterTab =
  | 'ALL'
  | 'SCHEDULED'
  | 'CONFIRMED'
  | 'IN_PROGRESS'
  | 'COMPLETED'
  | 'CANCELLED';

const VET_STATUS_TABS: Array<{ id: VetAppointmentFilterTab; label: string }> = [
  { id: 'ALL', label: 'All' },
  { id: 'SCHEDULED', label: 'Scheduled' },
  { id: 'CONFIRMED', label: 'Confirmed' },
  { id: 'IN_PROGRESS', label: 'In Progress' },
  { id: 'COMPLETED', label: 'Completed' },
  { id: 'CANCELLED', label: 'Cancelled' },
];

export function VeterinaryAppointmentsPage() {
  const [page, setPage] = useState(1);
  const [revision, setRevision] = useState(0);
  const [appointments, setAppointments] = useState<VeterinaryAppointment[]>([]);
  const [hasMore, setHasMore] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [statusFilter, setStatusFilter] = useState<VetAppointmentFilterTab>('ALL');
  const [searchQuery, setSearchQuery] = useState('');

  const [action, setAction] = useState<{ appointment: VeterinaryAppointment; type: 'cancel' | 'reschedule' } | null>(null);
  const [saving, setSaving] = useState(false);
  const [actionError, setActionError] = useState('');

  async function submitAction(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!action || saving) return;
    const data = new FormData(event.currentTarget);
    const cancellationReason = String(data.get('reason') ?? '').trim();
    if (action.type === 'cancel' && !cancellationReason) {
      setActionError('Enter a cancellation reason.');
      return;
    }

    const payload = action.type === 'cancel'
      ? { cancellationReason }
      : { appointmentDate: data.get('date'), startTime: data.get('time') };
    setSaving(true);
    setActionError('');
    try {
      await apiClient.put(`/api/v1/appointments/${encodeURIComponent(action.appointment.id)}/${action.type}`, payload);
      setAction(null);
      setRevision((value) => value + 1);
    } catch (error) {
      setActionError(error instanceof Error ? error.message : 'Could not update the appointment.');
    } finally {
      setSaving(false);
    }
  }

  useEffect(() => {
    let active = true;
    setLoading(true);
    setError('');
    doctorPetService.getAssignedAppointments({ page }).then(
      (result) => {
        if (!active) return;
        setAppointments(result.items);
        setHasMore(result.hasMore);
        setLoading(false);
      },
      () => {
        if (!active) return;
        setAppointments([]);
        setHasMore(false);
        setError('Could not load your pet appointments.');
        setLoading(false);
      },
    );
    return () => { active = false; };
  }, [page, revision]);

  const statusCounts = useMemo(() => {
    const counts: Record<VetAppointmentFilterTab, number> = {
      ALL: appointments.length,
      SCHEDULED: 0,
      CONFIRMED: 0,
      IN_PROGRESS: 0,
      COMPLETED: 0,
      CANCELLED: 0,
    };
    for (const appt of appointments) {
      const s = String(appt.status || '').toUpperCase() as VetAppointmentFilterTab;
      if (s in counts && s !== 'ALL') {
        counts[s] += 1;
      }
    }
    return counts;
  }, [appointments]);

  const filteredAppointments = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return appointments.filter((appt) => {
      if (statusFilter !== 'ALL' && String(appt.status || '').toUpperCase() !== statusFilter) {
        return false;
      }
      if (q) {
        const matchesPet = (appt.petName || '').toLowerCase().includes(q);
        const matchesSpecies = (appt.species || '').toLowerCase().includes(q);
        const matchesGuardian = (appt.guardianName || '').toLowerCase().includes(q);
        const matchesReason = (appt.reason || '').toLowerCase().includes(q);
        if (!matchesPet && !matchesSpecies && !matchesGuardian && !matchesReason) {
          return false;
        }
      }
      return true;
    });
  }, [appointments, statusFilter, searchQuery]);

  return (
    <section className="space-y-4 pb-8">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <h1 className="flex items-center gap-2 text-2xl font-bold text-[#191c1d]">
          <Calendar className="size-6 shrink-0 text-[#3f1d8b]" aria-hidden="true" />
          Pet Appointments
        </h1>
        <div className="relative w-full sm:w-64">
          <Search className="size-4 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2" aria-hidden="true" />
          <input
            type="text"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Search pet, guardian, reason..."
            aria-label="Search pet appointments"
            className="w-full h-9 pl-9 pr-3 text-xs bg-white border border-slate-200 rounded-lg focus:outline-none focus:ring-2 focus:ring-[#3f1d8b]"
          />
        </div>
      </div>

      {/* Status Filter Tabs with Count Badges */}
      <div className="flex flex-wrap items-center gap-2" role="tablist" aria-label="Appointment status filters">
        {VET_STATUS_TABS.map((tab) => {
          const active = statusFilter === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              onClick={() => setStatusFilter(tab.id)}
              className={`h-9 px-3.5 rounded-full text-xs font-semibold flex items-center gap-2 transition-colors cursor-pointer ${
                active
                  ? 'bg-[#3f1d8b] text-white shadow-xs'
                  : 'bg-white border border-slate-200 text-slate-700 hover:bg-slate-50'
              }`}
            >
              <span>{tab.label}</span>
              <span
                className={`px-1.5 py-0.5 rounded-full text-[10px] font-bold ${
                  active ? 'bg-white/20 text-white' : 'bg-slate-100 text-slate-600'
                }`}
              >
                {statusCounts[tab.id]}
              </span>
            </button>
          );
        })}
      </div>

      {loading ? <p role="status">Loading pet appointments…</p> : error ? (
        <div role="alert" className="rounded-xl border border-red-200 bg-red-50 p-4 text-red-800">
          {error} <button type="button" className="font-semibold underline" onClick={() => setRevision((value) => value + 1)}>Retry</button>
        </div>
      ) : filteredAppointments.length === 0 ? (
        <div className="rounded-xl border border-[#e1e3e4] bg-white p-5 flex flex-wrap items-center justify-between gap-3">
          <p className="text-sm text-[#494552]">
            {appointments.length === 0
              ? 'No assigned pet appointments on this page.'
              : 'No pet appointments match the selected filter.'}
          </p>
          {(statusFilter !== 'ALL' || searchQuery.trim() !== '') && (
            <button
              type="button"
              onClick={() => {
                setStatusFilter('ALL');
                setSearchQuery('');
              }}
              className="text-xs font-semibold text-[#3f1d8b] hover:underline cursor-pointer"
            >
              Clear filters
            </button>
          )}
        </div>
      ) : (
        <ul className="grid grid-cols-1 gap-4 sm:grid-cols-2">
          {filteredAppointments.map((appointment) => (
            <li key={appointment.id} className="min-w-0 rounded-xl border border-[#e1e3e4] bg-white p-4 shadow-sm [overflow-wrap:anywhere]">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <h2 className="font-semibold text-[#191c1d]">{appointment.petName} <span className="text-sm font-normal text-[#494552]">{appointment.species}</span></h2>
                <span className="rounded-full bg-purple-50 px-2 py-1 text-xs font-semibold capitalize text-[#3f1d8b]">
                  {appointment.status.toLowerCase().replace(/_/g, ' ')}
                </span>
              </div>
              <dl className="mt-3 space-y-2 text-sm text-[#494552]">
                <div><dt className="font-semibold">Appointment</dt><dd>{appointment.appointmentDate} · {appointment.startTime}–{appointment.endTime}{appointment.timezone ? ` (${appointment.timezone})` : ''}</dd></div>
                <div><dt className="font-semibold">Guardian</dt><dd>{appointment.guardianName || 'Unavailable'}</dd></div>
                {appointment.reason && <div><dt className="font-semibold">Reason</dt><dd>{appointment.reason}</dd></div>}
              </dl>
              <div className="mt-4 flex flex-wrap items-center gap-3 text-sm">
                {['SCHEDULED', 'CONFIRMED'].includes(appointment.status) && (
                  <button
                    type="button"
                    disabled={saving}
                    className="rounded-lg bg-[#006971] px-3 py-1.5 font-semibold text-white hover:bg-[#00555c]"
                    onClick={async () => {
                      setSaving(true);
                      setActionError('');
                      try {
                        await doctorPetService.startConsultation(appointment.id);
                        window.location.href = `/veterinary/pets?petId=${encodeURIComponent(appointment.petId)}&appointmentId=${encodeURIComponent(appointment.id)}&status=IN_PROGRESS&tab=encounters`;
                      } catch (err) {
                        setActionError(err instanceof Error ? err.message : 'Could not start consultation.');
                        setSaving(false);
                      }
                    }}
                  >
                    Start Consultation
                  </button>
                )}
                <Link
                  to={`/veterinary/pets?petId=${encodeURIComponent(appointment.petId)}&appointmentId=${encodeURIComponent(appointment.id)}&status=${encodeURIComponent(appointment.status)}&tab=encounters`}
                  className="font-semibold text-[#3f1d8b] hover:underline"
                >
                  {appointment.status === 'IN_PROGRESS' ? 'Continue Consultation' : 'Open animal chart'}
                </Link>
                {!['CANCELLED', 'COMPLETED', 'NO_SHOW'].includes(appointment.status) && (
                  <>
                    {appointment.status !== 'IN_PROGRESS' && (
                      <button type="button" disabled={saving} className="text-[#3f1d8b] hover:underline" onClick={() => {
                        setActionError('');
                        setAction({ appointment, type: 'reschedule' });
                      }}>Reschedule</button>
                    )}
                    <button type="button" disabled={saving} className="text-[#ba1a1a] hover:underline" onClick={() => {
                      setActionError('');
                      setAction({ appointment, type: 'cancel' });
                    }}>Cancel appointment</button>
                  </>
                )}
              </div>
              {action?.appointment.id === appointment.id && (
                <form key={action.type} className="mt-4 space-y-3 rounded-xl bg-slate-50 p-3 text-sm" onSubmit={submitAction}>
                  {action.type === 'cancel' ? (
                    <label className="block">
                      Cancellation reason
                      <textarea name="reason" autoFocus required className="mt-1 block w-full rounded-lg border border-slate-300 p-2" />
                    </label>
                  ) : (
                    <div className="grid gap-3 sm:grid-cols-2">
                      <label className="block">Appointment date
                        <input name="date" type="date" autoFocus required defaultValue={appointment.appointmentDate} className="mt-1 block w-full min-w-0 rounded-lg border border-slate-300 p-2" />
                      </label>
                      <label className="block">Start time {appointment.timezone && `(${appointment.timezone})`}
                        <input name="time" type="time" required defaultValue={appointment.startTime} className="mt-1 block w-full min-w-0 rounded-lg border border-slate-300 p-2" />
                      </label>
                    </div>
                  )}
                  {actionError && <p role="alert" className="text-red-800">{actionError}</p>}
                  <div className="flex flex-wrap gap-2">
                    <button type="submit" disabled={saving} className="rounded-lg bg-[#3f1d8b] px-3 py-2 font-semibold text-white disabled:opacity-50">
                      {saving ? 'Saving…' : action.type === 'cancel' ? 'Confirm cancellation' : 'Save time'}
                    </button>
                    <button type="button" disabled={saving} className="px-3 py-2 text-slate-700" onClick={() => setAction(null)}>Back</button>
                  </div>
                </form>
              )}
            </li>
          ))}
        </ul>
      )}
      {(page > 1 || hasMore) && (
        <div className="flex flex-wrap items-center gap-3 text-sm">
          <button type="button" className="rounded-lg border border-purple-200 px-3 py-2 text-[#3f1d8b] disabled:opacity-50" disabled={loading || page === 1} onClick={() => setPage(page - 1)}>Previous</button>
          <span>Page {page}</span>
          <button type="button" className="rounded-lg border border-purple-200 px-3 py-2 text-[#3f1d8b] disabled:opacity-50" disabled={loading || !hasMore} onClick={() => setPage(page + 1)}>Next</button>
        </div>
      )}
    </section>
  );
}

