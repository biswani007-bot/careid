import {
  GeminiDurationPredictionService,
  HistoricalDurationSample,
} from '../application/use-cases/gemini-duration-prediction.service';

function makeSamples(count: number, durationFn: (i: number) => number): HistoricalDurationSample[] {
  const baseMs = Date.UTC(2026, 11, 1, 9, 0, 0);
  return Array.from({ length: count }, (_, i) => ({
    visitCategory: 'GENERAL',
    consultationType: 'IN_PERSON',
    isFollowUp: false,
    observedDurationMinutes: durationFn(i),
    observedAtMs: baseMs + i * 3600_000,
  }));
}

describe('GeminiDurationPredictionService', () => {
  const originalEnv = process.env;

  beforeEach(() => {
    process.env = { ...originalEnv, GEMINI_API_KEY: 'test-key-never-logged', GEMINI_MODEL: 'gemini-2.0-flash' };
    jest.restoreAllMocks();
  });

  afterAll(() => {
    process.env = originalEnv;
  });

  it('returns DETERMINISTIC_BASELINE and GEMINI_READY_AWAITING_VALIDATION_DATA when < 15 samples', async () => {
    const svc = new GeminiDurationPredictionService();
    const res = await svc.predictDuration({
      doctorProfileId: 'doc-1',
      visitCategory: 'GENERAL',
      samplesOverride: makeSamples(5, () => 15),
    });
    expect(res.predictionSource).toBe('DETERMINISTIC_BASELINE');
    expect(res.lifecycleStatus).toBe('GEMINI_READY_AWAITING_VALIDATION_DATA');
    expect(res.predictedDurationMinutes).toBe(12);
    expect(res.sampleCount).toBe(5);
  });

  it('returns EMPIRICAL_STATISTICS for 15–29 clean samples and filters outliers', async () => {
    const svc = new GeminiDurationPredictionService();
    const samples = makeSamples(20, (i) => (i === 0 ? 250 : i === 1 ? -5 : 16));
    const res = await svc.predictDuration({
      doctorProfileId: 'doc-1',
      visitCategory: 'GENERAL',
      samplesOverride: samples,
    });
    expect(res.predictionSource).toBe('EMPIRICAL_STATISTICS');
    expect(res.predictedDurationMinutes).toBe(16);
    expect(res.sampleCount).toBe(18);
  });

  it('validates strict Gemini JSON and rejects extra, negative, or non-finite fields', () => {
    const svc = new GeminiDurationPredictionService();
    expect(
      svc.validateGeminiPayload({
        predictedDurationMinutes: 17,
        confidenceRangeMinutes: { lower: 13, upper: 21 },
      }),
    ).toEqual({ predictedDurationMinutes: 17, lower: 13, upper: 21 });

    expect(svc.validateGeminiPayload({ predictedDurationMinutes: -5, confidenceRangeMinutes: { lower: 1, upper: 5 } })).toBeNull();
    expect(svc.validateGeminiPayload({ predictedDurationMinutes: Number.NaN, confidenceRangeMinutes: { lower: 1, upper: 5 } })).toBeNull();
    expect(
      svc.validateGeminiPayload({
        predictedDurationMinutes: 15,
        confidenceRangeMinutes: { lower: 10, upper: 20 },
        diagnosis: 'should reject',
      }),
    ).toBeNull();
  });

  it('activates GEMINI automatically when chronological evaluation beats baseline, serves cached result, and rolls back on degradation', async () => {
    const fetchSpy = jest.spyOn(globalThis, 'fetch').mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({
        candidates: [
          {
            content: {
              parts: [
                {
                  text: JSON.stringify({
                    predictedDurationMinutes: 20,
                    confidenceRangeMinutes: { lower: 17, upper: 23 },
                  }),
                },
              ],
            },
          },
        ],
      }),
    } as any);

    const svc = new GeminiDurationPredictionService();
    // 32 real-shaped samples all around 20m (baseline GENERAL=12m -> MAE 8m, Gemini=20m -> MAE 0m!)
    const samples = makeSamples(32, () => 20);
    const evalOut = await svc.evaluateAndUpdateMode({
      doctorProfileId: 'doc-eval',
      visitCategory: 'GENERAL',
      samplesOverride: samples,
    });
    expect(evalOut.gatePassed).toBe(true);
    expect(evalOut.activatedMode).toBe('GEMINI');
    expect(evalOut.lifecycleStatus).toBe('GEMINI_ACTIVE');

    // Verify zero PHI sent in Gemini request body
    const reqBody = String((fetchSpy.mock.calls[0][1] as any).body);
    expect(reqBody).not.toContain('doc-eval');
    expect(reqBody).not.toContain('patientName');

    // First prediction hits Gemini
    const p1 = await svc.predictDuration({
      doctorProfileId: 'doc-eval',
      visitCategory: 'GENERAL',
      samplesOverride: samples,
    });
    expect(p1.predictionSource).toBe('GEMINI');
    expect(p1.cacheHit).toBe(false);

    // Second identical prediction uses cache
    const p2 = await svc.predictDuration({
      doctorProfileId: 'doc-eval',
      visitCategory: 'GENERAL',
      samplesOverride: samples,
    });
    expect(p2.cacheHit).toBe(true);

    // Simulate severe prediction drift -> automatic rollback to EMPIRICAL_STATISTICS
    svc.recordObservedPredictionOutcome({ doctorProfileId: 'doc-eval', visitCategory: 'GENERAL', predictedMinutes: 20, actualMinutes: 40 });
    svc.recordObservedPredictionOutcome({ doctorProfileId: 'doc-eval', visitCategory: 'GENERAL', predictedMinutes: 20, actualMinutes: 42 });
    const rb = svc.recordObservedPredictionOutcome({ doctorProfileId: 'doc-eval', visitCategory: 'GENERAL', predictedMinutes: 20, actualMinutes: 45 });
    expect(rb.rolledBack).toBe(true);
    expect(rb.activeMode).toBe('EMPIRICAL_STATISTICS');
  });

  it('rejects Gemini activation when accuracy gate fails and trips circuit breaker on repeated API failures', async () => {
    jest.spyOn(globalThis, 'fetch').mockResolvedValue({
      ok: false,
      status: 429,
    } as any);

    const svc = new GeminiDurationPredictionService();
    const samples = makeSamples(35, () => 12);
    const evalOut = await svc.evaluateAndUpdateMode({
      doctorProfileId: 'doc-rate-limit',
      visitCategory: 'GENERAL',
      samplesOverride: samples,
    });
    expect(evalOut.gatePassed).toBe(false);
    expect(evalOut.activatedMode).toBe('EMPIRICAL_STATISTICS');
    expect(svc.getOperationalMetrics().metrics.rateLimitHits).toBeGreaterThan(0);
    // API key never exposed in metrics
    expect(JSON.stringify(svc.getOperationalMetrics())).not.toContain('test-key-never-logged');
  });

  it('opens circuit breaker after repeated network failures', async () => {
    jest.spyOn(globalThis, 'fetch').mockRejectedValue(new Error('network down'));
    const svc = new GeminiDurationPredictionService();
    const stats = svc.computeStats([12, 13, 14, 13, 12]);
    for (let i = 0; i < 3; i++) {
      const r = await svc.callGeminiDurationEstimate({
        visitCategory: 'GENERAL',
        consultationType: 'IN_PERSON',
        stats,
        recentDelayMinutes: 0,
      });
      expect(r.ok).toBe(false);
    }
    expect(svc.getOperationalMetrics().circuitOpen).toBe(true);
  });
});
