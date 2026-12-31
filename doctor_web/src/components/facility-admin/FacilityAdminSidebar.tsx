import React, { useState } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import {
  LayoutDashboard,
  Users,
  Stethoscope,
  CalendarDays,
  Building2,
  MessageSquare,
  UserCircle,
  LifeBuoy,
  LogOut,
  ChevronDown,
  ChevronRight,
  Settings,
} from 'lucide-react';
import careidLogo from '@/assets/branding/careid-fingerprint-logo.png';
import {
  clearFacilityAdminSession,
  type FacilityModuleKey,
} from '@/services/facilityAdminService';
import { useFacilityAdminAccess } from './FacilityAdminAccessContext';

export interface FacilityAdminSidebarProps {
  facilityName?: string;
  onCloseMobile?: () => void;
}

export const FacilityAdminSidebar: React.FC<FacilityAdminSidebarProps> = ({
  facilityName,
  onCloseMobile,
}) => {
  const location = useLocation();
  const navigate = useNavigate();
  const { me, isMainFacilityAdmin, hasAccess } = useFacilityAdminAccess();
  const path = location.pathname;
  const [patientsOpen, setPatientsOpen] = useState(
    path.startsWith('/facility-admin/patients'),
  );
  const [settingsOpen, setSettingsOpen] = useState(
    path.startsWith('/facility-admin/settings'),
  );

  const go = (to: string) => {
    navigate(to);
    onCloseMobile?.();
  };

  const handleSignOut = () => {
    clearFacilityAdminSession();
    navigate('/auth/login', { replace: true });
  };

  const navBtn = (
    label: string,
    to: string,
    icon: React.ReactNode,
    active: boolean,
  ) => (
    <button
      key={to}
      type="button"
      onClick={() => go(to)}
      className={`w-full flex items-center gap-3 px-4 py-2.5 rounded-xl text-sm font-medium transition-colors ${
        active
          ? 'bg-[#5b14b8] text-white shadow-sm'
          : 'text-[#494552] hover:bg-[#f3efff] hover:text-[#28006d]'
      }`}
    >
      {icon}
      <span className="truncate">{label}</span>
    </button>
  );

  const hasPatientsParent = hasAccess('PATIENTS');
  const allPatientSubItems: Array<{
    label: string;
    to: string;
    module: FacilityModuleKey;
  }> = [
    { label: 'Patient Details', to: '/facility-admin/patients', module: 'PATIENT_DETAILS' },
    { label: 'Health Records', to: '/facility-admin/patients/health-records', module: 'HEALTH_RECORDS' },
    { label: 'Consultations', to: '/facility-admin/patients/consultations', module: 'CONSULTATIONS' },
    { label: 'Prescriptions', to: '/facility-admin/patients/prescriptions', module: 'PRESCRIPTIONS' },
  ];
  const patientSubItems = allPatientSubItems.filter(
    (item) => hasPatientsParent || hasAccess(item.module),
  );

  const showOpenDental = hasAccess('OPENDENTAL');
  const showRbac = isMainFacilityAdmin;
  const showSettingsGroup = showOpenDental || showRbac;

  return (
    <aside className="w-64 shrink-0 bg-white border-r border-[#e8e4ef] flex flex-col h-screen sticky top-0">
      <div className="px-5 py-5 border-b border-[#f0ecf7] flex items-center gap-3">
        <img src={careidLogo} alt="CareID" className="h-9 w-auto object-contain" />
        <div className="min-w-0">
          <div className="text-[11px] font-semibold uppercase tracking-wide text-[#5b14b8] truncate">
            {me?.user?.customRoleName || (isMainFacilityAdmin ? 'Facility Admin' : 'Facility Manager')}
          </div>
          {facilityName && (
            <div className="text-xs text-[#494552] truncate" title={facilityName}>
              {facilityName}
            </div>
          )}
        </div>
      </div>

      <nav className="flex-1 overflow-y-auto px-3 py-4 space-y-1">
        {hasAccess('DASHBOARD') &&
          navBtn(
            'Dashboard',
            '/facility-admin/dashboard',
            <LayoutDashboard size={18} />,
            path === '/facility-admin/dashboard',
          )}

        {patientSubItems.length > 0 && (
          <div>
            <button
              type="button"
              onClick={() => setPatientsOpen((v) => !v)}
              className={`w-full flex items-center justify-between px-4 py-2.5 rounded-xl text-sm font-medium transition-colors ${
                path.startsWith('/facility-admin/patients')
                  ? 'bg-[#f3efff] text-[#28006d]'
                  : 'text-[#494552] hover:bg-[#f3efff] hover:text-[#28006d]'
              }`}
            >
              <span className="flex items-center gap-3">
                <Users size={18} />
                <span>Patients</span>
              </span>
              {patientsOpen ? <ChevronDown size={15} /> : <ChevronRight size={15} />}
            </button>
            {patientsOpen && (
              <div className="mt-1 ml-6 pl-3 border-l border-[#e8e4ef] space-y-1">
                {patientSubItems.map((item) => (
                  <button
                    key={item.to}
                    type="button"
                    onClick={() => go(item.to)}
                    className={`w-full text-left px-3 py-2 rounded-lg text-xs font-medium transition-colors ${
                      path === item.to
                        ? 'bg-[#5b14b8] text-white'
                        : 'text-[#494552] hover:bg-[#f3efff] hover:text-[#28006d]'
                    }`}
                  >
                    {item.label}
                  </button>
                ))}
              </div>
            )}
          </div>
        )}

        {hasAccess('DOCTOR_MANAGEMENT') &&
          navBtn(
            'Doctor Management',
            '/facility-admin/doctors',
            <Stethoscope size={18} />,
            path.startsWith('/facility-admin/doctors'),
          )}

        {hasAccess('APPOINTMENTS') &&
          navBtn(
            'Appointments',
            '/facility-admin/appointments',
            <CalendarDays size={18} />,
            path.startsWith('/facility-admin/appointments'),
          )}

        {hasAccess('FACILITY_MANAGEMENT') &&
          navBtn(
            'Facility Management',
            '/facility-admin/facility',
            <Building2 size={18} />,
            path.startsWith('/facility-admin/facility'),
          )}

        {hasAccess('OFFICE_CHAT') &&
          navBtn(
            'Office Chat',
            '/facility-admin/chat',
            <MessageSquare size={18} />,
            path.startsWith('/facility-admin/chat'),
          )}

        {navBtn(
          'Profile',
          '/facility-admin/profile',
          <UserCircle size={18} />,
          path.startsWith('/facility-admin/profile'),
        )}

        {hasAccess('SUPPORT') &&
          navBtn(
            'Support',
            '/facility-admin/support',
            <LifeBuoy size={18} />,
            path.startsWith('/facility-admin/support'),
          )}

        {showSettingsGroup && (
          <div>
            <button
              type="button"
              onClick={() => setSettingsOpen((v) => !v)}
              className={`w-full flex items-center justify-between px-4 py-2.5 rounded-xl text-sm font-medium transition-colors ${
                path.startsWith('/facility-admin/settings')
                  ? 'bg-[#f3efff] text-[#28006d]'
                  : 'text-[#494552] hover:bg-[#f3efff] hover:text-[#28006d]'
              }`}
            >
              <span className="flex items-center gap-3">
                <Settings size={18} />
                <span>Settings</span>
              </span>
              {settingsOpen ? <ChevronDown size={15} /> : <ChevronRight size={15} />}
            </button>
            {settingsOpen && (
              <div className="mt-1 ml-6 pl-3 border-l border-[#e8e4ef] space-y-1">
                {showOpenDental && (
                  <>
                    <div className="px-3 pt-1 text-[10px] font-semibold uppercase tracking-wider text-[#7a7583]">
                      EHR Integration
                    </div>
                    <button
                      type="button"
                      onClick={() => go('/facility-admin/settings/ehr/opendental')}
                      className={`w-full text-left px-3 py-2 rounded-lg text-xs font-medium transition-colors ${
                        path === '/facility-admin/settings/ehr/opendental'
                          ? 'bg-[#5b14b8] text-white'
                          : 'text-[#494552] hover:bg-[#f3efff] hover:text-[#28006d]'
                      }`}
                    >
                      OpenDental
                    </button>
                  </>
                )}
                {showRbac && (
                  <button
                    type="button"
                    onClick={() => go('/facility-admin/settings/rbac')}
                    className={`w-full text-left px-3 py-2 rounded-lg text-xs font-medium transition-colors ${
                      path === '/facility-admin/settings/rbac'
                        ? 'bg-[#5b14b8] text-white'
                        : 'text-[#494552] hover:bg-[#f3efff] hover:text-[#28006d]'
                    }`}
                  >
                    Role-Based Access
                  </button>
                )}
              </div>
            )}
          </div>
        )}
      </nav>

      <div className="p-3 border-t border-[#f0ecf7]">
        <button
          type="button"
          onClick={handleSignOut}
          className="w-full flex items-center gap-3 px-4 py-2.5 rounded-xl text-sm font-medium text-[#ba1a1a] hover:bg-red-50 transition-colors"
        >
          <LogOut size={18} />
          <span>Sign Out</span>
        </button>
      </div>
    </aside>
  );
};

export default FacilityAdminSidebar;
