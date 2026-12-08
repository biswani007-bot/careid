import { useState, useEffect, useCallback } from 'react';
import {
  dashboardService,
  NOTIFICATIONS_UPDATED_EVENT,
} from '@/services/dashboardService';

/**
 * Tracks live unread notification count from GET /api/v1/notifications/unread-count.
 * Refreshes on mount, window focus, and custom `careid:notifications-updated` events.
 */
export function useUnreadNotificationCount(): number {
  const [unreadCount, setUnreadCount] = useState<number>(0);

  const refreshUnreadCount = useCallback(async () => {
    try {
      const count = await dashboardService.getUnreadNotificationCount();
      setUnreadCount(count);
    } catch {
      // Keep previous count if request fails (e.g., transient network error)
    }
  }, []);

  useEffect(() => {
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
  }, [refreshUnreadCount]);

  return unreadCount;
}
