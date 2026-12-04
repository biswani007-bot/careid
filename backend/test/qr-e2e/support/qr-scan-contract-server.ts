import * as crypto from 'crypto';
import * as http from 'http';
import {
  ALLOWLISTED_LEGACY_ORIGINS,
  CANONICAL_QR_PREFIX,
  OPAQUE_TOKEN_REGEX,
} from './qr-scan-env-guard';

export type ContractDeploymentMode = 'LOCAL' | 'LIVE';

interface UserRecord {
  id: string;
  phone: string;
  email: string | null;
  roles: string[];
}

interface DoctorProfileRecord {
  id: string;
  userId: string;
  fullName: string;
  primarySpecialization: string;
  clinicalPracticeType: 'HUMAN_HEALTHCARE' | 'VETERINARY_MEDICINE';
  verified: boolean;
  status: 'ACTIVE' | 'PENDING' | 'SUSPENDED';
  isDeleted: boolean;
}

interface FacilityRecord {
  id: string;
  name: string;
  verified: boolean;
  isDeleted: boolean;
  rooms: Array<{ id: string; roomNumber: string }>;
}

interface DoctorFacilityAssignment {
  doctorProfileId: string;
  facilityId: string;
  assignmentType: string;
  isActive: boolean;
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
  email: string | null;
  photoUrl: string | null;
  currentAddress: Record<string, string | undefined> | null;
  qrSharingEnabled: boolean;
  qrSharedFields: Record<string, boolean>;
  qrPreferencesUpdatedAt: string | null;
  isDeleted: boolean;
}

interface QrCodeRecord {
  id: string;
  entityId: string;
  entityType: string;
  ownerId: string;
  tokenHash: string;
  encryptedToken: string;
  legacyPlainToken?: string;
  tokenPreview: string;
  environment: ContractDeploymentMode;
  status: 'ACTIVE' | 'EXPIRED' | 'REVOKED' | 'ROTATED';
  issuedAtMs: number;
  expiresAtMs: number;
  revokedAtMs: number | null;
  rotatedAtMs: number | null;
  revocationReason: string | null;
  isDeleted: boolean;
}

interface ConsentRecord {
  id: string;
  patientProfileId: string;
  authorizedDoctorId: string | null;
  authorizedFacilityId: string | null;
  consentType: string;
  purpose: string;
  accessScope: string;
  status: 'GRANTED' | 'WITHDRAWN' | 'EXPIRED';
  grantedAtMs: number;
  expiresAtMs: number | null;
  withdrawnAtMs: number | null;
}

interface MedicalRecordItem {
  id: string;
  patientProfileId: string;
  title: string;
  category: string;
  chiefComplaint: string | null;
  clinicalNotes: string | null;
  diagnosisDescription: string | null;
  createdByUserId: string;
  createdAt: string;
  isDeleted: boolean;
}

interface ScanLogRecord {
  id: string;
  qrCodeId: string | null;
  entityId: string;
  entityType: string;
  verifierUserId: string | null;
  validationResult: string;
  errorCode: string | null;
  failureReason: string | null;
  deviceInfo: string | null;
  location: string | null;
  tokenPreview: string | null;
  scannedAt: string;
}

const DEFAULT_SHARED_FIELDS: Record<string, boolean> = {
  fullName: true,
  careIdNumber: true,
  dateOfBirth: false,
  bloodGroup: false,
  gender: false,
  profilePhoto: false,
  mobileNumber: false,
  emailAddress: false,
  residentialAddress: false,
};

export class QrScanContractServer {
  private server: http.Server | null = null;
  private port = 0;

  private readonly jwtSecret = crypto.randomBytes(32).toString('hex');
  private readonly tokenPepper = crypto.randomBytes(32).toString('hex');
  private readonly tokenEncKey = crypto.randomBytes(32);

  private qrDeploymentMode: ContractDeploymentMode = 'LOCAL';
  private defaultTtlHours = 24;
  private clockOffsetMs = 0;
  private simulateUnavailable = false;
  private outboundFetchAttempts = 0;

  private usersById = new Map<string, UserRecord>();
  private usersByPhone = new Map<string, UserRecord>();
  private doctorsById = new Map<string, DoctorProfileRecord>();
  private doctorsByUserId = new Map<string, DoctorProfileRecord>();
  private facilitiesById = new Map<string, FacilityRecord>();
  private doctorFacilities: DoctorFacilityAssignment[] = [];
  private profilesById = new Map<string, PatientProfileRecord>();
  private profilesByUserId = new Map<string, PatientProfileRecord>();
  private otpChallenges = new Map<string, { phone: string; otpCode: string; expiresAtMs: number; role?: string }>();
  private smsInboxByPhone = new Map<
    string,
    { to: string; maskedPhone: string; otpCode: string; receivedAt: string; expiresAt: string }
  >();
  private activeRefreshTokens = new Set<string>();
  private revokedAccessTokens = new Set<string>();
  private qrCodesById = new Map<string, QrCodeRecord>();
  private qrCodesByHash = new Map<string, QrCodeRecord>();
  private qrCodesByLegacyToken = new Map<string, QrCodeRecord>();
  private consentsById = new Map<string, ConsentRecord>();
  private medicalRecordsById = new Map<string, MedicalRecordItem>();
  private scanLogs: ScanLogRecord[] = [];
  private serverLogs: string[] = [];
  private patientSeq = 2000;

  constructor() {
    const adminId = 'admin-qr-scan-contract-001';
    this.usersById.set(adminId, {
      id: adminId,
      phone: '+16505559001',
      email: 'admin@careid.test',
      roles: ['ADMIN', 'SUPER_ADMIN'],
    });
    this.usersByPhone.set('+16505559001', this.usersById.get(adminId)!);
  }

  private nowMs(): number {
    return Date.now() + this.clockOffsetMs;
  }

  private hashToken(rawToken: string): string {
    return crypto.createHash('sha256').update(`${rawToken}${this.tokenPepper}`).digest('hex');
  }

  private encryptToken(rawToken: string, ownerId: string, env: string): string {
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv('aes-256-gcm', this.tokenEncKey, iv);
    cipher.setAAD(Buffer.from(`${ownerId}:${env}`, 'utf8'));
    const enc = Buffer.concat([cipher.update(rawToken, 'utf8'), cipher.final()]);
    const tag = cipher.getAuthTag();
    return `v1:${iv.toString('hex')}:${tag.toString('hex')}:${enc.toString('hex')}`;
  }

  private decryptToken(payload: string, ownerId: string, env: string): string {
    const [ver, ivHex, tagHex, encHex] = payload.split(':');
    if (ver !== 'v1') throw new Error('Malformed encrypted token');
    const decipher = crypto.createDecipheriv('aes-256-gcm', this.tokenEncKey, Buffer.from(ivHex, 'hex'));
    decipher.setAAD(Buffer.from(`${ownerId}:${env}`, 'utf8'));
    decipher.setAuthTag(Buffer.from(tagHex, 'hex'));
    return Buffer.concat([decipher.update(Buffer.from(encHex, 'hex')), decipher.final()]).toString('utf8');
  }

  private signJwt(payload: Record<string, unknown>, expiresInSec = 3600): string {
    const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
    const nowSec = Math.floor(Date.now() / 1000);
    const body = Buffer.from(
      JSON.stringify({ ...payload, jti: crypto.randomUUID(), iat: nowSec, exp: nowSec + expiresInSec }),
    ).toString('base64url');
    const sig = crypto.createHmac('sha256', this.jwtSecret).update(`${header}.${body}`).digest('base64url');
    return `${header}.${body}.${sig}`;
  }

