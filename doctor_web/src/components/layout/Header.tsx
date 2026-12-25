import React from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { Bell, HelpCircle, Menu, Search, Settings, X } from 'lucide-react';
import careidFingerprintLogo from '@/assets/branding/careid-fingerprint-logo.png';
import { useAuth } from '@/context/AuthContext';
import { useUnreadNotificationCount } from '@/hooks/useUnreadNotificationCount';

interface HeaderProps {
  onToggleSidebar?: () => void;
  isSidebarOpen?: boolean;
}

export const Header: React.FC<HeaderProps> = ({
  onToggleSidebar,
  isSidebarOpen = false,
}) => {
  const navigate = useNavigate();
  const { user } = useAuth();
  const unreadCount = useUnreadNotificationCount();

  return (
    <header className="sticky top-0 z-40 h-16 w-full bg-white border-b border-[#e1e3e4] px-4 sm:px-6 shadow-[0px_1px_1px_rgba(0,0,0,0.05)] flex items-center justify-between">
      {/* Left: Mobile Toggle & Brand Logo */}
      <div className="flex items-center gap-3 w-auto lg:w-60 shrink-0">
        <button
          type="button"
          onClick={onToggleSidebar}
          aria-label={isSidebarOpen ? 'Close navigation sidebar' : 'Open navigation sidebar'}
          className="lg:hidden p-1.5 rounded-lg text-[#494552] hover:bg-[#f3f4f5] focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
        >
          {isSidebarOpen ? <X className="size-5" /> : <Menu className="size-5" />}
        </button>

        <Link
          to="/dashboard"
          className="focus:outline-none focus:ring-2 focus:ring-[#5b14b8] rounded-md"
          aria-label="CareID Doctor Portal Home"
        >
          <img
            src={careidFingerprintLogo}
            alt="CareID"
            className="h-9 w-auto max-w-[140px] object-contain ml-[5%]"
          />
        </Link>
      </div>

      {/* Center: Global Search Bar */}
      <div className="hidden md:flex flex-1 max-w-lg mx-4 items-center justify-center">
        <div className="relative w-full max-w-[480px]">
          <div className="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-[#7a7583]">
            <Search className="size-4" aria-hidden="true" />
          </div>
          <input
            type="search"
            placeholder="Search patients, ID, or appointments..."
            className="w-full h-10 pl-10 pr-4 rounded-full bg-[#f3f4f5] border border-[#cbc4d4] text-sm text-[#191c1d] placeholder:text-[#494552] focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/30 focus:border-[#5b14b8] transition-colors"
          />
        </div>
      </div>

      {/* Right: Actions Cluster & User Profile */}
      <div className="flex items-center gap-2 sm:gap-3 shrink-0">
        {/* Notifications Button with Live Unread Badge */}
        <button
          type="button"
          onClick={() => navigate('/notifications')}
          className="relative p-2 rounded-full text-[#494552] hover:bg-[#f3f4f5] hover:text-[#191c1d] transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
          aria-label={
            unreadCount > 0
              ? `View notifications (${unreadCount} unread)`
              : 'View notifications'
          }
        >
          <Bell className="size-5" />
          {unreadCount > 0 && (
            <span
              className="absolute top-0.5 right-0.5 min-w-[18px] h-[18px] px-1 bg-[#ba1a1a] text-white text-[10px] font-bold rounded-full border border-white flex items-center justify-center leading-none"
              aria-hidden="true"
            >
              {unreadCount > 99 ? '99+' : unreadCount}
            </span>
          )}
        </button>

        {/* Help & Support Button */}
        <button
          type="button"
          onClick={() => navigate('/support')}
          className="p-2 rounded-full text-[#494552] hover:bg-[#f3f4f5] hover:text-[#191c1d] transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
          aria-label="Help and clinical support"
        >
          <HelpCircle className="size-5" />
        </button>

        {/* Settings Button */}
        <button
          type="button"
          onClick={() => navigate('/settings')}
          className="p-2 rounded-full text-[#494552] hover:bg-[#f3f4f5] hover:text-[#191c1d] transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
          aria-label="Portal settings"
        >
          <Settings className="size-5" />
        </button>

        {/* Doctor Avatar Thumbnail (Figma node 1:470) */}
        <div className="pl-1 sm:pl-2">
          <button
            type="button"
            onClick={() => navigate('/settings')}
            className="flex items-center rounded-full p-0.5 border-2 border-[#e7e8e9] hover:border-[#5b14b8] transition-colors focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
            aria-label={`Doctor profile: ${user?.fullName || 'Doctor'}`}
          >
            <div className="size-7 rounded-full overflow-hidden bg-[#3f1d8b] flex items-center justify-center text-white text-[10px] font-bold">
              {user?.avatarUrl ? (
                <img
                  src={user.avatarUrl}
                  alt={user.fullName || 'Doctor'}
                  className="size-full object-cover"
                />
              ) : (
                <span>
                  {(user?.fullName || 'DR')
                    .replace(/^Dr\.\s*/i, '')
                    .split(',')[0]
                    .trim()
                    .slice(0, 2)
                    .toUpperCase()}
                </span>
              )}
            </div>
          </button>
        </div>
      </div>
    </header>
  );
};
