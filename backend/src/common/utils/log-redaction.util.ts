/**
 * Redacts bearer/QR tokens from request URLs before logging or returning error metadata.
 */
export function redactSensitiveUrl(rawUrl?: string | null): string {
  if (!rawUrl || typeof rawUrl !== 'string') {
    return '';
  }

  let sanitized = rawUrl.replace(/(\/q\/)([^/?#]+)/gi, '$1[REDACTED]');
  sanitized = sanitized.replace(/(\/qr\/public\/)([^/?#]+)/gi, '$1[REDACTED]');
  sanitized = sanitized.replace(
    /([?&](?:token|access_token|refresh_token|jwt|secret)=)([^&#]+)/gi,
    '$1[REDACTED]',
  );

  return sanitized;
}
