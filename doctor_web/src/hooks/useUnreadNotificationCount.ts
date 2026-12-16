import { useState, useEffect, useCallback } from 'react';
import {
  dashboardService,
  NOTIFICATIONS_UPDATED_EVENT,
} from '@/services/dashboardService';
import { useAuth } from '@/context/AuthContext';

/**
 * Tracks live unread notification count from GET /api/v1/notifications/unread-count.
 * Refreshes on mount, window focus, and custom `careid:notifications-updated` events
 * only after authentication initialization has completed with an active session.
 */
export function useUnreadNotificationCount(): number {
  const { isAuthenticated, isInitializing: isAuthLoading } = useAuth();
  const [unreadCount, setUnreadCount] = useState<number>(0);

  const refreshUnreadCount = useCallback(async () => {
    if (isAuthLoading || !isAuthenticated || !sessionStorage.getItem('careid_access_token')) {
      return;
    }
    try {
      const count = await dashboardService.getUnreadNotificationCount();
      setUnreadCount(count);
    } catch {
      // Keep previous count if request fails (e.g., transient network error)
    }
  }, [isAuthenticated, isAuthLoading]);

  useEffect(() => {
    if (isAuthLoading) return;
    if (!isAuthenticated || !sessionStorage.getItem('careid_access_token')) {
      setUnreadCount(0);
      return;
    }

    void refreshUnreadCount();

    const handleFocus = () => {
      void refreshUnreadCount();
    };
    const handleNotificationsUpdated = () => {
      void refreshUnreadCount();
    };

    window.addEventListener('focus', handleFocus);
    window.addEventListener(NOTIFICATIONS_UPDATED_EVENT, handleNotificationsUpdated);

    return () => {
      window.removeEventListener('focus', handleFocus);
      window.removeEventListener(NOTIFICATIONS_UPDATED_EVENT, handleNotificationsUpdated);
    };
  }, [isAuthenticated, isAuthLoading, refreshUnreadCount]);

  return unreadCount;
}
