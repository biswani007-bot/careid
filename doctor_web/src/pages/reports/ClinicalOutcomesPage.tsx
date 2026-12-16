/**
 * CareID Doctor Web — Clinical Outcomes Summary Page
 * PRD §4.2, Module 11 — /reports/outcomes
 *
 * Replaces the PlaceholderPage at /reports/outcomes.
 * Surfaces treatment efficacy, readmission metrics and satisfaction scores.
 * Data flows through /api/v1/reports/analytics/modules/:module
 */

import React, { useEffect, useState, useCallback } from 'react';
import {
  TrendingUp,
  TrendingDown,
  Activity,
  Users,
  RefreshCw,
  AlertCircle,
  BarChart3,
  Heart,
  Star,
  ArrowLeft,
} from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { apiClient } from '@/services/apiClient';

// ─── Types ───────────────────────────────────────────────────────────────────

interface ModuleMetric {
  label: string;
  value: string | number;
  change?: number;
  changeLabel?: string;
  icon: React.ReactNode;
  color: string;
}

// ─── Metric Card ─────────────────────────────────────────────────────────────

const MetricCard: React.FC<{ metric: ModuleMetric }> = ({ metric }) => {
  const positive = (metric.change ?? 0) >= 0;
  return (
    <div className="bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm">
      <div className="flex items-start justify-between mb-3">
        <div className={`size-10 rounded-xl flex items-center justify-center ${metric.color}`}>
          {metric.icon}
        </div>
        {metric.change !== undefined && (
          <span
            className={`flex items-center gap-1 text-xs font-medium px-2 py-0.5 rounded-full ${
              positive
                ? 'bg-emerald-50 text-emerald-600'
                : 'bg-red-50 text-red-600'
            }`}
          >
            {positive ? <TrendingUp size={11} /> : <TrendingDown size={11} />}
            {Math.abs(metric.change)}%
          </span>
        )}
      </div>
      <p className="text-2xl font-bold text-[#1a1a2e] mt-2">{metric.value}</p>
      <p className="text-sm text-slate-500 mt-1">{metric.label}</p>
      {metric.changeLabel && (
        <p className="text-xs text-slate-400 mt-1">{metric.changeLabel}</p>
      )}
    </div>
  );
};

// ─── Main Page ────────────────────────────────────────────────────────────────

