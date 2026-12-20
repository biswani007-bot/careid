import React, { useCallback, useEffect, useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import {
  AlertTriangle,
  CalendarClock,
  CheckCircle2,
  History,
  Lock,
  Play,
  RefreshCw,
  SlidersHorizontal,
  Sparkles,
  Unlock,
  Users,
} from 'lucide-react';
import { GeneratedSlotDTO, scheduleService } from '@/services/scheduleService';
import {
  QueueAuditEventDTO,
  QueueOptimizationDTO,
  QueuePredictionDTO,
  QueueSessionDTO,
  queueService,
} from '@/services/queueService';

const formatTime = (iso?: string | null) => {
  if (!iso) return '--:--';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '--:--';
  return d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
};

export const LiveQueuePage: React.FC = () => {
  const [searchParams, setSearchParams] = useSearchParams();
  const [windows, setWindows] = useState<GeneratedSlotDTO[]>([]);
  const [selectedSlotId, setSelectedSlotId] = useState<string>(searchParams.get('slotId') || '');
  const [session, setSession] = useState<QueueSessionDTO | null>(null);
  const [prediction, setPrediction] = useState<QueuePredictionDTO | null>(null);
  const [audit, setAudit] = useState<QueueAuditEventDTO[]>([]);
  const [optimization, setOptimization] = useState<QueueOptimizationDTO | null>(null);

  const [loadingWindows, setLoadingWindows] = useState(true);
  const [loadingSession, setLoadingSession] = useState(false);
  const [mutating, setMutating] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const [showPolicy, setShowPolicy] = useState(false);
  const [showAudit, setShowAudit] = useState(false);
  const [policyMode, setPolicyMode] = useState<'MANUAL' | 'AUTONOMOUS'>('MANUAL');
  const [enableSenior, setEnableSenior] = useState(false);
  const [enableAccessibility, setEnableAccessibility] = useState(false);
  const [enableFollowUp, setEnableFollowUp] = useState(false);

  const loadWindows = useCallback(async () => {
    setLoadingWindows(true);
    setError(null);
    try {
      const today = new Date();
      const fromDate = today.toISOString().split('T')[0];
      const future = new Date(today);
      future.setDate(today.getDate() + 30);
      const toDate = future.toISOString().split('T')[0];
      const res = await scheduleService.listMySlots({ fromDate, toDate });
      const activeWindows = res.slots.filter(
        (s) => s.slotMode === 'CONSULTATION_WINDOW' && s.status !== 'CANCELLED',
      );
      setWindows(activeWindows);
      const requested = searchParams.get('slotId');
      if (requested && activeWindows.some((w) => w.id === requested)) {
        setSelectedSlotId(requested);
      } else if (activeWindows.length > 0 && !selectedSlotId) {
        setSelectedSlotId(activeWindows[0].id);
        setSearchParams({ slotId: activeWindows[0].id }, { replace: true });
      }
    } catch (err: any) {
      setError(err?.message || 'Unable to load consultation windows.');
    } finally {
      setLoadingWindows(false);
    }
  }, [searchParams, selectedSlotId, setSearchParams]);

  const loadSession = useCallback(async (slotId: string) => {
    if (!slotId) return;
    setLoadingSession(true);
    setError(null);
    try {
      const [s, pred, aud] = await Promise.all([
        queueService.getSession(slotId),
        queueService.getPredictionStatus(slotId).catch(() => null),
        queueService.getAudit(slotId).catch(() => []),
      ]);
      setSession(s);
      setPrediction(pred);
      setAudit(aud);
      setPolicyMode(s.queueMode === 'AUTONOMOUS' ? 'AUTONOMOUS' : 'MANUAL');
      setEnableSenior(Boolean(s.priorityPolicy?.enableSeniorPriority));
      setEnableAccessibility(Boolean(s.priorityPolicy?.enableAccessibilityPriority));
      setEnableFollowUp(Boolean(s.priorityPolicy?.enableFollowUpOptimization));
    } catch (err: any) {
      setError(err?.message || 'Unable to load live queue session.');
    } finally {
      setLoadingSession(false);
    }
  }, []);

  useEffect(() => {
    void loadWindows();
  }, [loadWindows]);

  useEffect(() => {
    if (selectedSlotId) {
      void loadSession(selectedSlotId);
    }
  }, [selectedSlotId, loadSession]);

  const runAction = async (fn: () => Promise<unknown>, okMsg?: string) => {
    setMutating(true);
    setError(null);
    setNotice(null);
    try {
      await fn();
      if (okMsg) setNotice(okMsg);
      if (selectedSlotId) await loadSession(selectedSlotId);
    } catch (err: any) {
      setError(err?.message || 'Queue action failed.');
    } finally {
      setMutating(false);
    }
  };

  const handlePreviewOptimization = async () => {
    if (!selectedSlotId) return;
    setMutating(true);
    setError(null);
    try {
      const plan = await queueService.previewOptimization(selectedSlotId);
      setOptimization(plan);
    } catch (err: any) {
      setError(err?.message || 'Unable to preview optimization.');
    } finally {
      setMutating(false);
    }
  };

  return (
    <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 space-y-6">
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-[#191c1d]">Live Queue</h1>
          <p className="text-sm text-[#494552] mt-0.5">
            Real-time SmartQueue consultation windows, ETA predictions, policies, and audit history.
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <Link
            to="/settings/schedule"
            className="inline-flex items-center gap-1.5 px-3 py-2 rounded-lg border border-slate-300 bg-white text-xs font-semibold text-[#28006d] hover:bg-slate-50"
          >
            <CalendarClock className="size-4" />
            Availability &amp; Windows
          </Link>
          <button
            type="button"
            onClick={() => selectedSlotId && void loadSession(selectedSlotId)}
            disabled={loadingSession || mutating || !selectedSlotId}
            className="inline-flex items-center gap-1.5 px-3 py-2 rounded-lg bg-[#006971] text-white text-xs font-semibold hover:bg-[#005258] disabled:opacity-60"
          >
            <RefreshCw className={`size-4 ${loadingSession ? 'animate-spin' : ''}`} />
            Refresh
          </button>
        </div>
      </div>

      {error && (
        <div className="rounded-xl border border-red-200 bg-red-50 p-3 flex items-center gap-2 text-sm text-red-700">
          <AlertTriangle className="size-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}
      {notice && (
        <div className="rounded-xl border border-emerald-200 bg-emerald-50 p-3 flex items-center gap-2 text-sm text-emerald-800">
          <CheckCircle2 className="size-4 shrink-0" />
          <span>{notice}</span>
        </div>
      )}

      {loadingWindows ? (
        <div className="rounded-xl border border-slate-200 bg-white p-10 text-center text-sm text-slate-500">
          Loading consultation windows...
        </div>
      ) : windows.length === 0 ? (
        <div className="rounded-xl border border-slate-200 bg-white p-10 text-center space-y-3">
          <Users className="size-8 mx-auto text-slate-400" />
          <h2 className="text-base font-semibold text-[#191c1d]">No Active Consultation Windows</h2>
          <p className="text-sm text-slate-500 max-w-md mx-auto">
            Create a Consultation Window inside Clinic Schedule &amp; Hours to manage live queue numbers,
            ETAs, and SmartQueue AI policies.
          </p>
          <Link
            to="/settings/schedule"
            className="inline-flex items-center gap-1.5 px-4 py-2 rounded-lg bg-[#5b14b8] text-white text-sm font-semibold hover:opacity-95"
          >
            Open Availability Management
          </Link>
        </div>
      ) : (
        <>
          <div className="rounded-xl border border-slate-200 bg-white p-4 flex flex-wrap items-center justify-between gap-3">
            <div className="flex items-center gap-2">
              <label htmlFor="window-select" className="text-xs font-semibold text-slate-600">
                Consultation Window:
              </label>
              <select
                id="window-select"
                value={selectedSlotId}
                onChange={(e) => {
                  setSelectedSlotId(e.target.value);
                  setOptimization(null);
                  setSearchParams({ slotId: e.target.value }, { replace: true });
                }}
                className="text-sm border border-slate-300 rounded-lg px-3 py-1.5 focus:outline-none focus:ring-2 focus:ring-[#006971]"
              >
                {windows.map((w) => (
                  <option key={w.id} value={w.id}>
                    {w.slotDate} · {w.startTime}–{w.endTime} ({w.bookedCount ?? 0}/{w.maxCapacity ?? 1} · {w.queueStatus ?? 'NOT_STARTED'})
                  </option>
                ))}
              </select>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <button
                type="button"
                onClick={() => setShowPolicy((v) => !v)}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-300 text-xs font-semibold text-slate-700 hover:bg-slate-50"
              >
                <SlidersHorizontal className="size-3.5" />
                SmartQueue Policy
              </button>
              <button
                type="button"
                onClick={() => void handlePreviewOptimization()}
                disabled={mutating || !selectedSlotId}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-[#5b14b8]/30 bg-[#f5f3ff] text-xs font-semibold text-[#5b14b8] hover:bg-[#ede9fe]"
              >
                <Sparkles className="size-3.5" />
                Preview Optimization
              </button>
              <button
                type="button"
                onClick={() => setShowAudit((v) => !v)}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-300 text-xs font-semibold text-slate-700 hover:bg-slate-50"
              >
                <History className="size-3.5" />
                Audit History ({audit.length})
              </button>
            </div>
          </div>

          {session && (
            <div className="rounded-xl border border-slate-200 bg-white p-5 space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <div className="text-lg font-bold text-[#191c1d]">
                    Booked: {session.bookedCount} / {session.maxCapacity}
                  </div>
                  <div className="text-xs text-slate-500 mt-0.5">
                    Mode: <span className="font-semibold text-slate-700">{session.queueMode || 'MANUAL'}</span> ·{' '}
                    {session.delayMinutes > 0 ? `Delay: +${session.delayMinutes} min` : 'Running on schedule'} ·{' '}
                    v{session.queueVersion}
                  </div>
                </div>
                <span className="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-semibold bg-[#e6f4f4] text-[#006971]">
                  {session.queueStatus}
                </span>
              </div>

              {prediction && (
                <div className="rounded-lg bg-[#f0f9ff] border border-sky-100 px-3 py-2 text-xs text-sky-900">
                  Estimated duration: <strong>{prediction.predictedDurationMinutes} min</strong>{' '}
                  ({prediction.confidenceRangeMinutes.lower}–{prediction.confidenceRangeMinutes.upper} min) ·{' '}
                  {prediction.predictionSource} ({prediction.modelVersion})
                </div>
              )}

              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  disabled={mutating}
                  onClick={() =>
                    void runAction(
                      () =>
                        queueService.setState(
                          session.slotId,
                          session.queueStatus === 'ACTIVE' ? 'PAUSED' : 'ACTIVE',
                        ),
                      session.queueStatus === 'ACTIVE' ? 'Queue paused.' : 'Queue started.',
                    )
                  }
                  className="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-lg bg-[#006971] text-white text-xs font-semibold hover:bg-[#005258]"
                >
                  <Play className="size-3.5" />
                  {session.queueStatus === 'ACTIVE' ? 'Pause Queue' : 'Start Queue'}
                </button>
                {[0, 10, 15, 30].map((d) => (
                  <button
                    key={d}
                    type="button"
                    disabled={mutating}
                    onClick={() =>
                      void runAction(
                        () => queueService.setDelay(session.slotId, d),
                        d === 0 ? 'Delay cleared.' : `Delay set to +${d}m.`,
                      )
                    }
                    className="px-3 py-1.5 rounded-lg border border-slate-300 text-xs font-medium text-slate-700 hover:bg-slate-50"
                  >
                    {d === 0 ? 'On Time' : `+${d}m`}
                  </button>
                ))}
              </div>
            </div>
          )}

          {showPolicy && session && (
            <div className="rounded-xl border border-slate-200 bg-white p-5 space-y-3">
              <h2 className="text-sm font-bold text-[#191c1d]">SmartQueue AI Policy</h2>
              <div className="flex items-center gap-2">
                {(['MANUAL', 'AUTONOMOUS'] as const).map((m) => (
                  <button
                    key={m}
                    type="button"
                    onClick={() => setPolicyMode(m)}
                    className={`px-3 py-1.5 rounded-lg text-xs font-semibold border ${
                      policyMode === m
                        ? 'bg-[#5b14b8] text-white border-[#5b14b8]'
                        : 'bg-white text-slate-700 border-slate-300'
                    }`}
                  >
                    {m}
                  </button>
                ))}
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-2 text-xs">
                <label className="flex items-center gap-2 p-2 rounded-lg bg-slate-50">
                  <input type="checkbox" checked={enableSenior} onChange={(e) => setEnableSenior(e.target.checked)} />
                  Senior-Citizen Priority
                </label>
                <label className="flex items-center gap-2 p-2 rounded-lg bg-slate-50">
                  <input type="checkbox" checked={enableAccessibility} onChange={(e) => setEnableAccessibility(e.target.checked)} />
                  Accessibility Accommodation
                </label>
                <label className="flex items-center gap-2 p-2 rounded-lg bg-slate-50">
                  <input type="checkbox" checked={enableFollowUp} onChange={(e) => setEnableFollowUp(e.target.checked)} />
                  Follow-Up Optimization
                </label>
              </div>
              <button
                type="button"
                disabled={mutating}
                onClick={() =>
                  void runAction(
                    () =>
                      queueService.updatePolicy(session.slotId, {
                        queueMode: policyMode,
                        enableSeniorPriority: enableSenior,
                        enableAccessibilityPriority: enableAccessibility,
                        enableFollowUpOptimization: enableFollowUp,
                      }),
                    'SmartQueue policy updated.',
                  )
                }
                className="px-4 py-2 rounded-lg bg-[#006971] text-white text-xs font-semibold hover:bg-[#005258]"
              >
                Save Policy
              </button>
            </div>
          )}

          {optimization && session && (
            <div className="rounded-xl border border-[#5b14b8]/25 bg-[#f5f3ff] p-4 space-y-2 text-xs">
              <div className="flex items-center justify-between gap-2">
                <span className="font-bold text-[#28006d]">
                  Optimization Preview ({optimization.source}) · {optimization.changedCount} move(s)
                </span>
                <button
                  type="button"
                  disabled={mutating || optimization.changedCount === 0}
                  onClick={() =>
                    void runAction(async () => {
                      await queueService.applyOptimization(
                        session.slotId,
                        optimization.queueVersion,
                        optimization.recommendedOrder.map((r) => r.appointmentId),
                      );
                      setOptimization(null);
                    }, 'Optimization applied.')
                  }
                  className="px-3 py-1 rounded-md bg-[#5b14b8] text-white font-semibold disabled:opacity-50"
                >
                  Apply Recommended Order
                </button>
              </div>
            </div>
          )}

          {session && (
            <div className="rounded-xl border border-slate-200 bg-white overflow-x-auto">
              <table className="min-w-full divide-y divide-slate-200 text-sm">
                <thead className="bg-slate-50 text-xs font-semibold text-slate-600 uppercase">
                  <tr>
                    <th className="px-4 py-3 text-left">Q# / Pos</th>
                    <th className="px-4 py-3 text-left">Patient</th>
                    <th className="px-4 py-3 text-left">Status</th>
                    <th className="px-4 py-3 text-left">ETA</th>
                    <th className="px-4 py-3 text-right">Actions</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {session.entries.length === 0 ? (
                    <tr>
                      <td colSpan={5} className="px-4 py-10 text-center text-slate-500">
                        No patients booked in this consultation window yet.
                      </td>
                    </tr>
                  ) : (
                    session.entries.map((e) => (
                      <tr key={e.appointmentId} className="hover:bg-slate-50/70">
                        <td className="px-4 py-3 font-semibold text-[#191c1d]">
                          Q#{e.queueNumber} · #{e.currentPosition}
                        </td>
                        <td className="px-4 py-3">{e.patientName}</td>
                        <td className="px-4 py-3">
                          <span className="inline-flex px-2 py-0.5 rounded-full text-xs font-semibold bg-slate-100 text-slate-700">
                            {e.status}
                          </span>
                        </td>
                        <td className="px-4 py-3 text-xs text-slate-600">
                          {formatTime(e.etaStartUtc)} – {formatTime(e.etaEndUtc)}
                        </td>
                        <td className="px-4 py-3 text-right space-x-1 whitespace-nowrap text-xs">
                          {(e.status === 'SCHEDULED' || e.status === 'CONFIRMED') && (
                            <button type="button" disabled={mutating} onClick={() => void runAction(() => queueService.checkIn(session.slotId, e.appointmentId))} className="px-2 py-1 rounded border border-slate-300 hover:bg-slate-100">
                              Check In
                            </button>
                          )}
                          {!['IN_PROGRESS', 'COMPLETED', 'CANCELLED'].includes(e.status) && (
                            <button type="button" disabled={mutating} onClick={() => void runAction(() => queueService.startConsultation(session.slotId, e.appointmentId))} className="px-2 py-1 rounded bg-[#006971] text-white">
                              Start
                            </button>
                          )}
                          {e.status === 'IN_PROGRESS' && (
                            <button type="button" disabled={mutating} onClick={() => void runAction(() => queueService.completeConsultation(session.slotId, e.appointmentId))} className="px-2 py-1 rounded bg-emerald-600 text-white">
                              Complete
                            </button>
                          )}
                          <button
                            type="button"
                            disabled={mutating}
                            onClick={() => void runAction(() => queueService.setLock(session.slotId, e.appointmentId, !e.isPositionLocked))}
                            className="inline-flex items-center gap-1 px-2 py-1 rounded border border-slate-300 hover:bg-slate-100"
                          >
                            {e.isPositionLocked ? <Unlock className="size-3" /> : <Lock className="size-3" />}
                            {e.isPositionLocked ? 'Unlock' : 'Lock'}
                          </button>
                          <button
                            type="button"
                            disabled={mutating}
                            onClick={() =>
                              void runAction(() =>
                                queueService.setPriority(
                                  session.slotId,
                                  e.appointmentId,
                                  e.priorityLevel === 'DOCTOR_PRIORITY' ? 'ROUTINE' : 'DOCTOR_PRIORITY',
                                ),
                              )
                            }
                            className="px-2 py-1 rounded border border-slate-300 hover:bg-slate-100"
                          >
                            {e.priorityLevel === 'DOCTOR_PRIORITY' ? 'Routine' : 'Priority'}
                          </button>
                          {e.currentPosition > 1 && (
                            <button type="button" disabled={mutating} onClick={() => void runAction(() => queueService.reorder(session.slotId, e.appointmentId, e.currentPosition - 1))} className="px-2 py-1 rounded border border-slate-300 hover:bg-slate-100">
                              Move Up
                            </button>
                          )}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          )}

          {showAudit && (
            <div className="rounded-xl border border-slate-200 bg-white p-4 space-y-2">
              <h2 className="text-sm font-bold text-[#191c1d]">Queue Audit History</h2>
              {audit.length === 0 ? (
                <p className="text-xs text-slate-500">No audit events recorded for this window yet.</p>
              ) : (
                <ul className="divide-y divide-slate-100 text-xs">
                  {audit.slice(0, 20).map((ev) => (
                    <li key={ev.id} className="py-2 flex items-center justify-between gap-2">
                      <div>
                        <span className="font-semibold text-slate-800">{ev.action}</span>
                        {ev.reason && <span className="text-slate-500 ml-2">{ev.reason}</span>}
                      </div>
                      <span className="text-slate-400">{formatTime(ev.createdAt)}</span>
                    </li>
                  ))}
                </ul>
              )}
            </div>
          )}
        </>
      )}
    </div>
  );
};
