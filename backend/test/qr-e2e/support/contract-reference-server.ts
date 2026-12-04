import * as crypto from 'crypto';
import * as http from 'http';
import {
  ALL_SHAREABLE_FIELD_KEYS,
  DEFAULT_SHARED_FIELDS,
  EXPECTED_PUBLIC_STATE_MESSAGES,
  QrSharedFieldsMap,
  ShareableFieldKey,
} from './fixtures';

export type ContractDeploymentMode = 'LOCAL' | 'LIVE';

interface UserRecord {
  id: string;
  phone: string;
  email: string | null;
  roles: string[];
}

interface PatientProfileRecord {
  id: string;
  userId: string;
  patientNumber: string;
  firstName: string | null;
  lastName: string | null;
  dateOfBirth: string | null;
  gender: string | null;
  bloodGroup: string | null;
  address: string | null;
  currentAddress: Record<string, string | undefined> | null;
  photoBytes: Buffer | null;
  photoContentType: string | null;
  photoUrl: string | null;
  qrSharingEnabled: boolean;
  qrSharedFields: QrSharedFieldsMap;
  qrPreferencesUpdatedAt: string | null;
}

interface QrCodeRecord {
  id: string;
  patientProfileId: string;
  tokenHash: string;
  encryptedToken: string;
  tokenPreview: string;
  environment: ContractDeploymentMode;
  status: 'ACTIVE' | 'EXPIRED' | 'REVOKED';
  issuedAtMs: number;
  expiresAtMs: number;
  revokedAtMs: number | null;
  revocationReason: string | null;
  isDeleted: boolean;
}

interface ScanLogRecord {
  id: string;
  qrCodeId: string;
  patientProfileId: string;
  scannedAt: string;
  qrStatus: string;
  accessOutcome: string;
  disclosedFields: string[];
  viewerIdentity: string;
  tokenPreview: string | null;
}

function escapeHtml(raw: string): string {
  return String(raw)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function isValidPngOrJpgOrWebp(buf: Buffer): 'image/png' | 'image/jpeg' | 'image/webp' | null {
  if (buf.length < 16) return null;
  // PNG magic + IHDR chunk header check
  if (
    buf[0] === 0x89 &&
    buf[1] === 0x50 &&
    buf[2] === 0x4e &&
    buf[3] === 0x47 &&
    buf[4] === 0x0d &&
    buf[5] === 0x0a &&
    buf[6] === 0x1a &&
    buf[7] === 0x0a &&
    buf.subarray(12, 16).toString('ascii') === 'IHDR'
  ) {
    return 'image/png';
  }
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) {
    return 'image/jpeg';
  }
  if (
    buf.subarray(0, 4).toString('ascii') === 'RIFF' &&
    buf.subarray(8, 12).toString('ascii') === 'WEBP'
  ) {
    return 'image/webp';
  }
  return null;
}

function isSafeExternalPhotoUrl(rawUrl: string): boolean {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    return false;
  }
  if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') return false;
  const host = parsed.hostname.toLowerCase().replace(/^\[|\]$/g, '');
  if (
    host === 'localhost' ||
    host === '0.0.0.0' ||
    host === '::1' ||
    host.startsWith('127.') ||
    host.startsWith('10.') ||
    host.startsWith('192.168.') ||
    host.startsWith('169.254.') ||
    /^172\.(1[6-9]|2\d|3[01])\./.test(host)
  ) {
    return false;
  }
  return true;
}

function isValidIsoDateOnly(val: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(val)) return false;
  const [y, m, d] = val.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
}

export class ContractReferenceServer {
  private server: http.Server | null = null;
  private port = 0;

  private readonly jwtSecret = crypto.randomBytes(32).toString('hex');
  private readonly tokenPepper = crypto.randomBytes(32).toString('hex');
  private readonly tokenEncKey = crypto.randomBytes(32);

  private qrDeploymentMode: ContractDeploymentMode = 'LOCAL';
  private defaultTtlHours = 24;
  private clockOffsetMs = 0;
  private simulateUnavailable = false;
  private publicRateLimitMax = 20;
  private verifyOtpRateLimitMax = 10;

  private usersById = new Map<string, UserRecord>();
  private usersByPhone = new Map<string, UserRecord>();
  private profilesByUserId = new Map<string, PatientProfileRecord>();
  private profilesById = new Map<string, PatientProfileRecord>();
  private otpChallenges = new Map<string, { phone: string; otpCode: string; expiresAtMs: number }>();
  private smsInboxByPhone = new Map<string, { to: string; maskedPhone: string; otpCode: string; receivedAt: string; expiresAt: string }>();
  private activeRefreshTokens = new Set<string>();
  private qrCodesById = new Map<string, QrCodeRecord>();
  private qrCodesByHash = new Map<string, QrCodeRecord>();
  private scanLogs: ScanLogRecord[] = [];
  private serverLogs: string[] = [];
  private publicRateHits = new Map<string, number[]>();
  private verifyOtpRateHits = new Map<string, number[]>();
  private patientSeq = 1000;

  constructor() {
    const adminId = 'admin-contract-001';
    this.usersById.set(adminId, {
      id: adminId,
      phone: '+16505559001',
      email: 'admin@careid.test',
      roles: ['ADMIN', 'SUPER_ADMIN'],
    });
    const docId = 'doctor-contract-001';
    this.usersById.set(docId, {
      id: docId,
      phone: '+16505559002',
      email: 'doctor@careid.test',
      roles: ['DOCTOR'],
    });
  }

  private nowMs(): number {
    return Date.now() + this.clockOffsetMs;
  }

  private getPublicBaseUrl(mode = this.qrDeploymentMode): string {
    return mode === 'LIVE' ? 'https://qr.vnvision.in' : 'http://192.168.10.110:3001';
  }

  private hashToken(rawToken: string): string {
    return crypto.createHash('sha256').update(`${rawToken}${this.tokenPepper}`).digest('hex');
  }

  private encryptToken(rawToken: string): string {
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv('aes-256-gcm', this.tokenEncKey, iv);
    const enc = Buffer.concat([cipher.update(rawToken, 'utf8'), cipher.final()]);
    const tag = cipher.getAuthTag();
    return `${iv.toString('base64url')}.${tag.toString('base64url')}.${enc.toString('base64url')}`;
  }

