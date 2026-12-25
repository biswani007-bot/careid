import React, { useEffect, useRef, useState } from 'react';
import { Link, NavLink, Outlet, useNavigate, useLocation } from 'react-router-dom';
import {
  Activity,
  Bell,
  Calendar,
  ChevronDown,
  HelpCircle,
  LayoutDashboard,
  LogOut,
  PawPrint,
  Plus,
  Search,
  Settings,
  Syringe,
  FileText,
  MessageSquare,
  User,
  Users,
  Menu,
  X,
} from 'lucide-react';
import { Logo } from '@/components/shared/Logo';
import { FloatingScanQrButton } from '@/components/shared/FloatingScanQrButton';
import { Breadcrumbs } from './Breadcrumbs';
import { cn } from '@/lib/utils';
import { useAuth } from '@/context/AuthContext';

const getInitials = (name?: string): string => {
  if (!name) return 'VT';
  const clean = name.replace(/^Dr\.\s*/i, '').split(',')[0].trim();
  const parts = clean.split(/\s+/).filter(Boolean);
  if (parts.length === 0) return 'VT';
  if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
  return `${parts[0][0]}${parts[parts.length - 1][0]}`.toUpperCase();
};

export const VeterinaryLayout: React.FC = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const { user, logout } = useAuth();

  const isDashboardRoute = location.pathname === '/veterinary/dashboard' || location.pathname === '/veterinary';
  const isPetsRoute = location.pathname.startsWith('/veterinary/pets') || location.pathname === '/pets';

  const [isPetsExpanded, setIsPetsExpanded] = useState<boolean>(true);
  const [isSidebarOpen, setIsSidebarOpen] = useState(false);
  const [searchTerm, setSearchTerm] = useState('');

  const drawerTrigger = useRef<HTMLButtonElement>(null);

  useEffect(() => {
    if (!isSidebarOpen) return;
    const handleEscape = (event: KeyboardEvent) => {
      if (event.key !== 'Escape' || event.defaultPrevented) return;
      const trigger = drawerTrigger.current;
      if (!trigger || trigger.getClientRects().length === 0) return;
      event.preventDefault();
      setIsSidebarOpen(false);
      trigger.focus();
    };
    window.addEventListener('keydown', handleEscape);
    return () => window.removeEventListener('keydown', handleEscape);
  }, [isSidebarOpen]);

  const currentTab = new URLSearchParams(location.search).get('tab');
  const isVaultActive = isPetsRoute && currentTab === 'vault';
  const isEncountersActive = isPetsRoute && currentTab === 'encounters';
  const isVaccinationsActive = isPetsRoute && currentTab === 'vaccinations';
  const isDirectoryActive = isPetsRoute && !currentTab;

  const handleGlobalSearch = (e: React.FormEvent) => {
    e.preventDefault();
    if (searchTerm.trim()) {
      navigate(`/veterinary/pets?search=${encodeURIComponent(searchTerm.trim())}`);
    } else {
      navigate('/veterinary/pets');
    }
  };

  return (
    <div className="h-dvh w-full bg-[#f8f9fa] text-[#191c1d] flex font-sans overflow-hidden">
      {/* Mobile/Tablet Backdrop Overlay */}
      {isSidebarOpen && (
        <div
          className="fixed inset-0 z-40 bg-black/30 xl:hidden"
          onClick={() => setIsSidebarOpen(false)}
          aria-hidden="true"
        />
      )}

      {/* Left: Full-Height Dedicated Clinical Sidebar (Matches Human Doctor Portal) */}
      <aside
        className={cn(
          'fixed inset-y-0 left-0 z-50 w-64 max-w-full shrink-0 bg-[#f3f4f5] border-r border-[#e1e3e4] h-dvh flex flex-col overflow-hidden transition-transform duration-200 ease-in-out',
          'xl:sticky xl:top-0 xl:z-40 xl:translate-x-0',
          isSidebarOpen ? 'visible translate-x-0' : 'invisible -translate-x-full xl:visible'
        )}
        id="veterinary-sidebar"
        aria-label="CareID Veterinary Portal Navigation"
      >
        <div className="shrink-0 flex flex-col">
          {/* 1. CareID Brand Logo */}
          <div className="pt-6 px-6 h-14 flex items-center justify-between">
            <NavLink
              to="/veterinary/dashboard"
              className="flex items-center gap-2 focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset rounded-md"
              onClick={() => setIsSidebarOpen(false)}
              aria-label="CareID Veterinary Dashboard"
            >
              <Logo className="h-6 w-auto" />
            </NavLink>
            <button
              type="button"
              onClick={() => setIsSidebarOpen(false)}
              className="xl:hidden p-1.5 rounded-lg text-[#494552] hover:bg-slate-200/70 focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset"
              aria-label="Close navigation sidebar"
            >
              <X className="size-5" />
            </button>
          </div>

          {/* 2. Attending Veterinarian Summary Card */}
          <div className="mt-6 px-6">
            <div className="flex items-center gap-3">
              <div className="size-10 rounded-full overflow-hidden bg-[#3f1d8b] text-white flex items-center justify-center shrink-0 border border-[#e1e3e4] shadow-sm">
                {user?.sidebarAvatarUrl || user?.avatarUrl ? (
                  <img
                    src={user.sidebarAvatarUrl || user.avatarUrl}
                    alt={user.fullName || 'Veterinarian profile'}
                    className="size-full object-cover"
                  />
                ) : (
                  <span className="text-xs font-bold">{getInitials(user?.fullName)}</span>
                )}
              </div>
              <div className="min-w-0 flex-1">
                <p className="text-sm font-semibold text-[#191c1d] truncate" title={user?.fullName || 'Veterinarian'}>
                  {user?.fullName || 'Dr. Alex Taylor'}
                </p>
                <div className="flex items-center gap-1.5 mt-0.5">
                  <span className="inline-block size-1.5 rounded-full bg-emerald-500 shrink-0" />
                  <p className="text-xs text-[#494552] truncate">
                    {user?.specialty || 'Veterinary Practitioner'}
                  </p>
                </div>
              </div>
            </div>
          </div>

          {/* 3. Veterinary Consultation CTA Button (Matches Human Doctor Portal) */}
          <div className="mt-8 px-6">
            <button
              type="button"
              onClick={() => {
                navigate('/veterinary/pets');
                setIsSidebarOpen(false);
              }}
              className={cn(
                'w-full min-h-11 px-3 rounded-full text-white font-medium text-sm',
                'bg-gradient-to-b from-[#a44cff] to-[#5b14b8]',
                'flex items-center justify-center gap-2 shadow-sm',
                'hover:opacity-95 transition-opacity focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset focus:ring-offset-2'
              )}
            >
              <Plus className="size-4 shrink-0" aria-hidden="true" />
              <span className="truncate">Vet Consultation</span>
            </button>
          </div>
        </div>

        {/* 4. Veterinary Navigation Tree */}
        <nav className="min-h-0 flex-1 space-y-1 overflow-y-auto overflow-x-hidden overscroll-contain px-4 pb-3 mt-6"
          aria-label="Veterinary Workspace Navigation"
          onClick={(event) => {
            if (event.target instanceof Element && event.target.closest('a')) setIsSidebarOpen(false);
          }}
        >
          <h2 className="px-3 pb-1 text-xs font-semibold uppercase tracking-wide text-[#494552]">
            Workspace
          </h2>
          {/* Dashboard */}
          <NavLink
            to="/veterinary/dashboard"
            className={cn(
              'w-full min-h-11 flex items-center gap-3 px-3 text-left rounded-full text-sm font-medium transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
              isDashboardRoute
                ? 'bg-[#3f1d8b] text-[#ab8efd] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                : 'text-[#494552] hover:bg-slate-200/60 hover:text-[#191c1d]'
            )}
          >
            <LayoutDashboard
              className={cn('size-5 shrink-0', isDashboardRoute ? 'text-[#ab8efd]' : 'text-[#494552]')}
              aria-hidden="true"
            />
            <span>Dashboard</span>
          </NavLink>

          {/* Companion Animals (Collapsible Group) */}
          <div className="space-y-1">
            <button
              type="button"
              onClick={() => {
                if (!isPetsRoute) {
                  navigate('/veterinary/pets');
                  setIsSidebarOpen(false);
                  setIsPetsExpanded(true);
                } else {
                  setIsPetsExpanded((prev) => !prev);
                }
              }}
              aria-expanded={isPetsExpanded}
              aria-controls="veterinary-pets-submenu"
              className={cn(
                'w-full min-h-11 flex items-center justify-between px-4 rounded-full text-sm font-medium transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
                isPetsRoute
                  ? 'bg-[#3f1d8b] text-[#ab8efd] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                  : 'text-[#494552] hover:bg-slate-200/60 hover:text-[#191c1d]'
              )}
            >
              <div className="flex items-center gap-3">
                <PawPrint
                  className={cn('size-5 shrink-0', isPetsRoute ? 'text-[#ab8efd]' : 'text-[#494552]')}
                  aria-hidden="true"
                />
                <span>Animal Patients</span>
              </div>
              <ChevronDown
                className={cn(
                  'size-4 shrink-0 transition-transform duration-200',
                  isPetsRoute ? 'text-[#ab8efd]' : 'text-[#494552]',
                  isPetsExpanded && 'rotate-180'
                )}
                aria-hidden="true"
              />
            </button>

            {/* Sub-links */}
            {isPetsExpanded && (
              <div id="veterinary-pets-submenu" className="ml-5 space-y-1 border-l border-[#e1e3e4] pl-2">
                <Link
                  to="/veterinary/pets"
                  aria-current={isDirectoryActive ? 'page' : undefined}
                  className={cn(
                    'w-full min-h-10 flex items-center gap-2 px-3 py-1 rounded-full text-sm transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
                    isDirectoryActive
                      ? 'bg-[#3f1d8b]/15 text-[#3f1d8b] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                      : 'text-[#494552] hover:bg-slate-200/60 font-normal'
                  )}
                >
                  <span className="pl-6">Pet Directory</span>
                </Link>
              </div>
            )}
          </div>

          <NavLink
            to="/veterinary/owners"
            end
            className={({ isActive }) => cn(
              'w-full min-h-11 flex items-center gap-3 px-3 rounded-full text-sm font-medium transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
              isActive
                ? 'bg-[#3f1d8b] text-[#ab8efd] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                : 'text-[#494552] hover:bg-slate-200/60 hover:text-[#191c1d]'
            )}
          >
            <Users className="size-5 shrink-0" aria-hidden="true" />
            <span>Pet Owners</span>
          </NavLink>

          {/* Office Chat (CR-07) */}
          <NavLink
            to="/chat"
            className={cn(
              'w-full min-h-11 flex items-center gap-3 px-3 text-left rounded-full text-sm font-medium transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
              location.pathname.startsWith('/communication/chat') || location.pathname === '/chat'
                ? 'bg-[#3f1d8b] text-[#ab8efd] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                : 'text-[#494552] hover:bg-slate-200/60 hover:text-[#191c1d]'
            )}
          >
            <MessageSquare
              className={cn(
                'size-5 shrink-0',
                location.pathname.startsWith('/communication/chat') || location.pathname === '/chat'
                  ? 'text-[#ab8efd]'
                  : 'text-[#494552]'
              )}
              aria-hidden="true"
            />
            <span>Office Chat</span>
          </NavLink>
          <NavLink
            to="/veterinary/appointments"
            className={({ isActive }) => cn(
              'w-full min-h-11 flex items-center gap-3 px-3 py-1 rounded-full text-sm transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
              isActive
                ? 'bg-[#3f1d8b] text-[#ab8efd] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                : 'text-[#494552] hover:bg-slate-200/60 hover:text-[#191c1d]'
            )}
          >
            <Calendar className="size-5 shrink-0" aria-hidden="true" />
            <span>Appointments</span>
          </NavLink>
          <h2 className="px-3 pt-4 pb-1 text-xs font-semibold uppercase tracking-wide text-[#494552]">
            Clinical Management
          </h2>
          <div className="space-y-1">
            <Link
              to="/veterinary/pets?tab=encounters"
              aria-current={isEncountersActive ? 'page' : undefined}
              className={cn(
                'w-full min-h-11 flex items-center gap-3 px-3 py-1 rounded-full text-sm transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
                isEncountersActive
                  ? 'bg-[#3f1d8b]/15 text-[#3f1d8b] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                  : 'text-[#494552] hover:bg-slate-200/60 font-normal'
              )}
            >
              <Activity className="size-5 shrink-0" aria-hidden="true" />
              <span>Clinical Encounters</span>
            </Link>

            <Link
              to="/veterinary/pets?tab=vault"
              aria-current={isVaultActive ? 'page' : undefined}
              className={cn(
                'w-full min-h-11 flex items-center gap-3 px-3 py-1 rounded-full text-sm transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
                isVaultActive
                  ? 'bg-[#3f1d8b] text-[#ab8efd] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                  : 'text-[#494552] hover:bg-slate-200/60 font-normal'
              )}
            >
              <FileText className="size-5 shrink-0" aria-hidden="true" />
              <span>Medical Records</span>
            </Link>

            <Link
              to="/veterinary/pets?tab=vaccinations"
              aria-current={isVaccinationsActive ? 'page' : undefined}
              className={cn(
                'w-full min-h-11 flex items-center gap-3 px-3 py-1 rounded-full text-sm transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
                isVaccinationsActive
                  ? 'bg-[#3f1d8b]/15 text-[#3f1d8b] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                  : 'text-[#494552] hover:bg-slate-200/60 font-normal'
              )}
            >
              <Syringe className="size-5 shrink-0" aria-hidden="true" />
              <span>Vaccinations</span>
            </Link>
          </div>

          <h2 className="px-3 pt-4 pb-1 text-xs font-semibold uppercase tracking-wide text-[#494552]">
            Account
          </h2>
          {[
            { to: '/notifications', label: 'Notifications', icon: Bell, active: location.pathname === '/notifications' },
            {
              to: '/settings',
              label: 'My Profile',
              icon: User,
              active: location.pathname === '/settings' || location.pathname === '/settings/profile',
            },
            { to: '/settings/security', label: 'Settings', icon: Settings, active: location.pathname === '/settings/security' },
          ].map(({ to, label, icon: Icon, active }) => (
            <Link
              key={to}
              to={to}
              aria-current={active ? 'page' : undefined}
              className={cn(
                'w-full min-h-11 flex items-center gap-3 px-3 text-left rounded-full text-sm font-medium transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset',
                active
                  ? 'bg-[#3f1d8b] text-[#ab8efd] font-semibold shadow-[0px_1px_1px_rgba(0,0,0,0.05)]'
                  : 'text-[#494552] hover:bg-slate-200/60 hover:text-[#191c1d]'
              )}
            >
              <Icon className="size-5 shrink-0" aria-hidden="true" />
              <span>{label}</span>
            </Link>
          ))}
        </nav>

        {/* 5. Bottom Utilities & Logout */}
        <div className="shrink-0 mt-auto p-4 border-t border-[#e1e3e4] space-y-1">
          <NavLink
            to="/support"
            onClick={() => setIsSidebarOpen(false)}
            className="w-full h-10 flex items-center gap-3 px-3 text-left rounded-full text-sm font-medium text-[#494552] hover:bg-slate-200/60 hover:text-[#191c1d] transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset"
          >
            <HelpCircle className="size-5 shrink-0" />
            <span>Support</span>
          </NavLink>

          <button
            type="button"
            onClick={() => logout()}
            className="w-full h-10 flex items-center gap-3 px-3 text-left rounded-full text-sm font-medium text-[#ba1a1a] hover:bg-red-50 transition-colors focus:outline-none focus:ring-2 focus:ring-[#ba1a1a]"
          >
            <LogOut className="size-5 shrink-0" />
            <span>Sign Out</span>
          </button>
        </div>
      </aside>

      {/* Main Container */}
      <div className="flex-1 flex flex-col min-w-0 h-dvh overflow-hidden">
        {/* Top Header Bar */}
        <header className="h-16 px-4 sm:px-6 bg-white border-b border-[#e1e3e4] flex items-center justify-between gap-2 sm:gap-4 sticky top-0 z-30 shrink-0">
          <div className="flex min-w-0 flex-1 items-center gap-2 sm:gap-3 max-w-md">
            <button
              type="button"
              ref={drawerTrigger}
              onClick={() => setIsSidebarOpen(true)}
              className="xl:hidden p-2 rounded-lg text-[#494552] hover:bg-slate-100 focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset"
              aria-label="Open navigation sidebar"
              aria-expanded={isSidebarOpen}
              aria-controls="veterinary-sidebar"
            >
              <Menu className="size-5" />
            </button>
            {/* Pet Patient Search */}
            <form onSubmit={handleGlobalSearch} className="min-w-0 flex-1 relative">
              <Search className="size-4 text-[#79747e] absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none" />
              <input
                type="search"
                value={searchTerm}
                onChange={(e) => setSearchTerm(e.target.value)}
                aria-label="Search pet patients by name, species, breed, or microchip"
                placeholder="Find a pet"
                className="w-full h-10 pl-10 pr-4 text-sm bg-[#f8f9fa] border border-[#e1e3e4] rounded-full focus:bg-white focus:outline-none focus:ring-2 focus:ring-[#5b14b8] focus:ring-inset focus:border-transparent transition-all placeholder:text-[#79747e]"
              />
            </form>
          </div>

          {/* Right Header Utilities (Matches Human Doctor Portal) */}
          <div className="flex shrink-0 items-center gap-1 sm:gap-3">

            <button
              type="button"
              onClick={() => navigate('/notifications')}
              className="p-2 rounded-full text-[#494552] hover:bg-slate-200/60 transition-colors focus:outline-none"
              aria-label="Notifications"
            >
              <Bell className="size-5" />
            </button>

            <button
              type="button"
              onClick={() => navigate('/support')}
              className="p-2 rounded-full text-[#494552] hover:bg-slate-200/60 transition-colors focus:outline-none"
              aria-label="Support"
            >
              <HelpCircle className="size-5" />
            </button>

            <button
              type="button"
              onClick={() => navigate('/settings')}
              className="p-2 rounded-full text-[#494552] hover:bg-slate-200/60 transition-colors focus:outline-none"
              aria-label="Settings"
            >
              <Settings className="size-5" />
            </button>

            <button
              type="button"
              onClick={() => navigate('/settings')}
              className="flex items-center rounded-full p-0.5 border-2 border-[#e7e8e9] hover:border-[#5b14b8] transition-colors focus:outline-none"
              aria-label={`Veterinary Profile: ${user?.fullName || 'Doctor'}`}
            >
              <div className="size-7 rounded-full overflow-hidden bg-[#3f1d8b] flex items-center justify-center">
                {user?.avatarUrl ? (
                  <img
                    src={user.avatarUrl}
                    alt={user.fullName || 'Veterinarian profile'}
                    className="size-full object-cover"
                  />
                ) : (
                  <span className="text-[10px] font-bold text-white">
                    {getInitials(user?.fullName)}
                  </span>
                )}
              </div>
            </button>
          </div>
        </header>

        {/* Content Workspace */}
        <main id="main-content" tabIndex={-1} className="flex-1 min-h-0 outline-none overflow-y-auto p-3 sm:p-6">
          <div className="max-w-[1440px] mx-auto w-full">
            <Breadcrumbs />
            <Outlet />
          </div>
        </main>
      </div>
      <FloatingScanQrButton />
    </div>
  );
};
