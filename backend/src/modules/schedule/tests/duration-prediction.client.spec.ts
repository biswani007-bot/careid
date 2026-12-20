import { DurationPredictionClient } from '../application/use-cases/duration-prediction.client';

describe('DurationPredictionClient', () => {
  const originalEnv = process.env;

  beforeEach(() => {
    process.env = { ...originalEnv };
    jest.restoreAllMocks();
  });

  afterAll(() => {
    process.env = originalEnv;
  });

  it('returns deterministic LOCAL_FALLBACK when SMARTQUEUE_AI_URL is unset', async () => {
    delete process.env.SMARTQUEUE_AI_URL;
    const client = new DurationPredictionClient();
    const res = await client.predictDuration({
      doctorProfileId: 'doc-123',
      visitCategory: 'GENERAL',
    });
    expect(res.predictionSource).toBe('LOCAL_FALLBACK');
    expect(res.predictedDurationMinutes).toBe(12);
    expect(res.confidenceRangeMinutes.lower).toBeLessThan(res.predictedDurationMinutes);
    expect(res.confidenceRangeMinutes.upper).toBeGreaterThan(res.predictedDurationMinutes);
  });

  it('sends strictly pseudonymized payload with zero PHI and parses valid AI response', async () => {
    process.env.SMARTQUEUE_AI_URL = 'http://smartqueue-ai:8000';
    const fetchSpy = jest.spyOn(globalThis, 'fetch').mockResolvedValue({
      ok: true,
      json: async () => ({
        predictedDurationMinutes: 16,
        confidenceRangeMinutes: { lower: 13, upper: 20 },
        predictionSource: 'EMPIRICAL_STATISTICS',
        modelVersion: 'baseline-v1.0.0',
        sampleCount: 25,
        dataQualityStatus: 'OK_EMPIRICAL_STATS',
        promotionStatus: 'ML_MODEL_NOT_PROMOTED — INSUFFICIENT_EVIDENCE',
      }),
    } as any);

    const client = new DurationPredictionClient();
    const res = await client.predictDuration({
      doctorProfileId: 'doc-secret-id',
      visitCategory: 'GENERAL',
      consultationType: 'IN_PERSON',
      isFollowUp: false,
      hourOfDay: 10,
      recentDelayMinutes: 5,
    });

    expect(res.predictionSource).toBe('EMPIRICAL_STATISTICS');
    expect(res.predictedDurationMinutes).toBe(16);
    expect(fetchSpy).toHaveBeenCalledTimes(1);

    const sentBody = JSON.parse(String((fetchSpy.mock.calls[0][1] as any).body));
    expect(sentBody.doctorKey).not.toContain('doc-secret-id');
    expect(sentBody.doctorKey).toHaveLength(24);
    expect(sentBody.patientName).toBeUndefined();
    expect(sentBody.email).toBeUndefined();
    expect(sentBody.diagnosis).toBeUndefined();
  });

  it('falls back deterministically and opens circuit after repeated failures', async () => {
    process.env.SMARTQUEUE_AI_URL = 'http://smartqueue-ai:8000';
    const fetchSpy = jest.spyOn(globalThis, 'fetch').mockRejectedValue(new Error('ECONNREFUSED'));
    const client = new DurationPredictionClient();

    for (let i = 0; i < 3; i++) {
      const res = await client.predictDuration({
        doctorProfileId: 'doc-123',
        visitCategory: 'FOLLOW_UP',
      });
      expect(res.predictionSource).toBe('LOCAL_FALLBACK');
      expect(res.predictedDurationMinutes).toBe(8);
    }

    const callsAfterTrip = fetchSpy.mock.calls.length;
    const circuitOpenRes = await client.predictDuration({
      doctorProfileId: 'doc-123',
      visitCategory: 'FOLLOW_UP',
    });
    expect(circuitOpenRes.dataQualityStatus).toBe('FALLBACK_CIRCUIT_OPEN');
    expect(fetchSpy.mock.calls.length).toBe(callsAfterTrip);
  });
});
