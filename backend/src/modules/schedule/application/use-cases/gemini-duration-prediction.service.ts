import { createHash } from 'node:crypto';
import { Injectable, Logger, Optional } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';

export type PredictionSourceMode =
  | 'DETERMINISTIC_BASELINE'
  | 'EMPIRICAL_STATISTICS'
  | 'GEMINI';

export interface HistoricalDurationSample {
  visitCategory: string;
  consultationType: string;
  isFollowUp: boolean;
  observedDurationMinutes: number;
  observedAtMs: number;
}

export interface HistoricalDurationStats {
  sampleCount: number;
  outliersDropped: number;
  medianDurationMinutes: number | null;
  p20DurationMinutes: number | null;
  p80DurationMinutes: number | null;
}

export interface GeminiPredictionResult {
  predictedDurationMinutes: number;
  confidenceRangeMinutes: { lower: number; upper: number };
  predictionSource: PredictionSourceMode;
  modelVersion: string;
  sampleCount: number;
  lifecycleStatus:
    | 'GEMINI_ACTIVE'
    | 'GEMINI_READY_AWAITING_VALIDATION_DATA'
    | 'EMPIRICAL_ACTIVE'
    | 'BASELINE_ACTIVE_FALLBACK';
  cacheHit: boolean;
  evaluatedAt: string;
}

export interface EvaluationOutcome {
  scopeKey: string;
  sampleCount: number;
  trainCount: number;
  testCount: number;
  baselineMae: number | null;
  empiricalMae: number | null;
  geminiMae: number | null;
  baselineMedAe: number | null;
  geminiMedAe: number | null;
  intervalCoverage: number | null;
  invalidResponseRate: number;
  timeoutRate: number;
  apiFailureRate: number;
  gatePassed: boolean;
  activatedMode: PredictionSourceMode;
  lifecycleStatus: string;
  reason: string;
  evaluatedAt: string;
}

const DEFAULT_CATEGORY_DURATION: Record<string, number> = {
  GENERAL: 12,
  FOLLOW_UP: 8,
  COMPLEX: 20,
};

const ALLOWED_RESPONSE_KEYS = new Set([
  'predictedDurationMinutes',
  'confidenceRangeMinutes',
  'rationale',
]);

@Injectable()
export class GeminiDurationPredictionService {
  private readonly logger = new Logger(GeminiDurationPredictionService.name);
  private readonly minEmpiricalSamples = Number(process.env.SMARTQUEUE_MIN_EMPIRICAL_SAMPLES || 15);
  private readonly minGeminiEvalSamples = Number(process.env.SMARTQUEUE_MIN_GEMINI_SAMPLES || 30);
  private readonly promotionMaeDelta = Number(process.env.SMARTQUEUE_GEMINI_MAE_DELTA || 0.5);
  private readonly timeoutMs = Number(process.env.GEMINI_QUEUE_TIMEOUT_MS || 3000);
  private readonly maxRetries = 1;
  private readonly cacheTtlMs = 5 * 60 * 1000;

  private consecutiveFailures = 0;
  private circuitOpenUntilMs = 0;
  private readonly cache = new Map<string, { expiresAt: number; result: GeminiPredictionResult }>();
  private readonly scopeMode = new Map<string, PredictionSourceMode>();
  private readonly scopeLastEval = new Map<string, EvaluationOutcome>();
  private readonly scopeRollingErrors = new Map<string, number[]>();
  private readonly windowRequestCount = new Map<string, number>();

  private metrics = {
    totalRequests: 0,
    cacheHits: 0,
    geminiApiCalls: 0,
    apiFailures: 0,
    timeouts: 0,
    invalidResponses: 0,
    rateLimitHits: 0,
    fallbackCount: 0,
    activations: 0,
    rollbacks: 0,
  };

  constructor(@Optional() private readonly db?: DatabaseService) {}

  private getConfiguredModel(): string {
    return (process.env.GEMINI_MODEL || 'gemini-2.0-flash').trim();
  }

  private hasApiKey(): boolean {
    return Boolean(process.env.GEMINI_API_KEY?.trim());
  }

  private buildScopeKey(doctorProfileId: string, visitCategory: string): string {
    const docHash = createHash('sha256').update(`careid-doc:${doctorProfileId}`).digest('hex').slice(0, 16);
    const cat = (visitCategory || 'GENERAL').trim().toUpperCase();
    return `${docHash}:${cat}`;
  }

