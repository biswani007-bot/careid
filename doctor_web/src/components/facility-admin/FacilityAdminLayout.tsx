import React, { useEffect, useState } from 'react';
import { Navigate, Outlet, useLocation, useNavigate } from 'react-router-dom';
import { Menu, Settings, X } from 'lucide-react';
import FacilityAdminSidebar from './FacilityAdminSidebar';
import { FacilityAdminAccessProvider } from './FacilityAdminAccessContext';
import {
  facilityAdminApi,
  fetchProtectedFacilityImage,
  getFacilityAdminToken,
  hasFacilityModuleAccess,
  resolveFacilityAssetUrl,
  useFacilityAdminQuery,
} from '@/services/facilityAdminService';

const getInitials = (name: string): string =>
  name
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map((part) => part[0]?.toUpperCase() || '')
    .join('') || '?';

const HeaderUserAvatar: React.FC<{
  src?: string | null;
  name: string;
}> = ({ src, name }) => {
  const [failed, setFailed] = useState(false);
  const [blobUrl, setBlobUrl] = useState<string | null>(null);
  const isProtectedFaUrl = Boolean(src && src.includes('/api/v1/facility-admin/'));
  const resolved = isProtectedFaUrl ? blobUrl : resolveFacilityAssetUrl(src);

  useEffect(() => {
    setFailed(false);
    let active = true;
    let created: string | null = null;

    if (!src || !src.includes('/api/v1/facility-admin/')) {
      setBlobUrl(null);
      return;
    }

    fetchProtectedFacilityImage(src)
      .then((url) => {
        if (!active) {
          if (url) URL.revokeObjectURL(url);
          return;
        }
        created = url;
        setBlobUrl(url);
        if (!url) setFailed(true);
      })
      .catch(() => {
        if (active) {
          setBlobUrl(null);
          setFailed(true);
        }
      });

    return () => {
      active = false;
      if (created) URL.revokeObjectURL(created);
    };
  }, [src]);

  if (resolved && !failed) {
    return (
      <img
        src={resolved}
        alt={name}
        onError={() => setFailed(true)}
        className="w-9 h-9 rounded-full object-cover border border-[#e5dafc] ring-2 ring-white shadow-sm shrink-0 bg-[#f3efff]"
      />
    );
  }

  return (
    <div
      aria-hidden="true"
      className="w-9 h-9 rounded-full bg-gradient-to-br from-[#f3efff] to-[#e9e0ff] text-[#5b14b8] border border-[#e5dafc] ring-2 ring-white shadow-sm text-xs font-bold flex items-center justify-center shrink-0"
    >
      {getInitials(name)}
    </div>
  );
};

export const FacilityAdminLayout: React.FC = () => {
  const [mobileOpen, setMobileOpen] = useState(false);
  const navigate = useNavigate();
  const location = useLocation();
  const token = getFacilityAdminToken();
  const { data: me, isLoading, refetch } = useFacilityAdminQuery(
    () => facilityAdminApi.getMe(),
    [token],
    { enabled: Boolean(token) },
  );

  if (!token) {
    return <Navigate to="/auth/login" replace />;
  }

  const isMainFacilityAdmin = me?.user?.facilityRole === 'MAIN_FACILITY_ADMIN';
  const showOpenDental = hasFacilityModuleAccess(me, 'OPENDENTAL');
  const settingsRoute = isMainFacilityAdmin
    ? '/facility-admin/settings/rbac'
    : showOpenDental
    ? '/facility-admin/settings/ehr/opendental'
    : null;
  const isSettingsActive = location.pathname.startsWith('/facility-admin/settings');

  const displayName = me?.user?.fullName?.trim() || me?.user?.email?.trim() || 'User';
  const roleLabel =
    me?.user?.customRoleName?.trim() ||
    (isMainFacilityAdmin ? 'Main Facility Admin' : me ? 'Facility Manager' : '');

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
          <header className="sticky top-0 z-30 bg-white/95 backdrop-blur-sm border-b border-[#e8e4ef] px-4 sm:px-6 lg:px-8 h-16 flex items-center justify-between lg:justify-end gap-3">
            {/* Mobile Menu + Facility Name */}
            <div className="flex items-center gap-2.5 min-w-0 lg:hidden">
              <button
                type="button"
                onClick={() => setMobileOpen(true)}
                className="p-2 rounded-lg text-[#494552] hover:bg-[#f3efff] shrink-0 cursor-pointer"
                aria-label="Open menu"
              >
                <Menu size={20} />
              </button>
              <span
                className="text-sm font-bold text-[#28006d] truncate"
                title={me?.facility?.name}
              >
                {me?.facility?.name || ''}
              </span>
            </div>

            {/* Right Actions: Settings Icon + User Profile */}
            <div className="flex items-center gap-2 sm:gap-3 shrink-0">
              {settingsRoute && (
                <button
                  type="button"
                  onClick={() => navigate(settingsRoute)}
                  title="Settings"
                  aria-label="Settings"
                  className={`h-9 w-9 inline-flex items-center justify-center rounded-xl border transition-all cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#5b14b8] focus-visible:ring-offset-1 active:scale-95 ${
                    isSettingsActive
                      ? 'bg-[#f3efff] border-[#c8b5ee] text-[#5b14b8]'
                      : 'bg-white border-[#e8e4ef] text-[#494552] hover:bg-[#f3efff] hover:border-[#d8cef0] hover:text-[#28006d]'
                  }`}
                >
                  <Settings size={18} />
                </button>
              )}

              <button
                type="button"
                onClick={() => navigate('/facility-admin/profile')}
                className="flex items-center gap-2.5 pl-1 pr-2 sm:pr-3 py-1 rounded-xl hover:bg-[#f3efff]/70 transition-colors cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#5b14b8] focus-visible:ring-offset-1 min-w-0 max-w-[260px]"
                title={displayName}
                aria-label={`View profile for ${displayName}`}
              >
                <HeaderUserAvatar src={me?.user?.avatarUrl} name={displayName} />
                <div className="hidden sm:flex flex-col items-start text-left min-w-0 leading-tight">
                  <span className="text-sm font-semibold text-[#191c1d] truncate max-w-[180px]">
                    {displayName}
                  </span>
                  {roleLabel && (
                    <span className="text-[11px] font-medium text-[#5b14b8] truncate max-w-[180px]">
                      {roleLabel}
                    </span>
                  )}
                </div>
              </button>
            </div>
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