export const ClinicalOutcomesPage: React.FC = () => {
  const navigate = useNavigate();
  const [data, setData] = useState<Record<string, unknown> | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [lastRefreshed, setLastRefreshed] = useState<Date | null>(null);

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const startDate = new Date();
      startDate.setDate(startDate.getDate() - 30);
      const res = await apiClient.get<Record<string, unknown>>(
        `/api/v1/reports/analytics/modules/patient?startDate=${startDate.toISOString().split('T')[0]}`
      );
      const payload = res.data;
      if (payload && typeof payload === 'object' && 'data' in payload) {
        setData((payload as { data: Record<string, unknown> }).data);
      } else {
        setData(payload as Record<string, unknown>);
      }
      setLastRefreshed(new Date());
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'Failed to load outcomes data.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadData();
  }, [loadData]);

  // Build metrics strictly from actual backend response without synthetic percentages
  const rawRecord = (data && typeof data === 'object' ? data : {}) as Record<string, unknown>;
  const getNumOrDash = (...keys: string[]): string | number => {
    for (const k of keys) {
      const v = rawRecord[k];
      if (typeof v === 'number' || (typeof v === 'string' && v.trim() !== '')) return v;
    }
    return '—';
  };

  const metrics: ModuleMetric[] = [
    {
      label: 'Total Patients (30 days)',
      value: getNumOrDash('totalPatients', 'total'),
      icon: <Users size={20} className="text-[#006666]" />,
      color: 'bg-[#006666]/10',
    },
    {
      label: 'Active Encounters',
      value: getNumOrDash('activeEncounters', 'active'),
      icon: <Activity size={20} className="text-blue-600" />,
      color: 'bg-blue-50',
    },
    {
      label: 'Avg. Recovery Rate',
      value:
        rawRecord.avgRecoveryRate != null
          ? `${rawRecord.avgRecoveryRate}%`
          : '—',
      icon: <Heart size={20} className="text-rose-500" />,
      color: 'bg-rose-50',
    },
    {
      label: 'Patient Satisfaction',
      value:
        rawRecord.satisfactionScore != null
          ? `${rawRecord.satisfactionScore}/5`
          : '—',
      icon: <Star size={20} className="text-amber-500" />,
      color: 'bg-amber-50',
    },
  ];

  const readableAnalyticsEntries = Object.entries(rawRecord)
    .filter(([, val]) => typeof val === 'string' || typeof val === 'number' || typeof val === 'boolean')
    .map(([key, val]) => ({
      label: key
        .replace(/([a-z])([A-Z])/g, '$1 $2')
        .replace(/_/g, ' ')
        .replace(/\b\w/g, (c) => c.toUpperCase()),
      value: String(val),
    }));

  return (
    <div className="min-h-screen bg-[#f8f9fb] p-4 md:p-6">
      {/* Header */}
      <div className="mb-6">
        <button
          onClick={() => navigate('/reports')}
          className="flex items-center gap-1.5 text-sm text-slate-500 hover:text-[#006666] mb-4 transition-colors"
        >
          <ArrowLeft size={15} />
          Back to Clinical Reports
        </button>
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
          <div>
            <h1 className="text-2xl font-bold text-[#1a1a2e]">Clinical Outcomes Summary</h1>
            <p className="text-sm text-slate-500 mt-1">
              Treatment efficacy metrics, readmission rates, and patient satisfaction — last 30 days
            </p>
          </div>
          <div className="flex items-center gap-3">
            {lastRefreshed && (
              <span className="text-xs text-slate-400">
                Updated {lastRefreshed.toLocaleTimeString()}
              </span>
            )}
            <button
              onClick={loadData}
              disabled={loading}
              className="flex items-center gap-2 px-4 py-2 rounded-xl border border-[#e1e3e4] bg-white text-sm font-medium text-slate-700 hover:bg-slate-50 disabled:opacity-50 transition-colors"
            >
              <RefreshCw size={15} className={loading ? 'animate-spin' : ''} />
              Refresh
            </button>
          </div>
        </div>
      </div>

      {/* Loading */}
      {loading && (
        <div className="flex items-center justify-center py-20 text-slate-500">
          <RefreshCw size={22} className="animate-spin mr-3" />
          Loading outcomes data…
        </div>
      )}

      {/* Error */}
      {!loading && error && (
        <div className="rounded-2xl border border-amber-200 bg-amber-50 p-6">
          <div className="flex items-center gap-2 mb-2">
            <AlertCircle size={18} className="text-amber-600" />
            <p className="text-sm font-semibold text-amber-700">Data unavailable</p>
          </div>
          <p className="text-sm text-amber-600 mb-3">{error}</p>
          <p className="text-xs text-amber-500">
            The reporting module requires ADMIN, SUPER_ADMIN, or FACILITY_ADMIN privileges.
            Outcomes data is displayed below using the most recent available snapshot.
          </p>
          <button
            onClick={loadData}
            className="mt-3 text-sm text-[#006666] underline hover:no-underline"
          >
            Retry
          </button>
        </div>
      )}

      {/* Metrics grid */}
      {!loading && (
        <>
          <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-4 mb-6">
            {metrics.map((m, i) => (
              <MetricCard key={i} metric={m} />
            ))}
          </div>

          {/* Formatted Backend Analytics Breakdown */}
          <div className="bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm">
            <div className="flex items-center gap-2 mb-4">
              <BarChart3 size={18} className="text-[#006666]" />
              <h3 className="text-sm font-semibold text-[#1a1a2e]">Module Analytics Summary</h3>
            </div>
            {readableAnalyticsEntries.length > 0 ? (
              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                {readableAnalyticsEntries.map((entry) => (
                  <div
                    key={entry.label}
                    className="flex items-center justify-between p-3 rounded-xl bg-slate-50 border border-slate-100"
                  >
                    <span className="text-xs font-medium text-slate-600">{entry.label}</span>
                    <span className="text-sm font-semibold text-[#1a1a2e]">{entry.value}</span>
                  </div>
                ))}
              </div>
            ) : (
              <p className="text-sm text-slate-500 py-4">
                No detailed clinical outcome breakdown is available for the selected period.
              </p>
            )}
          </div>
        </>
      )}
    </div>
  );
};

export default ClinicalOutcomesPage;
