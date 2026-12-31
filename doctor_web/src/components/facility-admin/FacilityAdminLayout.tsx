import React, { useState } from 'react';
import { Navigate, Outlet } from 'react-router-dom';
import { Menu, X } from 'lucide-react';
import FacilityAdminSidebar from './FacilityAdminSidebar';
import { FacilityAdminAccessProvider } from './FacilityAdminAccessContext';
import {
  facilityAdminApi,
  getFacilityAdminToken,
  useFacilityAdminQuery,
} from '@/services/facilityAdminService';

export const FacilityAdminLayout: React.FC = () => {
  const [mobileOpen, setMobileOpen] = useState(false);
  const token = getFacilityAdminToken();
  const { data: me, isLoading, refetch } = useFacilityAdminQuery(
    () => facilityAdminApi.getMe(),
    [token],
    { enabled: Boolean(token) },
  );

  if (!token) {
    return <Navigate to="/auth/login" replace />;
  }

  return (
    <FacilityAdminAccessProvider
      me={me}
      isLoading={isLoading}
      refreshMe={refetch}
    >
      <div className="min-h-screen bg-[#faf8ff] flex">
        {/* Desktop Sidebar */}
        <div className="hidden lg:block">
          <FacilityAdminSidebar facilityName={me?.facility?.name} />
        </div>

        {/* Mobile Drawer */}
        {mobileOpen && (
          <div className="fixed inset-0 z-50 lg:hidden flex">
            <div className="fixed inset-0 bg-black/30" onClick={() => setMobileOpen(false)} />
            <div className="relative z-10 flex">
              <FacilityAdminSidebar
                facilityName={me?.facility?.name}
                onCloseMobile={() => setMobileOpen(false)}
              />
              <button
                type="button"
                onClick={() => setMobileOpen(false)}
                className="m-3 p-2 h-10 w-10 rounded-xl bg-white text-[#191c1d] shadow"
                aria-label="Close menu"
              >
                <X size={20} />
              </button>
            </div>
          </div>
        )}

        {/* Main Content */}
        <div className="flex-1 min-w-0 flex flex-col">
          <header className="lg:hidden sticky top-0 z-30 bg-white border-b border-[#e8e4ef] px-4 py-3 flex items-center justify-between">
            <button
              type="button"
              onClick={() => setMobileOpen(true)}
              className="p-2 rounded-lg text-[#494552] hover:bg-[#f3efff]"
              aria-label="Open menu"
            >
              <Menu size={20} />
            </button>
            <span className="text-sm font-bold text-[#28006d] truncate">
              {me?.facility?.name || 'Facility Admin'}
            </span>
            <span className="w-9" />
          </header>

          <main className="flex-1 p-4 sm:p-6 lg:p-8 max-w-7xl w-full mx-auto">
            <Outlet />
          </main>
        </div>
      </div>
    </FacilityAdminAccessProvider>
  );
};

export default FacilityAdminLayout;
