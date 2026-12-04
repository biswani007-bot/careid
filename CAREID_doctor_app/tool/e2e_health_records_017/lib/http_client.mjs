import { normalizeApiEndpoint, normalizeBaseUrl } from './config.mjs';
import { sha256Hex } from './fixtures.mjs';

export function extractPaginatedList(envelopeOrPayload) {
  if (!envelopeOrPayload) {
    return { items: [], totalItems: 0, meta: {} };
  }

  // Standard NestJS unwrapped PaginatedResponseDto: { data: [...], meta: { totalItems, ... } }
  if (Array.isArray(envelopeOrPayload.data)) {
    const meta = envelopeOrPayload.meta || {};
    const totalItems =
      typeof meta.totalItems === 'number'
        ? meta.totalItems
        : typeof meta.total === 'number'
          ? meta.total
          : envelopeOrPayload.data.length;
    return { items: envelopeOrPayload.data, totalItems, meta };
  }

  // Exception endpoint /doctors/pets: { data: { data: [...], total, page, limit }, meta: { timestamp } }
  if (envelopeOrPayload.data && Array.isArray(envelopeOrPayload.data.data)) {
    const nested = envelopeOrPayload.data;
    const totalItems =
      typeof nested.total === 'number' ? nested.total : nested.data.length;
    return {
      items: nested.data,
      totalItems,
      meta: { ...envelopeOrPayload.meta, ...nested },
    };
  }

  // Raw array fallback
  if (Array.isArray(envelopeOrPayload)) {
    return { items: envelopeOrPayload, totalItems: envelopeOrPayload.length, meta: {} };
  }

  return { items: [], totalItems: 0, meta: envelopeOrPayload.meta || {} };
}

export class HttpClient {
  constructor({ baseUrl, fetchImpl = globalThis.fetch, timeoutMs = 15000 } = {}) {
    if (typeof fetchImpl !== 'function') {
      throw new TypeError('HttpClient requires a fetch implementation');
    }
    this.baseUrl = normalizeBaseUrl(baseUrl);
    this.fetchImpl = fetchImpl;
    this.timeoutMs = timeoutMs;
    this.sessionCache = new Map();
    this.otpVerifyCallCount = 0;
  }

  buildUrl(pathOrUrl, query) {
    const baseJoined = normalizeApiEndpoint(this.baseUrl, pathOrUrl);
    if (!query || Object.keys(query).length === 0) {
      return baseJoined;
    }
    const u = new URL(baseJoined);
    for (const [k, v] of Object.entries(query)) {
      if (v !== undefined && v !== null && v !== '') {
        u.searchParams.set(k, String(v));
      }
    }
    return u.toString();
  }