  /** Filters negative, non-finite, out-of-range (<1 or >180m), and IQR outliers. */
  computeStats(rawDurations: number[]): HistoricalDurationStats {
    const bounded = rawDurations.filter((v) => typeof v === 'number' && Number.isFinite(v) && v >= 1 && v <= 180);
    let dropped = rawDurations.length - bounded.length;
    if (bounded.length === 0) {
      return {
        sampleCount: 0,
        outliersDropped: dropped,
        medianDurationMinutes: null,
        p20DurationMinutes: null,
        p80DurationMinutes: null,
      };
    }

    const sorted = [...bounded].sort((a, b) => a - b);
    let cleaned = sorted;
    if (sorted.length >= 4) {
      const q1 = this.percentile(sorted, 25);
      const q3 = this.percentile(sorted, 75);
      const iqr = q3 - q1;
      if (iqr > 0) {
        const low = Math.max(1, q1 - 1.5 * iqr);
        const high = Math.min(180, q3 + 1.5 * iqr);
        cleaned = sorted.filter((v) => v >= low && v <= high);
        dropped += sorted.length - cleaned.length;
      }
    }

    if (cleaned.length === 0) {
      return {
        sampleCount: 0,
        outliersDropped: dropped,
        medianDurationMinutes: null,
        p20DurationMinutes: null,
        p80DurationMinutes: null,
      };
    }

    return {
      sampleCount: cleaned.length,
      outliersDropped: dropped,
      medianDurationMinutes: Math.round(this.percentile(cleaned, 50) * 10) / 10,
      p20DurationMinutes: Math.round(this.percentile(cleaned, 20) * 10) / 10,
      p80DurationMinutes: Math.round(this.percentile(cleaned, 80) * 10) / 10,
    };
  }

  private percentile(sorted: number[], p: number): number {
    if (sorted.length === 1) return sorted[0];
    const idx = (p / 100) * (sorted.length - 1);
    const lo = Math.floor(idx);
    const hi = Math.ceil(idx);
    if (lo === hi) return sorted[lo];
    return sorted[lo] + (sorted[hi] - sorted[lo]) * (idx - lo);
  }

  async fetchHistoricalSamples(doctorProfileId: string, visitCategory: string): Promise<HistoricalDurationSample[]> {
    if (!this.db) return [];
    const cat = (visitCategory || 'GENERAL').trim().toUpperCase();
    const rows = await this.db.appointment.findMany({
      where: {
        doctorProfileId,
        isDeleted: false,
        status: 'COMPLETED',
        visitCategory: cat,
        consultationStartAt: { not: null },
        consultationEndAt: { not: null },
      },
      select: {
        visitCategory: true,
        type: true,
        consultationStartAt: true,
        consultationEndAt: true,
      },
      orderBy: { consultationEndAt: 'asc' },
      take: 300,
    });

    const out: HistoricalDurationSample[] = [];
    for (const r of rows) {
      if (!r.consultationStartAt || !r.consultationEndAt) continue;
      const diffMin = (r.consultationEndAt.getTime() - r.consultationStartAt.getTime()) / 60_000;
      if (!Number.isFinite(diffMin) || diffMin < 1 || diffMin > 180) continue;
      out.push({
        visitCategory: (r.visitCategory || 'GENERAL').toUpperCase(),
        consultationType: (r.type || 'IN_PERSON').toUpperCase(),
        isFollowUp: (r.visitCategory || '').toUpperCase() === 'FOLLOW_UP',
        observedDurationMinutes: diffMin,
        observedAtMs: r.consultationEndAt.getTime(),
      });
    }
    return out;
  }

  private baselineResult(
    visitCategory: string,
    isFollowUp: boolean,
    recentDelayMinutes: number,
    sampleCount: number,
    lifecycleStatus: GeminiPredictionResult['lifecycleStatus'],
  ): GeminiPredictionResult {
    const cat = (visitCategory || 'GENERAL').trim().toUpperCase();
    const base =
      isFollowUp && cat === 'GENERAL'
        ? DEFAULT_CATEGORY_DURATION.FOLLOW_UP
        : DEFAULT_CATEGORY_DURATION[cat] ?? 12;
    const adjusted = Math.max(5, Math.min(60, base + (recentDelayMinutes >= 20 ? 2 : 0)));
    return {
      predictedDurationMinutes: adjusted,
      confidenceRangeMinutes: {
        lower: Math.max(3, Math.floor(adjusted * 0.75)),
        upper: Math.max(adjusted + 2, Math.ceil(adjusted * 1.4)),
      },
      predictionSource: 'DETERMINISTIC_BASELINE',
      modelVersion: 'deterministic-baseline-v1',
      sampleCount,
      lifecycleStatus,
      cacheHit: false,
      evaluatedAt: new Date().toISOString(),
    };
  }

