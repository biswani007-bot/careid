import { QrPublicPatientDetailsDto, QrPublicResolveResponseDto } from '../dto/qr-identity.dto';

export type QrPublicHtmlState =
  | QrPublicResolveResponseDto['state']
  | 'UNAVAILABLE'
  | 'BAD_REQUEST'
  | 'RATE_LIMITED';

export function escapeHtml(raw: unknown): string {
  const str = raw === null || raw === undefined ? '' : String(raw);
  return str
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;')
    .replace(/\//g, '&#x2F;');
}

const FIELD_LABELS: Array<{ key: keyof QrPublicPatientDetailsDto; label: string }> = [
  { key: 'fullName', label: 'Full Name' },
  { key: 'careIdNumber', label: 'CareID Number' },
  { key: 'dateOfBirth', label: 'Date of Birth' },
  { key: 'bloodGroup', label: 'Blood Group' },
  { key: 'gender', label: 'Gender' },
  { key: 'mobileNumber', label: 'Mobile Number' },
  { key: 'emailAddress', label: 'Email Address' },
  { key: 'residentialAddress', label: 'Residential Address' },
];

export function renderQrPublicHtml(params: {
  state: QrPublicHtmlState;
  message?: string | null;
  patient?: QrPublicPatientDetailsDto;
}): string {
  const { state, message } = params;

  const titleMap: Record<QrPublicHtmlState, string> = {
    ACTIVE: 'CareID Verification Required',
    LOCAL_BLOCKED: 'CareID QR Scanning Blocked',
    EXPIRED: 'CareID QR Expired',
    REVOKED: 'CareID QR Unavailable',
    DISABLED: 'CareID Verification Required',
    INVALID: 'Invalid CareID QR Code',
    UNAVAILABLE: 'CareID Temporarily Unavailable',
    BAD_REQUEST: 'Invalid CareID QR Request',
    RATE_LIMITED: 'CareID Rate Limit Exceeded',
  };

  const statusBadgeTextMap: Record<QrPublicHtmlState, string> = {
    ACTIVE: 'Authentication Required',
    LOCAL_BLOCKED: 'Local Environment',
    EXPIRED: 'Expired',
    REVOKED: 'Unavailable',
    DISABLED: 'Authentication Required',
    INVALID: 'Invalid Code',
    UNAVAILABLE: 'Service Unavailable',
    BAD_REQUEST: 'Bad Request',
    RATE_LIMITED: 'Rate Limited',
  };

  const badgeTone = state === 'LOCAL_BLOCKED' ? 'badge-warn' : 'badge-err';

  const fallbackMessageMap: Record<QrPublicHtmlState, string> = {
    ACTIVE: 'Authenticated CareID Doctor App verification is required. Patient details are not exposed on public web pages.',
    LOCAL_BLOCKED: 'QR Scanning Blocked — Patient details are available only in the live environment.',
    EXPIRED: 'This CareID QR code has expired.',
    REVOKED: 'This CareID QR code is no longer available.',
    DISABLED: 'Authenticated CareID Doctor App verification is required. Patient details are not exposed on public web pages.',
    INVALID: 'Invalid CareID QR code.',
    UNAVAILABLE: 'Unable to load CareID information. Please try again.',
    BAD_REQUEST: 'Invalid CareID QR request.',
    RATE_LIMITED: 'Too many requests. Please try again shortly.',
  };
  const displayMessage =
    state === 'ACTIVE' ? fallbackMessageMap.ACTIVE : message || fallbackMessageMap[state];
  const bodyHtml = `
      <div class="notice-box" role="alert">
        <p class="notice-text">${escapeHtml(displayMessage)}</p>
      </div>
    `;

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${escapeHtml(titleMap[state])}</title>
  <style>
    *, *::before, *::after { box-sizing: border-box; }
    html, body {
      margin: 0;
      padding: 0;
      background-color: #f4f7fb;
      color: #0f172a;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
      line-height: 1.5;
    }
    .page {
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 16px;
    }
    .card {
      width: 100%;
      max-width: 480px;
      background: #ffffff;
      border-radius: 16px;
      box-shadow: 0 10px 30px rgba(15, 23, 42, 0.08);
      border: 1px solid #e2e8f0;
      overflow: hidden;
    }
    .header {
      background: linear-gradient(135deg, #0b5ed7 0%, #0d47a1 100%);
      color: #ffffff;
      padding: 20px;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      flex-wrap: wrap;
    }
    .brand {
      font-size: 18px;
      font-weight: 700;
      letter-spacing: 0.2px;
      margin: 0;
    }
    .subtitle {
      font-size: 12px;
      opacity: 0.9;
      margin: 2px 0 0;
    }
    .badge {
      display: inline-block;
      padding: 4px 10px;
      border-radius: 999px;
      font-size: 12px;
      font-weight: 600;
    }
    .badge-ok { background: #dcfce7; color: #166534; }
    .badge-warn { background: #fef3c7; color: #92400e; }
    .badge-err { background: #fee2e2; color: #991b1b; }
    .content { padding: 20px; }
    .photo-wrap {
      display: flex;
      justify-content: center;
      margin-bottom: 16px;
    }
    .avatar {
      width: 96px;
      height: 96px;
      border-radius: 50%;
      object-fit: cover;
      border: 3px solid #e2e8f0;
      background: #f8fafc;
    }
    .details-list {
      display: flex;
      flex-direction: column;
      gap: 10px;
    }
    .row {
      display: flex;
      flex-direction: column;
      gap: 2px;
      padding: 10px 12px;
      background: #f8fafc;
      border: 1px solid #e2e8f0;
      border-radius: 10px;
    }
    .label {
      font-size: 12px;
      font-weight: 600;
      color: #475569;
      text-transform: uppercase;
      letter-spacing: 0.4px;
    }
    .value {
      font-size: 15px;
      font-weight: 600;
      color: #0f172a;
      word-break: break-word;
    }
    .muted { color: #64748b; font-weight: 500; }
    .notice-box {
      padding: 18px 16px;
      border-radius: 12px;
      background: #f8fafc;
      border: 1px solid #cbd5e1;
      text-align: center;
    }
    .notice-text {
      margin: 0;
      font-size: 15px;
      font-weight: 600;
      color: #1e293b;
    }
    .footnote {
      margin: 16px 0 0;
      font-size: 12px;
      color: #64748b;
      text-align: center;
    }
  </style>
</head>
<body>
  <main class="page">
    <section class="card">
      <header class="header">
        <div>
          <h1 class="brand">CareID</h1>
          <p class="subtitle">Secure Health Identity</p>
        </div>
        <span class="badge ${badgeTone}">${escapeHtml(statusBadgeTextMap[state])}</span>
      </header>
      <div class="content">
        ${bodyHtml}
      </div>
    </section>
  </main>
</body>
</html>`;
}