  async _fetchWithTimeout(url, init) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), this.timeoutMs);
    try {
      return await this.fetchImpl(url, { ...init, signal: controller.signal });
    } finally {
      clearTimeout(timer);
    }
  }

  async requestJson(method, pathOrUrl, { token, body, headers = {}, query } = {}) {
    const url = this.buildUrl(pathOrUrl, query);
    const reqHeaders = {
      Accept: 'application/json',
      ...headers,
    };
    if (token) {
      reqHeaders.Authorization = `Bearer ${token}`;
    }
    let serializedBody;
    if (body !== undefined) {
      reqHeaders['Content-Type'] = 'application/json';
      serializedBody = JSON.stringify(body);
    }

    const res = await this._fetchWithTimeout(url, {
      method,
      headers: reqHeaders,
      body: serializedBody,
    });

    const text = await res.text();
    let raw = null;
    try {
      raw = text ? JSON.parse(text) : null;
    } catch {
      raw = { rawText: text };
    }

    const isEnvelope = raw && typeof raw === 'object' && ('success' in raw || 'data' in raw);
    return {
      status: res.status,
      ok: res.ok,
      url,
      headers: res.headers,
      raw,
      data: isEnvelope && 'data' in raw ? raw.data : raw,
      meta: isEnvelope && raw.meta ? raw.meta : undefined,
      message: raw?.message,
      error: raw?.error,
    };
  }

  async uploadMultipart(
    pathOrUrl,
    { token, fields = {}, fileBuffer, fileName = 'document.pdf', mimeType = 'application/pdf', fieldName = 'file' } = {},
  ) {
    const url = this.buildUrl(pathOrUrl);
    const form = new FormData();
    for (const [k, v] of Object.entries(fields)) {
      if (v !== undefined && v !== null) {
        form.append(k, String(v));
      }
    }
    if (fileBuffer !== undefined && fileBuffer !== null) {
      const blob = new Blob([fileBuffer], { type: mimeType });
      form.append(fieldName, blob, fileName);
    }

    const reqHeaders = { Accept: 'application/json' };
    if (token) {
      reqHeaders.Authorization = `Bearer ${token}`;
    }

    const res = await this._fetchWithTimeout(url, {
      method: 'POST',
      headers: reqHeaders,
      body: form,
    });

    const text = await res.text();
    let raw = null;
    try {
      raw = text ? JSON.parse(text) : null;
    } catch {
      raw = { rawText: text };
    }

    const isEnvelope = raw && typeof raw === 'object' && ('success' in raw || 'data' in raw);
    return {
      status: res.status,
      ok: res.ok,
      url,
      headers: res.headers,
      raw,
      data: isEnvelope && 'data' in raw ? raw.data : raw,
      meta: isEnvelope && raw.meta ? raw.meta : undefined,
      message: raw?.message,
      error: raw?.error,
    };
  }

  async getBytes(pathOrUrl, { token, headers = {}, query } = {}) {
    const url = this.buildUrl(pathOrUrl, query);
    const reqHeaders = { ...headers };
    if (token) {
      reqHeaders.Authorization = `Bearer ${token}`;
    }

    const res = await this._fetchWithTimeout(url, {
      method: 'GET',
      headers: reqHeaders,
    });

    const arrBuf = await res.arrayBuffer();
    const bytes = Buffer.from(arrBuf);
    return {
      status: res.status,
      ok: res.ok,
      url,
      headers: res.headers,
      bytes,
      byteLength: bytes.length,
      sha256: sha256Hex(bytes),
    };
  }

  /**
   * Authenticates a persona once per harness run via OTP request -> OTP verify
   * (respecting 10/min/IP limit) and resolves `patientProfileId` via GET /patients/me
   * for patient personas.
   */
  async authenticatePersona(persona, { forceRefresh = false } = {}) {
    if (!forceRefresh && this.sessionCache.has(persona.key)) {
      return this.sessionCache.get(persona.key);
    }

    const reqBody = persona.role === 'DOCTOR'
      ? { phone: persona.phone, role: 'DOCTOR' }
      : { phone: persona.phone };

    const otpReq = await this.requestJson('POST', '/auth/otp/request', { body: reqBody });
    if (!otpReq.ok || !otpReq.data?.challengeId) {
      throw new Error(
        `OTP request failed for ${persona.key}: HTTP ${otpReq.status} (${otpReq.message || 'no challengeId'})`,
      );
    }

    const verifyBody = {
      challengeId: otpReq.data.challengeId,
      otpCode: persona.otp || '123456',
      phone: persona.phone,
      ...(persona.role === 'DOCTOR' ? { role: 'DOCTOR' } : {}),
    };

    this.otpVerifyCallCount += 1;
    const otpVerify = await this.requestJson('POST', '/auth/otp/verify', { body: verifyBody });
    if (!otpVerify.ok || !otpVerify.data?.accessToken) {
      throw new Error(
        `OTP verify failed for ${persona.key}: HTTP ${otpVerify.status} (${otpVerify.message || 'no accessToken'})`,
      );
    }

    const accessToken = otpVerify.data.accessToken;
    const refreshToken = otpVerify.data.refreshToken;
    const userId = otpVerify.data.user?.id || null;
    const roles = otpVerify.data.roles || otpVerify.data.user?.roles || [];
    const doctorProfileId = otpVerify.data.doctorProfile?.id || null;

    let patientProfileId = otpVerify.data.patientProfile?.id || null;
    if (persona.role !== 'DOCTOR' && !patientProfileId) {
      const meRes = await this.requestJson('GET', '/patients/me', { token: accessToken });
      if (!meRes.ok || !meRes.data?.id) {
        throw new Error(
          `GET /patients/me failed for ${persona.key}: HTTP ${meRes.status}`,
        );
      }
      patientProfileId = meRes.data.id;
    }

    const session = {
      key: persona.key,
      role: persona.role,
      accessToken,
      refreshToken,
      userId,
      patientProfileId,
      doctorProfileId,
      roles,
    };
    this.sessionCache.set(persona.key, session);
    return session;
  }
}
