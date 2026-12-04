import { ContractDeploymentMode, ContractReferenceServer } from './contract-reference-server';
import {
  assertSafeOutboundUrl,
  assertSafeSyntheticPhone,
  getValidatedE2eConfig,
  ValidatedE2eConfig,
} from './env-guard';
import { buildTestPngBuffer, SyntheticPatientSpec } from './fixtures';

export interface HttpResponse<T = any> {
  status: number;
  headers: Headers;
  rawText: string;
  rawBuffer: Buffer;
  body: any;
  data: T;
}

export interface PatientSession {
  accessToken: string;
  refreshToken: string;
  userId: string;
  profileId: string;
  careIdNumber: string;
  spec: SyntheticPatientSpec;
}

export class QrE2eTransport {
  public readonly config: ValidatedE2eConfig;
  private contractServer: ContractReferenceServer | null = null;
  private apiBaseUrl = '';
  private rootUrl = '';

  constructor() {
    this.config = getValidatedE2eConfig();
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
      this.contractServer = new ContractReferenceServer();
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
    if (cleanPath.startsWith('/api/')) {
      return `${this.rootUrl}${cleanPath}`;
    }
    return `${this.apiBaseUrl}${cleanPath}`;
  }

  /**
   * Maps logical QR URLs (e.g. http://192.168.10.110:3001/q/<tok> or https://qr.vnvision.in/q/<tok>)
   * to the active local test server or QR_E2E_PUBLIC_FETCH_URL without ever hitting qr.vnvision.in.
   */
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
    },
  ): Promise<HttpResponse<T>> {
    const targetUrl = this.resolveApiUrl(pathOrUrl);
    assertSafeOutboundUrl(targetUrl, 'API request URL');

    const headers: Record<string, string> = {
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
      headers: options?.headers,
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

  async authenticateSyntheticPatient(
    spec: SyntheticPatientSpec,
    options?: {
      withFullProfile?: boolean;
      withPhoto?: boolean;
      enableSharing?: boolean;
    },
  ): Promise<PatientSession> {
    assertSafeSyntheticPhone(spec.phone);

    const otpReq = await this.request<{ challengeId: string }>('POST', '/auth/otp/request', {
      body: { phone: spec.phone },
    });
    if (otpReq.status >= 400 || !otpReq.data?.challengeId) {
      throw new Error(`OTP request failed (${otpReq.status}): ${otpReq.rawText}`);
    }

    const inbox = await this.request<{ otpCode: string }>(
      'GET',
      `/test-support/sms-inbox/latest?phone=${encodeURIComponent(spec.phone)}`,
    );
    if (inbox.status >= 400 || !inbox.data?.otpCode) {
      throw new Error(`SMS inbox lookup failed (${inbox.status}): ${inbox.rawText}`);
    }

    let verify = await this.request<{
      accessToken: string;
      refreshToken: string;
      user: { id: string };
    }>('POST', '/auth/otp/verify', {
      body: {
        challengeId: otpReq.data.challengeId,
        otpCode: inbox.data.otpCode,
        phone: spec.phone,
      },
    });
    if (verify.status === 429) {
      await this.resetRateLimits();
      verify = await this.request('POST', '/auth/otp/verify', {
        body: {
          challengeId: otpReq.data.challengeId,
          otpCode: inbox.data.otpCode,
          phone: spec.phone,
        },
      });
    }
    if (verify.status >= 400 || !verify.data?.accessToken) {
      throw new Error(`OTP verify failed (${verify.status}): ${verify.rawText}`);
    }

    const accessToken = verify.data.accessToken;
    const refreshToken = verify.data.refreshToken;
    const userId = verify.data.user.id;

    const reg = await this.request<{ id: string; patientNumber: string }>(
      'POST',
      '/patients/register',
      { token: accessToken, body: {} },
    );
    if (reg.status >= 400 || !reg.data?.patientNumber) {
      throw new Error(`Patient register failed (${reg.status}): ${reg.rawText}`);
    }

    const profileId = reg.data.id;
    const careIdNumber = reg.data.patientNumber;

    if (options?.withFullProfile !== false) {
      const basicRes = await this.request('PATCH', '/patients/me/basic', {
        token: accessToken,
        body: {
          firstName: spec.firstName,
          lastName: spec.lastName,
          dateOfBirth: spec.dateOfBirth,
          gender: spec.gender,
          bloodGroup: spec.bloodGroup,
        },
      });
      if (basicRes.status >= 400) {
        throw new Error(`Update basic info failed (${basicRes.status}): ${basicRes.rawText}`);
      }

      const contactRes = await this.request('PATCH', '/patients/me/contact', {
        token: accessToken,
        body: { email: spec.email },
      });
      if (contactRes.status >= 400) {
        throw new Error(`Update contact failed (${contactRes.status}): ${contactRes.rawText}`);
      }

      const addrRes = await this.request('PATCH', '/patients/me/address', {
        token: accessToken,
        body: { currentAddress: spec.currentAddress },
      });
      if (addrRes.status >= 400) {
        throw new Error(`Update address failed (${addrRes.status}): ${addrRes.rawText}`);
      }
    }

    if (options?.withPhoto) {
      const photoRes = await this.uploadPatientPhoto(accessToken, buildTestPngBuffer());
      if (photoRes.status >= 400) {
        throw new Error(`Upload photo failed (${photoRes.status}): ${photoRes.rawText}`);
      }
    }

    if (options?.enableSharing) {
      const prefRes = await this.request('PATCH', '/qr/preferences', {
        token: accessToken,
        body: { qrSharingEnabled: true },
      });
      if (prefRes.status >= 400) {
        throw new Error(`Enable QR sharing failed (${prefRes.status}): ${prefRes.rawText}`);
      }
    }

    return {
      accessToken,
      refreshToken,
      userId,
      profileId,
      careIdNumber,
      spec,
    };
  }

  async uploadPatientPhoto(
    accessToken: string,
    fileBytes: Buffer,
    filename = 'avatar.png',
    mimeType = 'image/png',
  ): Promise<HttpResponse<{ photoUrl: string }>> {
    const boundary = `----CareIdBoundary${Date.now()}${Math.random().toString(16).slice(2)}`;
    const preamble = Buffer.from(
      `--${boundary}\r\nContent-Disposition: form-data; name="file"; filename="${filename}"\r\nContent-Type: ${mimeType}\r\n\r\n`,
      'utf8',
    );
    const epilogue = Buffer.from(`\r\n--${boundary}--\r\n`, 'utf8');
    const multipartBody = Buffer.concat([preamble, fileBytes, epilogue]);

    return this.request<{ photoUrl: string }>('POST', '/patients/me/photo', {
      token: accessToken,
      rawBody: multipartBody,
      headers: {
        'Content-Type': `multipart/form-data; boundary=${boundary}`,
      },
    });
  }

  async getAdminAccessToken(): Promise<string> {
    if (this.config.adminJwt) {
      return this.config.adminJwt;
    }
    if (!this.isContractMode) {
      const adminEmail = process.env.QR_E2E_ADMIN_EMAIL || 'admin@careid.test';
      const adminPassword = process.env.QR_E2E_ADMIN_PASSWORD;
      if (!adminPassword) {
        throw new Error('Live mode admin tests require QR_E2E_ADMIN_JWT or QR_E2E_ADMIN_PASSWORD');
      }
      const res = await this.request<{ accessToken: string }>('POST', '/auth/password/login', {
        body: { identifier: adminEmail, password: adminPassword },
      });
      if (res.status >= 400 || !res.data?.accessToken) {
        throw new Error(`Admin login failed (${res.status}): ${res.rawText}`);
      }
      return res.data.accessToken;
    }
    const res = await this.request<{ accessToken: string }>('POST', '/auth/password/login', {
      body: { identifier: 'admin@careid.test', password: 'contract-admin-login' },
    });
    return res.data.accessToken;
  }

  // --- Contract-mode test-control helpers ---
  async setContractDeploymentMode(mode: ContractDeploymentMode): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', `${this.rootUrl}/__contract/config`, {
      body: { qrDeploymentMode: mode },
    });
  }

  async setContractUnavailable(simulateUnavailable: boolean): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', `${this.rootUrl}/__contract/config`, {
      body: { simulateUnavailable },
    });
  }

  async advanceContractClockMs(advanceMs: number): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', `${this.rootUrl}/__contract/clock`, {
      body: { advanceMs },
    });
  }

  async resetContractClock(): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', `${this.rootUrl}/__contract/clock`, {
      body: { reset: true },
    });
  }

  async softDeleteContractQr(qrId: string): Promise<void> {
    if (!this.isContractMode) return;
    await this.request('POST', `${this.rootUrl}/__contract/soft-delete-qr`, {
      body: { qrId },
    });
  }

  async inspectContractStorage(): Promise<{
    qrCodes: Array<{
      id: string;
      patientProfileId: string;
      tokenHash: string;
      encryptedToken: string;
      tokenPreview: string;
      environment: string;
      status: string;
    }>;
    scanLogs: Array<Record<string, unknown>>;
    logs: string[];
  }> {
    if (!this.isContractMode) {
      throw new Error('inspectContractStorage is only available in contract mode');
    }
    const res = await this.request('GET', `${this.rootUrl}/__contract/inspect-storage`);
    return res.data;
  }
}