  private empiricalResult(stats: HistoricalDurationStats): GeminiPredictionResult {
    const predicted = Math.max(5, Math.min(120, Math.round(stats.medianDurationMinutes ?? 12)));
    const lower = Math.max(3, Math.min(predicted, Math.floor(stats.p20DurationMinutes ?? predicted * 0.75)));
    const upper = Math.max(predicted + 1, Math.min(180, Math.ceil(stats.p80DurationMinutes ?? predicted * 1.35)));
    return {
      predictedDurationMinutes: predicted,
      confidenceRangeMinutes: { lower, upper },
      predictionSource: 'EMPIRICAL_STATISTICS',
      modelVersion: 'empirical-stats-v1',
      sampleCount: stats.sampleCount,
      lifecycleStatus: 'EMPIRICAL_ACTIVE',
      cacheHit: false,
      evaluatedAt: new Date().toISOString(),
    };
  }

  /** Strict schema validation of untrusted Gemini JSON output. */
  validateGeminiPayload(raw: unknown): { predictedDurationMinutes: number; lower: number; upper: number } | null {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
    const obj = raw as Record<string, unknown>;
    for (const k of Object.keys(obj)) {
      if (!ALLOWED_RESPONSE_KEYS.has(k)) return null;
    }
    const pred = obj.predictedDurationMinutes;
    const range = obj.confidenceRangeMinutes;
    if (typeof pred !== 'number' || !Number.isFinite(pred) || pred < 1 || pred > 180) return null;
    if (!range || typeof range !== 'object' || Array.isArray(range)) return null;
    const r = range as Record<string, unknown>;
    if (
      typeof r.lower !== 'number' ||
      typeof r.upper !== 'number' ||
      !Number.isFinite(r.lower) ||
      !Number.isFinite(r.upper) ||
      r.lower < 1 ||
      r.upper > 180 ||
      r.lower > r.upper
    ) {
      return null;
    }
    return {
      predictedDurationMinutes: Math.max(5, Math.min(180, Math.round(pred))),
      lower: Math.max(3, Math.floor(r.lower)),
      upper: Math.max(Math.round(pred), Math.ceil(r.upper)),
    };
  }

