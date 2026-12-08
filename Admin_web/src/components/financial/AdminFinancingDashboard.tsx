import React, { useState, useEffect } from 'react';
import {
  CreditCard,
  DollarSign,
  TrendingUp,
  Clock,
  CheckCircle2,
  AlertCircle,
  Search,
  RefreshCw,
  Home,
  Menu,
  ChevronRight,
  Building2,
  X
} from 'lucide-react';
import AdminSidebar from '../common/AdminSidebar';
import { financingService, type FinancingApplication } from '../../services/financingService';
import './AdminFinancingDashboard.css';

export interface AdminFinancingDashboardProps {
  onNavigate?: (path: string, state?: any) => void;
  onLogout?: () => void;
}

export const AdminFinancingDashboard: React.FC<AdminFinancingDashboardProps> = ({
  onNavigate,
  onLogout,
}) => {
  const [isDrawerOpen, setIsDrawerOpen] = useState(false);
  const [isLoading, setIsLoading] = useState(true);
  const [applications, setApplications] = useState<FinancingApplication[]>([]);
  const [searchQuery, setSearchQuery] = useState('');
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [partnerFilter, setPartnerFilter] = useState('ALL');

  // Modal State for Reviewing / Updating Status
  const [selectedApp, setSelectedApp] = useState<FinancingApplication | null>(null);
  const [newStatus, setNewStatus] = useState<string>('APPROVED');
  const [reviewNotes, setReviewNotes] = useState('');
  const [isUpdatingStatus, setIsUpdatingStatus] = useState(false);
  const [modalError, setModalError] = useState<string | null>(null);
  const [availablePartners, setAvailablePartners] = useState<string[]>([]);
  const [notification, setNotification] = useState<{ type: 'success' | 'error'; message: string } | null>(null);
  const [cashDiscounts, setCashDiscounts] = useState<any[]>([]);
  const [cashDiscountBusyId, setCashDiscountBusyId] = useState<string | null>(null);

  const loadCashDiscounts = async () => {
    try {
      const res = await financingService.listCashDiscountRequests();
      if (res.success && Array.isArray(res.data)) {
        setCashDiscounts(res.data);
      }
    } catch {
      // Non-blocking
    }
  };

  useEffect(() => {
    void loadCashDiscounts();
  }, []);

  const handleSupervisorDecision = async (id: string, decision: 'APPROVE' | 'REJECT') => {
    setCashDiscountBusyId(id);
    try {
      const res = await financingService.supervisorDecisionCashDiscount(id, {
        decision,
        supervisorNotes: decision === 'APPROVE' ? 'Approved under facility policy' : undefined,
        rejectionReason: decision === 'REJECT' ? 'Declined by supervisor under facility discount policy' : undefined,
      });
      if (res.success) {
        setNotification({ type: 'success', message: `Cash discount request ${decision === 'APPROVE' ? 'approved' : 'declined'}.` });
        await loadCashDiscounts();
      } else {
        setNotification({ type: 'error', message: res.message || 'Supervisor decision failed.' });
      }
    } finally {
      setCashDiscountBusyId(null);
    }
  };

  const isTerminalStatus = (status: string): boolean =>
    status === 'REJECTED' || status === 'DISBURSED';

  const getStatusLabel = (status: string): string => {
    switch (status) {
      case 'PENDING':
        return 'Submitted';
      case 'UNDER_REVIEW':
        return 'Under Review';
      case 'APPROVED':
      case 'DISBURSED':
        return 'Approved';
      case 'REJECTED':
        return 'Rejected';
      default:
        return status.replace('_', ' ');
    }
  };

  const handleNav = (path: string) => {
    if (onNavigate) {
      onNavigate(path);
    } else {
      window.location.href = path;
    }
  };

  const loadApplications = async () => {
    setIsLoading(true);
    try {
      const res = await financingService.getApplications({
        status: statusFilter,
        partnerName: partnerFilter,
        search: searchQuery,
      });

      if (res.success && res.data) {
        setApplications(res.data);
        const partnersFromData = res.data
          .map((a) => a.partnerName)
          .filter((name): name is string => Boolean(name));
        if (partnerFilter === 'ALL') {
          setAvailablePartners(Array.from(new Set(partnersFromData)).sort());
        } else {
          setAvailablePartners((prev) =>
            Array.from(new Set([...prev, ...partnersFromData])).sort()
          );
        }
      } else {
        setApplications([]);
      }
    } catch (err: any) {
      console.warn('Financing API request returned error:', err);
      setApplications([]);
    } finally {
      setIsLoading(false);
    }
  };

  useEffect(() => {
    loadApplications();
  }, [statusFilter, partnerFilter]);

  const handleUpdateStatusSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedApp) return;

    if (isTerminalStatus(selectedApp.status)) {
      setModalError('This application is in a terminal state and cannot be updated.');
      return;
    }

    if (newStatus === 'APPROVED' && !reviewNotes.trim()) {
      setModalError('Verification notes are required when approving an application.');
      return;
    }

    setModalError(null);
    setIsUpdatingStatus(true);
    try {
      const res = await financingService.updateApplicationStatus(
        (selectedApp as any).backendId || selectedApp.id,
        newStatus,
        reviewNotes.trim() || undefined
      );

      if (res.success) {
        setNotification({
          type: 'success',
          message: `Application ${selectedApp.id} status updated to ${getStatusLabel(newStatus)}.`,
        });
        setApplications((prev) =>
          prev.map((app) =>
            app.id === selectedApp.id
              ? { ...app, status: newStatus as FinancingApplication['status'], reviewNotes: reviewNotes.trim() }
              : app
          )
        );
        setSelectedApp(null);
      } else {
        const errorMessage = res.error || 'Failed to update application status.';
        setModalError(errorMessage);
        setNotification({
          type: 'error',
          message: errorMessage,
        });
      }
    } catch (err: any) {
      const errorMessage = err?.message || 'Failed to update application status. Please try again.';
      setModalError(errorMessage);
      setNotification({
        type: 'error',
        message: errorMessage,
      });
    } finally {
      setIsUpdatingStatus(false);
    }
  };

  // Filtered applications
  const filteredApps = applications.filter((app) => {
    if (statusFilter !== 'ALL' && app.status !== statusFilter) return false;
    if (partnerFilter !== 'ALL' && app.partnerName !== partnerFilter) return false;
    if (searchQuery.trim()) {
      const q = searchQuery.toLowerCase();
      const matchName = app.patientName?.toLowerCase().includes(q);
      const matchId = app.id.toLowerCase().includes(q);
      const matchEmail = app.patientEmail?.toLowerCase().includes(q);
      const matchPartner = app.partnerName.toLowerCase().includes(q);
      const matchOffer =
        app.offerNumber?.toLowerCase().includes(q) ||
        app.treatmentOfferId?.toLowerCase().includes(q);
      if (!matchName && !matchId && !matchEmail && !matchPartner && !matchOffer) return false;
    }
    return true;
  });

  // Calculate Metrics
  const totalAppsCount = applications.length;
  const approvedVolume = applications
    .filter((a) => a.status === 'APPROVED' || a.status === 'DISBURSED')
    .reduce((sum, a) => sum + (a.approvedAmount || a.requestedAmount), 0);
  const pendingReviewCount = applications.filter(
    (a) => a.status === 'PENDING' || a.status === 'UNDER_REVIEW'
  ).length;
  const approvalRate = totalAppsCount
    ? Math.round(
        (applications.filter((a) => a.status === 'APPROVED' || a.status === 'DISBURSED').length /
          totalAppsCount) *
          100
      )
    : 0;

  return (
    <div className="financing-wrapper">
      <AdminSidebar
        activeNav="financing"
        isDrawerOpen={isDrawerOpen}
        onCloseDrawer={() => setIsDrawerOpen(false)}
        onNavigate={handleNav}
        onLogout={onLogout}
      />

      <div className="financing-main">
        {/* Header Bar */}
        <header className="financing-header">
          <div className="flex items-center gap-3">
            <button
              type="button"
              className="lg:hidden p-2 rounded-lg text-slate-600 hover:bg-slate-100"
              onClick={() => setIsDrawerOpen(true)}
              aria-label="Toggle Navigation"
            >
              <Menu size={20} />
            </button>
            <nav className="flex items-center gap-2 text-sm text-slate-500" aria-label="Breadcrumb">
              <button
                type="button"
                className="hover:text-slate-800 flex items-center gap-1"
                onClick={() => handleNav('/admin/dashboard')}
              >
                <Home size={14} />
                <span>Dashboard</span>
              </button>
              <ChevronRight size={14} className="text-slate-400" />
              <span className="text-slate-800 font-medium" aria-current="page">
                Financing & Assistance
              </span>
            </nav>
          </div>

          <div className="flex items-center gap-2">
            <button
              type="button"
              className="p-2 text-slate-500 hover:text-slate-700 hover:bg-slate-100 rounded-lg transition-colors"
              onClick={loadApplications}
              title="Refresh applications"
              disabled={isLoading}
            >
              <RefreshCw size={16} className={isLoading ? 'animate-spin' : ''} />
            </button>
          </div>
        </header>

        {/* Main Content */}
        <main className="financing-content">
          {/* Notification Toast */}
          {notification && (
            <div
              className={`mb-6 p-4 rounded-xl flex items-center justify-between border ${
                notification.type === 'success'
                  ? 'bg-emerald-50 text-emerald-800 border-emerald-200'
                  : 'bg-rose-50 text-rose-800 border-rose-200'
              }`}
            >
              <div className="flex items-center gap-2 font-medium text-sm">
                {notification.type === 'success' ? (
                  <CheckCircle2 size={18} className="text-emerald-600 shrink-0" />
                ) : (
                  <AlertCircle size={18} className="text-rose-600 shrink-0" />
                )}
                <span>{notification.message}</span>
              </div>
              <button
                type="button"
                className="text-xs underline hover:no-underline"
                onClick={() => setNotification(null)}
              >
                Dismiss
              </button>
            </div>
          )}

          {/* Page Title */}
          <section className="financing-title-section">
            <div>
              <h1 className="financing-page-title">Healthcare Financing & Financial Assistance</h1>
              <p className="financing-page-subtitle">
                Administrator oversight of patient EMI plans, partner underwriting, and medical treatment financing.
              </p>
            </div>
            <div className="flex items-center gap-2">
              <span className="px-3 py-1 bg-purple-50 text-purple-700 text-xs font-semibold rounded-full border border-purple-200">
                Authorized Financing Module
              </span>
            </div>
          </section>

          {/* KPI Summary Cards */}
          <section className="financing-kpi-grid">
            <div className="financing-kpi-card">
              <div className="financing-kpi-header">
                <span className="financing-kpi-label">Total Applications</span>
                <div className="financing-kpi-icon-box bg-purple-50 text-purple-600">
                  <CreditCard size={18} />
                </div>
              </div>
              <div className="financing-kpi-value">{totalAppsCount}</div>
              <div className="financing-kpi-subtext">Across all affiliated hospitals</div>
            </div>

            <div className="financing-kpi-card">
              <div className="financing-kpi-header">
                <span className="financing-kpi-label">Financed Volume</span>
                <div className="financing-kpi-icon-box bg-emerald-50 text-emerald-600">
                  <DollarSign size={18} />
                </div>
              </div>
              <div className="financing-kpi-value">${approvedVolume.toLocaleString()}</div>
              <div className="financing-kpi-subtext">Total approved credit volume</div>
            </div>

            <div className="financing-kpi-card">
              <div className="financing-kpi-header">
                <span className="financing-kpi-label">Pending Underwriting</span>
                <div className="financing-kpi-icon-box bg-amber-50 text-amber-600">
                  <Clock size={18} />
                </div>
              </div>
              <div className="financing-kpi-value">{pendingReviewCount}</div>
              <div className="financing-kpi-subtext">Awaiting partner credit review</div>
            </div>

            <div className="financing-kpi-card">
              <div className="financing-kpi-header">
                <span className="financing-kpi-label">Approval Rate</span>
                <div className="financing-kpi-icon-box bg-blue-50 text-blue-600">
                  <TrendingUp size={18} />
                </div>
              </div>
              <div className="financing-kpi-value">{approvalRate}%</div>
              <div className="financing-kpi-subtext">Platform approval efficiency</div>
            </div>
          </section>

          {/* Filters Bar */}
          <section className="financing-filter-card">
            <div className="financing-search-box">
              <Search size={15} className="financing-search-icon" />
              <input
                type="text"
                placeholder="Search by patient, application ID, or partner..."
                className="financing-search-input"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
              />
            </div>

            <div className="financing-filter-group">
              <div className="flex items-center gap-2">
                <span className="text-xs font-semibold text-slate-500">Status:</span>
                <select
                  value={statusFilter}
                  onChange={(e) => setStatusFilter(e.target.value)}
                  className="financing-select"
                >
                  <option value="ALL">All Statuses</option>
                  <option value="PENDING">Submitted</option>
                  <option value="UNDER_REVIEW">Under Review</option>
                  <option value="APPROVED">Approved</option>
                  <option value="DISBURSED">Disbursed</option>
                  <option value="REJECTED">Rejected</option>
                </select>
              </div>

              <div className="flex items-center gap-2">
                <span className="text-xs font-semibold text-slate-500">Partner:</span>
                <select
                  value={partnerFilter}
                  onChange={(e) => setPartnerFilter(e.target.value)}
                  className="financing-select"
                >
                  <option value="ALL">All Lending Partners</option>
                  {availablePartners.map((partner) => (
                    <option key={partner} value={partner}>
                      {partner}
                    </option>
                  ))}
                </select>
              </div>
            </div>
          </section>

          {/* Applications Table */}
          <section className="financing-table-card">
            <div className="overflow-x-auto">
              <table className="financing-table">
                <thead>
                  <tr>
                    <th>Application ID</th>
                    <th>Patient Name & Contact</th>
                    <th>Lending Partner</th>
                    <th>Requested / Approved</th>
                    <th>Tenure & EMI</th>
                    <th>Hospital / Facility</th>
                    <th>Status</th>
                    <th>Submitted</th>
                    <th>Action</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredApps.length === 0 ? (
                    <tr>
                      <td colSpan={9} className="text-center py-8 text-slate-400">
                        No financing applications match the selected criteria.
                      </td>
                    </tr>
                  ) : (
                    filteredApps.map((app) => (
                      <tr key={app.id}>
                        <td className="font-mono text-xs font-semibold text-[#6C2BD9]">
                          <div>{app.id}</div>
                          {(app.offerNumber || app.treatmentOfferId) && (
                            <div className="text-[11px] font-normal text-slate-500 mt-0.5">
                              Offer: {app.offerNumber || app.treatmentOfferId}
                            </div>
                          )}
                        </td>
                        <td>
                          <div className="font-medium text-slate-800">{app.patientName}</div>
                          <div className="text-xs text-slate-500">{app.patientEmail}</div>
                        </td>
                        <td className="font-medium text-slate-700">{app.partnerName}</td>
                        <td>
                          <div className="font-semibold text-slate-800">
                            ${app.requestedAmount.toLocaleString()}
                          </div>
                          {app.approvedAmount && (
                            <div className="text-xs text-emerald-600">
                              Approved: ${app.approvedAmount.toLocaleString()}
                            </div>
                          )}
                        </td>
                        <td>
                          <div className="text-slate-800">{app.tenureMonths} mos</div>
                          <div className="text-xs text-slate-500">
                            {app.monthlyEmi ? `~$${app.monthlyEmi}/mo` : '—'}
                          </div>
                        </td>
                        <td>
                          <div className="flex items-center gap-1 text-slate-700 text-xs">
                            <Building2 size={13} className="text-slate-400 shrink-0" />
                            <span>{app.facilityName || '—'}</span>
                          </div>
                        </td>
                        <td>
                          <span
                            className={`financing-status-badge ${
                              app.status === 'APPROVED'
                                ? 'status-approved'
                                : app.status === 'DISBURSED'
                                ? 'status-disbursed'
                                : app.status === 'UNDER_REVIEW'
                                ? 'status-under_review'
                                : app.status === 'REJECTED'
                                ? 'status-rejected'
                                : 'status-pending'
                            }`}
                          >
                            <span className="w-1.5 h-1.5 rounded-full bg-current" />
                            {getStatusLabel(app.status)}
                          </span>
                        </td>
                        <td className="text-xs text-slate-500">
                          {new Date(app.createdAt).toLocaleDateString()}
                        </td>
                        <td>
                          <button
                            type="button"
                            className="financing-action-btn"
                            onClick={() => {
                              setSelectedApp(app);
                              setNewStatus(app.status);
                              setReviewNotes(app.reviewNotes || '');
                              setModalError(null);
                            }}
                          >
                            {isTerminalStatus(app.status) ? 'View' : 'Review / Edit'}
                          </button>
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </section>

          {/* Cash Discount Requests & Supervisor Escalations */}
          <section className="financing-table-section" style={{ marginTop: '24px' }}>
            <div className="financing-table-header">
              <div>
                <h2 className="financing-table-title">Cash Discount Requests &amp; Escalations</h2>
                <p className="financing-table-subtitle">
                  Audit patient-initiated cash discount requests and review escalated approvals (&gt;15% threshold).
                </p>
              </div>
              <button
                type="button"
                className="financing-action-btn"
                onClick={() => void loadCashDiscounts()}
              >
                Refresh Requests
              </button>
            </div>
            <div className="financing-table-wrapper">
              <table className="financing-table">
                <thead>
                  <tr>
                    <th>Request #</th>
                    <th>Patient</th>
                    <th>Facility &amp; Procedure</th>
                    <th>Doctor</th>
                    <th>Discount / Final</th>
                    <th>Status</th>
                    <th>Supervisor Action</th>
                  </tr>
                </thead>
                <tbody>
                  {cashDiscounts.length === 0 ? (
                    <tr>
                      <td colSpan={7} className="financing-empty-cell">
                        No cash discount requests recorded yet.
                      </td>
                    </tr>
                  ) : (
                    cashDiscounts.map((cd) => (
                      <tr key={cd.id}>
                        <td className="font-mono text-xs">{cd.requestNumber}</td>
                        <td>{cd.patient?.fullName || 'Patient'}</td>
                        <td>
                          <div>{cd.procedure?.name}</div>
                          <div className="text-xs text-slate-500">{cd.facility?.name}</div>
                        </td>
                        <td>{cd.doctor?.fullName || 'Doctor'}</td>
                        <td>
                          {cd.approvedDiscountPercent != null
                            ? `${cd.approvedDiscountPercent}% → ${cd.currency} ${Number(cd.finalPayableAmount ?? cd.referencePrice).toFixed(2)}`
                            : `${cd.currency} ${Number(cd.referencePrice).toFixed(2)} (Pending)`}
                        </td>
                        <td>
                          <span className="financing-status-badge">
                            {String(cd.status || '').replace(/_/g, ' ')}
                          </span>
                        </td>
                        <td>
                          {cd.status === 'PENDING_SUPERVISOR_APPROVAL' ? (
                            <div className="flex items-center gap-2">
                              <button
                                type="button"
                                disabled={cashDiscountBusyId === cd.id}
                                className="financing-action-btn"
                                onClick={() => void handleSupervisorDecision(cd.id, 'APPROVE')}
                              >
                                Approve
                              </button>
                              <button
                                type="button"
                                disabled={cashDiscountBusyId === cd.id}
                                className="financing-action-btn"
                                onClick={() => void handleSupervisorDecision(cd.id, 'REJECT')}
                              >
                                Reject
                              </button>
                            </div>
                          ) : (
                            <span className="text-xs text-slate-400">Audited</span>
                          )}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </section>
        </main>
      </div>

      {/* Review / Status Update Dialog */}
      {selectedApp && (
        <div
          className="financing-modal-backdrop"
          role="dialog"
          aria-modal="true"
          aria-labelledby="review-financing-modal-title"
          onClick={() => setSelectedApp(null)}
        >
          <div className="financing-modal" onClick={(e) => e.stopPropagation()}>
            <div className="financing-modal-header">
              <div>
                <h3 id="review-financing-modal-title" className="financing-modal-title">
                  Review Financing Application
                </h3>
                <p className="financing-modal-subtitle">
                  Verify underwriting status and record partner review notes.
                </p>
              </div>
              <button
                type="button"
                aria-label="Close modal"
                className="financing-modal-close"
                onClick={() => setSelectedApp(null)}
              >
                <X size={18} />
              </button>
            </div>

            <form onSubmit={handleUpdateStatusSubmit} className="financing-modal-form">
              <div className="financing-modal-body">
                {modalError && (
                  <div className="financing-modal-alert financing-modal-alert-error">
                    <AlertCircle size={16} className="shrink-0" />
                    <span>{modalError}</span>
                  </div>
                )}

                <div className="financing-modal-summary">
                  <div className="financing-modal-row">
                    <span className="financing-modal-label">Application</span>
                    <span className="financing-modal-value financing-modal-mono text-purple-700">
                      {selectedApp.id}
                    </span>
                  </div>
                  <div className="financing-modal-row">
                    <span className="financing-modal-label">Treatment Offer</span>
                    <span className="financing-modal-value financing-modal-mono">
                      {selectedApp.offerNumber || selectedApp.treatmentOfferId || '—'}
                    </span>
                  </div>
                  <div className="financing-modal-row">
                    <span className="financing-modal-label">Patient</span>
                    <span className="financing-modal-value">{selectedApp.patientName}</span>
                  </div>
                  <div className="financing-modal-row">
                    <span className="financing-modal-label">Lending Partner</span>
                    <span className="financing-modal-value">{selectedApp.partnerName}</span>
                  </div>
                  <div className="financing-modal-row">
                    <span className="financing-modal-label">Requested Amount</span>
                    <span className="financing-modal-value financing-modal-amount">
                      ${selectedApp.requestedAmount.toLocaleString()}
                    </span>
                  </div>
                </div>

                {isTerminalStatus(selectedApp.status) && (
                  <div className="financing-modal-alert financing-modal-alert-info">
                    This application is in a terminal state ({getStatusLabel(selectedApp.status)}) and can no longer be updated.
                  </div>
                )}

                <div className="financing-modal-field">
                  <label htmlFor="modal-status-select" className="financing-modal-field-label">
                    Underwriting & Review Status
                  </label>
                  <select
                    id="modal-status-select"
                    value={newStatus}
                    disabled={isTerminalStatus(selectedApp.status)}
                    onChange={(e) => {
                      setNewStatus(e.target.value);
                      setModalError(null);
                    }}
                    className="financing-modal-control"
                  >
                    <option value="PENDING">Submitted</option>
                    <option value="UNDER_REVIEW">Under Review</option>
                    <option value="APPROVED">Approved</option>
                    <option value="DISBURSED">Disbursed</option>
                    <option value="REJECTED">Rejected</option>
                  </select>
                </div>

                <div className="financing-modal-field">
                  <label htmlFor="modal-notes-input" className="financing-modal-field-label">
                    Review / Underwriting Notes
                    {newStatus === 'APPROVED' && !isTerminalStatus(selectedApp.status) && (
                      <span className="text-rose-600"> *</span>
                    )}
                  </label>
                  <textarea
                    id="modal-notes-input"
                    rows={3}
                    value={reviewNotes}
                    disabled={isTerminalStatus(selectedApp.status)}
                    required={newStatus === 'APPROVED' && !isTerminalStatus(selectedApp.status)}
                    onChange={(e) => {
                      setReviewNotes(e.target.value);
                      if (modalError) setModalError(null);
                    }}
                    placeholder="Enter partner underwriting approval reference or decline notes..."
                    className="financing-modal-control financing-modal-textarea"
                  />
                </div>
              </div>

              <div className="financing-modal-footer">
                <button
                  type="button"
                  className="financing-modal-btn-secondary"
                  onClick={() => setSelectedApp(null)}
                >
                  {isTerminalStatus(selectedApp.status) ? 'Close' : 'Cancel'}
                </button>
                <button
                  type="submit"
                  disabled={isUpdatingStatus || isTerminalStatus(selectedApp.status)}
                  className="financing-modal-btn-primary"
                >
                  {isUpdatingStatus ? 'Saving...' : 'Update Application'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default AdminFinancingDashboard;
