import { createHash } from 'node:crypto';
import { Injectable, Logger } from '@nestjs/common';

export interface DurationPredictionInput {
  doctorProfileId: string;
  visitCategory?: string;
  consultationType?: string;
  isFollowUp?: boolean;
  hourOfDay?: number;
  recentDelayMinutes?: number;
  scheduledDurationMinutes?: number;
  historicalDurationsMinutes?: number[];
}

export interface DurationPredictionResult {
  predictedDurationMinutes: number;
  confidenceRangeMinutes: {
    lower: number;
    upper: number;
  };
  predictionSource:
    | 'DETERMINISTIC_BASELINE'
    | 'EMPIRICAL_STATISTICS'
    | 'ML_MODEL'
    | 'LOCAL_FALLBACK';
  modelVersion: string;
  sampleCount: number;
  dataQualityStatus: string;
  promotionStatus: string;
}

const DEFAULT_CATEGORY_DURATION_MINUTES: Record<string, number> = {
  GENERAL: 12,
  FOLLOW_UP: 8,
  COMPLEX: 20,
};

@Injectable()
export class DurationPredictionClient {
  private readonly logger = new Logger(DurationPredictionClient.name);
  private readonly baseUrl = (process.env.SMARTQUEUE_AI_URL || '').replace(/\/$/, '');
  private readonly timeoutMs = Number(process.env.SMARTQUEUE_AI_TIMEOUT_MS || 800);
  private readonly maxRetries = 1;
  private consecutiveFailures = 0;
  private circuitOpenUntilMs = 0;

  private pseudonymizeDoctorKey(doctorProfileId: string): string {
    return createHash('sha256').update(`careid-doc:${doctorProfileId}`).digest('hex').slice(0, 24);
  }

  buildDeterministicFallback(input: DurationPredictionInput, reason: string): DurationPredictionResult {
    const category = (input.visitCategory || 'GENERAL').trim().toUpperCase();
    const effective =
      input.isFollowUp && category === 'GENERAL'
        ? DEFAULT_CATEGORY_DURATION_MINUTES.FOLLOW_UP
        : DEFAULT_CATEGORY_DURATION_MINUTES[category] ?? input.scheduledDurationMinutes ?? 12;
    const adjusted = Math.max(
      5,
      Math.min(60, effective + ((input.recentDelayMinutes ?? 0) >= 20 ? 2 : 0)),
    );
    return {
      predictedDurationMinutes: adjusted,
      confidenceRangeMinutes: {
        lower: Math.max(3, Math.floor(adjusted * 0.75)),
        upper: Math.max(adjusted + 2, Math.ceil(adjusted * 1.4)),
      },
      predictionSource: 'LOCAL_FALLBACK',
      modelVersion: 'local-fallback-v1.0.0',
      sampleCount: input.historicalDurationsMinutes?.length ?? 0,
      dataQualityStatus: `FALLBACK_${reason}`,
      promotionStatus: 'ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE',
    };
  }

  async predictDuration(input: DurationPredictionInput): Promise<DurationPredictionResult> {
    if (!this.baseUrl) {
      return this.buildDeterministicFallback(input, 'SERVICE_UNCONFIGURED');
    }

    const nowMs = Date.now();
    if (nowMs < this.circuitOpenUntilMs) {
      return this.buildDeterministicFallback(input, 'CIRCUIT_OPEN');
    }

    // Strictly zero-PHI operational payload only
    const payload = {
      doctorKey: this.pseudonymizeDoctorKey(input.doctorProfileId),
      visitCategory: (input.visitCategory || 'GENERAL').toUpperCase(),
      consultationType: (input.consultationType || 'IN_PERSON').toUpperCase(),
      isFollowUp: Boolean(input.isFollowUp),
      hourOfDay:
        typeof input.hourOfDay === 'number'
          ? Math.max(0, Math.min(23, Math.floor(input.hourOfDay)))
          : undefined,
      recentDelayMinutes: Math.max(0, Math.min(240, input.recentDelayMinutes ?? 0)),
      scheduledDurationMinutes: input.scheduledDurationMinutes,
      historicalDurationsMinutes: (input.historicalDurationsMinutes || []).slice(-200),
    };

    for (let attempt = 0; attempt <= this.maxRetries; attempt++) {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), this.timeoutMs);
      try {
        const res = await fetch(`${this.baseUrl}/v1/predict-duration`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload),
          signal: controller.signal,
        });
        clearTimeout(timer);

        if (!res.ok) {
          throw new Error(`HTTP_${res.status}`);
        }
        const data = (await res.json()) as Partial<DurationPredictionResult>;
        if (
          typeof data.predictedDurationMinutes !== 'number' ||
          !data.confidenceRangeMinutes ||
          typeof data.confidenceRangeMinutes.lower !== 'number' ||
          typeof data.confidenceRangeMinutes.upper !== 'number'
        ) {
          throw new Error('INVALID_RESPONSE_CONTRACT');
        }

        this.consecutiveFailures = 0;
        return {
          predictedDurationMinutes: Math.max(5, Math.min(180, Math.round(data.predictedDurationMinutes))),
          confidenceRangeMinutes: {
            lower: Math.max(3, Math.floor(data.confidenceRangeMinutes.lower)),
            upper: Math.max(5, Math.ceil(data.confidenceRangeMinutes.upper)),
          },
          predictionSource: data.predictionSource || 'DETERMINISTIC_BASELINE',
          modelVersion: data.modelVersion || 'baseline-v1.0.0',
          sampleCount: data.sampleCount ?? 0,
          dataQualityStatus: data.dataQualityStatus || 'OK',
          promotionStatus:
            data.promotionStatus || 'ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE',
        };
      } catch (err: any) {
        clearTimeout(timer);
        if (attempt === this.maxRetries) {
          this.consecutiveFailures++;
          if (this.consecutiveFailures >= 3) {
            this.circuitOpenUntilMs = Date.now() + 30_000;
            this.logger.warn(
              `SmartQueue AI circuit opened for 30s after ${this.consecutiveFailures} failures (${err?.name || err?.message})`,
            );
          }
          return this.buildDeterministicFallback(input, err?.name === 'AbortError' ? 'TIMEOUT' : 'UNAVAILABLE');
        }
      }
    }

    return this.buildDeterministicFallback(input, 'UNAVAILABLE');
  }
}