  private decryptToken(payload: string): string {
    const [ivB64, tagB64, encB64] = payload.split('.');
    const decipher = crypto.createDecipheriv(
      'aes-256-gcm',
      this.tokenEncKey,
      Buffer.from(ivB64, 'base64url'),
    );
    decipher.setAuthTag(Buffer.from(tagB64, 'base64url'));
    return Buffer.concat([
      decipher.update(Buffer.from(encB64, 'base64url')),
      decipher.final(),
    ]).toString('utf8');
  }

  private signJwt(payload: Record<string, unknown>, expiresInSec = 3600): string {
    const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
    const nowSec = Math.floor(this.nowMs() / 1000);
    const body = Buffer.from(
      JSON.stringify({ ...payload, iat: nowSec, exp: nowSec + expiresInSec }),
    ).toString('base64url');
    const sig = crypto
      .createHmac('sha256', this.jwtSecret)
      .update(`${header}.${body}`)
      .digest('base64url');
    return `${header}.${body}.${sig}`;
  }

  private verifyJwt(token: string): Record<string, unknown> | null {
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    const [header, body, sig] = parts;
    const expectedSig = crypto
      .createHmac('sha256', this.jwtSecret)
      .update(`${header}.${body}`)
      .digest('base64url');
    const sigBuf = Buffer.from(sig);
    const expBuf = Buffer.from(expectedSig);
    if (sigBuf.length !== expBuf.length || !crypto.timingSafeEqual(sigBuf, expBuf)) {
      return null;
    }
    try {
      const parsed = JSON.parse(Buffer.from(body, 'base64url').toString('utf8')) as Record<string, unknown>;
      const exp = Number(parsed.exp || 0);
      if (exp <= Math.floor(this.nowMs() / 1000)) return null;
      return parsed;
    } catch {
      return null;
    }
  }

  async start(): Promise<{ apiBaseUrl: string; rootUrl: string }> {
    if (this.server) {
      return {
        apiBaseUrl: `http://127.0.0.1:${this.port}/api/v1`,
        rootUrl: `http://127.0.0.1:${this.port}`,
      };
    }

    this.server = http.createServer((req, res) => {
      void this.handleRequest(req, res).catch((err: Error) => {
        this.sendError(res, 500, 'Internal Server Error', err.message, req.url || '/');
      });
    });
    this.server.keepAliveTimeout = 60_000;
    this.server.headersTimeout = 65_000;

    await new Promise<void>((resolve) => {
      this.server!.listen(0, '127.0.0.1', () => {
        const addr = this.server!.address();
        if (addr && typeof addr === 'object') {
          this.port = addr.port;
        }
        resolve();
      });
    });

    console.info(
      `[CONTRACT HARNESS] OFFLINE CONTRACT HARNESS VALIDATION ONLY — NOT REAL BACKEND INTEGRATION (127.0.0.1:${this.port})`,
    );

    return {
      apiBaseUrl: `http://127.0.0.1:${this.port}/api/v1`,
      rootUrl: `http://127.0.0.1:${this.port}`,
    };
  }

  async stop(): Promise<void> {
    if (!this.server) return;
    this.server.closeAllConnections?.();
    await new Promise<void>((resolve, reject) => {
      this.server!.close((err) => (err ? reject(err) : resolve()));
    });
    this.server = null;
  }

  private async readBody(req: http.IncomingMessage): Promise<Buffer> {
    const chunks: Buffer[] = [];
    for await (const chunk of req) {
      chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
    }
    return Buffer.concat(chunks);
  }

  private sendJson(
    res: http.ServerResponse,
    statusCode: number,
    data: unknown,
    headers: Record<string, string> = {},
    wrapEnvelope = true,
  ): void {
    const body = wrapEnvelope
      ? {
          success: true,
          statusCode,
          message: 'OK',
          data,
          meta: { timestamp: new Date(this.nowMs()).toISOString() },
        }
      : data;

    res.writeHead(statusCode, {
      'Content-Type': 'application/json; charset=utf-8',
      'X-CareID-Contract-Harness': 'offline-contract-validation-only',
      ...headers,
    });
    res.end(JSON.stringify(body));
  }

  private sendError(
    res: http.ServerResponse,
    statusCode: number,
    error: string,
    message: string,
    path: string,
    extra: Record<string, unknown> = {},
    headers: Record<string, string> = {},
  ): void {
    res.writeHead(statusCode, {
      'Content-Type': 'application/json; charset=utf-8',
      'X-CareID-Contract-Harness': 'offline-contract-validation-only',
      ...headers,
    });
    res.end(
      JSON.stringify({
        success: false,
        statusCode,
        error,
        message,
        ...extra,
        meta: {
          timestamp: new Date(this.nowMs()).toISOString(),
          path,
        },
      }),
    );
  }

  private sendHtml(
    res: http.ServerResponse,
    statusCode: number,
    html: string,
    headers: Record<string, string> = {},
  ): void {
    res.writeHead(statusCode, {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store, private',
      'X-CareID-Contract-Harness': 'offline-contract-validation-only',
      ...headers,
    });
    res.end(html);
  }

  private checkSlidingWindow(
    store: Map<string, number[]>,
    key: string,
    limit: number,
    windowMs = 60_000,
  ): { allowed: boolean; retryAfterSec: number } {
    const now = this.nowMs();
    const hits = (store.get(key) || []).filter((ts) => now - ts < windowMs);
    if (hits.length >= limit) {
      const oldest = hits[0] ?? now;
      const retryAfterSec = Math.max(1, Math.ceil((windowMs - (now - oldest)) / 1000));
      store.set(key, hits);
      return { allowed: false, retryAfterSec };
    }
    hits.push(now);
    store.set(key, hits);
    return { allowed: true, retryAfterSec: 0 };
  }

  private authenticate(req: http.IncomingMessage): UserRecord | null {
    const auth = req.headers.authorization;
    if (!auth || !auth.startsWith('Bearer ')) return null;
    const token = auth.slice(7).trim();
    const claims = this.verifyJwt(token);
    if (!claims || typeof claims.sub !== 'string') return null;
    return this.usersById.get(claims.sub) || null;
  }

  private computeQrStatus(qr: QrCodeRecord): 'ACTIVE' | 'EXPIRED' | 'REVOKED' {
    if (qr.status === 'REVOKED') return 'REVOKED';
    if (qr.status === 'EXPIRED' || this.nowMs() >= qr.expiresAtMs) return 'EXPIRED';
    return 'ACTIVE';
  }

  private findLatestQrForProfile(profileId: string, env?: ContractDeploymentMode): QrCodeRecord | null {
    const all = Array.from(this.qrCodesById.values())
      .filter((q) => q.patientProfileId === profileId && !q.isDeleted && (!env || q.environment === env))
      .sort((a, b) => b.issuedAtMs - a.issuedAtMs);
    return all[0] || null;
  }

