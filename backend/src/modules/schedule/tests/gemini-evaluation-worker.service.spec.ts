import { GeminiEvaluationWorkerService } from '../application/use-cases/gemini-evaluation-worker.service';
import { GeminiDurationPredictionService } from '../application/use-cases/gemini-duration-prediction.service';

describe('GeminiEvaluationWorkerService', () => {
  beforeEach(() => {
    jest.useFakeTimers();
    jest.restoreAllMocks();
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  it('prevents duplicate evaluation when another worker holds the lease', async () => {
    const mockDb: any = {
      smartQueuePredictionState: { findUnique: jest.fn().mockResolvedValue(null) },
      $executeRaw: jest.fn().mockResolvedValue(1),
      $queryRaw: jest.fn().mockResolvedValue([]), // Lease already held
    };
    const mockPred = { evaluateAndUpdateMode: jest.fn() } as unknown as GeminiDurationPredictionService;
    const worker = new GeminiEvaluationWorkerService(mockPred, mockDb);

    const res = await worker.evaluateScopeWithLease('doc-1', 'GENERAL');
    expect(res.executed).toBe(false);
    expect(res.reason).toBe('LEASE_HELD_BY_OTHER_WORKER');
    expect(mockPred.evaluateAndUpdateMode).not.toHaveBeenCalled();
  });

  it('fences stale worker when evaluation_version changed before commit', async () => {
    const mockDb: any = {
      smartQueuePredictionState: { findUnique: jest.fn().mockResolvedValue(null) },
      smartQueuePredictionAudit: { create: jest.fn() },
      $executeRaw: jest
        .fn()
        .mockResolvedValueOnce(1) // INSERT ON CONFLICT DO NOTHING
        .mockResolvedValueOnce(0), // Fenced UPDATE affects 0 rows
      $queryRaw: jest.fn().mockResolvedValue([{ evaluation_version: 2 }]),
    };
    const mockPred = {
      evaluateAndUpdateMode: jest.fn().mockResolvedValue({
        sampleCount: 35,
        baselineMae: 6,
        empiricalMae: 4,
        geminiMae: 2,
        intervalCoverage: 0.9,
        gatePassed: true,
        activatedMode: 'GEMINI',
        lifecycleStatus: 'GEMINI_ACTIVE',
        reason: 'ok',
      }),
    } as unknown as GeminiDurationPredictionService;

    const worker = new GeminiEvaluationWorkerService(mockPred, mockDb);
    const res = await worker.evaluateScopeWithLease('doc-1', 'GENERAL');
    expect(res.executed).toBe(false);
    expect(res.reason).toBe('STALE_WORKER_FENCED');
    expect(mockDb.smartQueuePredictionAudit.create).not.toHaveBeenCalled();
  });

  it('enforces rollback cooldown and blocks immediate reactivation', async () => {
    const future = new Date(Date.now() + 30 * 60 * 1000);
    const mockDb: any = {
      smartQueuePredictionState: {
        findUnique: jest.fn().mockResolvedValue({
          scopeKey: 'abc:GENERAL',
          activeMode: 'EMPIRICAL_STATISTICS',
          lifecycleStatus: 'ROLLBACK_COOLDOWN',
          cooldownUntil: future,
        }),
      },
    };
    const mockPred = { evaluateAndUpdateMode: jest.fn() } as unknown as GeminiDurationPredictionService;
    const worker = new GeminiEvaluationWorkerService(mockPred, mockDb);

    const res = await worker.evaluateScopeWithLease('doc-1', 'GENERAL');
    expect(res.executed).toBe(false);
    expect(res.reason).toBe('ROLLBACK_COOLDOWN_ACTIVE');
    expect(mockPred.evaluateAndUpdateMode).not.toHaveBeenCalled();
  });

  it('persists automatic rollback and writes immutable audit log', async () => {
    const mockDb: any = {
      smartQueuePredictionState: {
        findUnique: jest.fn().mockResolvedValue({ activeMode: 'GEMINI' }),
        upsert: jest.fn().mockResolvedValue({
          scopeKey: 'abc:GENERAL',
          activeMode: 'EMPIRICAL_STATISTICS',
          lifecycleStatus: 'ROLLBACK_COOLDOWN',
          validSampleCount: 35,
          baselineMae: 5,
          geminiMae: 9,
          modelVersion: 'gemini-3.5-flash-lite',
          rollbackReason: 'MAE degraded',
          evaluationVersion: 3,
        }),
      },
      smartQueuePredictionAudit: { create: jest.fn().mockResolvedValue({}) },
    };
    const worker = new GeminiEvaluationWorkerService({} as any, mockDb);
    const snap = await worker.rollbackScope('doc-1', 'GENERAL', 'MAE degraded');
    expect(snap?.activeMode).toBe('EMPIRICAL_STATISTICS');
    expect(snap?.lifecycleStatus).toBe('ROLLBACK_COOLDOWN');
    expect(mockDb.smartQueuePredictionAudit.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          eventType: 'GEMINI_AUTO_ROLLBACK',
          previousMode: 'GEMINI',
          newMode: 'EMPIRICAL_STATISTICS',
        }),
      }),
    );
  });

  it('debounces rapid consultation completion notifications into a single evaluation', async () => {
    const worker = new GeminiEvaluationWorkerService({} as any, {
      smartQueuePredictionState: { findUnique: jest.fn().mockResolvedValue(null) },
    } as any);
    const spy = jest.spyOn(worker, 'evaluateScopeWithLease').mockResolvedValue({ executed: true, reason: 'ok' });

    worker.notifyConsultationCompleted('doc-1', 'GENERAL');
    worker.notifyConsultationCompleted('doc-1', 'GENERAL');
    worker.notifyConsultationCompleted('doc-1', 'GENERAL');
    expect(spy).not.toHaveBeenCalled();

    jest.advanceTimersByTime(10_500);
    await Promise.resolve();
    expect(spy).toHaveBeenCalledTimes(1);
    worker.onModuleDestroy();
  });

  it('reads persisted active mode across simulated restarts', async () => {
    const mockDb: any = {
      smartQueuePredictionState: {
        findUnique: jest.fn().mockResolvedValue({ activeMode: 'GEMINI' }),
      },
    };
    const worker = new GeminiEvaluationWorkerService({} as any, mockDb);
    expect(await worker.getPersistedActiveMode('doc-1', 'GENERAL')).toBe('GEMINI');
  });
});
