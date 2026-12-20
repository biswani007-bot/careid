import React, { useEffect, useState, useCallback } from 'react';
import { RefreshCw, Clock, Users, ShieldCheck, AlertTriangle } from 'lucide-react';
import { apiClient } from '../../services/apiClient';

interface QueueAuditItem {
  id: string;
  action: string;
  previousPosition?: number | null;
  newPosition?: number | null;
  reason?: string | null;
  createdAt: string;
}

interface QueueSessionOperational {
  slotId: string;
  slotDate: string;
  startTime: string;
  endTime: string;
  timezone: string;
  slotMode: string;
  maxCapacity: number;
  bookedCount: number;
  remainingCapacity: number;
  delayMinutes: number;
  queueStatus: string;
  queueVersion: number;
}

interface AdminQueueMonitorCardProps {
  slotId: string;
}

/**
 * Operational visibility card for CareID Admin Web.
 * Displays consultation window capacity, queue status, delay offset, and audit events.
 * Intentionally omits clinical details and clinical priority controls.
 */
export const AdminQueueMonitorCard: React.FC<AdminQueueMonitorCardProps> = ({ slotId }) => {
  const [session, setSession] = useState<QueueSessionOperational | null>(null);
  const [audit, setAudit] = useState<QueueAuditItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [sRes, aRes] = await Promise.all([
        apiClient.get<QueueSessionOperational>(`/api/v1/queue/sessions/${slotId}`),
        apiClient.get<QueueAuditItem[]>(`/api/v1/queue/sessions/${slotId}/audit`),
      ]);
      setSession(sRes.data ?? null);
      setAudit(Array.isArray(aRes.data) ? aRes.data.slice(0, 15) : []);
    } catch (err: any) {
      setError(err?.message || 'Unable to load queue operational metrics.');
    } finally {
      setLoading(false);
    }
  }, [slotId]);

  useEffect(() => {
    if (slotId) {
      void load();
    }
  }, [slotId, load]);

  return (
    <div className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
      <div className="flex items-center justify-between mb-3">
        <div className="flex items-center gap-2">
          <Clock className="w-4 h-4 text-teal-700" />
          <h3 className="text-sm font-semibold text-slate-900">Smart Queue Operations</h3>
        </div>
        <button
          type="button"
          onClick={load}
          disabled={loading}
          className="inline-flex items-center gap-1 rounded-md border border-slate-200 px-2.5 py-1 text-xs font-medium text-slate-700 hover:bg-slate-50"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
          Refresh
        </button>
      </div>

      {error && (
        <div className="flex items-center gap-2 rounded-lg bg-red-50 p-3 text-xs text-red-700">
          <AlertTriangle className="w-4 h-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {!error && session && (
        <div className="space-y-3">
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 text-xs">
            <div className="rounded-lg bg-slate-50 p-2.5">
              <div className="text-slate-500">Window</div>
              <div className="font-semibold text-slate-900">
                {session.startTime}–{session.endTime}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 p-2.5">
              <div className="text-slate-500 flex items-center gap-1">
                <Users className="w-3 h-3" /> Capacity
              </div>
              <div className="font-semibold text-slate-900">
                {session.bookedCount} / {session.maxCapacity}
              </div>
            </div>
            <div className="rounded-lg bg-slate-50 p-2.5">
              <div className="text-slate-500">Queue Status</div>
              <div className="font-semibold text-teal-700">{session.queueStatus}</div>
            </div>
            <div className="rounded-lg bg-slate-50 p-2.5">
              <div className="text-slate-500">Delay Offset</div>
              <div className="font-semibold text-amber-700">
                {session.delayMinutes > 0 ? `+${session.delayMinutes} min` : 'On time'}
              </div>
            </div>
          </div>

          <div>
            <div className="flex items-center gap-1.5 text-xs font-semibold text-slate-700 mb-2">
              <ShieldCheck className="w-3.5 h-3.5 text-slate-500" />
              Recent Queue Audit Events
            </div>
            {audit.length === 0 ? (
              <p className="text-xs text-slate-500">No queue audit events recorded yet.</p>
            ) : (
              <ul className="divide-y divide-slate-100 rounded-lg border border-slate-100 text-xs">
                {audit.map((ev) => (
                  <li key={ev.id} className="flex items-center justify-between px-3 py-2">
                    <span className="font-medium text-slate-800">{ev.action}</span>
                    <span className="text-slate-500">
                      {new Date(ev.createdAt).toLocaleString()}
                    </span>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </div>
      )}
    </div>
  );
};
