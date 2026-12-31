import React, { useCallback, useEffect, useState } from 'react';
import {
  Activity,
  AlertCircle,
  Building2,
  CheckCircle2,
  Clock,
  Database,
  Info,
  KeyRound,
  Loader2,
  PlugZap,
  Power,
  RefreshCw,
  Save,
  ShieldCheck,
  Trash2,
  Unplug,
  XCircle,
} from 'lucide-react';
import {
  openDentalApi,
  type OpenDentalConfig,
  type OpenDentalPanelMode,
  type OpenDentalSyncRecord,
} from '@/services/openDentalService';

export interface OpenDentalSettingsPanelProps {
  mode: OpenDentalPanelMode;
}

const formatTimestamp = (iso?: string | null): string => {
  if (!iso) return 'Never';
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso;
  return dt.toLocaleString();
};

const getErrorMessage = (err: unknown, fallback: string): string =>
  err instanceof Error && err.message ? err.message : fallback;

const StatusPill: React.FC<{ status: string; isActive?: boolean }> = ({ status, isActive }) => {
  const s = String(status || '').toUpperCase();
  if (isActive && s === 'CONNECTED') {
    return (
      <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200">
        <CheckCircle2 size={13} /> Connected & Active
      </span>
    );
  }
  if (s === 'CONNECTED') {
    return (
      <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-blue-50 text-blue-700 border border-blue-200">
        <CheckCircle2 size={13} /> Verified (Inactive)
      </span>
    );
  }
  if (s === 'ERROR') {
    return (
      <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-red-50 text-red-700 border border-red-200">
        <XCircle size={13} /> Connection Error
      </span>
    );
  }
  if (s === 'DISCONNECTED') {
    return (
      <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-amber-50 text-amber-800 border border-amber-200">
        <Unplug size={13} /> Disconnected
      </span>
    );
  }
  return (
    <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-slate-100 text-slate-700 border border-slate-200">
      <Clock size={13} /> Not Configured
    </span>
  );
};

