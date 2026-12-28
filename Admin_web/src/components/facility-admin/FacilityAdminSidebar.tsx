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
} from 'lucide-react';
import careidLogo from '../../assets/dashboard/careid-fingerprint-logo.png';
import { clearFacilityAdminSession } from '../../services/facilityAdminService';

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
  const path = location.pathname;
  const [patientsOpen, setPatientsOpen] = useState(
    path.startsWith('/facility-admin/patients'),
  );

  const go = (to: string) => {
    navigate(to);
    onCloseMobile?.();
  };

  const handleSignOut = () => {
    clearFacilityAdminSession();
    navigate('/facility-admin/login', { replace: true });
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

  return (
    <aside className="w-64 shrink-0 bg-white border-r border-[#e8e4ef] flex flex-col h-screen sticky top-0">
      <div className="px-5 py-5 border-b border-[#f0ecf7] flex items-center gap-3">
        <img src={careidLogo} alt="CareID" className="h-9 w-auto object-contain" />
        <div className="min-w-0">
          <div className="text-[11px] font-semibold uppercase tracking-wide text-[#5b14b8]">
            Facility Admin
          </div>
          {facilityName && (
            <div className="text-xs text-[#494552] truncate" title={facilityName}>
              {facilityName}
            </div>
          )}
        </div>
      </div>

      <nav className="flex-1 overflow-y-auto px-3 py-4 space-y-1">
        {/* 1. Dashboard */}
        {navBtn(
          'Dashboard',
          '/facility-admin/dashboard',
          <LayoutDashboard size={18} />,
          path === '/facility-admin/dashboard',
        )}

        {/* 2. Patients (expandable submenu) */}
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
              {[
                { label: 'Patient Details', to: '/facility-admin/patients' },
                { label: 'Health Records', to: '/facility-admin/patients/health-records' },
                { label: 'Consultations', to: '/facility-admin/patients/consultations' },
                { label: 'Prescriptions', to: '/facility-admin/patients/prescriptions' },
              ].map((item) => (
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

        {/* 3. Doctor Management (includes Doctor Schedule) */}
        {navBtn(
          'Doctor Management',
          '/facility-admin/doctors',
          <Stethoscope size={18} />,
          path.startsWith('/facility-admin/doctors'),
        )}

        {/* 4. Appointments */}
        {navBtn(
          'Appointments',
          '/facility-admin/appointments',
          <CalendarDays size={18} />,
          path.startsWith('/facility-admin/appointments'),
        )}

        {/* 5. Facility Management */}
        {navBtn(
          'Facility Management',
          '/facility-admin/facility',
          <Building2 size={18} />,
          path.startsWith('/facility-admin/facility'),
        )}

        {/* 6. Office Chat */}
        {navBtn(
          'Office Chat',
          '/facility-admin/chat',
          <MessageSquare size={18} />,
          path.startsWith('/facility-admin/chat'),
        )}

        {/* 7. Profile */}
        {navBtn(
          'Profile',
          '/facility-admin/profile',
          <UserCircle size={18} />,
          path.startsWith('/facility-admin/profile'),
        )}

        {/* 8. Support */}
        {navBtn(
          'Support',
          '/facility-admin/support',
          <LifeBuoy size={18} />,
          path.startsWith('/facility-admin/support'),
        )}
      </nav>

      {/* 9. Sign Out */}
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