  private buildDisclosedPatient(
    profile: PatientProfileRecord,
    rawToken: string,
  ): { patient: Record<string, string | null>; disclosedFields: string[] } {
    const fields = profile.qrSharedFields;
    const patient: Record<string, string | null> = {};
    const disclosedFields: string[] = [];

    const orNotProvided = (v: string | null | undefined): string => {
      const trimmed = (v || '').trim();
      return trimmed.length > 0 ? trimmed : 'Not provided';
    };

    if (fields.fullName) {
      const full = [profile.firstName, profile.lastName].filter(Boolean).join(' ').trim();
      patient.fullName = orNotProvided(full);
      disclosedFields.push('fullName');
    }
    if (fields.careIdNumber) {
      patient.careIdNumber = orNotProvided(profile.patientNumber);
      disclosedFields.push('careIdNumber');
    }
    if (fields.dateOfBirth) {
      patient.dateOfBirth = orNotProvided(profile.dateOfBirth);
      disclosedFields.push('dateOfBirth');
    }
    if (fields.bloodGroup) {
      patient.bloodGroup = orNotProvided(profile.bloodGroup);
      disclosedFields.push('bloodGroup');
    }
    if (fields.gender) {
      patient.gender = orNotProvided(profile.gender);
      disclosedFields.push('gender');
    }
    if (fields.profilePhoto) {
      patient.photoUrl = profile.photoBytes ? `/api/v1/qr/public/${rawToken}/photo` : null;
      disclosedFields.push('profilePhoto');
    }
    if (fields.mobileNumber) {
      const user = this.usersById.get(profile.userId);
      patient.mobileNumber = orNotProvided(user?.phone);
      disclosedFields.push('mobileNumber');
    }
    if (fields.emailAddress) {
      const user = this.usersById.get(profile.userId);
      patient.emailAddress = orNotProvided(user?.email);
      disclosedFields.push('emailAddress');
    }
    if (fields.residentialAddress) {
      patient.residentialAddress = orNotProvided(profile.address);
      disclosedFields.push('residentialAddress');
    }

    return { patient, disclosedFields };
  }

  private resolvePublicToken(
    rawToken: string,
    recordAudit: boolean,
  ): {
    state: 'LOCAL_BLOCKED' | 'ACTIVE' | 'EXPIRED' | 'REVOKED' | 'DISABLED' | 'INVALID' | 'UNAVAILABLE';
    message: string | null;
    patient?: Record<string, string | null>;
    qr?: QrCodeRecord;
  } {
    if (this.simulateUnavailable) {
      return { state: 'UNAVAILABLE', message: EXPECTED_PUBLIC_STATE_MESSAGES.UNAVAILABLE };
    }

    const decodedToken = (() => {
      try {
        return decodeURIComponent(rawToken);
      } catch {
        return rawToken;
      }
    })();

    const clean = decodedToken.trim();
    if (!clean || clean.length > 512 || !/^[A-Za-z0-9_-]+$/.test(clean)) {
      return { state: 'INVALID', message: EXPECTED_PUBLIC_STATE_MESSAGES.INVALID };
    }

    const hash = this.hashToken(clean);
    const qr = this.qrCodesByHash.get(hash);
    if (!qr || qr.isDeleted) {
      return { state: 'INVALID', message: EXPECTED_PUBLIC_STATE_MESSAGES.INVALID };
    }

    const profile = this.profilesById.get(qr.patientProfileId);
    if (!profile) {
      return { state: 'INVALID', message: EXPECTED_PUBLIC_STATE_MESSAGES.INVALID };
    }

    const effectiveStatus = this.computeQrStatus(qr);

    if (this.qrDeploymentMode === 'LOCAL') {
      if (recordAudit && qr.environment === 'LOCAL') {
        this.scanLogs.unshift({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          patientProfileId: profile.id,
          scannedAt: new Date(this.nowMs()).toISOString(),
          qrStatus: effectiveStatus,
          accessOutcome: 'BLOCKED_LOCAL_ENV',
          disclosedFields: [],
          viewerIdentity: 'Anonymous viewer',
          tokenPreview: qr.tokenPreview,
        });
      }
      return {
        state: 'LOCAL_BLOCKED',
        message: EXPECTED_PUBLIC_STATE_MESSAGES.LOCAL_BLOCKED,
        qr,
      };
    }

    // LIVE mode rejects LOCAL-issued tokens as INVALID (cross-environment isolation)
    if (qr.environment !== 'LIVE') {
      return { state: 'INVALID', message: EXPECTED_PUBLIC_STATE_MESSAGES.INVALID };
    }

    if (effectiveStatus === 'REVOKED') {
      if (recordAudit) {
        this.scanLogs.unshift({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          patientProfileId: profile.id,
          scannedAt: new Date(this.nowMs()).toISOString(),
          qrStatus: 'REVOKED',
          accessOutcome: 'DENIED_REVOKED',
          disclosedFields: [],
          viewerIdentity: 'Anonymous viewer',
          tokenPreview: qr.tokenPreview,
        });
      }
      return { state: 'REVOKED', message: EXPECTED_PUBLIC_STATE_MESSAGES.REVOKED, qr };
    }

    if (effectiveStatus === 'EXPIRED') {
      if (recordAudit) {
        this.scanLogs.unshift({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          patientProfileId: profile.id,
          scannedAt: new Date(this.nowMs()).toISOString(),
          qrStatus: 'EXPIRED',
          accessOutcome: 'DENIED_EXPIRED',
          disclosedFields: [],
          viewerIdentity: 'Anonymous viewer',
          tokenPreview: qr.tokenPreview,
        });
      }
      return { state: 'EXPIRED', message: EXPECTED_PUBLIC_STATE_MESSAGES.EXPIRED, qr };
    }

    if (!profile.qrSharingEnabled) {
      if (recordAudit) {
        this.scanLogs.unshift({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          patientProfileId: profile.id,
          scannedAt: new Date(this.nowMs()).toISOString(),
          qrStatus: 'DISABLED',
          accessOutcome: 'DENIED_DISABLED',
          disclosedFields: [],
          viewerIdentity: 'Anonymous viewer',
          tokenPreview: qr.tokenPreview,
        });
      }
      return { state: 'DISABLED', message: EXPECTED_PUBLIC_STATE_MESSAGES.DISABLED, qr };
    }

    const { patient, disclosedFields } = this.buildDisclosedPatient(profile, clean);
    if (recordAudit) {
      this.scanLogs.unshift({
        id: crypto.randomUUID(),
        qrCodeId: qr.id,
        patientProfileId: profile.id,
        scannedAt: new Date(this.nowMs()).toISOString(),
        qrStatus: 'ACTIVE',
        accessOutcome: 'ALLOWED',
        disclosedFields,
        viewerIdentity: 'Anonymous viewer',
        tokenPreview: qr.tokenPreview,
      });
    }

    return { state: 'ACTIVE', message: null, patient, qr };
  }

