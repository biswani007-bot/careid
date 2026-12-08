import React, { useEffect, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import {
  BadgePercent,
  CheckCircle2,
  Clock,
  RefreshCw,
  XCircle,
} from 'lucide-react';
import {
  cashDiscountService,
  CashDiscountRequestItem,
} from '@/services/cashDiscountService';

export const CashDiscountRequestsPage: React.FC = () => {
  const { id: routeId } = useParams<{ id?: string }>();
  const navigate = useNavigate();

  const [requests, setRequests] = useState<CashDiscountRequestItem[]>([]);
  const [selected, setSelected] = useState<CashDiscountRequestItem | null>(null);
  const [statusFilter, setStatusFilter] = useState<string>('ALL');
  const [loading, setLoading] = useState<boolean>(true);
  const [submitting, setSubmitting] = useState<boolean>(false);
  const [error, setError] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  const [discountPercent, setDiscountPercent] = useState<string>('10');
  const [doctorNotes, setDoctorNotes] = useState<string>('');
  const [rejectionReason, setRejectionReason] = useState<string>('');
  const [counterNotes, setCounterNotes] = useState<string>('');
  const [actionTab, setActionTab] = useState<'APPROVE' | 'COUNTER' | 'REJECT'>('APPROVE');

  const loadList = async () => {
    setLoading(true);
    setError(null);
    try {
      const list = await cashDiscountService.listDoctorRequests(statusFilter);
      setRequests(list);
      if (routeId) {
        const detail = await cashDiscountService.getRequestById(routeId);
        setSelected(detail);
      } else if (list.length > 0 && !selected) {
        const detail = await cashDiscountService.getRequestById(list[0].id);
        setSelected(detail);
      }
    } catch (err: any) {
      setError(err?.response?.data?.message || err?.message || 'Failed to load requests');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void loadList();
  }, [statusFilter, routeId]);

  const selectRequest = async (id: string) => {
    navigate(`/cash-discount-requests/${id}`);
  };

  const handleApprove = async () => {
    if (!selected) return;
    const pct = Number(discountPercent);
    if (Number.isNaN(pct) || pct < 0 || pct > 100) {
      setError('Enter a valid discount percentage between 0 and 100.');
      return;
    }
    setSubmitting(true);
    setError(null);
    setSuccessMsg(null);
    try {
      const updated = await cashDiscountService.approve(selected.id, {
        approvedDiscountPercent: pct,
        doctorNotes: doctorNotes.trim() || undefined,
      });
      setSelected(updated);
      setSuccessMsg(
        updated.status === 'PENDING_SUPERVISOR_APPROVAL'
          ? 'Approved by doctor and escalated for facility supervisor approval.'
          : 'Cash discount request approved and patient notified.',
      );
      await loadList();
    } catch (err: any) {
      setError(err?.response?.data?.message || err?.message || 'Approval failed');
    } finally {
      setSubmitting(false);
    }
  };

  const handleCounterOffer = async () => {
    if (!selected) return;
    const pct = Number(discountPercent);
    if (Number.isNaN(pct) || pct < 0 || pct > 100 || !counterNotes.trim()) {
      setError('Provide a valid discount percentage and counter-offer note.');
      return;
    }
    setSubmitting(true);
    setError(null);
    setSuccessMsg(null);
    try {
      const updated = await cashDiscountService.counterOffer(selected.id, {
        counterOfferDiscountPercent: pct,
        counterOfferNotes: counterNotes.trim(),
      });
      setSelected(updated);
      setSuccessMsg('Counter offer sent to patient.');
      await loadList();
    } catch (err: any) {
      setError(err?.response?.data?.message || err?.message || 'Counter offer failed');
    } finally {
      setSubmitting(false);
    }
  };

  const handleReject = async () => {
    if (!selected) return;
    if (!rejectionReason.trim()) {
      setError('A rejection reason is required.');
      return;
    }
    setSubmitting(true);
    setError(null);
    setSuccessMsg(null);
    try {
      const updated = await cashDiscountService.reject(selected.id, {
        rejectionReason: rejectionReason.trim(),
        doctorNotes: doctorNotes.trim() || undefined,
      });
      setSelected(updated);
      setSuccessMsg('Request declined and patient notified.');
      await loadList();
    } catch (err: any) {
      setError(err?.response?.data?.message || err?.message || 'Rejection failed');
    } finally {
      setSubmitting(false);
    }
  };

  const supervisorThreshold =
    selected?.facilityPolicy?.supervisorApprovalRequiredThresholdPercent ?? 15;
  const maxCeiling = selected?.facilityPolicy?.maxDiscountCeilingPercent ?? 30;
  const previewPct = Number(discountPercent);
  const previewFinal =
    selected && !Number.isNaN(previewPct)
      ? Math.max(
          0,
          Math.round(
            (selected.referencePrice -
              (selected.referencePrice * previewPct) / 100) *
              100,
          ) / 100,
        )
      : null;

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <p className="text-xs font-bold uppercase tracking-wider text-[#5b14b8]">
            Patient Requests
          </p>
          <h1 className="text-2xl font-bold text-[#191c1d]">
            Cash Discount Requests
          </h1>
          <p className="text-sm text-[#494552]">
            Review patient-initiated discount and payment preference requests within facility policy.
          </p>
        </div>

        <div className="flex items-center gap-3">
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="h-10 rounded-lg border border-[#cbc4d4] bg-white px-3 text-sm text-[#191c1d]"
          >
            <option value="ALL">All Statuses</option>
            <option value="PENDING_DOCTOR_REVIEW">Pending Review</option>
            <option value="PENDING_SUPERVISOR_APPROVAL">Supervisor Escalation</option>
            <option value="COUNTER_OFFERED">Counter Offered</option>
            <option value="APPROVED">Approved</option>
            <option value="REJECTED">Rejected</option>
          </select>
          <button
            type="button"
            onClick={() => void loadList()}
            className="h-10 px-4 rounded-lg border border-[#cbc4d4] bg-white text-sm font-semibold text-[#191c1d] hover:bg-slate-50 flex items-center gap-2"
          >
            <RefreshCw className="size-4 text-[#5b14b8]" />
            Refresh
          </button>
        </div>
      </div>

      {error && (
        <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-800">
          {error}
        </div>
      )}
      {successMsg && (
        <div className="rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm text-emerald-800">
          {successMsg}
        </div>
      )}

      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
        {/* Incoming List */}
        <div className="lg:col-span-5 space-y-3">
          {loading ? (
            <div className="rounded-2xl border border-[#cbc4d4] bg-white p-6 text-sm text-[#494552]">
              Loading requests...
            </div>
          ) : requests.length === 0 ? (
            <div className="rounded-2xl border border-[#cbc4d4] bg-white p-6 text-sm text-[#494552]">
              No cash discount requests found.
            </div>
          ) : (
            requests.map((r) => (
              <button
                key={r.id}
                type="button"
                onClick={() => void selectRequest(r.id)}
                className={`w-full text-left rounded-2xl border p-4 transition-all bg-white ${
                  selected?.id === r.id
                    ? 'border-[#5b14b8] ring-2 ring-[#5b14b8]/15'
                    : 'border-[#cbc4d4] hover:border-[#5b14b8]/50'
                }`}
              >
                <div className="flex items-center justify-between gap-2">
                  <span className="text-xs font-bold text-[#5b14b8]">
                    {r.requestNumber}
                  </span>
                  <span className="rounded-full bg-slate-100 px-2.5 py-0.5 text-[11px] font-bold text-[#191c1d]">
                    {r.status.replace(/_/g, ' ')}
                  </span>
                </div>
                <p className="mt-1 font-bold text-[#191c1d]">
                  {r.patient?.fullName || 'Patient'}
                </p>
                <p className="text-xs text-[#494552]">
                  {r.procedure?.name} • {r.facility?.name}
                </p>
                <p className="mt-1 text-xs font-semibold text-[#00696b]">
                  Ref: {r.currency} {r.referencePrice.toFixed(2)} •{' '}
                  {r.paymentPreference === 'FINANCING' ? 'Financing' : 'Full Payment'}
                </p>
              </button>
            ))
          )}
        </div>

        {/* Detail & Review */}
        <div className="lg:col-span-7">
          {!selected ? (
            <div className="rounded-2xl border border-[#cbc4d4] bg-white p-8 text-center text-sm text-[#494552]">
              Select a request from the list to review details and apply a decision.
            </div>
          ) : (
            <div className="rounded-2xl border border-[#cbc4d4] bg-white p-6 space-y-6">
              <div className="flex flex-wrap items-start justify-between gap-3 border-b border-slate-100 pb-4">
                <div>
                  <span className="text-xs font-bold text-[#5b14b8]">
                    {selected.requestNumber}
                  </span>
                  <h2 className="text-xl font-bold text-[#191c1d]">
                    {selected.procedure?.name}
                  </h2>
                  <p className="text-sm text-[#494552]">
                    {selected.patient?.fullName} • {selected.facility?.name}
                  </p>
                </div>
                <span className="rounded-full bg-[#eff4ff] px-3 py-1 text-xs font-bold text-[#28006d]">
                  {selected.status.replace(/_/g, ' ')}
                </span>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 text-sm">
                <div className="rounded-xl bg-slate-50 p-3">
                  <p className="text-xs text-[#494552]">Reference Price</p>
                  <p className="font-bold text-[#191c1d]">
                    {selected.currency} {selected.referencePrice.toFixed(2)}
                  </p>
                </div>
                <div className="rounded-xl bg-slate-50 p-3">
                  <p className="text-xs text-[#494552]">Payment Preference</p>
                  <p className="font-bold text-[#191c1d]">
                    {selected.paymentPreference === 'FINANCING'
                      ? `Financing (${selected.financingPackage?.name || 'Plan'})`
                      : 'Pay in Full'}
                  </p>
                </div>
                <div className="rounded-xl bg-slate-50 p-3">
                  <p className="text-xs text-[#494552]">Doctor Policy Threshold</p>
                  <p className="font-bold text-[#191c1d]">
                    Up to {supervisorThreshold}% (Ceiling {maxCeiling}%)
                  </p>
                </div>
                <div className="rounded-xl bg-slate-50 p-3">
                  <p className="text-xs text-[#494552]">Current Final Payable</p>
                  <p className="font-bold text-[#00696b]">
                    {selected.finalPayableAmount != null
                      ? `${selected.currency} ${selected.finalPayableAmount.toFixed(2)}`
                      : 'Pending Review'}
                  </p>
                </div>
              </div>

              {(selected.status === 'PENDING_DOCTOR_REVIEW' ||
                selected.status === 'SUBMITTED') && (
                <div className="space-y-4 border-t border-slate-100 pt-4">
                  <div className="flex gap-2">
                    <button
                      type="button"
                      onClick={() => setActionTab('APPROVE')}
                      className={`px-4 py-2 rounded-lg text-xs font-bold flex items-center gap-1.5 ${
                        actionTab === 'APPROVE'
                          ? 'bg-[#28006d] text-white'
                          : 'bg-slate-100 text-[#191c1d]'
                      }`}
                    >
                      <CheckCircle2 className="size-4" />
                      Approve Discount
                    </button>
                    <button
                      type="button"
                      onClick={() => setActionTab('COUNTER')}
                      className={`px-4 py-2 rounded-lg text-xs font-bold flex items-center gap-1.5 ${
                        actionTab === 'COUNTER'
                          ? 'bg-[#28006d] text-white'
                          : 'bg-slate-100 text-[#191c1d]'
                      }`}
                    >
                      <BadgePercent className="size-4" />
                      Counter Offer
                    </button>
                    <button
                      type="button"
                      onClick={() => setActionTab('REJECT')}
                      className={`px-4 py-2 rounded-lg text-xs font-bold flex items-center gap-1.5 ${
                        actionTab === 'REJECT'
                          ? 'bg-rose-700 text-white'
                          : 'bg-slate-100 text-[#191c1d]'
                      }`}
                    >
                      <XCircle className="size-4" />
                      Reject
                    </button>
                  </div>

                  {actionTab === 'APPROVE' && (
                    <div className="space-y-3">
                      <label className="block text-xs font-semibold text-[#191c1d]">
                        Approved Discount (%)
                        <input
                          type="number"
                          min={0}
                          max={maxCeiling}
                          step="0.5"
                          value={discountPercent}
                          onChange={(e) => setDiscountPercent(e.target.value)}
                          className="mt-1 w-full rounded-lg border border-[#cbc4d4] px-3 py-2 text-sm"
                        />
                      </label>
                      {previewFinal != null && (
                        <p className="text-xs font-semibold text-[#00696b]">
                          Computed Final Payable: {selected.currency}{' '}
                          {previewFinal.toFixed(2)}
                          {previewPct > supervisorThreshold &&
                            ` (Exceeds ${supervisorThreshold}% — requires supervisor approval)`}
                        </p>
                      )}
                      <textarea
                        rows={2}
                        placeholder="Optional explanatory note"
                        value={doctorNotes}
                        onChange={(e) => setDoctorNotes(e.target.value)}
                        className="w-full rounded-lg border border-[#cbc4d4] px-3 py-2 text-sm"
                      />
                      <button
                        type="button"
                        disabled={submitting}
                        onClick={() => void handleApprove()}
                        className="h-10 px-5 rounded-lg bg-[#28006d] text-white text-sm font-semibold hover:opacity-95 disabled:opacity-50"
                      >
                        {submitting ? 'Submitting...' : 'Confirm Approval'}
                      </button>
                    </div>
                  )}

                  {actionTab === 'COUNTER' && (
                    <div className="space-y-3">
                      <label className="block text-xs font-semibold text-[#191c1d]">
                        Proposed Discount (%)
                        <input
                          type="number"
                          min={0}
                          max={maxCeiling}
                          step="0.5"
                          value={discountPercent}
                          onChange={(e) => setDiscountPercent(e.target.value)}
                          className="mt-1 w-full rounded-lg border border-[#cbc4d4] px-3 py-2 text-sm"
                        />
                      </label>
                      <textarea
                        rows={2}
                        placeholder="Counter-offer terms & explanation (required)"
                        value={counterNotes}
                        onChange={(e) => setCounterNotes(e.target.value)}
                        className="w-full rounded-lg border border-[#cbc4d4] px-3 py-2 text-sm"
                      />
                      <button
                        type="button"
                        disabled={submitting}
                        onClick={() => void handleCounterOffer()}
                        className="h-10 px-5 rounded-lg bg-[#28006d] text-white text-sm font-semibold hover:opacity-95 disabled:opacity-50"
                      >
                        {submitting ? 'Sending...' : 'Send Counter Offer'}
                      </button>
                    </div>
                  )}

                  {actionTab === 'REJECT' && (
                    <div className="space-y-3">
                      <input
                        type="text"
                        placeholder="Rejection reason (required)"
                        value={rejectionReason}
                        onChange={(e) => setRejectionReason(e.target.value)}
                        className="w-full rounded-lg border border-[#cbc4d4] px-3 py-2 text-sm"
                      />
                      <textarea
                        rows={2}
                        placeholder="Optional note"
                        value={doctorNotes}
                        onChange={(e) => setDoctorNotes(e.target.value)}
                        className="w-full rounded-lg border border-[#cbc4d4] px-3 py-2 text-sm"
                      />
                      <button
                        type="button"
                        disabled={submitting}
                        onClick={() => void handleReject()}
                        className="h-10 px-5 rounded-lg bg-rose-700 text-white text-sm font-semibold hover:opacity-95 disabled:opacity-50"
                      >
                        {submitting ? 'Submitting...' : 'Confirm Rejection'}
                      </button>
                    </div>
                  )}
                </div>
              )}

              {selected.auditTrail && selected.auditTrail.length > 0 && (
                <div className="border-t border-slate-100 pt-4 space-y-2">
                  <h3 className="text-xs font-bold uppercase tracking-wider text-[#494552] flex items-center gap-1.5">
                    <Clock className="size-3.5" />
                    Audit Trail
                  </h3>
                  {selected.auditTrail.map((entry, idx) => (
                    <div
                      key={idx}
                      className="rounded-lg bg-slate-50 px-3 py-2 text-xs text-[#191c1d]"
                    >
                      <span className="font-bold">{entry.action}</span> ({entry.actorRole}) —{' '}
                      {entry.details}
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
