import { ContractDeploymentMode, QrScanContractServer } from './qr-scan-contract-server';
import {
  assertSafeOutboundUrl,
  assertSafeSyntheticPhone,
  getValidatedQrScanConfig,
  ValidatedQrScanConfig,
} from './qr-scan-env-guard';

export interface HttpResponse<T = any> {
  status: number;
  headers: Headers;
  rawText: string;
  rawBuffer: Buffer;
  body: any;
  data: T;
}

export class QrScanTransport {
  public readonly config: ValidatedQrScanConfig;
  private contractServer: QrScanContractServer | null = null;
  private apiBaseUrl = '';
  private rootUrl = '';

  constructor() {
    this.config = getValidatedQrScanConfig();
  }

  get isContractMode(): boolean {
    return this.config.mode === 'contract';
  }

  get currentApiBaseUrl(): string {
    return this.apiBaseUrl;
  }

  get currentRootUrl(): string {
    return this.rootUrl;
  }

  async init(): Promise<void> {
    if (this.config.mode === 'contract') {
      this.contractServer = new QrScanContractServer();
      const started = await this.contractServer.start();
      this.apiBaseUrl = started.apiBaseUrl;
      this.rootUrl = started.rootUrl;
    } else {
      this.apiBaseUrl = this.config.apiBaseUrl;
      const parsed = new URL(this.apiBaseUrl);
      this.rootUrl = this.config.publicFetchUrl || `${parsed.protocol}//${parsed.host}`;
    }
  }

  async close(): Promise<void> {
    if (this.contractServer) {
      await this.contractServer.stop();
      this.contractServer = null;
    }
  }

  private resolveApiUrl(pathOrUrl: string): string {
    if (/^https?:\/\//i.test(pathOrUrl)) {
      return pathOrUrl;
    }
    const cleanPath = pathOrUrl.startsWith('/') ? pathOrUrl : `/${pathOrUrl}`;
    if (cleanPath.startsWith('/api/') || cleanPath.startsWith('/__contract/')) {
      return `${this.rootUrl}${cleanPath}`;
    }
    return `${this.apiBaseUrl}${cleanPath}`;
  }

  public resolvePublicFetchUrl(qrUrlOrPath: string): string {
    if (/^https?:\/\//i.test(qrUrlOrPath)) {
      const parsed = new URL(qrUrlOrPath);
      if (this.isContractMode || this.config.publicFetchUrl || parsed.hostname === 'qr.vnvision.in') {
        return `${this.rootUrl}${parsed.pathname}${parsed.search}`;
      }
      return qrUrlOrPath;
    }
    const cleanPath = qrUrlOrPath.startsWith('/') ? qrUrlOrPath : `/${qrUrlOrPath}`;
    return `${this.rootUrl}${cleanPath}`;
  }

  async request<T = any>(
    method: string,
    pathOrUrl: string,
    options?: {
      token?: string;
      body?: unknown;
      rawBody?: BodyInit;
      headers?: Record<string, string>;
      signal?: AbortSignal;
    },
  ): Promise<HttpResponse<T>> {
    const targetUrl = this.resolveApiUrl(pathOrUrl);
    assertSafeOutboundUrl(targetUrl, 'API request URL');

    const headers: Record<string, string> = {
      Connection: 'close',
      ...(options?.headers || {}),
    };
    if (options?.token) {
      headers['Authorization'] = `Bearer ${options.token}`;
    }

    let fetchBody: BodyInit | undefined = options?.rawBody;
    if (options?.body !== undefined && fetchBody === undefined) {
      headers['Content-Type'] = 'application/json';
      fetchBody = JSON.stringify(options.body);
    }

    const res = await fetch(targetUrl, {
      method: method.toUpperCase(),
      headers,
      body: fetchBody,
      signal: options?.signal,
    });

    const arrBuf = await res.arrayBuffer();
    const rawBuffer = Buffer.from(arrBuf);
    const rawText = rawBuffer.toString('utf8');
    let parsed: any = null;
    try {
      parsed = rawText ? JSON.parse(rawText) : null;
    } catch {
      parsed = null;
    }

    const unwrapped =
      parsed && typeof parsed === 'object' && 'data' in parsed && 'success' in parsed
        ? parsed.data
        : parsed;

    return {
      status: res.status,
      headers: res.headers,
      rawText,
      rawBuffer,
      body: parsed,
      data: unwrapped as T,
    };
  }