  private verifyJwt(token: string): Record<string, unknown> | null {
    if (this.revokedAccessTokens.has(token)) return null;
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
      if (exp <= Math.floor(Date.now() / 1000)) return null;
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
  ): void {
    const body = {
      success: true,
      statusCode,
      message: 'Operation executed successfully',
      data,
      meta: { timestamp: new Date(this.nowMs()).toISOString() },
    };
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
    pathUrl: string,
    extra: Record<string, unknown> = {},
  ): void {
    res.writeHead(statusCode, {
      'Content-Type': 'application/json; charset=utf-8',
      'X-CareID-Contract-Harness': 'offline-contract-validation-only',
    });
    res.end(
      JSON.stringify({
        success: false,
        statusCode,
        error,
        message,
        path: pathUrl,
        timestamp: new Date(this.nowMs()).toISOString(),
        ...extra,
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
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'no-referrer',
      'Content-Security-Policy': "default-src 'none'; script-src 'none'; style-src 'unsafe-inline'",
      ...headers,
    });
    res.end(html);
  }

  private computeQrStatus(qr: QrCodeRecord): 'ACTIVE' | 'EXPIRED' | 'REVOKED' | 'ROTATED' {
    if (qr.status === 'REVOKED') return 'REVOKED';
    if (qr.status === 'ROTATED') return 'ROTATED';
    if (qr.status === 'EXPIRED' || this.nowMs() >= qr.expiresAtMs) return 'EXPIRED';
    return 'ACTIVE';
  }

  private issueNewIdentityQr(profile: PatientProfileRecord, reason = 'GENERATED'): { qr: QrCodeRecord; rawToken: string } {
    const rawToken = crypto.randomBytes(32).toString('base64url');
    const tokenHash = this.hashToken(rawToken);
    const tokenPreview = `${rawToken.slice(0, 6)}...${rawToken.slice(-4)}`;
    const now = this.nowMs();
    const qr: QrCodeRecord = {
      id: crypto.randomUUID(),
      entityId: profile.id,
      entityType: 'PATIENT_IDENTITY',
      ownerId: profile.id,
      tokenHash,
      encryptedToken: this.encryptToken(rawToken, profile.id, this.qrDeploymentMode),
      tokenPreview,
      environment: this.qrDeploymentMode,
      status: 'ACTIVE',
      issuedAtMs: now,
      expiresAtMs: now + this.defaultTtlHours * 60 * 60 * 1000,
      revokedAtMs: null,
      rotatedAtMs: null,
      revocationReason: null,
      isDeleted: false,
    };
    this.qrCodesById.set(qr.id, qr);
    this.qrCodesByHash.set(tokenHash, qr);
    this.serverLogs.push(`qr.${reason.toLowerCase()} qrId=${qr.id} preview=${tokenPreview}`);
    return { qr, rawToken };
  }

  private findLatestQrForProfile(profileId: string, env: ContractDeploymentMode): QrCodeRecord | null {
    const matches = Array.from(this.qrCodesById.values()).filter(
      (q) => !q.isDeleted && q.entityType === 'PATIENT_IDENTITY' && q.ownerId === profileId && q.environment === env,
    );
    if (matches.length === 0) return null;
    matches.sort((a, b) => b.issuedAtMs - a.issuedAtMs);
    return matches[0];
  }

  private formatFullName(profile: PatientProfileRecord): string {
    const parts = [profile.firstName, profile.lastName].filter((v): v is string => Boolean(v && v.trim()));
    return parts.length > 0 ? parts.join(' ') : 'Not provided';
  }

  private hasActiveFacility(doctorProfileId: string): boolean {
    return this.doctorFacilities.some((df) => {
      if (!df.isActive || df.doctorProfileId !== doctorProfileId) return false;
      const fac = this.facilitiesById.get(df.facilityId);
      return Boolean(fac && !fac.isDeleted && fac.verified);
    });
  }

  private assertDoctorAuthorized(user: UserRecord): { isAdmin: boolean; doctor: DoctorProfileRecord | null; error?: { code: string; message: string } } {
    const isAdmin = user.roles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN');
    const isDoctor = user.roles.includes('DOCTOR');

    if (!isDoctor && !isAdmin) {
      return { isAdmin: false, doctor: null, error: { code: 'FORBIDDEN_ROLE', message: 'Doctor role required' } };
    }
    if (isAdmin && !isDoctor) {
      return { isAdmin: true, doctor: null };
    }

    const doc = this.doctorsByUserId.get(user.id);
    if (!doc || doc.isDeleted) {
      return {
        isAdmin: false,
        doctor: null,
        error: { code: 'DOCTOR_UNAUTHORIZED', message: 'Doctor profile not found' },
      };
    }
    if (doc.clinicalPracticeType === 'VETERINARY_MEDICINE') {
      return {
        isAdmin: false,
        doctor: doc,
        error: {
          code: 'DOCTOR_UNAUTHORIZED',
          message: 'Veterinary practitioners cannot verify human patient QR codes',
        },
      };
    }
    if (!doc.verified || doc.status !== 'ACTIVE') {
      return {
        isAdmin: false,
        doctor: doc,
        error: { code: 'DOCTOR_UNAUTHORIZED', message: 'Doctor account must be verified and active' },
      };
    }
    if (!this.hasActiveFacility(doc.id)) {
      return {
        isAdmin: false,
        doctor: doc,
        error: { code: 'DOCTOR_UNAUTHORIZED', message: 'Doctor must be assigned to an active verified facility' },
      };
    }
    return { isAdmin: false, doctor: doc };
  }

  private hasActiveClinicalConsent(patientProfileId: string, doctorProfileId: string | null): ConsentRecord | null {
    const now = this.nowMs();
    for (const c of this.consentsById.values()) {
      if (c.patientProfileId !== patientProfileId) continue;
      if (c.status !== 'GRANTED') continue;
      if (c.expiresAtMs !== null && c.expiresAtMs <= now) continue;
      if (!doctorProfileId || !c.authorizedDoctorId || c.authorizedDoctorId === doctorProfileId) {
        return c;
      }
    }
    return null;
  }

  private parseVerifyInput(
    rawInput: string,
  ):
    | { kind: 'CANONICAL_V1'; rawToken: string }
    | { kind: 'LEGACY_CAREID_URL'; rawToken: string }
    | { kind: 'LEGACY_ENTITY'; token: string }
    | { kind: 'MALFORMED'; errorCode: 'QR_MALFORMED'; reason: string }
    | { kind: 'UNSUPPORTED_FORMAT'; errorCode: 'QR_UNSUPPORTED_FORMAT'; reason: string } {
    if (/[\x00-\x1f\x7f]/.test(rawInput)) {
      return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'QR payload contains control characters' };
    }
    const trimmed = rawInput.trim();
    if (!trimmed) {
      return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'QR payload cannot be empty' };
    }
    if (trimmed.length > 2048) {
      return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'QR payload exceeds maximum length' };
    }
    if (/^sha256:/i.test(trimmed)) {
      return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'Database token digests cannot be verified directly' };
    }
    if (trimmed.startsWith(CANONICAL_QR_PREFIX)) {
      const rawToken = trimmed.slice(CANONICAL_QR_PREFIX.length);
      if (!OPAQUE_TOKEN_REGEX.test(rawToken)) {
        return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'Malformed CareID canonical QR token' };
      }
      return { kind: 'CANONICAL_V1', rawToken };
    }
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'Raw JSON payloads are not supported' };
    }
    if (/^(?:careid|javascript|data|file|vbscript|ftp):/i.test(trimmed)) {
      return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'Unsupported URI scheme in QR payload' };
    }
    if (/^(?:HC|HV360|CID|PT-CAREID|PT)-/i.test(trimmed)) {
      return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'Card/patient numbers are not valid QR credentials' };
    }
    if (/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(trimmed)) {
      return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'Raw UUIDs are not valid QR credentials' };
    }
    if (/^https?:\/\//i.test(trimmed)) {
      let parsedUrl: URL;
      try {
        parsedUrl = new URL(trimmed);
      } catch {
        return { kind: 'MALFORMED', errorCode: 'QR_MALFORMED', reason: 'Malformed URL in QR payload' };
      }
      if (parsedUrl.username !== '' || parsedUrl.password !== '') {
        return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'URLs with credentials are not permitted' };
      }
      const allowed = new Set<string>(ALLOWLISTED_LEGACY_ORIGINS.map((u) => new URL(u).origin));
      if (!allowed.has(parsedUrl.origin)) {
        return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'URL origin is not allowlisted' };
      }
      if (parsedUrl.search && parsedUrl.search.length > 0) {
        return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'Query parameters not permitted on legacy URLs' };
      }
      const m = parsedUrl.pathname.match(/^\/q\/([A-Za-z0-9_-]{16,128})\/?$/);
      if (!m) {
        return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'URL path is not an allowlisted CareID /q/ route' };
      }
      return { kind: 'LEGACY_CAREID_URL', rawToken: m[1] };
    }
    if (/^HVQR-[A-Za-z0-9_-]{4,64}$/.test(trimmed)) {
      return { kind: 'LEGACY_ENTITY', token: trimmed };
    }
    return { kind: 'UNSUPPORTED_FORMAT', errorCode: 'QR_UNSUPPORTED_FORMAT', reason: 'Unsupported QR payload format' };
  }

  private async handleRequest(req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
    const reqUrl = new URL(req.url || '/', `http://127.0.0.1:${this.port}`);
    const pathname = reqUrl.pathname;
    const method = (req.method || 'GET').toUpperCase();
    const rawBody = await this.readBody(req);

    const parseJsonBody = (): Record<string, any> => {
      if (!rawBody.length) return {};
      try {
        const parsed = JSON.parse(rawBody.toString('utf8'));
        return parsed && typeof parsed === 'object' ? parsed : {};
      } catch {
        throw new Error('INVALID_JSON');
      }
    };

    // --- Contract control endpoints ---
    if (pathname === '/__contract/config' && method === 'POST') {
      const b = parseJsonBody();
      if (b.qrDeploymentMode === 'LOCAL' || b.qrDeploymentMode === 'LIVE') {
        this.qrDeploymentMode = b.qrDeploymentMode;
      }
      if (typeof b.simulateUnavailable === 'boolean') {
        this.simulateUnavailable = b.simulateUnavailable;
      }
      return this.sendJson(res, 200, {
        qrDeploymentMode: this.qrDeploymentMode,
        simulateUnavailable: this.simulateUnavailable,
      });
    }

    if (pathname === '/__contract/unavailable' && method === 'POST') {
      const b = parseJsonBody();
      this.simulateUnavailable = Boolean(b.unavailable ?? b.simulateUnavailable);
      return this.sendJson(res, 200, { simulateUnavailable: this.simulateUnavailable });
    }

    if (pathname === '/__contract/clock' && method === 'POST') {
      const b = parseJsonBody();
      if (b.reset) {
        this.clockOffsetMs = 0;
      } else if (typeof b.advanceMs === 'number') {
        this.clockOffsetMs += b.advanceMs;
      }
      return this.sendJson(res, 200, { clockOffsetMs: this.clockOffsetMs, now: new Date(this.nowMs()).toISOString() });
    }

    if (pathname === '/__contract/soft-delete-qr' && method === 'POST') {
      const b = parseJsonBody();
      const qr = this.qrCodesById.get(String(b.qrId || ''));
      if (qr) qr.isDeleted = true;
      return this.sendJson(res, 200, { deleted: Boolean(qr) });
    }

    if (pathname === '/__contract/inspect-storage' && method === 'GET') {
      return this.sendJson(res, 200, {
        qrCodes: Array.from(this.qrCodesById.values()),
        scanLogs: this.scanLogs,
        logs: this.serverLogs,
        outboundFetchAttempts: this.outboundFetchAttempts,
      });
    }

    if (this.simulateUnavailable) {
      return this.sendError(res, 503, 'Service Unavailable', 'Backend service unavailable', pathname, {
        code: 'SERVICE_UNAVAILABLE',
      });
    }

    if (pathname === '/api/v1/health' && method === 'GET') {
      return this.sendJson(res, 200, { status: 'ok' });
    }

    // --- Public routes (ZERO PII hygiene) ---
    if (pathname.startsWith('/api/v1/qr/public/') && method === 'GET') {
      const state = this.qrDeploymentMode === 'LOCAL' ? 'LOCAL_BLOCKED' : 'INVALID';
      const message =
        this.qrDeploymentMode === 'LOCAL'
          ? 'QR Scanning Blocked — Patient details are available only in the live environment.'
          : 'Public QR lookup is disabled; scan using the authenticated CareID Doctor App.';
      return this.sendJson(res, 200, { state, message });
    }

    if ((pathname === '/q' || pathname.startsWith('/q/')) && method === 'GET') {
      return this.sendHtml(
        res,
        200,
        '<!doctype html><html><head><title>CareID QR</title></head><body><h1>CareID Verification</h1><p>Use the authenticated CareID Doctor App to verify this QR code.</p></body></html>',
      );
    }

    // --- Auth & Test Support ---
    if (pathname === '/api/v1/test-support/rate-limit/reset' && method === 'POST') {
      return this.sendJson(res, 200, { reset: true });
    }

    if (pathname === '/api/v1/auth/otp/request' && method === 'POST') {
      const b = parseJsonBody();
      const phone = String(b.phone || '').trim();
      const role = typeof b.role === 'string' ? b.role.trim().toUpperCase() : undefined;
      if (!phone) return this.sendError(res, 400, 'Bad Request', 'phone is required', pathname);
      const challengeId = crypto.randomUUID();
      const otpCode = String(100000 + crypto.randomInt(0, 900000));
      const now = this.nowMs();
      this.otpChallenges.set(challengeId, { phone, otpCode, expiresAtMs: now + 300_000, role });
      this.smsInboxByPhone.set(phone, {
        to: phone,
        maskedPhone: `***${phone.slice(-4)}`,
        otpCode,
        receivedAt: new Date(now).toISOString(),
        expiresAt: new Date(now + 300_000).toISOString(),
      });
      return this.sendJson(res, 200, { challengeId, message: 'OTP sent' });
    }

    if (pathname === '/api/v1/test-support/sms-inbox/latest' && method === 'GET') {
      const phone = String(reqUrl.searchParams.get('phone') || '').trim();
      const entry = this.smsInboxByPhone.get(phone);
      if (!entry) return this.sendError(res, 404, 'Not Found', 'No OTP found for phone', pathname);
      return this.sendJson(res, 200, entry);
    }

    if (pathname === '/api/v1/auth/otp/verify' && method === 'POST') {
      const b = parseJsonBody();
      const ch = this.otpChallenges.get(String(b.challengeId || ''));
      if (!ch || ch.otpCode !== String(b.otpCode || '').trim()) {
        return this.sendError(res, 401, 'Unauthorized', 'Invalid OTP', pathname);
      }
      this.otpChallenges.delete(String(b.challengeId));
      let user = this.usersByPhone.get(ch.phone);
      const requestedRole = typeof b.role === 'string' ? b.role.trim().toUpperCase() : ch.role;
      if (!user) {
        user = {
          id: crypto.randomUUID(),
          phone: ch.phone,
          email: null,
          roles: [requestedRole || 'PATIENT'],
        };
        this.usersById.set(user.id, user);
        this.usersByPhone.set(user.phone, user);
      } else if (requestedRole && !user.roles.includes(requestedRole)) {
        user.roles.push(requestedRole);
      }
      const accessToken = this.signJwt({ sub: user.id, userId: user.id, roles: user.roles, phone: user.phone });
      const refreshToken = crypto.randomUUID();
      this.activeRefreshTokens.add(refreshToken);
      const doctorProfile = this.doctorsByUserId.get(user.id) || null;
      const patientProfile = this.profilesByUserId.get(user.id) || null;
      return this.sendJson(res, 200, {
        accessToken,
        refreshToken,
        expiresIn: 3600,
        user,
        roles: user.roles,
        ...(doctorProfile ? { doctorProfile } : {}),
        ...(patientProfile ? { patientProfile } : {}),
      });
    }

    if (pathname === '/api/v1/auth/password/login' && method === 'POST') {
      const b = parseJsonBody();
      if (b.identifier === 'admin@careid.test' && b.password === 'contract-admin-login') {
        const admin = Array.from(this.usersById.values()).find((u) => u.email === 'admin@careid.test')!;
        const accessToken = this.signJwt({ sub: admin.id, userId: admin.id, roles: admin.roles });
        return this.sendJson(res, 200, { accessToken, expiresIn: 3600, user: admin });
      }
      return this.sendError(res, 401, 'Unauthorized', 'Invalid credentials', pathname);
    }

    if (pathname === '/api/v1/auth/logout' && method === 'POST') {
      const authHeader = String(req.headers.authorization || '');
      const bearer = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
      if (bearer) this.revokedAccessTokens.add(bearer);
      const b = parseJsonBody();
      if (b.refreshToken) this.activeRefreshTokens.delete(String(b.refreshToken));
      return this.sendJson(res, 200, { loggedOut: true });
    }

    // --- Auth required for all remaining endpoints ---
    const authHeader = String(req.headers.authorization || '');
    const bearer = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
    const jwtPayload = bearer ? this.verifyJwt(bearer) : null;
    if (!jwtPayload) {
      return this.sendError(res, 401, 'Unauthorized', 'Authentication required', pathname, {
        code: 'UNAUTHORIZED',
      });
    }
    const caller = this.usersById.get(String(jwtPayload.userId || jwtPayload.sub));
    if (!caller) {
      return this.sendError(res, 401, 'Unauthorized', 'User not found', pathname);
    }

    const isAdmin = caller.roles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN');
    const isPatient = caller.roles.includes('PATIENT');
    const isDoctor = caller.roles.includes('DOCTOR');

    // --- Admin / Doctor / Facility Provisioning ---
    if (pathname === '/api/v1/admin/users' && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const b = parseJsonBody();
      const phone = String(b.phone || '').trim();
      const role = String(b.role || 'PATIENT').trim().toUpperCase();
      const user: UserRecord = {
        id: crypto.randomUUID(),
        phone,
        email: b.email ? String(b.email) : null,
        roles: [role],
      };
      this.usersById.set(user.id, user);
      this.usersByPhone.set(phone, user);
      let doctorProfileId: string | undefined;
      if (role === 'DOCTOR') {
        const doc: DoctorProfileRecord = {
          id: crypto.randomUUID(),
          userId: user.id,
          fullName: String(b.fullName || 'Dr. Synthetic'),
          primarySpecialization: String(b.primarySpecialization || 'General Medicine'),
          clinicalPracticeType:
            b.clinicalPracticeType === 'VETERINARY_MEDICINE' ? 'VETERINARY_MEDICINE' : 'HUMAN_HEALTHCARE',
          verified: false,
          status: 'PENDING',
          isDeleted: false,
        };
        this.doctorsById.set(doc.id, doc);
        this.doctorsByUserId.set(user.id, doc);
        doctorProfileId = doc.id;
      }
      return this.sendJson(res, 201, { ...user, ...(doctorProfileId ? { doctorProfileId } : {}) });
    }

    if (pathname === '/api/v1/admin/doctors' && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const b = parseJsonBody();
      const userId = String(b.userId || '');
      const existing = this.doctorsByUserId.get(userId);
      if (existing) return this.sendJson(res, 201, existing);
      const doc: DoctorProfileRecord = {
        id: crypto.randomUUID(),
        userId,
        fullName: String(b.fullName || 'Dr. Synthetic'),
        primarySpecialization: String(b.primarySpecialization || 'General Medicine'),
        clinicalPracticeType:
          b.clinicalPracticeType === 'VETERINARY_MEDICINE' ? 'VETERINARY_MEDICINE' : 'HUMAN_HEALTHCARE',
        verified: false,
        status: 'PENDING',
        isDeleted: false,
      };
      this.doctorsById.set(doc.id, doc);
      this.doctorsByUserId.set(userId, doc);
      return this.sendJson(res, 201, doc);
    }

    const docVerifyMatch = pathname.match(/^\/api\/v1\/doctors\/([^/]+)\/verify$/);
    if (docVerifyMatch && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const doc = this.doctorsById.get(docVerifyMatch[1]);
      if (!doc) return this.sendError(res, 404, 'Not Found', 'Doctor not found', pathname);
      doc.verified = true;
      doc.status = 'ACTIVE';
      return this.sendJson(res, 200, doc);
    }

    const docDelMatch = pathname.match(/^\/api\/v1\/doctors\/([^/]+)$/);
    if (docDelMatch && method === 'DELETE') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const doc = this.doctorsById.get(docDelMatch[1]);
      if (doc) doc.isDeleted = true;
      return this.sendJson(res, 200, { deleted: true });
    }

    if (pathname === '/api/v1/facilities' && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const b = parseJsonBody();
      const fac: FacilityRecord = {
        id: crypto.randomUUID(),
        name: String(b.name || 'E2E Clinic'),
        verified: false,
        isDeleted: false,
        rooms: [],
      };
      this.facilitiesById.set(fac.id, fac);
      return this.sendJson(res, 201, fac);
    }

    const facVerifyMatch = pathname.match(/^\/api\/v1\/facilities\/([^/]+)\/verify$/);
    if (facVerifyMatch && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const fac = this.facilitiesById.get(facVerifyMatch[1]);
      if (!fac) return this.sendError(res, 404, 'Not Found', 'Facility not found', pathname);
      fac.verified = true;
      return this.sendJson(res, 200, fac);
    }

    const facRoomsMatch = pathname.match(/^\/api\/v1\/facilities\/([^/]+)\/rooms$/);
    if (facRoomsMatch && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const fac = this.facilitiesById.get(facRoomsMatch[1]);
      if (!fac) return this.sendError(res, 404, 'Not Found', 'Facility not found', pathname);
      const b = parseJsonBody();
      const room = { id: crypto.randomUUID(), roomNumber: String(b.roomNumber || '101') };
      fac.rooms.push(room);
      return this.sendJson(res, 201, room);
    }

    const facAssignMatch = pathname.match(/^\/api\/v1\/facilities\/([^/]+)\/assign-doctor$/);
    if (facAssignMatch && method === 'POST') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const fac = this.facilitiesById.get(facAssignMatch[1]);
      if (!fac) return this.sendError(res, 404, 'Not Found', 'Facility not found', pathname);
      const b = parseJsonBody();
      this.doctorFacilities.push({
        doctorProfileId: String(b.doctorId),
        facilityId: fac.id,
        assignmentType: String(b.assignmentType || 'PRIMARY'),
        isActive: true,
      });
      return this.sendJson(res, 200, { assigned: true });
    }

    const facDelMatch = pathname.match(/^\/api\/v1\/facilities\/([^/]+)$/);
    if (facDelMatch && method === 'DELETE') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const fac = this.facilitiesById.get(facDelMatch[1]);
      if (fac) fac.isDeleted = true;
      return this.sendJson(res, 200, { deleted: true });
    }

    // --- Patient Registration & Profile ---
    if (pathname === '/api/v1/patients/register' && method === 'POST') {
      const b = parseJsonBody();
      if (Object.keys(b).length > 0) {
        return this.sendError(res, 400, 'Bad Request', 'property should not exist', pathname);
      }
      let profile = this.profilesByUserId.get(caller.id);
      if (!profile) {
        this.patientSeq += 1;
        profile = {
          id: crypto.randomUUID(),
          userId: caller.id,
          patientNumber: `PT-CAREID-${this.patientSeq}`,
          firstName: null,
          lastName: null,
          dateOfBirth: null,
          gender: null,
          bloodGroup: null,
          email: null,
          photoUrl: null,
          currentAddress: null,
          qrSharingEnabled: false,
          qrSharedFields: { ...DEFAULT_SHARED_FIELDS },
          qrPreferencesUpdatedAt: null,
          isDeleted: false,
        };
        this.profilesById.set(profile.id, profile);
        this.profilesByUserId.set(caller.id, profile);
      }
      return this.sendJson(res, 201, { id: profile.id, profileId: profile.id, patientNumber: profile.patientNumber });
    }

    const callerProfile = this.profilesByUserId.get(caller.id) || null;

    if (pathname === '/api/v1/patients/me/basic' && method === 'PATCH') {
      if (!callerProfile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      const b = parseJsonBody();
      if (typeof b.firstName === 'string') callerProfile.firstName = b.firstName;
      if (typeof b.lastName === 'string') callerProfile.lastName = b.lastName;
      if (typeof b.dateOfBirth === 'string') callerProfile.dateOfBirth = b.dateOfBirth;
      if (typeof b.gender === 'string') callerProfile.gender = b.gender;
      if (typeof b.bloodGroup === 'string') callerProfile.bloodGroup = b.bloodGroup;
      return this.sendJson(res, 200, callerProfile);
    }

    if (pathname === '/api/v1/patients/me/contact' && method === 'PATCH') {
      if (!callerProfile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      const b = parseJsonBody();
      if (typeof b.email === 'string') callerProfile.email = b.email;
      return this.sendJson(res, 200, callerProfile);
    }

    if (pathname === '/api/v1/patients/me/address' && method === 'PATCH') {
      if (!callerProfile) return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      const b = parseJsonBody();
      if (b.currentAddress && typeof b.currentAddress === 'object') {
        callerProfile.currentAddress = b.currentAddress;
      }
      return this.sendJson(res, 200, callerProfile);
    }

    if (pathname === '/api/v1/patients/me' && method === 'DELETE') {
      if (callerProfile) callerProfile.isDeleted = true;
      return this.sendJson(res, 200, { deleted: true });
    }

    // --- Patient QR Identity & Preferences ---
    if (pathname === '/api/v1/qr/preferences' && method === 'GET') {
      if (!isPatient || !callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient role required', pathname);
      return this.sendJson(res, 200, {
        qrSharingEnabled: callerProfile.qrSharingEnabled,
        fields: callerProfile.qrSharedFields,
        updatedAt: callerProfile.qrPreferencesUpdatedAt,
      });
    }

    if (pathname === '/api/v1/qr/preferences' && method === 'PATCH') {
      if (!isPatient || !callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient role required', pathname);
      const b = parseJsonBody();
      if (typeof b.qrSharingEnabled === 'boolean') {
        callerProfile.qrSharingEnabled = b.qrSharingEnabled;
      }
      if (b.fields && typeof b.fields === 'object') {
        callerProfile.qrSharedFields = { ...callerProfile.qrSharedFields, ...b.fields };
      }
      callerProfile.qrPreferencesUpdatedAt = new Date(this.nowMs()).toISOString();
      return this.sendJson(res, 200, {
        qrSharingEnabled: callerProfile.qrSharingEnabled,
        fields: callerProfile.qrSharedFields,
        updatedAt: callerProfile.qrPreferencesUpdatedAt,
      });
    }

    if (pathname === '/api/v1/qr/me' && method === 'GET') {
      if (!isPatient || !callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient role required', pathname);
      const patientName = this.formatFullName(callerProfile);
      const latest = this.findLatestQrForProfile(callerProfile.id, this.qrDeploymentMode);
      if (!callerProfile.qrSharingEnabled) {
        return this.sendJson(res, 200, {
          id: latest?.id ?? null,
          status: 'DISABLED',
          environment: this.qrDeploymentMode,
          qrPayload: null,
          tokenFormat: null,
          qrUrl: null,
          qrSharingEnabled: false,
          issuedAt: latest ? new Date(latest.issuedAtMs).toISOString() : null,
          expiresAt: latest ? new Date(latest.expiresAtMs).toISOString() : null,
          revokedAt: latest?.revokedAtMs ? new Date(latest.revokedAtMs).toISOString() : null,
          tokenPreview: latest?.tokenPreview ?? null,
          patientName,
          careIdNumber: callerProfile.patientNumber,
        });
      }
      if (!latest) {
        return this.sendJson(res, 200, {
          id: null,
          status: 'NONE',
          environment: this.qrDeploymentMode,
          qrPayload: null,
          tokenFormat: null,
          qrUrl: null,
          qrSharingEnabled: true,
          issuedAt: null,
          expiresAt: null,
          revokedAt: null,
          tokenPreview: null,
          patientName,
          careIdNumber: callerProfile.patientNumber,
        });
      }
      const eff = this.computeQrStatus(latest);
      let qrPayload: string | null = null;
      if (eff === 'ACTIVE') {
        const rawToken = this.decryptToken(latest.encryptedToken, callerProfile.id, latest.environment);
        qrPayload = `${CANONICAL_QR_PREFIX}${rawToken}`;
      }
      return this.sendJson(res, 200, {
        id: latest.id,
        status: eff === 'ROTATED' ? 'REVOKED' : eff,
        environment: latest.environment,
        qrPayload,
        tokenFormat: eff === 'ACTIVE' ? 'CAREID-QR-V1' : null,
        qrUrl: null,
        qrSharingEnabled: true,
        issuedAt: new Date(latest.issuedAtMs).toISOString(),
        expiresAt: new Date(latest.expiresAtMs).toISOString(),
        revokedAt: latest.revokedAtMs ? new Date(latest.revokedAtMs).toISOString() : null,
        tokenPreview: latest.tokenPreview,
        patientName,
        careIdNumber: callerProfile.patientNumber,
      });
    }

    if (pathname === '/api/v1/qr/me/ensure' && method === 'POST') {
      if (!isPatient || !callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient role required', pathname);
      const b = parseJsonBody();
      if (Object.keys(b).length > 0) {
        return this.sendError(res, 400, 'Bad Request', 'Unexpected properties in request body', pathname);
      }
      if (!callerProfile.qrSharingEnabled) {
        return this.sendError(res, 409, 'Conflict', 'Public QR sharing is disabled', pathname, {
          code: 'QR_SHARING_DISABLED',
          errorCode: 'QR_SHARING_DISABLED',
        });
      }
      const patientName = this.formatFullName(callerProfile);
      const latest = this.findLatestQrForProfile(callerProfile.id, this.qrDeploymentMode);
      if (latest && this.computeQrStatus(latest) === 'ACTIVE') {
        const rawToken = this.decryptToken(latest.encryptedToken, callerProfile.id, latest.environment);
        return this.sendJson(res, 200, {
          id: latest.id,
          status: 'ACTIVE',
          environment: latest.environment,
          qrPayload: `${CANONICAL_QR_PREFIX}${rawToken}`,
          tokenFormat: 'CAREID-QR-V1',
          qrUrl: null,
          qrSharingEnabled: true,
          issuedAt: new Date(latest.issuedAtMs).toISOString(),
          expiresAt: new Date(latest.expiresAtMs).toISOString(),
          revokedAt: null,
          tokenPreview: latest.tokenPreview,
          patientName,
          careIdNumber: callerProfile.patientNumber,
          regenerated: false,
        });
      }
      const { qr, rawToken } = this.issueNewIdentityQr(callerProfile, 'GENERATED');
      return this.sendJson(res, 200, {
        id: qr.id,
        status: 'ACTIVE',
        environment: qr.environment,
        qrPayload: `${CANONICAL_QR_PREFIX}${rawToken}`,
        tokenFormat: 'CAREID-QR-V1',
        qrUrl: null,
        qrSharingEnabled: true,
        issuedAt: new Date(qr.issuedAtMs).toISOString(),
        expiresAt: new Date(qr.expiresAtMs).toISOString(),
        revokedAt: null,
        tokenPreview: qr.tokenPreview,
        patientName,
        careIdNumber: callerProfile.patientNumber,
        regenerated: true,
      });
    }

    if (pathname === '/api/v1/qr/me/replace' && method === 'POST') {
      if (!isPatient || !callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient role required', pathname);
      if (!callerProfile.qrSharingEnabled) {
        return this.sendError(res, 409, 'Conflict', 'Public QR sharing is disabled', pathname, {
          code: 'QR_SHARING_DISABLED',
          errorCode: 'QR_SHARING_DISABLED',
        });
      }
      for (const q of this.qrCodesById.values()) {
        if (
          q.ownerId === callerProfile.id &&
          q.entityType === 'PATIENT_IDENTITY' &&
          q.environment === this.qrDeploymentMode &&
          this.computeQrStatus(q) === 'ACTIVE'
        ) {
          q.status = 'ROTATED';
          q.rotatedAtMs = this.nowMs();
          q.revokedAtMs = this.nowMs();
          q.revocationReason = 'REPLACED_BY_PATIENT';
        }
      }
      const { qr, rawToken } = this.issueNewIdentityQr(callerProfile, 'REPLACED');
      return this.sendJson(res, 200, {
        id: qr.id,
        status: 'ACTIVE',
        environment: qr.environment,
        qrPayload: `${CANONICAL_QR_PREFIX}${rawToken}`,
        tokenFormat: 'CAREID-QR-V1',
        qrUrl: null,
        qrSharingEnabled: true,
        issuedAt: new Date(qr.issuedAtMs).toISOString(),
        expiresAt: new Date(qr.expiresAtMs).toISOString(),
        revokedAt: null,
        tokenPreview: qr.tokenPreview,
        patientName: this.formatFullName(callerProfile),
        careIdNumber: callerProfile.patientNumber,
        replaced: true,
      });
    }

    if (pathname === '/api/v1/qr/me/revoke' && method === 'POST') {
      if (!isPatient || !callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient role required', pathname);
      const latest = this.findLatestQrForProfile(callerProfile.id, this.qrDeploymentMode);
      if (!latest || this.computeQrStatus(latest) !== 'ACTIVE') {
        return this.sendError(res, 404, 'Not Found', 'No active QR code found to revoke', pathname);
      }
      latest.status = 'REVOKED';
      latest.revokedAtMs = this.nowMs();
      latest.revocationReason = 'REVOKED_BY_PATIENT';
      return this.sendJson(res, 200, {
        id: latest.id,
        status: 'REVOKED',
        environment: latest.environment,
        qrPayload: null,
        tokenFormat: null,
        qrUrl: null,
        qrSharingEnabled: callerProfile.qrSharingEnabled,
        issuedAt: new Date(latest.issuedAtMs).toISOString(),
        expiresAt: new Date(latest.expiresAtMs).toISOString(),
        revokedAt: new Date(latest.revokedAtMs).toISOString(),
        tokenPreview: latest.tokenPreview,
        patientName: this.formatFullName(callerProfile),
        careIdNumber: callerProfile.patientNumber,
      });
    }

    if (pathname === '/api/v1/qr/access-history' && method === 'GET') {
      if (!isPatient || !callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient role required', pathname);
      const items = this.scanLogs
        .filter((s) => s.entityId === callerProfile.id)
        .map((s) => ({
          id: s.id,
          scannedAt: s.scannedAt,
          qrStatus: s.validationResult,
          accessOutcome: s.validationResult,
          disclosedFields: [],
          viewerIdentity: s.verifierUserId || 'Doctor',
          tokenPreview: s.tokenPreview,
        }));
      return this.sendJson(res, 200, { items, total: items.length });
    }

    const adminHistoryMatch = pathname.match(/^\/api\/v1\/qr\/access-history\/([^/]+)$/);
    if (adminHistoryMatch && method === 'GET') {
      if (!isAdmin) return this.sendError(res, 403, 'Forbidden', 'Admin role required', pathname);
      const targetId = adminHistoryMatch[1];
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(targetId)) {
        return this.sendError(res, 400, 'Bad Request', 'Invalid patientProfileId format. Must be a valid UUID', pathname);
      }
      if (!this.profilesById.has(targetId)) {
        return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      }
      const items = this.scanLogs
        .filter((s) => s.entityId === targetId)
        .map((s) => ({
          id: s.id,
          scannedAt: s.scannedAt,
          qrStatus: s.validationResult,
          accessOutcome: s.validationResult,
          disclosedFields: [],
          viewerIdentity: s.verifierUserId || 'Doctor',
          tokenPreview: s.tokenPreview,
        }));
      return this.sendJson(res, 200, { items, total: items.length });
    }

    // --- Legacy entity QR creation (HVQR-*) ---
    if ((pathname === '/api/v1/qr' || pathname === '/api/v1/qr/generate') && method === 'POST') {
      const b = parseJsonBody();
      const entityId = String(b.entityId || callerProfile?.id || caller.id);
      const entityType = String(b.entityType || 'CUSTOM');
      const rawToken = `HVQR-${crypto.randomBytes(8).toString('hex').toUpperCase()}`;
      const now = this.nowMs();
      const qr: QrCodeRecord = {
        id: crypto.randomUUID(),
        entityId,
        entityType,
        ownerId: callerProfile?.id || caller.id,
        tokenHash: this.hashToken(rawToken),
        encryptedToken: this.encryptToken(rawToken, callerProfile?.id || caller.id, this.qrDeploymentMode),
        legacyPlainToken: rawToken,
        tokenPreview: `${rawToken.slice(0, 6)}...${rawToken.slice(-4)}`,
        environment: this.qrDeploymentMode,
        status: 'ACTIVE',
        issuedAtMs: now,
        expiresAtMs: now + (Number(b.validityDays) || 365) * 86_400_000,
        revokedAtMs: null,
        rotatedAtMs: null,
        revocationReason: null,
        isDeleted: false,
      };
      this.qrCodesById.set(qr.id, qr);
      this.qrCodesByLegacyToken.set(rawToken, qr);
      return this.sendJson(res, 201, {
        id: qr.id,
        entityId: qr.entityId,
        entityType: qr.entityType,
        ownerId: qr.ownerId,
        token: rawToken,
        signature: `hmac:${qr.tokenHash.slice(0, 16)}`,
        status: qr.status,
        version: 1,
        nonce: crypto.randomBytes(8).toString('hex'),
        issuedAt: new Date(qr.issuedAtMs).toISOString(),
        expiresAt: new Date(qr.expiresAtMs).toISOString(),
        isDeleted: false,
        createdAt: new Date(qr.issuedAtMs).toISOString(),
        updatedAt: new Date(qr.issuedAtMs).toISOString(),
      });
    }

    // --- Authenticated QR Verification (POST /api/v1/qr/verify) ---
    if (pathname === '/api/v1/qr/verify' && method === 'POST') {
      const authCheck = this.assertDoctorAuthorized(caller);
      if (authCheck.error) {
        return this.sendError(res, 403, 'Forbidden', authCheck.error.message, pathname, {
          code: authCheck.error.code,
        });
      }

      let b: Record<string, any>;
      try {
        b = parseJsonBody();
      } catch {
        return this.sendError(res, 400, 'Bad Request', 'Malformed JSON body', pathname);
      }

      const allowedKeys = new Set(['token', 'deviceInfo', 'location']);
      for (const k of Object.keys(b)) {
        if (!allowedKeys.has(k)) {
          return this.sendError(res, 400, 'Bad Request', `property ${k} should not exist`, pathname);
        }
      }
      if (typeof b.token !== 'string' || b.token.length === 0) {
        return this.sendError(res, 400, 'Bad Request', 'token must be a non-empty string', pathname);
      }

      const scannedAt = new Date(this.nowMs()).toISOString();
      const parsed = this.parseVerifyInput(b.token);

      if (parsed.kind === 'MALFORMED' || parsed.kind === 'UNSUPPORTED_FORMAT') {
        const status = parsed.kind === 'MALFORMED' ? 'MALFORMED' : 'UNSUPPORTED_FORMAT';
        this.scanLogs.push({
          id: crypto.randomUUID(),
          qrCodeId: null,
          entityId: 'UNKNOWN',
          entityType: 'UNKNOWN',
          verifierUserId: caller.id,
          validationResult: status,
          errorCode: parsed.errorCode,
          failureReason: parsed.reason,
          deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
          location: typeof b.location === 'string' ? b.location : null,
          tokenPreview: null,
          scannedAt,
        });
        return this.sendJson(res, 200, {
          isValid: false,
          status,
          errorCode: parsed.errorCode,
          entityType: 'UNKNOWN',
          entityId: 'UNKNOWN',
          ownerId: 'UNKNOWN',
          failureReason: parsed.reason,
          scannedAt,
        });
      }

      let qr: QrCodeRecord | undefined;
      if (parsed.kind === 'CANONICAL_V1' || parsed.kind === 'LEGACY_CAREID_URL') {
        qr = this.qrCodesByHash.get(this.hashToken(parsed.rawToken));
      } else {
        qr = this.qrCodesByLegacyToken.get(parsed.token);
      }

      if (
        !qr ||
        qr.isDeleted ||
        (qr.entityType === 'PATIENT_IDENTITY' && qr.environment !== this.qrDeploymentMode)
      ) {
        this.scanLogs.push({
          id: crypto.randomUUID(),
          qrCodeId: null,
          entityId: 'UNKNOWN',
          entityType: 'UNKNOWN',
          verifierUserId: caller.id,
          validationResult: 'INVALID',
          errorCode: 'QR_INVALID',
          failureReason: 'Invalid or non-existing QR token',
          deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
          location: typeof b.location === 'string' ? b.location : null,
          tokenPreview: null,
          scannedAt,
        });
        return this.sendJson(res, 200, {
          isValid: false,
          status: 'INVALID',
          errorCode: 'QR_INVALID',
          tokenFormat: parsed.kind,
          entityType: 'UNKNOWN',
          entityId: 'UNKNOWN',
          ownerId: 'UNKNOWN',
          failureReason: 'Invalid or non-existing QR token',
          scannedAt,
        });
      }

      const effStatus = this.computeQrStatus(qr);
      if (effStatus === 'REVOKED') {
        this.scanLogs.push({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId: caller.id,
          validationResult: 'REVOKED',
          errorCode: 'QR_REVOKED',
          failureReason: 'QR code has been revoked',
          deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
          location: typeof b.location === 'string' ? b.location : null,
          tokenPreview: qr.tokenPreview,
          scannedAt,
        });
        return this.sendJson(res, 200, {
          isValid: false,
          status: 'REVOKED',
          errorCode: 'QR_REVOKED',
          tokenFormat: parsed.kind,
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'QR token has been revoked',
          scannedAt,
        });
      }

      if (effStatus === 'ROTATED') {
        this.scanLogs.push({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId: caller.id,
          validationResult: 'ROTATED',
          errorCode: 'QR_ROTATED',
          failureReason: 'QR code has been rotated',
          deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
          location: typeof b.location === 'string' ? b.location : null,
          tokenPreview: qr.tokenPreview,
          scannedAt,
        });
        return this.sendJson(res, 200, {
          isValid: false,
          status: 'ROTATED',
          errorCode: 'QR_ROTATED',
          tokenFormat: parsed.kind,
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'QR token has been rotated out of service',
          scannedAt,
        });
      }

      if (effStatus === 'EXPIRED') {
        this.scanLogs.push({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId: caller.id,
          validationResult: 'EXPIRED',
          errorCode: 'QR_EXPIRED',
          failureReason: 'QR code has expired',
          deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
          location: typeof b.location === 'string' ? b.location : null,
          tokenPreview: qr.tokenPreview,
          scannedAt,
        });
        return this.sendJson(res, 200, {
          isValid: false,
          status: 'EXPIRED',
          errorCode: 'QR_EXPIRED',
          tokenFormat: parsed.kind,
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'QR token has expired',
          scannedAt,
        });
      }

      if (qr.entityType !== 'PATIENT_IDENTITY') {
        this.scanLogs.push({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId: caller.id,
          validationResult: 'VALID',
          errorCode: null,
          failureReason: null,
          deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
          location: typeof b.location === 'string' ? b.location : null,
          tokenPreview: qr.tokenPreview,
          scannedAt,
        });
        return this.sendJson(res, 200, {
          isValid: true,
          status: 'VALID',
          tokenFormat: parsed.kind,
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          scannedAt,
        });
      }

      const patient = this.profilesById.get(qr.entityId);
      if (!patient || patient.isDeleted) {
        return this.sendJson(res, 200, {
          isValid: false,
          status: 'INVALID',
          errorCode: 'QR_INVALID',
          tokenFormat: parsed.kind,
          entityType: 'UNKNOWN',
          entityId: 'UNKNOWN',
          ownerId: 'UNKNOWN',
          failureReason: 'Patient profile not found',
          scannedAt,
        });
      }

      if (!patient.qrSharingEnabled) {
        this.scanLogs.push({
          id: crypto.randomUUID(),
          qrCodeId: qr.id,
          entityId: qr.entityId,
          entityType: qr.entityType,
          verifierUserId: caller.id,
          validationResult: 'DISABLED',
          errorCode: 'QR_SHARING_DISABLED',
          failureReason: 'Patient QR sharing is disabled',
          deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
          location: typeof b.location === 'string' ? b.location : null,
          tokenPreview: qr.tokenPreview,
          scannedAt,
        });
        return this.sendJson(res, 200, {
          isValid: false,
          status: 'DISABLED',
          errorCode: 'QR_SHARING_DISABLED',
          tokenFormat: parsed.kind,
          entityType: qr.entityType,
          entityId: qr.entityId,
          ownerId: qr.ownerId,
          failureReason: 'Patient QR sharing is currently disabled',
          scannedAt,
        });
      }

      const consent = this.hasActiveClinicalConsent(patient.id, authCheck.doctor?.id ?? null);
      this.scanLogs.push({
        id: crypto.randomUUID(),
        qrCodeId: qr.id,
        entityId: qr.entityId,
        entityType: qr.entityType,
        verifierUserId: caller.id,
        validationResult: 'VALID',
        errorCode: null,
        failureReason: null,
        deviceInfo: typeof b.deviceInfo === 'string' ? b.deviceInfo : null,
        location: typeof b.location === 'string' ? b.location : null,
        tokenPreview: qr.tokenPreview,
        scannedAt,
      });

      return this.sendJson(res, 200, {
        isValid: true,
        status: 'VALID',
        tokenFormat: parsed.kind,
        entityType: qr.entityType,
        entityId: patient.id,
        ownerId: patient.id,
        scannedAt,
        patient: {
          id: patient.id,
          patientNumber: patient.patientNumber,
          fullName: this.formatFullName(patient),
          firstName: patient.firstName,
          lastName: patient.lastName,
          dateOfBirth: patient.dateOfBirth,
          gender: patient.gender,
          bloodGroup: patient.bloodGroup,
          photoUrl: patient.photoUrl,
        },
        clinicalAccess: {
          hasRecordAccess: Boolean(consent) || authCheck.isAdmin,
          hasProfileAccess: true,
          accessSource: consent ? 'EXPLICIT_CONSENT' : authCheck.isAdmin ? 'ADMIN' : 'QR_VERIFIED_IDENTITY_ONLY',
          consentStatus: consent ? 'GRANTED' : 'NONE',
          reason: consent ? undefined : 'Explicit patient consent required to access private medical records',
        },
      });
    }

    // --- Ownership-enforced QR ID endpoints (/api/v1/qr/:id*) ---
    const qrIdMatch = pathname.match(/^\/api\/v1\/qr\/([^/]+)(?:\/(revoke|rotate|restore|scans))?$/);
    if (qrIdMatch) {
      const targetQrId = qrIdMatch[1];
      const subAction = qrIdMatch[2];
      const targetQr = this.qrCodesById.get(targetQrId);
      if (!targetQr) return this.sendError(res, 404, 'Not Found', 'QR code not found', pathname);
      if (!isAdmin && (!callerProfile || targetQr.ownerId !== callerProfile.id)) {
        return this.sendError(res, 403, 'Forbidden', 'Access denied', pathname);
      }
      if (!subAction && method === 'GET') {
        return this.sendJson(res, 200, {
          id: targetQr.id,
          status: this.computeQrStatus(targetQr),
          environment: targetQr.environment,
          tokenPreview: targetQr.tokenPreview,
        });
      }
      if (!subAction && method === 'DELETE') {
        targetQr.isDeleted = true;
        return this.sendJson(res, 200, { id: targetQr.id, isDeleted: true });
      }
      if (subAction === 'revoke' && method === 'POST') {
        targetQr.status = 'REVOKED';
        targetQr.revokedAtMs = this.nowMs();
        return this.sendJson(res, 200, { id: targetQr.id, status: 'REVOKED' });
      }
      if (subAction === 'restore' && method === 'POST') {
        targetQr.status = 'ACTIVE';
        targetQr.revokedAtMs = null;
        return this.sendJson(res, 200, { id: targetQr.id, status: 'ACTIVE' });
      }
      if (subAction === 'scans' && method === 'GET') {
        return this.sendJson(
          res,
          200,
          this.scanLogs.filter((s) => s.qrCodeId === targetQr.id),
        );
      }
    }

    // --- Doctor Patient Profile & Medical Records ---
    const docPatientRecordsMatch = pathname.match(/^\/api\/v1\/doctors\/patients\/([^/]+)\/medical-records(\/timeline)?$/);
    if (docPatientRecordsMatch && method === 'GET') {
      if (!isDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      const authCheck = this.assertDoctorAuthorized(caller);
      if (authCheck.error || !authCheck.doctor) {
        return this.sendError(res, 403, 'Forbidden', authCheck.error?.message || 'Doctor unauthorized', pathname, {
          code: 'DOCTOR_UNAUTHORIZED',
        });
      }
      const patientId = docPatientRecordsMatch[1];
      const patient = this.profilesById.get(patientId);
      if (!patient || patient.isDeleted) {
        return this.sendError(res, 404, 'Not Found', 'Patient not found', pathname);
      }
      const consent = this.hasActiveClinicalConsent(patientId, authCheck.doctor.id);
      if (!consent) {
        return this.sendError(
          res,
          403,
          'Forbidden',
          'Clinical access denied: no active patient consent for medical records',
          pathname,
          { code: 'CLINICAL_ACCESS_DENIED' },
        );
      }
      const records = Array.from(this.medicalRecordsById.values()).filter(
        (r) => !r.isDeleted && r.patientProfileId === patientId,
      );
      return this.sendJson(res, 200, {
        data: records,
        items: records,
        total: records.length,
        page: 1,
        limit: 20,
      });
    }

    const docPatientProfileMatch = pathname.match(/^\/api\/v1\/doctors\/patients\/([^/]+)$/);
    if (docPatientProfileMatch && method === 'GET') {
      if (!isDoctor) return this.sendError(res, 403, 'Forbidden', 'Doctor role required', pathname);
      const authCheck = this.assertDoctorAuthorized(caller);
      if (authCheck.error) {
        return this.sendError(res, 403, 'Forbidden', authCheck.error.message, pathname, {
          code: authCheck.error.code,
        });
      }
      const patient = this.profilesById.get(docPatientProfileMatch[1]);
      if (!patient || patient.isDeleted) {
        return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      }
      return this.sendJson(res, 200, {
        id: patient.id,
        patientNumber: patient.patientNumber,
        fullName: this.formatFullName(patient),
        firstName: patient.firstName,
        lastName: patient.lastName,
        dateOfBirth: patient.dateOfBirth,
        gender: patient.gender,
        bloodGroup: patient.bloodGroup,
        photoUrl: patient.photoUrl,
      });
    }

    // --- Security Consents ---
    if ((pathname === '/api/v1/security/consents' || pathname === '/api/v1/security/consents/grant') && method === 'POST') {
      const b = parseJsonBody();
      let patientProfileId = typeof b.patientId === 'string' ? b.patientId : callerProfile?.id || '';
      if (isPatient && !isAdmin) {
        if (!callerProfile) return this.sendError(res, 403, 'Forbidden', 'Patient profile required', pathname);
        if (b.patientId && b.patientId !== callerProfile.id) {
          return this.sendError(res, 403, 'Forbidden', 'Cannot grant consent for another patient', pathname);
        }
        patientProfileId = callerProfile.id;
      }
      if (!patientProfileId || !this.profilesById.has(patientProfileId)) {
        return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      }
      const consent: ConsentRecord = {
        id: crypto.randomUUID(),
        patientProfileId,
        authorizedDoctorId: typeof b.authorizedDoctorId === 'string' ? b.authorizedDoctorId : null,
        authorizedFacilityId: typeof b.authorizedFacilityId === 'string' ? b.authorizedFacilityId : null,
        consentType: String(b.consentType || 'TREATMENT'),
        purpose: String(b.purpose || 'Clinical care authorization'),
        accessScope: String(b.accessScope || 'ALL'),
        status: 'GRANTED',
        grantedAtMs: this.nowMs(),
        expiresAtMs: typeof b.expiresAt === 'string' ? Date.parse(b.expiresAt) : null,
        withdrawnAtMs: null,
      };
      this.consentsById.set(consent.id, consent);
      return this.sendJson(res, 201, consent);
    }

    const withdrawConsentMatch = pathname.match(/^\/api\/v1\/security\/consents\/([^/]+)\/withdraw$/);
    if (withdrawConsentMatch && method === 'POST') {
      const consent = this.consentsById.get(withdrawConsentMatch[1]);
      if (!consent) return this.sendError(res, 404, 'Not Found', 'Consent not found', pathname);
      if (!isAdmin && (!callerProfile || consent.patientProfileId !== callerProfile.id)) {
        return this.sendError(res, 403, 'Forbidden', 'Cannot withdraw another patient consent', pathname);
      }
      consent.status = 'WITHDRAWN';
      consent.withdrawnAtMs = this.nowMs();
      return this.sendJson(res, 200, consent);
    }

    // --- Medical Records ---
    if (pathname === '/api/v1/medical-records' && method === 'POST') {
      const b = parseJsonBody();
      const targetPatientId =
        typeof b.patientProfileId === 'string'
          ? b.patientProfileId
          : callerProfile?.id || '';
      if (isPatient && !isAdmin && (!callerProfile || targetPatientId !== callerProfile.id)) {
        return this.sendError(res, 403, 'Forbidden', 'Cannot create record for another patient', pathname);
      }
      if (!targetPatientId || !this.profilesById.has(targetPatientId)) {
        return this.sendError(res, 404, 'Not Found', 'Patient profile not found', pathname);
      }
      const record: MedicalRecordItem = {
        id: crypto.randomUUID(),
        patientProfileId: targetPatientId,
        title: String(b.title || 'Clinical Visit Note'),
        category: String(b.category || 'GENERAL_MEDICAL'),
        chiefComplaint: typeof b.chiefComplaint === 'string' ? b.chiefComplaint : null,
        clinicalNotes: typeof b.clinicalNotes === 'string' ? b.clinicalNotes : null,
        diagnosisDescription:
          Array.isArray(b.diagnoses) && b.diagnoses[0]?.description
            ? String(b.diagnoses[0].description)
            : null,
        createdByUserId: caller.id,
        createdAt: new Date(this.nowMs()).toISOString(),
        isDeleted: false,
      };
      this.medicalRecordsById.set(record.id, record);
      return this.sendJson(res, 201, record);
    }

    const delRecordMatch = pathname.match(/^\/api\/v1\/medical-records\/([^/]+)$/);
    if (delRecordMatch && method === 'DELETE') {
      const rec = this.medicalRecordsById.get(delRecordMatch[1]);
      if (rec) rec.isDeleted = true;
      return this.sendJson(res, 200, { deleted: true });
    }

    return this.sendError(res, 404, 'Not Found', `Route not found: ${method} ${pathname}`, pathname);
  }
}