export const OpenDentalSettingsPanel: React.FC<OpenDentalSettingsPanelProps> = ({ mode }) => {
  const [selectedFacilityId, setSelectedFacilityId] = useState<string | undefined>(undefined);
  const [config, setConfig] = useState<OpenDentalConfig | null>(null);
  const [syncRecords, setSyncRecords] = useState<OpenDentalSyncRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadErr, setLoadErr] = useState('');

  // Form state (never persists credentials in localStorage/sessionStorage)
  const [baseUrl, setBaseUrl] = useState('https://api.opendental.com/api/v1');
  const [developerKey, setDeveloperKey] = useState('');
  const [customerKey, setCustomerKey] = useState('');

  // Operation state
  const [busyAction, setBusyAction] = useState<string | null>(null);
  const [bannerMsg, setBannerMsg] = useState('');
  const [bannerErr, setBannerErr] = useState('');
  const [confirmModal, setConfirmModal] = useState<'disconnect' | 'delete' | null>(null);
  const [showRecords, setShowRecords] = useState(false);

  const loadAll = useCallback(
    async (facilityId?: string) => {
      setLoading(true);
      setLoadErr('');
      try {
        const cfg = await openDentalApi.getConfig(mode, facilityId);
        setConfig(cfg);
        setBaseUrl(cfg.baseUrl || 'https://api.opendental.com/api/v1');
        if (!facilityId && cfg.facilityId) {
          setSelectedFacilityId(cfg.facilityId);
        }
        if (cfg.configured) {
          const recs = await openDentalApi.getSyncRecords(mode, cfg.facilityId).catch(() => []);
          setSyncRecords(Array.isArray(recs) ? recs : []);
        } else {
          setSyncRecords([]);
        }
      } catch (err) {
        setLoadErr(getErrorMessage(err, 'Unable to load OpenDental integration settings.'));
      } finally {
        setLoading(false);
      }
    },
    [mode],
  );

  useEffect(() => {
    loadAll(selectedFacilityId);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [mode, selectedFacilityId]);

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    setBannerMsg('');
    setBannerErr('');

    if (!config?.configured && (!developerKey.trim() || !customerKey.trim())) {
      setBannerErr('Both Developer API Key and Customer API Key are required for initial setup.');
      return;
    }

    setBusyAction('save');
    try {
      const updated = await openDentalApi.upsertConfig(mode, {
        facilityId: selectedFacilityId,
        baseUrl: baseUrl.trim(),
        ...(developerKey.trim() ? { developerKey: developerKey.trim() } : {}),
        ...(customerKey.trim() ? { customerKey: customerKey.trim() } : {}),
      });
      setConfig(updated);
      setDeveloperKey('');
      setCustomerKey('');
      setBannerMsg(
        'OpenDental credentials saved securely. Run "Test Connection" to verify connectivity.',
      );
    } catch (err) {
      setBannerErr(getErrorMessage(err, 'Failed to save OpenDental credentials.'));
    } finally {
      setBusyAction(null);
    }
  };

  const handleTest = async () => {
    setBannerMsg('');
    setBannerErr('');
    setBusyAction('test');
    try {
      const res = await openDentalApi.testConnection(mode, selectedFacilityId);
      setConfig(res.config);
      if (res.test.success) {
        setBannerMsg(res.test.message);
      } else {
        setBannerErr(res.test.message);
      }
    } catch (err) {
      setBannerErr(getErrorMessage(err, 'Connection test failed.'));
    } finally {
      setBusyAction(null);
    }
  };

  const handleActivate = async () => {
    setBannerMsg('');
    setBannerErr('');
    setBusyAction('activate');
    try {
      const updated = await openDentalApi.activate(mode, selectedFacilityId);
      setConfig(updated);
      setBannerMsg('OpenDental integration activated for this facility.');
    } catch (err) {
      setBannerErr(getErrorMessage(err, 'Failed to activate OpenDental integration.'));
    } finally {
      setBusyAction(null);
    }
  };

  const handleDisconnect = async () => {
    setConfirmModal(null);
    setBannerMsg('');
    setBannerErr('');
    setBusyAction('disconnect');
    try {
      const updated = await openDentalApi.disconnect(mode, selectedFacilityId);
      setConfig(updated);
      setBannerMsg('OpenDental integration disconnected. Saved credentials are preserved.');
    } catch (err) {
      setBannerErr(getErrorMessage(err, 'Failed to disconnect OpenDental integration.'));
    } finally {
      setBusyAction(null);
    }
  };

  const handleDelete = async () => {
    setConfirmModal(null);
    setBannerMsg('');
    setBannerErr('');
    setBusyAction('delete');
    try {
      const res = await openDentalApi.deleteConfig(mode, selectedFacilityId);
      setConfig(res.config);
      setBaseUrl(res.config.baseUrl || 'https://api.opendental.com/api/v1');
      setDeveloperKey('');
      setCustomerKey('');
      setSyncRecords([]);
      setBannerMsg(
        'OpenDental configuration and sync metadata deleted. CareID patient and clinical records were not affected.',
      );
    } catch (err) {
      setBannerErr(getErrorMessage(err, 'Failed to delete OpenDental configuration.'));
    } finally {
      setBusyAction(null);
    }
  };

  const handleSync = async () => {
    setBannerMsg('');
    setBannerErr('');
    setBusyAction('sync');
    try {
      const res = await openDentalApi.syncNow(mode, {
        facilityId: selectedFacilityId,
      });
      setConfig(res.config);
      const recs = await openDentalApi
        .getSyncRecords(mode, selectedFacilityId)
        .catch(() => []);
      setSyncRecords(Array.isArray(recs) ? recs : []);
      if (res.status === 'SUCCESS') {
        setBannerMsg(
          `Sync completed: ${res.counts.providers ?? 0} providers, ${res.counts.patients ?? 0} patients, ${res.counts.appointments ?? 0} appointments.`,
        );
      } else {
        setBannerErr(
          `Sync ${res.status.toLowerCase()}: ${res.errors.join(' | ') || 'One or more resources failed.'}`,
        );
      }
    } catch (err) {
      setBannerErr(getErrorMessage(err, 'OpenDental synchronization failed.'));
    } finally {
      setBusyAction(null);
    }
  };

  if (loading && !config) {
    return (
      <div className="p-10 flex items-center justify-center gap-2 text-sm text-[#7a7583]">
        <Loader2 size={18} className="animate-spin text-[#5b14b8]" />
        Loading OpenDental EHR settings...
      </div>
    );
  }

  if (loadErr && !config) {
    return (
      <div className="p-4 rounded-xl bg-red-50 border border-red-200 text-sm text-red-700 flex items-center gap-2">
        <AlertCircle size={18} className="shrink-0" />
        <span>{loadErr}</span>
      </div>
    );
  }

  if (!config) return null;

  const isBusy = Boolean(busyAction);
  const canSwitchFacility =
    mode === 'doctor' && (config.availableFacilities || []).length > 1;

  return (
    <div className="space-y-5 max-w-5xl mx-auto">
      {/* Header Card */}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_4px_rgba(25,28,29,0.04)] overflow-hidden">
        <div className="h-1.5 bg-gradient-to-r from-[#5b14b8] via-[#7c3aed] to-[#a78bfa]" />
        <div className="p-5 sm:p-6 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div className="space-y-1.5 min-w-0">
            <div className="flex flex-wrap items-center gap-2.5">
              <h1 className="text-2xl font-bold tracking-tight text-[#191c1d]">
                OpenDental EHR Integration
              </h1>
              <StatusPill status={config.connectionStatus} isActive={config.isActive} />
            </div>
            <p className="text-xs sm:text-sm text-[#60596c]">
              Shared facility-level OpenDental REST API v1 configuration for{' '}
              <strong className="text-[#191c1d]">{config.facilityName}</strong>{' '}
              <span className="font-mono text-xs px-1.5 py-0.5 rounded bg-[#f4f1f9] border border-[#e5dafc]">
                {config.facilityCode}
              </span>
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2 shrink-0">
            {canSwitchFacility && (
              <div className="flex items-center gap-1.5">
                <Building2 size={14} className="text-[#5b14b8]" />
                <select
                  value={selectedFacilityId || config.facilityId}
                  onChange={(e) => {
                    setDeveloperKey('');
                    setCustomerKey('');
                    setBannerMsg('');
                    setBannerErr('');
                    setSelectedFacilityId(e.target.value);
                  }}
                  className="px-3 py-2 rounded-xl border border-[#d6cfe3] bg-white text-xs font-semibold text-[#191c1d] focus:outline-none focus:border-[#5b14b8]"
                >
                  {config.availableFacilities.map((f) => (
                    <option key={f.id} value={f.id}>
                      {f.name} ({f.assignmentType})
                    </option>
                  ))}
                </select>
              </div>
            )}
            <button
              type="button"
              onClick={() => loadAll(selectedFacilityId)}
              disabled={loading || isBusy}
              className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl border border-[#ddd7e8] bg-white text-xs font-semibold text-[#494552] hover:bg-[#faf8ff] disabled:opacity-50"
            >
              <RefreshCw size={13} className={loading ? 'animate-spin' : ''} />
              Refresh
            </button>
          </div>
        </div>
      </div>

      {bannerMsg && (
        <div className="p-3.5 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 font-medium flex items-center gap-2">
          <CheckCircle2 size={16} className="shrink-0" />
          <span>{bannerMsg}</span>
        </div>
      )}
      {bannerErr && (
        <div className="p-3.5 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center gap-2">
          <AlertCircle size={16} className="shrink-0" />
          <span>{bannerErr}</span>
        </div>
      )}

      {/* Status Overview Strip */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-4">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583] flex items-center gap-1.5">
            <Activity size={12} className="text-[#5b14b8]" /> Connection Status
          </div>
          <div className="mt-1.5 text-sm font-bold text-[#191c1d]">
            {config.isActive && config.connectionStatus === 'CONNECTED'
              ? 'Active & Connected'
              : config.connectionStatus.replace(/_/g, ' ')}
          </div>
        </div>

        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-4">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583] flex items-center gap-1.5">
            <PlugZap size={12} className="text-[#5b14b8]" /> Last Connection Test
          </div>
          <div className="mt-1.5 text-xs font-semibold text-[#191c1d]">
            {formatTimestamp(config.lastTestAt)}
          </div>
          {config.lastTestStatus && (
            <div
              className={`mt-0.5 text-[11px] font-semibold ${
                config.lastTestStatus === 'SUCCESS' ? 'text-emerald-700' : 'text-red-600'
              }`}
            >
              {config.lastTestStatus}
            </div>
          )}
        </div>

        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-4">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583] flex items-center gap-1.5">
            <Database size={12} className="text-[#5b14b8]" /> Last Successful Sync
          </div>
          <div className="mt-1.5 text-xs font-semibold text-[#191c1d]">
            {formatTimestamp(config.lastSyncAt)}
          </div>
          {config.lastSyncStatus && (
            <div
              className={`mt-0.5 text-[11px] font-semibold ${
                config.lastSyncStatus === 'SUCCESS'
                  ? 'text-emerald-700'
                  : config.lastSyncStatus === 'PARTIAL'
                  ? 'text-amber-700'
                  : 'text-red-600'
              }`}
            >
              {config.lastSyncStatus}
            </div>
          )}
        </div>

        <div className="bg-white rounded-2xl border border-[#e8e4ef] p-4">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-[#7a7583] flex items-center gap-1.5">
            <ShieldCheck size={12} className="text-[#5b14b8]" /> Shared Scope
          </div>
          <div className="mt-1.5 text-xs font-semibold text-[#191c1d]">
            Facility-Wide (Shared)
          </div>
          <div className="mt-0.5 text-[11px] text-[#7a7583]">
            Synced between Doctor & Admin panels
          </div>
        </div>
      </div>

      {/* Latest Test / Sync Error Details */}
      {config.lastTestMessage && (
        <div
          className={`p-3.5 rounded-xl border text-xs flex items-start gap-2 ${
            config.lastTestStatus === 'SUCCESS'
              ? 'bg-emerald-50/70 border-emerald-200 text-emerald-800'
              : 'bg-amber-50 border-amber-200 text-amber-900'
          }`}
        >
          <Info size={15} className="shrink-0 mt-0.5" />
          <div>
            <span className="font-semibold">Latest test result:</span> {config.lastTestMessage}
          </div>
        </div>
      )}
      {config.lastSyncError && (
        <div className="p-3.5 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 flex items-start gap-2">
          <AlertCircle size={15} className="shrink-0 mt-0.5" />
          <div>
            <span className="font-semibold">Latest sync error:</span> {config.lastSyncError}
          </div>
        </div>
      )}

      {/* Credentials Configuration Form */}
      <form
        onSubmit={handleSave}
        className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden"
      >
        <div className="px-5 sm:px-6 py-4 border-b border-[#f1edf7] flex items-center gap-3">
          <span className="w-9 h-9 rounded-xl bg-[#f4eeff] text-[#5b14b8] flex items-center justify-center shrink-0">
            <KeyRound size={18} />
          </span>
          <div>
            <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
              API Credentials & Connection
            </h2>
            <p className="text-xs text-[#7a7583]">
              Keys are encrypted with AES-256-GCM at rest and never returned in plaintext after saving
            </p>
          </div>
        </div>

        <div className="p-5 sm:p-6 space-y-4">
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <div>
              <label className="block text-xs font-semibold text-[#494552] mb-1.5">
                Developer API Key {config.configured ? '(leave blank to keep saved key)' : '*'}
              </label>
              <input
                type="password"
                autoComplete="off"
                value={developerKey}
                onChange={(e) => setDeveloperKey(e.target.value)}
                placeholder={
                  config.hasDeveloperKey
                    ? `Saved: ${config.developerKeyMasked}`
                    : 'Enter OpenDental Developer API Key'
                }
                className="w-full px-3.5 py-2.5 rounded-xl border border-[#d6cfe3] bg-white text-sm focus:outline-none focus:border-[#5b14b8] focus:ring-2 focus:ring-[#5b14b8]/10"
              />
            </div>
            <div>
              <label className="block text-xs font-semibold text-[#494552] mb-1.5">
                Customer API Key {config.configured ? '(leave blank to keep saved key)' : '*'}
              </label>
              <input
                type="password"
                autoComplete="off"
                value={customerKey}
                onChange={(e) => setCustomerKey(e.target.value)}
                placeholder={
                  config.hasCustomerKey
                    ? `Saved: ${config.customerKeyMasked}`
                    : 'Enter office Customer API Key'
                }
                className="w-full px-3.5 py-2.5 rounded-xl border border-[#d6cfe3] bg-white text-sm focus:outline-none focus:border-[#5b14b8] focus:ring-2 focus:ring-[#5b14b8]/10"
              />
            </div>
            <div className="md:col-span-2">
              <label className="block text-xs font-semibold text-[#494552] mb-1.5">
                OpenDental API Base URL
              </label>
              <input
                type="url"
                value={baseUrl}
                onChange={(e) => setBaseUrl(e.target.value)}
                placeholder="https://api.opendental.com/api/v1"
                className="w-full px-3.5 py-2.5 rounded-xl border border-[#d6cfe3] bg-white text-sm font-mono focus:outline-none focus:border-[#5b14b8] focus:ring-2 focus:ring-[#5b14b8]/10"
              />
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2.5 pt-2 border-t border-[#f1edf7]">
            <button
              type="submit"
              disabled={isBusy}
              className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] disabled:opacity-60"
            >
              {busyAction === 'save' ? <Loader2 size={14} className="animate-spin" /> : <Save size={14} />}
              {config.configured ? 'Update Credentials' : 'Save Credentials'}
            </button>

            <button
              type="button"
              disabled={!config.configured || isBusy}
              onClick={handleTest}
              className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] text-xs font-semibold hover:bg-[#e7ddff] disabled:opacity-50"
            >
              {busyAction === 'test' ? <Loader2 size={14} className="animate-spin" /> : <PlugZap size={14} />}
              Test Connection
            </button>

            {!config.isActive ? (
              <button
                type="button"
                disabled={!config.configured || config.lastTestStatus !== 'SUCCESS' || isBusy}
                onClick={handleActivate}
                className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-emerald-600 text-white text-xs font-semibold hover:bg-emerald-700 disabled:opacity-50"
              >
                {busyAction === 'activate' ? <Loader2 size={14} className="animate-spin" /> : <Power size={14} />}
                Activate / Connect
              </button>
            ) : (
              <button
                type="button"
                disabled={isBusy}
                onClick={() => setConfirmModal('disconnect')}
                className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-amber-50 text-amber-800 border border-amber-200 text-xs font-semibold hover:bg-amber-100 disabled:opacity-50"
              >
                {busyAction === 'disconnect' ? <Loader2 size={14} className="animate-spin" /> : <Unplug size={14} />}
                Disconnect
              </button>
            )}

            <button
              type="button"
              disabled={!config.isActive || isBusy}
              onClick={handleSync}
              className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-white text-[#191c1d] border border-[#d6cfe3] text-xs font-semibold hover:bg-[#faf8ff] disabled:opacity-50"
            >
              {busyAction === 'sync' ? <Loader2 size={14} className="animate-spin" /> : <RefreshCw size={14} />}
              Sync Now
            </button>

            {config.configured && (
              <button
                type="button"
                disabled={isBusy}
                onClick={() => setConfirmModal('delete')}
                className="sm:ml-auto inline-flex items-center gap-1.5 px-3.5 py-2.5 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-semibold hover:bg-red-100 disabled:opacity-50"
              >
                <Trash2 size={14} />
                Delete Configuration
              </button>
            )}
          </div>
        </div>
      </form>

      {/* Sync Summary & Records */}
      {config.configured && (
        <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] p-5 sm:p-6 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h2 className="text-sm sm:text-base font-bold text-[#191c1d]">
                Synchronized Reference Data (Read-Only)
              </h2>
              <p className="text-xs text-[#7a7583]">
                Idempotent sync of OpenDental Providers, Patients, and Appointments. Existing CareID clinical records are never overwritten.
              </p>
            </div>
            <button
              type="button"
              onClick={() => setShowRecords((v) => !v)}
              className="text-xs font-semibold text-[#5b14b8] hover:underline"
            >
              {showRecords ? 'Hide Records' : `View Records (${syncRecords.length})`}
            </button>
          </div>

          <div className="grid grid-cols-3 gap-3">
            {[
              { label: 'Providers', value: config.syncCounts?.providers ?? 0 },
              { label: 'Patients', value: config.syncCounts?.patients ?? 0 },
              { label: 'Appointments', value: config.syncCounts?.appointments ?? 0 },
            ].map((item) => (
              <div key={item.label} className="rounded-xl bg-[#faf8ff] border border-[#ebe6f4] p-3 text-center">
                <div className="text-[11px] font-semibold uppercase text-[#7a7583]">{item.label}</div>
                <div className="text-xl font-bold text-[#191c1d] mt-0.5 tabular-nums">{item.value}</div>
              </div>
            ))}
          </div>

          {showRecords && (
            syncRecords.length === 0 ? (
              <div className="text-xs text-[#7a7583] py-4 text-center">
                No OpenDental records synchronized yet.
              </div>
            ) : (
              <div className="overflow-x-auto rounded-xl border border-[#eee9f6]">
                <table className="w-full text-xs">
                  <thead className="bg-[#f9f7fc] text-[#60596c] uppercase text-[10.5px]">
                    <tr>
                      <th className="px-3.5 py-2.5 text-left">Type</th>
                      <th className="px-3.5 py-2.5 text-left">External ID</th>
                      <th className="px-3.5 py-2.5 text-left">Summary</th>
                      <th className="px-3.5 py-2.5 text-right">Last Synced</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#f1edf7]">
                    {syncRecords.map((r) => (
                      <tr key={r.id}>
                        <td className="px-3.5 py-2 font-semibold text-[#5b14b8]">{r.resourceType}</td>
                        <td className="px-3.5 py-2 font-mono text-[#494552]">{r.externalId}</td>
                        <td className="px-3.5 py-2 text-[#191c1d]">
                          {String(r.metadata?.displayName || r.metadata?.dateTime || r.metadata?.status || '—')}
                        </td>
                        <td className="px-3.5 py-2 text-right text-[#7a7583]">{formatTimestamp(r.lastSyncedAt)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )
          )}
        </div>
      )}

      {/* Prerequisites Info Card */}
      <div className="rounded-2xl border border-[#e5dafc] bg-[#faf8ff] p-5 text-xs text-[#494552] space-y-2">
        <div className="font-bold text-[#28006d] flex items-center gap-1.5">
          <Info size={14} /> OpenDental Prerequisites
        </div>
        <ul className="list-disc pl-5 space-y-1">
          <li>Install and run the <strong>eConnector Service</strong> on the office OpenDental server (<code>eServices → eConnector Service</code>).</li>
          <li>Enable the API in OpenDental (<code>Setup → Advanced Setup → API → Enabled</code>).</li>
          <li>Use the <strong>Developer API Key</strong> and the office-specific <strong>Customer API Key</strong> (sent via <code>Authorization: ODFHIR &#123;DeveloperKey&#125;/&#123;CustomerKey&#125;</code>).</li>
          <li>Current sync scope is safe, idempotent <strong>read-only</strong> synchronization for <code>/providers</code>, <code>/patients</code>, and <code>/appointments</code>. Bidirectional writes require explicit conflict-handling approval.</li>
        </ul>
      </div>

      {/* Confirmation Modal */}
      {confirmModal && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl max-w-sm w-full p-5 space-y-4">
            <h3 className="text-base font-bold text-[#191c1d]">
              {confirmModal === 'disconnect'
                ? 'Disconnect OpenDental?'
                : 'Delete OpenDental Configuration?'}
            </h3>
            <p className="text-xs text-[#60596c]">
              {confirmModal === 'disconnect'
                ? 'This will pause synchronization for both the Doctor Panel and Facility Admin Panel at this facility. Saved credentials remain encrypted so you can reconnect later.'
                : 'This permanently deletes this facility’s OpenDental credentials and sync metadata for both panels. CareID patient records, appointments, prescriptions, and clinical notes will NOT be affected.'}
            </p>
            <div className="flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setConfirmModal(null)}
                className="px-3.5 py-2 rounded-xl border border-[#ddd7e8] text-xs font-semibold text-[#494552]"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={confirmModal === 'disconnect' ? handleDisconnect : handleDelete}
                className={`px-3.5 py-2 rounded-xl text-white text-xs font-semibold ${
                  confirmModal === 'disconnect'
                    ? 'bg-amber-600 hover:bg-amber-700'
                    : 'bg-red-600 hover:bg-red-700'
                }`}
              >
                {confirmModal === 'disconnect' ? 'Disconnect' : 'Delete Configuration'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default OpenDentalSettingsPanel;