  private renderPublicHtml(
    resolution: ReturnType<ContractReferenceServer['resolvePublicToken']>,
  ): string {
    const title = 'CareID — Secure Health Identity';
    let bodyContent = '';
    if (resolution.state === 'ACTIVE' && resolution.patient) {
      const rows = Object.entries(resolution.patient)
        .filter(([k]) => k !== 'photoUrl')
        .map(
          ([k, v]) =>
            `<div class="field"><span class="label">${escapeHtml(k)}</span><span class="value">${escapeHtml(String(v ?? 'Not provided'))}</span></div>`,
        )
        .join('');
      const photoHtml = resolution.patient.photoUrl
        ? `<img class="avatar" src="${escapeHtml(resolution.patient.photoUrl)}" alt="Patient photo" />`
        : '';
      bodyContent = `<section class="card"><h1>CareID</h1><p class="subtitle">Secure Health Identity</p>${photoHtml}${rows}</section>`;
    } else {
      const banner = escapeHtml(
        resolution.message || EXPECTED_PUBLIC_STATE_MESSAGES.UNAVAILABLE,
      );
      bodyContent = `<section class="card status"><h1>CareID</h1><p class="banner">${banner}</p></section>`;
    }

    return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${title}</title>
</head>
<body>
  <main class="container">${bodyContent}</main>
</body>
</html>`;
  }

  private issueNewQrForProfile(profile: PatientProfileRecord): { qr: QrCodeRecord; rawToken: string; qrUrl: string } {
    const rawToken = crypto.randomBytes(32).toString('base64url');
    const tokenHash = this.hashToken(rawToken);
    const encryptedToken = this.encryptToken(rawToken);
    const issuedAtMs = this.nowMs();
    const expiresAtMs = issuedAtMs + this.defaultTtlHours * 3600 * 1000;
    const qr: QrCodeRecord = {
      id: crypto.randomUUID(),
      patientProfileId: profile.id,
      tokenHash,
      encryptedToken,
      tokenPreview: `••••${rawToken.slice(-4)}`,
      environment: this.qrDeploymentMode,
      status: 'ACTIVE',
      issuedAtMs,
      expiresAtMs,
      revokedAtMs: null,
      revocationReason: null,
      isDeleted: false,
    };
    this.qrCodesById.set(qr.id, qr);
    this.qrCodesByHash.set(tokenHash, qr);
    this.serverLogs.push(
      `QR_ISSUED id=${qr.id} profile=${profile.id} env=${qr.environment} preview=${qr.tokenPreview}`,
    );
    const qrUrl = `${this.getPublicBaseUrl(qr.environment)}/q/${rawToken}`;
    return { qr, rawToken, qrUrl };
  }

  private async handleRequest(req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
    const urlObj = new URL(req.url || '/', `http://127.0.0.1:${this.port}`);
    const pathname = urlObj.pathname;
    const method = (req.method || 'GET').toUpperCase();
    const rawBody = method === 'GET' || method === 'HEAD' || method === 'DELETE'
      ? Buffer.alloc(0)
      : await this.readBody(req);

    const parseJsonBody = (): Record<string, unknown> => {
      if (!rawBody.length) return {};
      try {
        return JSON.parse(rawBody.toString('utf8')) as Record<string, unknown>;
      } catch {
        throw new Error('INVALID_JSON');
      }
    };

    // --- Contract-only test harness control hooks ---
    if (pathname === '/__contract/config' && method === 'POST') {
      const body = parseJsonBody();
      if (body.qrDeploymentMode === 'LOCAL' || body.qrDeploymentMode === 'LIVE') {
        this.qrDeploymentMode = body.qrDeploymentMode;
      }
      if (typeof body.defaultTtlHours === 'number') {
        this.defaultTtlHours = body.defaultTtlHours;
      }
      if (typeof body.simulateUnavailable === 'boolean') {
        this.simulateUnavailable = body.simulateUnavailable;
      }
      if (typeof body.publicRateLimitMax === 'number') {
        this.publicRateLimitMax = body.publicRateLimitMax;
      }
      return this.sendJson(res, 200, {
        qrDeploymentMode: this.qrDeploymentMode,
        publicBaseUrl: this.getPublicBaseUrl(),
        defaultTtlHours: this.defaultTtlHours,
        simulateUnavailable: this.simulateUnavailable,
      });
    }

    if (pathname === '/__contract/clock' && method === 'POST') {
      const body = parseJsonBody();
      if (body.reset === true) {
        this.clockOffsetMs = 0;
      } else if (typeof body.advanceMs === 'number') {
        this.clockOffsetMs += body.advanceMs;
      } else if (typeof body.offsetMs === 'number') {
        this.clockOffsetMs = body.offsetMs;
      }
      return this.sendJson(res, 200, {
        clockOffsetMs: this.clockOffsetMs,
        nowIso: new Date(this.nowMs()).toISOString(),
      });
    }

    if (pathname === '/__contract/soft-delete-qr' && method === 'POST') {
      const body = parseJsonBody();
      const qr = typeof body.qrId === 'string' ? this.qrCodesById.get(body.qrId) : undefined;
      if (!qr) return this.sendError(res, 404, 'Not Found', 'QR not found', pathname);
      qr.isDeleted = true;
      return this.sendJson(res, 200, { id: qr.id, isDeleted: true });
    }

    if (pathname === '/__contract/inspect-storage' && method === 'GET') {
      return this.sendJson(res, 200, {
        qrCodes: Array.from(this.qrCodesById.values()),
        scanLogs: this.scanLogs,
        logs: this.serverLogs,
      });
    }

    // --- Public HTML route GET /q/:token (VERSION_NEUTRAL, outside /api) ---
    if (pathname.startsWith('/q/')) {
      if (method !== 'GET') {
        return this.sendError(res, 405, 'Method Not Allowed', 'Only GET is allowed on /q/:token', pathname, {}, { 'Cache-Control': 'no-store, private' });
      }
      const remoteKey = req.socket.remoteAddress || '127.0.0.1';
      const rl = this.checkSlidingWindow(this.publicRateHits, `html:${remoteKey}`, this.publicRateLimitMax);
      if (!rl.allowed) {
        return this.sendError(
          res,
          429,
          'Too Many Requests',
          'Rate limit exceeded. Please try again shortly.',
          pathname,
          { retryAfter: rl.retryAfterSec },
          { 'Retry-After': String(rl.retryAfterSec), 'Cache-Control': 'no-store, private' },
        );
      }

      if (urlObj.searchParams.has('fields') || urlObj.searchParams.has('include') || urlObj.searchParams.has('select') || urlObj.searchParams.has('expand')) {
        return this.sendError(res, 400, 'Bad Request', 'Query parameter field selection is forbidden.', pathname, {}, { 'Cache-Control': 'no-store, private' });
      }

      const token = pathname.slice(3);
      const resolution = this.resolvePublicToken(token, true);
      const html = this.renderPublicHtml(resolution);
      const status = resolution.state === 'UNAVAILABLE' ? 503 : resolution.state === 'INVALID' ? 404 : 200;
      return this.sendHtml(res, status, html);
    }

    // --- Test support endpoints ---
    if (pathname === '/api/v1/test-support/sms-inbox/latest' && method === 'GET') {
      const phone = urlObj.searchParams.get('phone') || '';
      const entry = this.smsInboxByPhone.get(phone);
      if (!entry) return this.sendError(res, 404, 'Not Found', 'No OTP found for phone', pathname);
      return this.sendJson(res, 200, entry);
    }

    if (pathname === '/api/v1/test-support/rate-limit/reset' && method === 'POST') {
      this.publicRateHits.clear();
      this.verifyOtpRateHits.clear();
      return this.sendJson(res, 200, { reset: true });
    }

    // --- Auth endpoints ---
    if (pathname === '/api/v1/auth/otp/request' && method === 'POST') {
      const body = parseJsonBody();
      const phone = String(body.phone || '').trim();
      if (!/^\+[1-9]\d{1,14}$/.test(phone)) {
        return this.sendError(res, 400, 'Bad Request', 'phone must be valid E.164', pathname);
      }
      let user = this.usersByPhone.get(phone);
      if (!user) {
        user = { id: crypto.randomUUID(), phone, email: null, roles: ['PATIENT'] };
        this.usersById.set(user.id, user);
        this.usersByPhone.set(phone, user);
      }
      const challengeId = crypto.randomUUID();
      const otpCode = '123456';
      this.otpChallenges.set(challengeId, {
        phone,
        otpCode,
        expiresAtMs: this.nowMs() + 300_000,
      });
      this.smsInboxByPhone.set(phone, {
        to: phone,
        maskedPhone: `***${phone.slice(-4)}`,
        otpCode,
        receivedAt: new Date(this.nowMs()).toISOString(),
        expiresAt: new Date(this.nowMs() + 300_000).toISOString(),
      });
      return this.sendJson(res, 200, { challengeId, message: 'OTP sent' });
    }

    if (pathname === '/api/v1/auth/otp/verify' && method === 'POST') {
      const remoteKey = req.socket.remoteAddress || '127.0.0.1';
      const rl = this.checkSlidingWindow(this.verifyOtpRateHits, `otp:${remoteKey}`, this.verifyOtpRateLimitMax);
      if (!rl.allowed) {
        return this.sendError(res, 429, 'Too Many Requests', 'Too many verification attempts', pathname, { retryAfter: rl.retryAfterSec });
      }
      const body = parseJsonBody();
      const challengeId = String(body.challengeId || '');
      const otpCode = String(body.otpCode || '');
      const phone = String(body.phone || '');
      const ch = this.otpChallenges.get(challengeId);
      if (!ch || ch.phone !== phone || ch.otpCode !== otpCode || this.nowMs() > ch.expiresAtMs) {
        return this.sendError(res, 401, 'Unauthorized', 'Invalid or expired OTP', pathname);
      }
      this.otpChallenges.delete(challengeId);
      const user = this.usersByPhone.get(phone)!;
      const accessToken = this.signJwt({ sub: user.id, phone: user.phone, roles: user.roles });
      const refreshToken = crypto.randomBytes(24).toString('base64url');
      this.activeRefreshTokens.add(refreshToken);
      return this.sendJson(res, 200, {
        accessToken,
        refreshToken,
        expiresIn: 3600,
        user: { id: user.id, phone: user.phone, email: user.email, status: 'ACTIVE', roles: user.roles },
        roles: user.roles,
      });
    }

    if (pathname === '/api/v1/auth/password/login' && method === 'POST') {
      const body = parseJsonBody();
      const identifier = String(body.identifier || '').trim().toLowerCase();
      const user = Array.from(this.usersById.values()).find((u) => u.email === identifier);
      if (!user) {
        return this.sendError(res, 401, 'Unauthorized', 'Invalid credentials', pathname);
      }
      const accessToken = this.signJwt({ sub: user.id, phone: user.phone, roles: user.roles });
      const refreshToken = crypto.randomBytes(24).toString('base64url');
      this.activeRefreshTokens.add(refreshToken);
      return this.sendJson(res, 200, {
        accessToken,
        access_token: accessToken,
        refreshToken,
        user: { id: user.id, phone: user.phone, email: user.email, roles: user.roles },
      });
    }

    if (pathname === '/api/v1/auth/logout' && method === 'POST') {
      const body = parseJsonBody();
      if (typeof body.refreshToken === 'string') {
        this.activeRefreshTokens.delete(body.refreshToken);
      }
      return this.sendJson(res, 200, { loggedOut: true });
    }

    if (pathname === '/api/v1/auth/logout-all' && method === 'POST') {
      const user = this.authenticate(req);
      if (!user) return this.sendError(res, 401, 'Unauthorized', 'Missing or invalid token', pathname);
      return this.sendJson(res, 200, { loggedOutAll: true });
    }

    if (pathname === '/api/v1/auth/me' && method === 'GET') {
      const user = this.authenticate(req);
      if (!user) return this.sendError(res, 401, 'Unauthorized', 'Missing or invalid token', pathname);
      return this.sendJson(res, 200, user);
    }

    // --- Public QR JSON & Photo endpoints (no JWT, rate-limited, no-store) ---
    if (pathname.startsWith('/api/v1/qr/public/')) {
      const cacheHeaders = { 'Cache-Control': 'no-store, private' };
      const remoteKey = req.socket.remoteAddress || '127.0.0.1';
      // Deliberately ignore spoofed X-Forwarded-For (TRUST_PROXY=loopback safety)
      const rl = this.checkSlidingWindow(this.publicRateHits, `api:${remoteKey}`, this.publicRateLimitMax);
      if (!rl.allowed) {
        return this.sendError(
          res,
          429,
          'Too Many Requests',
          'Rate limit exceeded',
          pathname,
          { retryAfter: rl.retryAfterSec },
          { ...cacheHeaders, 'Retry-After': String(rl.retryAfterSec) },
        );
      }

      if (Array.from(urlObj.searchParams.keys()).length > 0) {
        return this.sendError(
          res,
          400,
          'Bad Request',
          'Query parameter field selection is not permitted on public QR endpoints.',
          pathname,
          {},
          cacheHeaders,
        );
      }

      const rest = pathname.slice('/api/v1/qr/public/'.length);
      if (rest.endsWith('/photo')) {
        const token = rest.slice(0, -'/photo'.length);
        const resolution = this.resolvePublicToken(token, false);
        if (resolution.state !== 'ACTIVE' || !resolution.qr) {
          return this.sendError(res, 404, 'Not Found', 'Photo unavailable', pathname, {}, cacheHeaders);
        }
        const profile = this.profilesById.get(resolution.qr.patientProfileId);
        if (!profile || !profile.qrSharedFields.profilePhoto || !profile.photoBytes) {
          return this.sendError(res, 404, 'Not Found', 'Photo unavailable', pathname, {}, cacheHeaders);
        }
        res.writeHead(200, {
          'Content-Type': profile.photoContentType || 'image/png',
          'Cache-Control': 'no-store, private',
          'X-CareID-Contract-Harness': 'offline-contract-validation-only',
        });
        res.end(profile.photoBytes);
        return;
      }

      const resolution = this.resolvePublicToken(rest, true);
      if (resolution.state === 'UNAVAILABLE') {
        return this.sendError(res, 503, 'Service Unavailable', resolution.message!, pathname, { state: 'UNAVAILABLE' }, cacheHeaders);
      }
      return this.sendJson(
        res,
        200,
        {
          state: resolution.state,
          message: resolution.message,
          ...(resolution.patient ? { patient: resolution.patient } : {}),
        },
        cacheHeaders,
      );
    }

    // --- Authenticated Patient & QR routes ---
    const user = this.authenticate(req);
    if (!user) {
      return this.sendError(res, 401, 'Unauthorized', 'Authentication required', pathname);
    }

    // Patient registration & profile updates
    if (pathname === '/api/v1/patients/register' && method === 'POST') {
      if (this.profilesByUserId.has(user.id)) {
        return this.sendError(res, 400, 'Bad Request', 'Patient profile already registered', pathname);
      }
      this.patientSeq += 1;
      const profile: PatientProfileRecord = {
        id: crypto.randomUUID(),
        userId: user.id,
        patientNumber: `PT-${this.nowMs()}-${this.patientSeq}`,
        firstName: null,
        lastName: null,
        dateOfBirth: null,
        gender: null,
        bloodGroup: null,
        address: null,
        currentAddress: null,
        photoBytes: null,
        photoContentType: null,
        photoUrl: null,
        qrSharingEnabled: false,
        qrSharedFields: { ...DEFAULT_SHARED_FIELDS },
        qrPreferencesUpdatedAt: null,
      };
      this.profilesByUserId.set(user.id, profile);
      this.profilesById.set(profile.id, profile);
      return this.sendJson(res, 201, {
        id: profile.id,
        patientNumber: profile.patientNumber,
        status: 'DRAFT',
        onboardingStep: 1,
      });
    }

    const profile = this.profilesByUserId.get(user.id);

    if (pathname === '/api/v1/patients/me/basic' && method === 'PATCH') {
      if (!profile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      const body = parseJsonBody();
      if (body.dateOfBirth !== undefined && body.dateOfBirth !== null) {
        if (typeof body.dateOfBirth !== 'string' || !isValidIsoDateOnly(body.dateOfBirth)) {
          return this.sendError(res, 400, 'Bad Request', 'dateOfBirth must be valid YYYY-MM-DD', pathname);
        }
        profile.dateOfBirth = body.dateOfBirth;
      }
      if (body.firstName !== undefined) profile.firstName = body.firstName === null ? null : String(body.firstName);
      if (body.lastName !== undefined) profile.lastName = body.lastName === null ? null : String(body.lastName);
      if (body.gender !== undefined) profile.gender = body.gender === null ? null : String(body.gender);
      if (body.bloodGroup !== undefined) profile.bloodGroup = body.bloodGroup === null ? null : String(body.bloodGroup);
      return this.sendJson(res, 200, { updated: true });
    }

    if (pathname === '/api/v1/patients/me/contact' && method === 'PATCH') {
      if (!profile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      const body = parseJsonBody();
      if (body.email !== undefined) {
        user.email = body.email === null ? null : String(body.email).trim().toLowerCase();
      }
      return this.sendJson(res, 200, { updated: true });
    }

    if (pathname === '/api/v1/patients/me/address' && method === 'PATCH') {
      if (!profile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      const body = parseJsonBody();
      const addr = (body.currentAddress || {}) as Record<string, string | undefined>;
      profile.currentAddress = addr;
      const parts = [addr.line1, addr.city, addr.state].filter((p) => p && String(p).trim().length > 0);
      profile.address = parts.length > 0 ? parts.join(', ') : null;
      return this.sendJson(res, 200, { updated: true, address: profile.address });
    }

    if (pathname === '/api/v1/patients/me/photo' && method === 'POST') {
      if (!profile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      const ct = String(req.headers['content-type'] || '');
      if (ct.includes('multipart/form-data')) {
        const boundaryMatch = ct.match(/boundary=([^\s;]+)/i);
        if (!boundaryMatch) {
          return this.sendError(res, 400, 'Bad Request', 'Missing multipart boundary', pathname);
        }
        const boundary = `--${boundaryMatch[1]}`;
        const headerEnd = rawBody.indexOf(Buffer.from('\r\n\r\n'));
        if (headerEnd === -1) {
          return this.sendError(res, 400, 'Bad Request', 'Malformed multipart body', pathname);
        }
        const start = headerEnd + 4;
        const end = rawBody.indexOf(Buffer.from(`\r\n${boundary}`), start);
        const fileBytes = end > start ? rawBody.subarray(start, end) : rawBody.subarray(start);
        const detectedType = isValidPngOrJpgOrWebp(fileBytes);
        if (!detectedType) {
          return this.sendError(res, 400, 'Bad Request', 'Uploaded file is not a valid PNG, JPEG, or WEBP image', pathname);
        }
        profile.photoBytes = Buffer.from(fileBytes);
        profile.photoContentType = detectedType;
        profile.photoUrl = `/api/v1/patients/me/photo/file/patient-${profile.id}.png`;
        return this.sendJson(res, 200, { photoUrl: profile.photoUrl });
      }

      const body = parseJsonBody();
      const photoUrl = String(body.photoUrl || '').trim();
      if (!isSafeExternalPhotoUrl(photoUrl)) {
        return this.sendError(res, 400, 'Bad Request', 'Invalid or unsafe photoUrl (SSRF rejected)', pathname);
      }
      profile.photoUrl = photoUrl;
      return this.sendJson(res, 200, { photoUrl });
    }

    if (pathname === '/api/v1/patients/me/photo' && method === 'DELETE') {
      if (!profile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      profile.photoBytes = null;
      profile.photoContentType = null;
      profile.photoUrl = null;
      return this.sendJson(res, 200, { deleted: true });
    }

    if (pathname === '/api/v1/patients/me/full' && method === 'GET') {
      if (!profile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      return this.sendJson(res, 200, {
        id: profile.id,
        patientNumber: profile.patientNumber,
        firstName: profile.firstName,
        lastName: profile.lastName,
        phone: user.phone,
        email: user.email,
        dateOfBirth: profile.dateOfBirth,
        gender: profile.gender,
        bloodGroup: profile.bloodGroup,
        address: profile.address,
        currentAddress: profile.currentAddress,
        photoUrl: profile.photoUrl,
      });
    }

    // --- QR Management Endpoints ---
    const isAdmin = user.roles.includes('ADMIN') || user.roles.includes('SUPER_ADMIN');
    const isPatient = user.roles.includes('PATIENT');

    if (pathname === '/api/v1/qr/search' && method === 'GET') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      return this.sendJson(res, 200, { items: [], total: 0 });
    }

    if (pathname === '/api/v1/qr/statistics' && method === 'GET') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      return this.sendJson(res, 200, { totalQrCodes: this.qrCodesById.size, totalScans: this.scanLogs.length });
    }

    if (pathname.startsWith('/api/v1/qr/access-history/') && method === 'GET') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const targetProfileId = pathname.slice('/api/v1/qr/access-history/'.length);
      const items = this.scanLogs.filter((s) => s.patientProfileId === targetProfileId);
      return this.sendJson(res, 200, { items, total: items.length });
    }

    if (pathname === '/api/v1/qr/access-history' && method === 'GET') {
      if (!isPatient || !profile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
      const limitParam = urlObj.searchParams.get('limit');
      const offsetParam = urlObj.searchParams.get('offset');
      const limit = limitParam !== null ? Number(limitParam) : 50;
      const offset = offsetParam !== null ? Number(offsetParam) : 0;
      if (!Number.isInteger(limit) || limit < 1 || limit > 100 || !Number.isInteger(offset) || offset < 0) {
        return this.sendError(res, 400, 'Bad Request', 'Invalid pagination parameters', pathname);
      }
      const all = this.scanLogs.filter((s) => s.patientProfileId === profile.id);
      const items = all.slice(offset, offset + limit);
      return this.sendJson(res, 200, { items, total: all.length });
    }

    if (pathname === '/api/v1/qr/preferences' && method === 'GET') {
      if (!isPatient || !profile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
      return this.sendJson(res, 200, {
        qrSharingEnabled: profile.qrSharingEnabled,
        fields: { ...profile.qrSharedFields },
        updatedAt: profile.qrPreferencesUpdatedAt,
      });
    }

    if (pathname === '/api/v1/qr/preferences' && method === 'PATCH') {
      if (!isPatient || !profile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
      const body = parseJsonBody();
      const allowedTopKeys = new Set(['qrSharingEnabled', 'fields']);
      for (const k of Object.keys(body)) {
        if (!allowedTopKeys.has(k)) {
          return this.sendError(res, 400, 'Bad Request', `Unknown property '${k}'`, pathname);
        }
      }
      if (body.qrSharingEnabled !== undefined) {
        if (typeof body.qrSharingEnabled !== 'boolean') {
          return this.sendError(res, 400, 'Bad Request', 'qrSharingEnabled must be boolean', pathname);
        }
        profile.qrSharingEnabled = body.qrSharingEnabled;
      }
      if (body.fields !== undefined) {
        if (!body.fields || typeof body.fields !== 'object' || Array.isArray(body.fields)) {
          return this.sendError(res, 400, 'Bad Request', 'fields must be an object', pathname);
        }
        const incoming = body.fields as Record<string, unknown>;
        const allowedFields = new Set<string>(ALL_SHAREABLE_FIELD_KEYS);
        for (const [k, v] of Object.entries(incoming)) {
          if (!allowedFields.has(k)) {
            return this.sendError(res, 400, 'Bad Request', `Unknown preference field '${k}'`, pathname);
          }
          if (typeof v !== 'boolean') {
            return this.sendError(res, 400, 'Bad Request', `Field '${k}' must be boolean`, pathname);
          }
        }
        for (const [k, v] of Object.entries(incoming)) {
          profile.qrSharedFields[k as ShareableFieldKey] = v as boolean;
        }
      }
      profile.qrPreferencesUpdatedAt = new Date(this.nowMs()).toISOString();
      return this.sendJson(res, 200, {
        qrSharingEnabled: profile.qrSharingEnabled,
        fields: { ...profile.qrSharedFields },
        updatedAt: profile.qrPreferencesUpdatedAt,
      });
    }

    if (pathname === '/api/v1/qr/me' && method === 'GET') {
      if (!isPatient || !profile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
      const patientName = [profile.firstName, profile.lastName].filter(Boolean).join(' ').trim();
      if (!profile.qrSharingEnabled) {
        return this.sendJson(res, 200, {
          id: null,
          status: 'DISABLED',
          environment: this.qrDeploymentMode,
          qrUrl: null,
          qrSharingEnabled: false,
          issuedAt: null,
          expiresAt: null,
          revokedAt: null,
          tokenPreview: null,
          patientName,
          careIdNumber: profile.patientNumber,
        });
      }
      const latest = this.findLatestQrForProfile(profile.id, this.qrDeploymentMode);
      if (!latest) {
        return this.sendJson(res, 200, {
          id: null,
          status: 'NONE',
          environment: this.qrDeploymentMode,
          qrUrl: null,
          qrSharingEnabled: true,
          issuedAt: null,
          expiresAt: null,
          revokedAt: null,
          tokenPreview: null,
          patientName,
          careIdNumber: profile.patientNumber,
        });
      }
      const effectiveStatus = this.computeQrStatus(latest);
      const rawToken = this.decryptToken(latest.encryptedToken);
      const qrUrl = effectiveStatus === 'ACTIVE'
        ? `${this.getPublicBaseUrl(latest.environment)}/q/${rawToken}`
        : null;
      return this.sendJson(res, 200, {
        id: latest.id,
        status: effectiveStatus,
        environment: latest.environment,
        qrUrl,
        qrSharingEnabled: true,
        issuedAt: new Date(latest.issuedAtMs).toISOString(),
        expiresAt: new Date(latest.expiresAtMs).toISOString(),
        revokedAt: latest.revokedAtMs ? new Date(latest.revokedAtMs).toISOString() : null,
        tokenPreview: latest.tokenPreview,
        patientName,
        careIdNumber: profile.patientNumber,
      });
    }

    if (pathname === '/api/v1/qr/me/ensure' && method === 'POST') {
      if (!isPatient || !profile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
      const body = parseJsonBody();
      if (Object.keys(body).length > 0) {
        return this.sendError(res, 400, 'Bad Request', 'Unexpected properties in request body', pathname);
      }
      if (!profile.qrSharingEnabled) {
        return this.sendError(res, 409, 'Conflict', 'QR sharing is currently disabled', pathname, {
          code: 'QR_SHARING_DISABLED',
        });
      }
      const latest = this.findLatestQrForProfile(profile.id, this.qrDeploymentMode);
      if (latest && this.computeQrStatus(latest) === 'ACTIVE') {
        const rawToken = this.decryptToken(latest.encryptedToken);
        return this.sendJson(res, 200, {
          id: latest.id,
          status: 'ACTIVE',
          environment: latest.environment,
          qrUrl: `${this.getPublicBaseUrl(latest.environment)}/q/${rawToken}`,
          issuedAt: new Date(latest.issuedAtMs).toISOString(),
          expiresAt: new Date(latest.expiresAtMs).toISOString(),
          tokenPreview: latest.tokenPreview,
          regenerated: false,
        });
      }
      const { qr, qrUrl } = this.issueNewQrForProfile(profile);
      return this.sendJson(res, 201, {
        id: qr.id,
        status: 'ACTIVE',
        environment: qr.environment,
        qrUrl,
        issuedAt: new Date(qr.issuedAtMs).toISOString(),
        expiresAt: new Date(qr.expiresAtMs).toISOString(),
        tokenPreview: qr.tokenPreview,
        regenerated: true,
      });
    }

    if (pathname === '/api/v1/qr/me/replace' && method === 'POST') {
      if (!isPatient || !profile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
      if (!profile.qrSharingEnabled) {
        return this.sendError(res, 409, 'Conflict', 'QR sharing is currently disabled', pathname, {
          code: 'QR_SHARING_DISABLED',
        });
      }
      for (const existing of this.qrCodesById.values()) {
        if (
          existing.patientProfileId === profile.id &&
          existing.environment === this.qrDeploymentMode &&
          this.computeQrStatus(existing) === 'ACTIVE'
        ) {
          existing.status = 'REVOKED';
          existing.revokedAtMs = this.nowMs();
          existing.revocationReason = 'REPLACED_BY_PATIENT';
        }
      }
      const { qr, qrUrl } = this.issueNewQrForProfile(profile);
      return this.sendJson(res, 201, {
        id: qr.id,
        status: 'ACTIVE',
        environment: qr.environment,
        qrUrl,
        issuedAt: new Date(qr.issuedAtMs).toISOString(),
        expiresAt: new Date(qr.expiresAtMs).toISOString(),
        tokenPreview: qr.tokenPreview,
        replaced: true,
      });
    }

    if (pathname === '/api/v1/qr/me/revoke' && method === 'POST') {
      if (!isPatient || !profile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
      const latest = this.findLatestQrForProfile(profile.id, this.qrDeploymentMode);
      if (!latest || this.computeQrStatus(latest) !== 'ACTIVE') {
        return this.sendError(res, 404, 'Not Found', 'No active QR code to revoke', pathname);
      }
      latest.status = 'REVOKED';
      latest.revokedAtMs = this.nowMs();
      latest.revocationReason = 'REVOKED_BY_PATIENT';
      return this.sendJson(res, 200, {
        id: latest.id,
        status: 'REVOKED',
        revokedAt: new Date(latest.revokedAtMs).toISOString(),
      });
    }

    // Ownership-enforced QR ID endpoints (/api/v1/qr/:id*)
    const idMatch = pathname.match(/^\/api\/v1\/qr\/([^/]+)(?:\/(revoke|rotate|restore|scans))?$/);
    if (idMatch) {
      const targetQrId = idMatch[1];
      const subAction = idMatch[2];
      const targetQr = this.qrCodesById.get(targetQrId);
      if (!targetQr) return this.sendError(res, 404, 'Not Found', 'QR code not found', pathname);
      if (!isAdmin && (!profile || targetQr.patientProfileId !== profile.id)) {
        return this.sendError(res, 403, 'Forbidden', 'Cannot access or manage another patient QR code', pathname);
      }
      if (!subAction && method === 'GET') {
        return this.sendJson(res, 200, {
          id: targetQr.id,
          status: this.computeQrStatus(targetQr),
          environment: targetQr.environment,
          tokenPreview: targetQr.tokenPreview,
        });
      }
      if (subAction === 'scans' && method === 'GET') {
        const items = this.scanLogs.filter((s) => s.qrCodeId === targetQr.id);
        return this.sendJson(res, 200, { items, total: items.length });
      }
      if (subAction === 'revoke' && method === 'POST') {
        targetQr.status = 'REVOKED';
        targetQr.revokedAtMs = this.nowMs();
        return this.sendJson(res, 200, { id: targetQr.id, status: 'REVOKED' });
      }
      if (subAction === 'restore' && method === 'POST') {
        return this.sendError(res, 403, 'Forbidden', 'Revoked PATIENT_IDENTITY tokens cannot be restored', pathname);
      }
    }

    return this.sendError(res, 404, 'Not Found', `Route not found: ${method} ${pathname}`, pathname);
  }
}