  async fetchPublic(
    qrUrlOrPath: string,
    options?: { method?: string; headers?: Record<string, string> },
  ): Promise<HttpResponse> {
    const targetUrl = this.resolvePublicFetchUrl(qrUrlOrPath);
    assertSafeOutboundUrl(targetUrl, 'Public fetch URL');

    const res = await fetch(targetUrl, {
      method: (options?.method || 'GET').toUpperCase(),
      headers: {
        Connection: 'close',
        ...(options?.headers || {}),
      },
    });

    const arrBuf = await res.arrayBuffer();
    const rawBuffer = Buffer.from(arrBuf);
    const rawText = rawBuffer.toString('utf8');
    let parsed: any = null;
    try {
      parsed = rawText ? JSON.parse(rawText) : null;
    } catch {
      parsed = null;
    }
    const unwrapped =
      parsed && typeof parsed === 'object' && 'data' in parsed && 'success' in parsed
        ? parsed.data
        : parsed;

    return {
      status: res.status,
      headers: res.headers,
      rawText,
      rawBuffer,
      body: parsed,
      data: unwrapped,
    };
  }

  async resetRateLimits(): Promise<void> {
    const res = await this.request('POST', '/test-support/rate-limit/reset');
    if (res.status >= 400) {
      throw new Error(`Failed to reset rate limits (status=${res.status}): ${res.rawText}`);
    }
  }

  async requestAndVerifyOtp(
    phone: string,
    role?: 'PATIENT' | 'DOCTOR' | 'ADMIN',
  ): Promise<{ accessToken: string; refreshToken: string; user: any; doctorProfile?: any }> {
    assertSafeSyntheticPhone(phone);

    const reqBody: Record<string, unknown> = { phone };
    if (role) reqBody.role = role;

    const otpReq = await this.request<{ challengeId: string }>('POST', '/auth/otp/request', {
      body: reqBody,
    });
    if (otpReq.status >= 400 || !otpReq.data?.challengeId) {
      throw new Error(`OTP request failed for ${phone} (${otpReq.status}): ${otpReq.rawText}`);
    }

    const inbox = await this.request<{ otpCode: string }>(
      'GET',
      `/test-support/sms-inbox/latest?phone=${encodeURIComponent(phone)}`,
    );
    if (inbox.status >= 400 || !inbox.data?.otpCode) {
      throw new Error(`SMS inbox lookup failed for ${phone} (${inbox.status}): ${inbox.rawText}`);
    }

    const verifyBody: Record<string, unknown> = {
      challengeId: otpReq.data.challengeId,
      otpCode: inbox.data.otpCode,
      phone,
    };
    if (role) verifyBody.role = role;

    let verify = await this.request<{
      accessToken: string;
      refreshToken: string;
      user: any;
      doctorProfile?: any;
    }>('POST', '/auth/otp/verify', { body: verifyBody });

    if (verify.status === 429) {
      await this.resetRateLimits();
      verify = await this.request('POST', '/auth/otp/verify', { body: verifyBody });
    }
    if (verify.status >= 400 || !verify.data?.accessToken) {
      throw new Error(`OTP verify failed for ${phone} (${verify.status}): ${verify.rawText}`);
    }
    return verify.data;
  }

  async getAdminAccessToken(): Promise<string> {
    if (this.config.adminJwt) {
      return this.config.adminJwt;
    }
    if (!this.isContractMode) {
      const adminEmail = this.config.adminEmail || 'admin@careid.test';
      const adminPassword = this.config.adminPassword;
      if (adminPassword) {
        const res = await this.request<{ accessToken: string }>('POST', '/auth/password/login', {
          body: { identifier: adminEmail, password: adminPassword },
        });
        if (res.status < 400 && res.data?.accessToken) {
          return res.data.accessToken;
        }
      }
      // Fallback: seeded integration admin OTP login (read-only auth only, never mutated)
      const otpReq = await this.request<{ challengeId: string }>('POST', '/auth/otp/request', {
        body: { phone: '+16505550002' },
      });
      if (otpReq.status >= 400 || !otpReq.data?.challengeId) {
        throw new Error(`Admin login failed (${otpReq.status}): ${otpReq.rawText}`);
      }
      const inbox = await this.request<{ otpCode: string }>(
        'GET',
        '/test-support/sms-inbox/latest?phone=%2B16505550002',
      );
      const otpCode = inbox.data?.otpCode || '123456';
      const verify = await this.request<{ accessToken: string }>('POST', '/auth/otp/verify', {
        body: {
          challengeId: otpReq.data.challengeId,
          otpCode,
          phone: '+16505550002',
        },
      });
      if (verify.status >= 400 || !verify.data?.accessToken) {
        throw new Error(`Admin OTP verify failed (${verify.status}): ${verify.rawText}`);
      }
      return verify.data.accessToken;
    }

    const res = await this.request<{ accessToken: string }>('POST', '/auth/password/login', {
      body: { identifier: 'admin@careid.test', password: 'contract-admin-login' },
    });
    return res.data.accessToken;
  }

