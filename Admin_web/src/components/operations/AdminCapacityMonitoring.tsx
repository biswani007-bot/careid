import React, { useState, useMemo } from 'react';
import {
  Building2,
  Home,
  RefreshCw,
  Menu,
  ChevronRight
} from 'lucide-react';
import { useQuery } from '@tanstack/react-query';
import AdminSidebar from '../common/AdminSidebar';
import { facilityService } from '../../services/facilityService';
import { apiClient } from '../../services/apiClient';
import './AdminCapacityMonitoring.css';

export interface AdminCapacityMonitoringProps {
  onNavigate?: (path: string, state?: any) => void;
  onLogout?: () => void;
}

interface FacilityCapacityItem {
  id: string;
  facilityName: string;
  department: string;
  doctorCount: number;
  totalSlots: number;
  bookedSlots: number;
  utilizationRate: number;
  peakHours: string;
  status: 'OPTIMAL' | 'HIGH_DEMAND' | 'UNDERUTILIZED' | 'NO_SCHEDULE';
}

export const AdminCapacityMonitoring: React.FC<AdminCapacityMonitoringProps> = ({
  onNavigate,
  onLogout,
}) => {
  const [isDrawerOpen, setIsDrawerOpen] = useState(false);
  const [facilityFilter, setFacilityFilter] = useState('ALL');

  const { data: liveCapacity = [], isLoading, refetch } = useQuery<FacilityCapacityItem[]>({
    queryKey: ['facilityCapacityLive'],
    staleTime: 1000 * 30,
    queryFn: async () => {
      const facilities = await facilityService.getFacilities();
      if (!facilities || facilities.length === 0) return [];

      const doctorResults = await Promise.allSettled(
        facilities.map((f) => apiClient.get<any[]>(`/api/v1/facilities/${f.id}/doctors`)),
      );

      // Build facility -> active human/vet doctor sets and doctor -> facilities reverse index
      const facilityDoctorsMap = new Map<string, Set<string>>();
      const doctorFacilitiesMap = new Map<string, Set<string>>();
      const doctorPracticeTypeMap = new Map<string, string>();

      facilities.forEach((f, idx) => {
        const res = doctorResults[idx];
        const rawDocs: any[] =
          res.status === 'fulfilled' && Array.isArray(res.value?.data)
            ? res.value.data
            : [];

        const activeDoctorIds = new Set<string>();
        for (const d of rawDocs) {
          const docId = d?.id || d?.doctorId;
          if (!docId) continue;
          const idStr = String(docId);
          const verif = String(d?.verificationStatus || '').toUpperCase();
          const mappingActive = d?.isActive !== false;
          if (mappingActive && verif !== 'SUSPENDED' && verif !== 'REJECTED') {
            activeDoctorIds.add(idStr);
            if (!doctorFacilitiesMap.has(idStr)) {
              doctorFacilitiesMap.set(idStr, new Set<string>());
            }
            doctorFacilitiesMap.get(idStr)!.add(f.id);
            if (d?.clinicalPracticeType) {
              doctorPracticeTypeMap.set(idStr, String(d.clinicalPracticeType).toUpperCase());
            }
          }
        }
        facilityDoctorsMap.set(f.id, activeDoctorIds);
      });

      // Compute reporting window: today .. today + 30 days (YYYY-MM-DD)
      const now = new Date();
      const pad = (n: number) => String(n).padStart(2, '0');
      const fmtDate = (dt: Date) => `${dt.getFullYear()}-${pad(dt.getMonth() + 1)}-${pad(dt.getDate())}`;
      const fromDate = fmtDate(now);
      const endDt = new Date(now.getTime() + 30 * 24 * 3600 * 1000);
      const toDate = fmtDate(endDt);

      // Fetch active schedules & aggregate real generated_slots without cross-facility guessing
      const slotAggByFacility = new Map<string, { booked: number; available: number; seenSlotIds: Set<string> }>();
      const ensureAgg = (facId: string) => {
        if (!slotAggByFacility.has(facId)) {
          slotAggByFacility.set(facId, { booked: 0, available: 0, seenSlotIds: new Set<string>() });
        }
        return slotAggByFacility.get(facId)!;
      };

      try {
        const [schedRes, allDocsRes] = await Promise.all([
          apiClient.get<any>('/api/v1/schedules?isActive=true'),
          apiClient.get<any>('/api/v1/admin/doctors?limit=100').catch(() =>
            apiClient.get<any>('/api/v1/doctors?limit=100').catch(() => null),
          ),
        ]);

        const allDocRows: any[] = Array.isArray(allDocsRes?.data)
          ? allDocsRes.data
          : Array.isArray(allDocsRes?.data?.data)
          ? allDocsRes.data.data
          : [];
        for (const dr of allDocRows) {
          if (dr?.id && dr?.clinicalPracticeType) {
            doctorPracticeTypeMap.set(String(dr.id), String(dr.clinicalPracticeType).toUpperCase());
          }
        }

        const schedules: any[] = Array.isArray(schedRes?.data)
          ? schedRes.data
          : Array.isArray(schedRes?.data?.data)
          ? schedRes.data.data
          : [];

        const attributedSchedules: Array<{ schedule: any; facilityId: string }> = [];
        for (const s of schedules) {
          if (!s?.id || s.isDeleted) continue;
          const docId = s.doctorProfileId ? String(s.doctorProfileId) : '';
          // Keep veterinary schedules isolated from human hospital capacity
          if (docId && String(doctorPracticeTypeMap.get(docId) || '').includes('VET')) {
            continue;
          }

          let targetFacilityId: string | null = s.facilityId ? String(s.facilityId) : null;
          // If schedule has no explicit facilityId, only attribute when doctor has EXACTLY 1 active facility
          if (!targetFacilityId && docId) {
            const facs = doctorFacilitiesMap.get(docId);
            if (facs && facs.size === 1) {
              targetFacilityId = Array.from(facs)[0];
            }
          }

          if (targetFacilityId && facilityDoctorsMap.has(targetFacilityId)) {
            attributedSchedules.push({ schedule: s, facilityId: targetFacilityId });
          }
        }

        const slotResults = await Promise.allSettled(
          attributedSchedules.map(({ schedule }) =>
            apiClient.get<any[]>(
              `/api/v1/schedules/${encodeURIComponent(schedule.id)}/slots?fromDate=${fromDate}&toDate=${toDate}`,
            ),
          ),
        );

        attributedSchedules.forEach(({ facilityId }, idx) => {
          const r = slotResults[idx];
          const slots: any[] =
            r.status === 'fulfilled' && Array.isArray(r.value?.data)
              ? r.value.data
              : [];
          const agg = ensureAgg(facilityId);
          for (const sl of slots) {
            if (!sl?.id || agg.seenSlotIds.has(String(sl.id))) continue;
            agg.seenSlotIds.add(String(sl.id));
            const status = String(sl.status || '').toUpperCase();
            if (status === 'BOOKED') {
              agg.booked++;
            } else if (status === 'AVAILABLE') {
              agg.available++;
            }
            // CANCELLED / BLOCKED / UNAVAILABLE / EXPIRED excluded from bookable total
          }
        });
      } catch (err) {
        console.warn('Capacity Monitor schedule slot aggregation notice:', err);
      }

      return facilities.map((f) => {
        const doctorCount = facilityDoctorsMap.get(f.id)?.size ?? 0;
        const department =
          (Array.isArray(f.capabilities) && f.capabilities.length > 0 && f.capabilities[0]) ||
          f.facilityType ||
          'General Services';

        const agg = slotAggByFacility.get(f.id);
        const bookedSlots = agg?.booked ?? 0;
        const availableSlots = agg?.available ?? 0;
        const totalSlots = bookedSlots + availableSlots;
        const utilizationRate = totalSlots > 0 ? Math.round((bookedSlots / totalSlots) * 100) : 0;

        return {
          id: f.id,
          facilityName: f.legalName,
          department,
          doctorCount,
          totalSlots,
          bookedSlots,
          utilizationRate,
          peakHours: '—',
          status:
            totalSlots === 0
              ? 'NO_SCHEDULE'
              : utilizationRate > 80
              ? 'HIGH_DEMAND'
              : utilizationRate < 30
              ? 'UNDERUTILIZED'
              : 'OPTIMAL',
        };
      });
    },
  });

  const capacityList = useMemo<FacilityCapacityItem[]>(() => liveCapacity, [liveCapacity]);

  const handleNav = (path: string) => {
    if (onNavigate) {
      onNavigate(path);
    } else {
      window.location.href = path;
    }
  };

  const filteredList = capacityList.filter((item) => {
    if (facilityFilter !== 'ALL' && item.facilityName !== facilityFilter) return false;
    return true;
  });

  const totalSlots = filteredList.reduce((sum, item) => sum + item.totalSlots, 0);
  const totalBooked = filteredList.reduce((sum, item) => sum + item.bookedSlots, 0);
  const averageUtilization = totalSlots ? Math.round((totalBooked / totalSlots) * 100) : 0;
  const vacantSlots = totalSlots - totalBooked;

  return (
    <div className="capacity-wrapper">
      <AdminSidebar
        activeNav="capacity"
        isDrawerOpen={isDrawerOpen}
        onCloseDrawer={() => setIsDrawerOpen(false)}
        onNavigate={handleNav}
        onLogout={onLogout}
      />

      <div className="capacity-main">
        {/* Header Bar */}
        <header className="capacity-header">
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
              <button
                type="button"
                className="hover:text-slate-800"
                onClick={() => handleNav('/admin/reports')}
              >
                Reports
              </button>
              <ChevronRight size={14} className="text-slate-400" />
              <span className="text-slate-800 font-medium" aria-current="page">
                Operational Capacity Monitoring (CR-03 & CR-04)
              </span>
            </nav>
          </div>

          <div className="flex items-center gap-2">
            <button
              type="button"
              className="p-2 text-slate-500 hover:text-slate-700 hover:bg-slate-100 rounded-lg transition-colors"
              onClick={() => {
                refetch();
              }}
              title="Refresh capacity metrics"
              disabled={isLoading}
            >
              <RefreshCw size={16} className={isLoading ? 'animate-spin' : ''} />
            </button>
          </div>
        </header>

        {/* Content Area */}
        <main className="capacity-content">
          {/* Page Title Section */}
          <section className="capacity-title-section">
            <div>
              <h1 className="capacity-page-title">Doctor Rostering & Clinic Capacity Monitoring</h1>
              <p className="capacity-page-subtitle">
                Real-time appointment slot utilization, clinic vacancy rates, and multi-hospital doctor allocation (CR-03 & CR-04).
              </p>
            </div>
            <div className="flex items-center gap-2">
              <span className="px-3 py-1 bg-purple-50 text-purple-700 text-xs font-semibold rounded-full border border-purple-200">
                CR-03 / CR-04 Module
              </span>
            </div>
          </section>

          {/* KPI Summary Cards */}
          <section className="capacity-kpi-grid">
            <div className="capacity-kpi-card">
              <span className="capacity-kpi-label">Total Doctor Slots</span>
              <div className="capacity-kpi-value">{totalSlots}</div>
              <div className="capacity-kpi-subtext">Across {filteredList.length} active departments</div>
            </div>

            <div className="capacity-kpi-card">
              <span className="capacity-kpi-label">Booked Consultations</span>
              <div className="capacity-kpi-value text-emerald-600">{totalBooked}</div>
              <div className="capacity-kpi-subtext">Confirmed patient visits</div>
            </div>

            <div className="capacity-kpi-card">
              <span className="capacity-kpi-label">Average Utilization</span>
              <div className="capacity-kpi-value text-[#6C2BD9]">{averageUtilization}%</div>
              <div className="capacity-kpi-subtext">Platform roster efficiency</div>
            </div>

            <div className="capacity-kpi-card">
              <span className="capacity-kpi-label">Vacant / Open Slots</span>
              <div className="capacity-kpi-value text-amber-600">{vacantSlots}</div>
              <div className="capacity-kpi-subtext">Available for walk-in / referrals</div>
            </div>
          </section>

          {/* Table Section */}
          <section className="capacity-table-card">
            <div className="capacity-card-header">
              <span className="text-sm font-bold text-slate-800">
                Departmental Scheduling Breakdown
              </span>
              <div className="flex items-center gap-2">
                <span className="text-xs font-semibold text-slate-500">Facility:</span>
                <select
                  value={facilityFilter}
                  onChange={(e) => setFacilityFilter(e.target.value)}
                  className="text-xs p-1.5 border border-slate-300 rounded-lg bg-white"
                >
                  <option value="ALL">All Hospital Facilities</option>
                  {capacityList.map((c) => (
                    <option key={c.id} value={c.facilityName}>
                      {c.facilityName}
                    </option>
                  ))}
                </select>
              </div>
            </div>

            <div className="overflow-x-auto">
              <table className="capacity-table">
                <thead>
                  <tr>
                    <th>Facility & Clinic</th>
                    <th>Department</th>
                    <th>Active Doctors</th>
                    <th>Slots (Booked / Total)</th>
                    <th>Utilization Rate</th>
                    <th>Peak Traffic Hours</th>
                    <th>Operational Status</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredList.map((item) => (
                    <tr key={item.id}>
                      <td className="font-semibold text-slate-800">
                        <div className="flex items-center gap-2">
                          <Building2 size={14} className="text-slate-400 shrink-0" />
                          <span>{item.facilityName}</span>
                        </div>
                      </td>
                      <td className="text-slate-700">{item.department}</td>
                      <td className="font-medium text-slate-800">{item.doctorCount} doctors</td>
                      <td>
                        <span className="font-semibold text-slate-900">{item.bookedSlots}</span>
                        <span className="text-slate-400"> / {item.totalSlots}</span>
                      </td>
                      <td>
                        <div className="flex items-center gap-2">
                          <div className="capacity-progress-track">
                            <div
                              className="capacity-progress-fill"
                              style={{
                                width: `${item.utilizationRate}%`,
                                backgroundColor:
                                  item.utilizationRate > 80
                                    ? '#059669'
                                    : item.utilizationRate > 60
                                    ? '#6C2BD9'
                                    : '#D97706',
                              }}
                            />
                          </div>
                          <span className="font-bold text-xs">{item.utilizationRate}%</span>
                        </div>
                      </td>
                      <td className="text-xs text-slate-600 font-mono">{item.peakHours}</td>
                      <td>
                        <span
                          className={`px-2.5 py-0.5 rounded-full text-xs font-semibold ${
                            item.status === 'OPTIMAL'
                              ? 'bg-emerald-50 text-emerald-700 border border-emerald-200'
                              : item.status === 'HIGH_DEMAND'
                              ? 'bg-purple-50 text-purple-700 border border-purple-200'
                              : item.status === 'NO_SCHEDULE'
                              ? 'bg-slate-100 text-slate-600 border border-slate-200'
                              : 'bg-amber-50 text-amber-700 border border-amber-200'
                          }`}
                        >
                          {item.status.replace('_', ' ')}
                        </span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>
        </main>
      </div>
    </div>
  );
};

export default AdminCapacityMonitoring;