  /** Calls existing Gemini API with strictly zero-PHI aggregated stats. */
  async callGeminiDurationEstimate(input: {
    visitCategory: string;
    consultationType: string;
    stats: HistoricalDurationStats;
    recentDelayMinutes: number;
    windowKey?: string;
  }): Promise<{ ok: true; data: { predictedDurationMinutes: number; lower: number; upper: number } } | { ok: false; reason: 'NO_KEY' | 'CIRCUIT_OPEN' | 'RATE_LIMITED' | 'TIMEOUT' | 'API_ERROR' | 'INVALID_JSON' }> {
    const apiKey = process.env.GEMINI_API_KEY?.trim();
    if (!apiKey) return { ok: false, reason: 'NO_KEY' };
    if (Date.now() < this.circuitOpenUntilMs) return { ok: false, reason: 'CIRCUIT_OPEN' };

    if (input.windowKey) {
      const count = this.windowRequestCount.get(input.windowKey) ?? 0;
      if (count >= 20) {
        this.metrics.rateLimitHits++;
        return { ok: false, reason: 'RATE_LIMITED' };
      }
      this.windowRequestCount.set(input.windowKey, count + 1);
    }

    const model = this.getConfiguredModel();
    const prompt = [
      'You are a healthcare operational scheduling estimator.',
      'Return ONLY a valid JSON object with EXACT keys: "predictedDurationMinutes" (number 5..180) and "confidenceRangeMinutes" (object with "lower" and "upper" numbers).',
      'Do not include any extra keys, markdown, diagnoses, or clinical advice.',
      'Aggregated operational stats (no PHI): ' +
        JSON.stringify({
          consultationCategory: input.visitCategory.toUpperCase(),
          consultationType: input.consultationType.toUpperCase(),
          historicalStatistics: {
            sampleCount: input.stats.sampleCount,
            medianDurationMinutes: input.stats.medianDurationMinutes,
            p20DurationMinutes: input.stats.p20DurationMinutes,
            p80DurationMinutes: input.stats.p80DurationMinutes,
          },
          recentAverageDelayMinutes: Math.max(0, Math.min(240, input.recentDelayMinutes)),
        }),
    ].join('\n');

    for (let attempt = 0; attempt <= this.maxRetries; attempt++) {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), this.timeoutMs);
      this.metrics.geminiApiCalls++;
      try {
        const res = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`,
          {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            signal: controller.signal,
            body: JSON.stringify({
              contents: [{ parts: [{ text: prompt }] }],
              generationConfig: { responseMimeType: 'application/json', maxOutputTokens: 120 },
            }),
          },
        );
        clearTimeout(timer);

        if (res.status === 429) {
          this.metrics.rateLimitHits++;
          return { ok: false, reason: 'RATE_LIMITED' };
        }
        if (!res.ok) {
          throw new Error(`HTTP_${res.status}`);
        }
        const body: any = await res.json();
        const rawText = body?.candidates?.[0]?.content?.parts?.[0]?.text;
        if (typeof rawText !== 'string') {
          this.metrics.invalidResponses++;
          return { ok: false, reason: 'INVALID_JSON' };
        }
        let parsed: unknown;
        try {
          parsed = JSON.parse(rawText);
        } catch {
          this.metrics.invalidResponses++;
          return { ok: false, reason: 'INVALID_JSON' };
        }
        const validated = this.validateGeminiPayload(parsed);
        if (!validated) {
          this.metrics.invalidResponses++;
          return { ok: false, reason: 'INVALID_JSON' };
        }
        this.consecutiveFailures = 0;
        return { ok: true, data: validated };
      } catch (err: any) {
        clearTimeout(timer);
        if (err?.name === 'AbortError') {
          this.metrics.timeouts++;
          if (attempt === this.maxRetries) {
            this.recordFailure();
            return { ok: false, reason: 'TIMEOUT' };
          }
        } else {
          this.metrics.apiFailures++;
          if (attempt === this.maxRetries) {
            this.recordFailure();
            return { ok: false, reason: 'API_ERROR' };
          }
        }
      }
    }
    return { ok: false, reason: 'API_ERROR' };
  }

  private recordFailure(): void {
    this.consecutiveFailures++;
    if (this.consecutiveFailures >= 3) {
      this.circuitOpenUntilMs = Date.now() + 30_000;
      this.logger.warn(`Gemini duration circuit opened for 30s after ${this.consecutiveFailures} failures`);
    }
  }

  async predictDuration(input: {
    doctorProfileId: string;
    visitCategory?: string;
    consultationType?: string;
    isFollowUp?: boolean;
    recentDelayMinutes?: number;
    windowKey?: string;
    samplesOverride?: HistoricalDurationSample[];
  }): Promise<GeminiPredictionResult> {
    this.metrics.totalRequests++;
    const category = (input.visitCategory || 'GENERAL').trim().toUpperCase();
    const consultType = (input.consultationType || 'IN_PERSON').trim().toUpperCase();
    const delay = Math.max(0, Math.min(240, input.recentDelayMinutes ?? 0));
    const scopeKey = this.buildScopeKey(input.doctorProfileId, category);

    const samples =
      input.samplesOverride ?? (await this.fetchHistoricalSamples(input.doctorProfileId, category));
    const stats = this.computeStats(samples.map((s) => s.observedDurationMinutes));

    // Cache key avoids duplicate Gemini API calls across UI refreshes
    const cacheKey = `${scopeKey}:${consultType}:${stats.sampleCount}:${stats.medianDurationMinutes ?? 'none'}:${Math.floor(delay / 5)}`;
    const cached = this.cache.get(cacheKey);
    if (cached && cached.expiresAt > Date.now()) {
      this.metrics.cacheHits++;
      return { ...cached.result, cacheHit: true };
    }

    let result: GeminiPredictionResult;
    if (stats.sampleCount < this.minEmpiricalSamples) {
      result = this.baselineResult(
        category,
        Boolean(input.isFollowUp),
        delay,
        stats.sampleCount,
        'GEMINI_READY_AWAITING_VALIDATION_DATA',
      );
    } else if (this.scopeMode.get(scopeKey) !== 'GEMINI') {
      result = this.empiricalResult(stats);
    } else {
      const geminiRes = await this.callGeminiDurationEstimate({
        visitCategory: category,
        consultationType: consultType,
        stats,
        recentDelayMinutes: delay,
        windowKey: input.windowKey,
      });
      if (geminiRes.ok) {
        result = {
          predictedDurationMinutes: geminiRes.data.predictedDurationMinutes,
          confidenceRangeMinutes: { lower: geminiRes.data.lower, upper: geminiRes.data.upper },
          predictionSource: 'GEMINI',
          modelVersion: this.getConfiguredModel(),
          sampleCount: stats.sampleCount,
          lifecycleStatus: 'GEMINI_ACTIVE',
          cacheHit: false,
          evaluatedAt: new Date().toISOString(),
        };
      } else {
        this.metrics.fallbackCount++;
        result = this.empiricalResult(stats);
      }
    }

    this.cache.set(cacheKey, { expiresAt: Date.now() + this.cacheTtlMs, result });
    return result;
  }

  /**
   * Chronological 80/20 evaluation & automatic activation gate.
   * Never leaks future observations into historical stats supplied to Gemini.
   */
  async evaluateAndUpdateMode(params: {
    doctorProfileId: string;
    visitCategory: string;
    samplesOverride?: HistoricalDurationSample[];
  }): Promise<EvaluationOutcome> {
    const category = (params.visitCategory || 'GENERAL').trim().toUpperCase();
    const scopeKey = this.buildScopeKey(params.doctorProfileId, category);
    const samples = (
      params.samplesOverride ?? (await this.fetchHistoricalSamples(params.doctorProfileId, category))
    )
      .filter((s) => Number.isFinite(s.observedDurationMinutes) && s.observedDurationMinutes >= 1 && s.observedDurationMinutes <= 180)
      .sort((a, b) => a.observedAtMs - b.observedAtMs);

    if (samples.length < this.minGeminiEvalSamples) {
      const mode: PredictionSourceMode =
        samples.length >= this.minEmpiricalSamples ? 'EMPIRICAL_STATISTICS' : 'DETERMINISTIC_BASELINE';
      this.scopeMode.set(scopeKey, mode);
      const outcome: EvaluationOutcome = {
        scopeKey,
        sampleCount: samples.length,
        trainCount: 0,
        testCount: 0,
        baselineMae: null,
        empiricalMae: null,
        geminiMae: null,
        baselineMedAe: null,
        geminiMedAe: null,
        intervalCoverage: null,
        invalidResponseRate: 0,
        timeoutRate: 0,
        apiFailureRate: 0,
        gatePassed: false,
        activatedMode: mode,
        lifecycleStatus: 'GEMINI_READY_AWAITING_VALIDATION_DATA',
        reason: `Only ${samples.length} valid samples; minimum ${this.minGeminiEvalSamples} required for Gemini chronological evaluation.`,
        evaluatedAt: new Date().toISOString(),
      };
      this.scopeLastEval.set(scopeKey, outcome);
      return outcome;
    }

    const splitIdx = Math.floor(samples.length * 0.8);
    const train = samples.slice(0, splitIdx);
    const test = samples.slice(splitIdx);
    const trainStats = this.computeStats(train.map((s) => s.observedDurationMinutes));
    const basePred = DEFAULT_CATEGORY_DURATION[category] ?? 12;
    const empPred = Math.round(trainStats.medianDurationMinutes ?? basePred);

    const baseErrors = test.map((t) => Math.abs(t.observedDurationMinutes - basePred));
    const empErrors = test.map((t) => Math.abs(t.observedDurationMinutes - empPred));
    const geminiErrors: number[] = [];
    let covered = 0;
    let invalid = 0;
    let timeouts = 0;
    let apiFails = 0;

    for (const item of test) {
      const g = await this.callGeminiDurationEstimate({
        visitCategory: item.visitCategory,
        consultationType: item.consultationType,
        stats: trainStats,
        recentDelayMinutes: 0,
      });
      if (!g.ok) {
        if (g.reason === 'INVALID_JSON') invalid++;
        else if (g.reason === 'TIMEOUT') timeouts++;
        else apiFails++;
        continue;
      }
      geminiErrors.push(Math.abs(item.observedDurationMinutes - g.data.predictedDurationMinutes));
      if (item.observedDurationMinutes >= g.data.lower && item.observedDurationMinutes <= g.data.upper) {
        covered++;
      }
    }

    const avg = (arr: number[]) => (arr.length ? Math.round((arr.reduce((a, b) => a + b, 0) / arr.length) * 100) / 100 : null);
    const med = (arr: number[]) => (arr.length ? Math.round(this.percentile([...arr].sort((a, b) => a - b), 50) * 100) / 100 : null);

    const baselineMae = avg(baseErrors);
    const empiricalMae = avg(empErrors);
    const geminiMae = avg(geminiErrors);
    const invalidRate = test.length ? invalid / test.length : 1;
    const timeoutRate = test.length ? timeouts / test.length : 1;
    const apiFailRate = test.length ? apiFails / test.length : 1;

    const gatePassed =
      this.hasApiKey() &&
      geminiErrors.length > 0 &&
      baselineMae !== null &&
      geminiMae !== null &&
      invalidRate <= 0.1 &&
      timeoutRate + apiFailRate <= 0.2 &&
      baselineMae - geminiMae >= this.promotionMaeDelta;

    const activatedMode: PredictionSourceMode = gatePassed ? 'GEMINI' : 'EMPIRICAL_STATISTICS';
    this.scopeMode.set(scopeKey, activatedMode);
    if (gatePassed) this.metrics.activations++;

    const outcome: EvaluationOutcome = {
      scopeKey,
      sampleCount: samples.length,
      trainCount: train.length,
      testCount: test.length,
      baselineMae,
      empiricalMae,
      geminiMae,
      baselineMedAe: med(baseErrors),
      geminiMedAe: med(geminiErrors),
      intervalCoverage: geminiErrors.length ? Math.round((covered / geminiErrors.length) * 1000) / 1000 : null,
      invalidResponseRate: Math.round(invalidRate * 1000) / 1000,
      timeoutRate: Math.round(timeoutRate * 1000) / 1000,
      apiFailureRate: Math.round(apiFailRate * 1000) / 1000,
      gatePassed,
      activatedMode,
      lifecycleStatus: gatePassed ? 'GEMINI_ACTIVE' : 'EMPIRICAL_ACTIVE',
      reason: gatePassed
        ? `Gemini improved MAE by ${(baselineMae! - geminiMae!).toFixed(2)}m over deterministic baseline.`
        : 'Accuracy or reliability gate not met; retaining empirical baseline.',
      evaluatedAt: new Date().toISOString(),
    };
    this.scopeLastEval.set(scopeKey, outcome);
    return outcome;
  }

  /**
   * Continuous monitoring hook: compares predicted vs actual completed duration.
   * Automatically rolls back GEMINI -> EMPIRICAL_STATISTICS if rolling error degrades.
   */
  recordObservedPredictionOutcome(params: {
    doctorProfileId: string;
    visitCategory: string;
    predictedMinutes: number;
    actualMinutes: number;
  }): { rolledBack: boolean; activeMode: PredictionSourceMode; rollingMae: number } {
    const scopeKey = this.buildScopeKey(params.doctorProfileId, params.visitCategory);
    const err = Math.abs(params.actualMinutes - params.predictedMinutes);
    const arr = this.scopeRollingErrors.get(scopeKey) ?? [];
    arr.push(err);
    if (arr.length > 10) arr.shift();
    this.scopeRollingErrors.set(scopeKey, arr);

    const rollingMae = Math.round((arr.reduce((a, b) => a + b, 0) / arr.length) * 100) / 100;
    const baselineMae = this.scopeLastEval.get(scopeKey)?.baselineMae ?? 5;
    let rolledBack = false;
    if (this.scopeMode.get(scopeKey) === 'GEMINI' && arr.length >= 3 && rollingMae > baselineMae + 2) {
      this.scopeMode.set(scopeKey, 'EMPIRICAL_STATISTICS');
      this.metrics.rollbacks++;
      rolledBack = true;
      this.logger.warn(`Auto-rolled back scope ${scopeKey} from GEMINI to EMPIRICAL_STATISTICS (rollingMAE=${rollingMae})`);
    }

    return {
      rolledBack,
      activeMode: this.scopeMode.get(scopeKey) ?? 'DETERMINISTIC_BASELINE',
      rollingMae,
    };
  }

  getOperationalMetrics() {
    return {
      modelConfigured: this.getConfiguredModel(),
      apiKeyConfigured: this.hasApiKey(),
      circuitOpen: Date.now() < this.circuitOpenUntilMs,
      metrics: { ...this.metrics },
      thresholds: {
        minEmpiricalSamples: this.minEmpiricalSamples,
        minGeminiEvalSamples: this.minGeminiEvalSamples,
        promotionMaeDeltaMinutes: this.promotionMaeDelta,
        timeoutMs: this.timeoutMs,
      },
    };
  }
}