  async logout(accessToken: string, refreshToken: string): Promise<HttpResponse<any>> {
    return this.request('POST', '/auth/logout', {
      token: accessToken,
      body: { refreshToken },
    });
  }

  // --- QR Patient & Verification Endpoints ---
  async getMyQr(token: string): Promise<HttpResponse<any>> {
    return this.request('GET', '/qr/me', { token });
  }

  async ensureMyQr(token: string, body?: Record<string, unknown>): Promise<HttpResponse<any>> {
    return this.request('POST', '/qr/me/ensure', { token, body: body ?? {} });
  }

  async replaceMyQr(token: string): Promise<HttpResponse<any>> {
    return this.request('POST', '/qr/me/replace', { token });
  }

  async revokeMyQr(token: string): Promise<HttpResponse<any>> {
    return this.request('POST', '/qr/me/revoke', { token });
  }

  async getQrPreferences(token: string): Promise<HttpResponse<any>> {
    return this.request('GET', '/qr/preferences', { token });
  }

  async updateQrPreferences(token: string, body: Record<string, unknown>): Promise<HttpResponse<any>> {
    return this.request('PATCH', '/qr/preferences', { token, body });
  }

  async getMyAccessHistory(token: string): Promise<HttpResponse<any>> {
    return this.request('GET', '/qr/access-history', { token });
  }

  async getAdminAccessHistory(adminToken: string, patientProfileId: string): Promise<HttpResponse<any>> {
    return this.request('GET', `/qr/access-history/${patientProfileId}`, { token: adminToken });
  }

  async verifyQr(
    token: string | undefined,
    payload: { token: string; deviceInfo?: string; location?: string } & Record<string, unknown>,
    options?: { signal?: AbortSignal },
  ): Promise<HttpResponse<any>> {
    return this.request('POST', '/qr/verify', {
      token,
      body: payload,
      signal: options?.signal,
    });
  }

  // --- Doctor Clinical Endpoints ---
  async getDoctorPatientProfile(doctorToken: string, patientProfileId: string): Promise<HttpResponse<any>> {
    return this.request('GET', `/doctors/patients/${patientProfileId}`, { token: doctorToken });
  }

  async getDoctorPatientRecords(doctorToken: string, patientProfileId: string): Promise<HttpResponse<any>> {
    return this.request('GET', `/doctors/patients/${patientProfileId}/medical-records`, {
      token: doctorToken,
    });
  }

  async getDoctorPatientTimeline(doctorToken: string, patientProfileId: string): Promise<HttpResponse<any>> {
    return this.request('GET', `/doctors/patients/${patientProfileId}/medical-records/timeline`, {
      token: doctorToken,
    });
  }

  // --- Consent & Medical Record Endpoints ---
  async createConsent(
    token: string,
    dto: {
      patientId?: string;
      consentType?: string;
      purpose: string;
      authorizedDoctorId?: string;
      authorizedFacilityId?: string;
      accessScope?: string;
      expiresAt?: string;
    },
  ): Promise<HttpResponse<any>> {
    return this.request('POST', '/security/consents', { token, body: dto });
  }

  async withdrawConsent(token: string, consentId: string): Promise<HttpResponse<any>> {
    return this.request('POST', `/security/consents/${consentId}/withdraw`, { token, body: {} });
  }

  async createMedicalRecord(
    token: string,
    dto: {
      patientProfileId?: string;
      title: string;
      category?: string;
      chiefComplaint?: string;
      clinicalNotes?: string;
      diagnoses?: Array<{ code?: string; description: string; type?: string; status?: string }>;
    },
  ): Promise<HttpResponse<any>> {
    return this.request('POST', '/medical-records', { token, body: dto });
  }

  // --- Contract-mode hooks ---
  async setContractDeploymentMode(mode: ContractDeploymentMode): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', '/__contract/config', { body: { qrDeploymentMode: mode } });
  }

  async setContractUnavailable(unavailable: boolean): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', '/__contract/unavailable', { body: { unavailable } });
  }

  async advanceContractClockMs(advanceMs: number): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', '/__contract/clock', { body: { advanceMs } });
  }

  async resetContractClock(): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', '/__contract/clock', { body: { reset: true } });
  }

  async softDeleteContractQr(qrId: string): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', '/__contract/soft-delete-qr', { body: { qrId } });
  }

  async inspectContractStorage(): Promise<{
    qrCodes: Array<Record<string, any>>;
    scanLogs: Array<Record<string, any>>;
    logs: string[];
    outboundFetchAttempts: number;
  }> {
    if (!this.isContractMode) {
      throw new Error('inspectContractStorage is only available in contract mode');
    }
    const res = await this.request('GET', '/__contract/inspect-storage');
    return res.data;
  }
}
