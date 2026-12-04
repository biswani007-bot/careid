import { ContractReferenceServer } from './contract-reference-server';
import {
  assertSafeOutboundUrl,
  assertSafeSyntheticPhone,
  getValidatedApptE2eConfig,
  ValidatedApptE2eConfig,
} from './env-guard';

export interface HttpResponse<T = any> {
  status: number;
  headers: Headers;
  rawText: string;
  rawBuffer: Buffer;
  body: any;
  data: T;
}

export class ApptE2eTransport {
  public readonly config: ValidatedApptE2eConfig;
  private contractServer: ContractReferenceServer | null = null;
  private apiBaseUrl = '';
  private rootUrl = '';

  constructor() {
    this.config = getValidatedApptE2eConfig();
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
      this.rootUrl = `${parsed.protocol}//${parsed.host}`;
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
    if (cleanPath.startsWith('/__contract/')) {
      return `${this.rootUrl}${cleanPath}`;
    }
    return `${this.apiBaseUrl}${cleanPath}`;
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

  async uploadPatientPhoto(
    accessToken: string,
    fileBytes: Buffer,
    filename = 'e2e_patient_avatar.png',
    mimeType = 'image/png',
  ): Promise<HttpResponse<{ photoUrl: string }>> {
    const boundary = `----CareIdApptE2e${Date.now()}${Math.random().toString(16).slice(2)}`;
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

  async uploadAttachment(
    accessToken: string,
    patientProfileId: string,
    fileBytes: Buffer,
    filename = 'e2e_attachment.pdf',
    mimeType = 'application/pdf',
    category = 'REFERRAL_ATTACHMENT',
    recordId?: string,
  ): Promise<
    HttpResponse<{ id: string; fileName: string; originalName?: string; url?: string; storageUrl?: string }>
  > {
    const boundary = `----CareIdAttE2e${Date.now()}${Math.random().toString(16).slice(2)}`;
    const fieldsPart = Buffer.from(
      `--${boundary}\r\nContent-Disposition: form-data; name="patientProfileId"\r\n\r\n${patientProfileId}\r\n` +
        `--${boundary}\r\nContent-Disposition: form-data; name="category"\r\n\r\n${category}\r\n` +
        `--${boundary}\r\nContent-Disposition: form-data; name="file"; filename="${filename}"\r\nContent-Type: ${mimeType}\r\n\r\n`,
      'utf8',
    );
    const epilogue = Buffer.from(`\r\n--${boundary}--\r\n`, 'utf8');
    const multipartBody = Buffer.concat([fieldsPart, fileBytes, epilogue]);

    const targetPath = recordId ? `/medical-records/${recordId}/attachments` : '/attachments';
    return this.request<{
      id: string;
      fileName: string;
      originalName?: string;
      url?: string;
      storageUrl?: string;
    }>(
      'POST',
      targetPath,
      {
        token: accessToken,
        rawBody: multipartBody,
        headers: {
          'Content-Type': `multipart/form-data; boundary=${boundary}`,
        },
      },
    );
  }

  // --- Contract-mode deterministic fixture helpers ---
  async contractSeedLegacyAppointment(payload: {
    patientProfileId: string;
    doctorProfileId: string;
    appointmentDate: string;
    startTime: string;
  }): Promise<{ id: string; appointmentNumber: string }> {
    if (!this.isContractMode) {
      throw new Error('contractSeedLegacyAppointment is only available in contract mode');
    }
    const res = await this.request<{ id: string; appointmentNumber: string }>(
      'POST',
      '/__contract/seed-legacy-appointment',
      { body: payload },
    );
    if (res.status >= 400) {
      throw new Error(`Failed to seed legacy appointment (${res.status}): ${res.rawText}`);
    }
    return res.data;
  }

  async contractSeedReferralWithoutDoctor(payload: {
    patientId: string;
    receivingDoctorId: string;
    receivingFacilityId: string;
    reasonForReferral: string;
  }): Promise<{ id: string; referralNumber: string }> {
    if (!this.isContractMode) {
      throw new Error('contractSeedReferralWithoutDoctor is only available in contract mode');
    }
    const res = await this.request<{ id: string; referralNumber: string }>(
      'POST',
      '/__contract/seed-referral-no-doctor',
      { body: payload },
    );
    if (res.status >= 400) {
      throw new Error(`Failed to seed referral without doctor (${res.status}): ${res.rawText}`);
    }
    return res.data;
  }

  async contractExpireConsent(consentId: string): Promise<void> {
    if (!this.isContractMode) return;
    const res = await this.request('POST', '/__contract/expire-consent', {
      body: { consentId },
    });
    if (res.status >= 400) {
      throw new Error(`Failed to expire consent (${res.status}): ${res.rawText}`);
    }
  }

  async contractSetAppointmentPolicy(policy: {
    minNoticeHoursCancel?: number;
    maxReschedulesAllowed?: number;
  }): Promise<void> {
    if (!this.isContractMode) return;
    const res = await this.request('POST', '/__contract/policy', { body: policy });
    if (res.status >= 400) {
      throw new Error(`Failed to set contract policy (${res.status}): ${res.rawText}`);
    }
  }
}
