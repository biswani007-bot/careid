/**
 * Centralized frontend-only visibility configuration for Doctor Web authentication screens.
 *
 * These flags control UI visibility only — they do NOT restrict backend authentication
 * endpoints, and no existing routes, components, or handlers have been removed.
 *
 * Restoration instructions:
 * - Restore Phone Number Login: set `showPhoneLogin: true` (and `defaultLoginMethod: 'phone'` if desired)
 * - Restore Password Login: set `showPasswordLogin: true`
 * - Restore Provider Registration link: set `showRegistrationLink: true`
 */
export interface AuthUiConfig {
  defaultLoginMethod: 'emailOtp' | 'phone';
  showPhoneLogin: boolean;
  showPasswordLogin: boolean;
  showRegistrationLink: boolean;
}

export const AUTH_UI_CONFIG: AuthUiConfig = {
  defaultLoginMethod: 'emailOtp',
  showPhoneLogin: false,
  showPasswordLogin: false,
  showRegistrationLink: false,
};
