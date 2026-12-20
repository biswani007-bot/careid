import { createHash, randomUUID } from 'node:crypto';
import { hostname } from 'node:os';
import { Injectable, Logger, OnModuleDestroy, OnModuleInit, Optional } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import {
  GeminiDurationPredictionService,
  PredictionSourceMode,
} from './gemini-duration-prediction.service';

export interface PersistedLifecycleSnapshot {
  scopeKey: string;
  activeMode: PredictionSourceMode;
  lifecycleStatus: string;
  validSampleCount: number;
  baselineMae: number | null;
  empiricalMae: number | null;
  geminiMae: number | null;
  intervalCoverage: number | null;
  lastEvaluationAt: string | null;
  nextEvaluationAt: string | null;
  activatedAt: string | null;
  rolledBackAt: string | null;
  rollbackReason: string | null;
  cooldownUntil: string | null;
  modelVersion: string | null;
  evaluationVersion: number;
  workerHealthy: boolean;
}

@Injectable()
export class GeminiEvaluationWorkerService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(GeminiEvaluationWorkerService.name);
  readonly workerId = `${hostname()}-${process.pid}-${randomUUID().slice(0, 8)}`;

  private readonly enabled =
    (process.env.SMARTQUEUE_GEMINI_AUTO_EVALUATION_ENABLED ?? 'true').toLowerCase() !== 'false';
  private readonly intervalMinutes = Math.max(
    1,
    Number(process.env.SMARTQUEUE_GEMINI_EVALUATION_INTERVAL_MINUTES || 60),
  );
  private readonly leaseTtlMs = 2 * 60 * 1000;
  private readonly debounceMs = 10_000;
  private readonly cooldownMs = 60 * 60 * 1000;

  private timer: NodeJS.Timeout | null = null;
  private readonly debounceTimers = new Map<string, NodeJS.Timeout>();
  private lastCycleAt: Date | null = null;
  private lastCycleError: string | null = null;

  constructor(
    private readonly geminiPrediction: GeminiDurationPredictionService,
    @Optional() private readonly db?: DatabaseService,
  ) {}

  onModuleInit(): void {
    if (!this.enabled || !this.db) {
      this.logger.log(
        `GeminiEvaluationWorker inactive (enabled=${this.enabled}, hasDb=${Boolean(this.db)})`,
      );
      return;
    }
    const intervalMs = this.intervalMinutes * 60 * 1000;
    this.timer = setInterval(() => {
      void this.runPeriodicSweep().catch((err) => {
        this.lastCycleError = err?.message || String(err);
        this.logger.warn(`Periodic Gemini evaluation sweep failed: ${this.lastCycleError}`);
      });
    }, intervalMs);
    this.timer.unref?.();

    // Non-blocking startup catch-up sweep (short delay so server boots fast)
    const startupTimer = setTimeout(() => {
      void this.runPeriodicSweep().catch((err) => {
        this.lastCycleError = err?.message || String(err);
      });
    }, 5_000);
    startupTimer.unref?.();

    this.logger.log(
      `GeminiEvaluationWorker started (workerId=${this.workerId}, intervalMin=${this.intervalMinutes})`,
    );
  }

  onModuleDestroy(): void {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
    for (const t of this.debounceTimers.values()) {
      clearTimeout(t);
    }
    this.debounceTimers.clear();
  }

  buildScopeKey(doctorProfileId: string, visitCategory: string): string {
    const docHash = createHash('sha256')
      .update(`careid-doc:${doctorProfileId}`)
      .digest('hex')
      .slice(0, 16);
    return `${docHash}:${(visitCategory || 'GENERAL').trim().toUpperCase()}`;
  }

  /**
   * Non-blocking debounced notification after a consultation completes.
   * Never delays the doctor's completion request.
   */
  notifyConsultationCompleted(doctorProfileId: string, visitCategory = 'GENERAL'): void {
    if (!this.enabled || !this.db) return;
    const key = `${doctorProfileId}:${(visitCategory || 'GENERAL').toUpperCase()}`;
    const existing = this.debounceTimers.get(key);
    if (existing) clearTimeout(existing);

    const t = setTimeout(() => {
      this.debounceTimers.delete(key);
      void this.evaluateScopeWithLease(doctorProfileId, visitCategory).catch((err) => {
        this.lastCycleError = err?.message || String(err);
        this.logger.warn(`Debounced Gemini evaluation failed for scope: ${this.lastCycleError}`);
      });
    }, this.debounceMs);
    t.unref?.();
    this.debounceTimers.set(key, t);
  }

  /** Atomically acquires a PostgreSQL-backed lease with fencing token (`evaluation_version`). */
  async tryAcquireLease(scopeKey: string): Promise<{ acquired: boolean; evaluationVersion: number }> {
    if (!this.db) return { acquired: false, evaluationVersion: 0 };

    await this.db.$executeRaw`
      INSERT INTO smartqueue_prediction_states (scope_key, active_mode, lifecycle_status, updated_at)
      VALUES (${scopeKey}, 'DETERMINISTIC_BASELINE', 'GEMINI_READY_AWAITING_VALIDATION_DATA', NOW())
      ON CONFLICT (scope_key) DO NOTHING
    `;

    const expiresAt = new Date(Date.now() + this.leaseTtlMs);
    const rows = await this.db.$queryRaw<Array<{ evaluation_version: number }>>`
      UPDATE smartqueue_prediction_states
      SET lease_owner = ${this.workerId},
          lease_expires_at = ${expiresAt},
          lifecycle_status = 'EVALUATING',
          evaluation_version = evaluation_version + 1,
          updated_at = NOW()
      WHERE scope_key = ${scopeKey}
        AND (lease_expires_at IS NULL OR lease_expires_at < NOW())
      RETURNING evaluation_version
    `;

    if (!rows || rows.length === 0) {
      return { acquired: false, evaluationVersion: 0 };
    }
    return { acquired: true, evaluationVersion: Number(rows[0].evaluation_version) };
  }

  /**
   * Evaluates one doctor/category scope under distributed lease & fencing token.
   * Respects rollback cooldown and persists both state and immutable audit record.
   */
  async evaluateScopeWithLease(
    doctorProfileId: string,
    visitCategory = 'GENERAL',
  ): Promise<{ executed: boolean; reason: string; snapshot?: PersistedLifecycleSnapshot }> {
    if (!this.db) return { executed: false, reason: 'NO_DB' };
    const scopeKey = this.buildScopeKey(doctorProfileId, visitCategory);

    // Respect rollback cooldown before attempting a fresh Gemini evaluation
    const existing = await this.db.smartQueuePredictionState.findUnique({ where: { scopeKey } });
    if (existing?.cooldownUntil && existing.cooldownUntil.getTime() > Date.now()) {
      return {
        executed: false,
        reason: 'ROLLBACK_COOLDOWN_ACTIVE',
        snapshot: this.mapSnapshot(existing),
      };
    }

    const lease = await this.tryAcquireLease(scopeKey);
    if (!lease.acquired) {
      return { executed: false, reason: 'LEASE_HELD_BY_OTHER_WORKER' };
    }

    try {
      const outcome = await this.geminiPrediction.evaluateAndUpdateMode({
        doctorProfileId,
        visitCategory,
      });

      const now = new Date();
      const nextEval = new Date(now.getTime() + this.intervalMinutes * 60 * 1000);
      const previousMode = existing?.activeMode ?? 'DETERMINISTIC_BASELINE';
      const fingerprint = createHash('sha256')
        .update(`${scopeKey}:${outcome.sampleCount}:${outcome.geminiMae ?? 'na'}:${outcome.baselineMae ?? 'na'}`)
        .digest('hex')
        .slice(0, 16);

      // Fenced conditional update: stale worker cannot overwrite newer decision
      const updatedCount = await this.db.$executeRaw`
        UPDATE smartqueue_prediction_states
        SET active_mode = ${outcome.activatedMode},
            lifecycle_status = ${outcome.lifecycleStatus},
            valid_sample_count = ${outcome.sampleCount},
            baseline_mae = ${outcome.baselineMae},
            empirical_mae = ${outcome.empiricalMae},
            gemini_mae = ${outcome.geminiMae},
            interval_coverage = ${outcome.intervalCoverage},
            model_version = ${outcome.gatePassed ? (process.env.GEMINI_MODEL || 'gemini-2.0-flash') : 'deterministic-baseline-v1'},
            dataset_fingerprint = ${fingerprint},
            last_evaluation_at = ${now},
            next_evaluation_at = ${nextEval},
            activated_at = CASE WHEN ${outcome.gatePassed} THEN ${now} ELSE activated_at END,
            lease_owner = NULL,
            lease_expires_at = NULL,
            updated_at = NOW()
        WHERE scope_key = ${scopeKey}
          AND lease_owner = ${this.workerId}
          AND evaluation_version = ${lease.evaluationVersion}
      `;

      if (Number(updatedCount) === 0) {
        return { executed: false, reason: 'STALE_WORKER_FENCED' };
      }

      await this.db.smartQueuePredictionAudit.create({
        data: {
          scopeKey,
          eventType: outcome.gatePassed ? 'GEMINI_ACTIVATED' : 'EVALUATION_RETAINED_BASELINE',
          previousMode,
          newMode: outcome.activatedMode,
          sampleCount: outcome.sampleCount,
          baselineMae: outcome.baselineMae,
          geminiMae: outcome.geminiMae,
          modelVersion: outcome.gatePassed
            ? process.env.GEMINI_MODEL || 'gemini-2.0-flash'
            : 'deterministic-baseline-v1',
          reason: outcome.reason,
          workerId: this.workerId,
        },
      });

      const fresh = await this.db.smartQueuePredictionState.findUnique({ where: { scopeKey } });
      return {
        executed: true,
        reason: outcome.reason,
        snapshot: fresh ? this.mapSnapshot(fresh) : undefined,
      };
    } catch (err: any) {
      // Safely release lease on unexpected error without corrupting active_mode
      await this.db.$executeRaw`
        UPDATE smartqueue_prediction_states
        SET lease_owner = NULL,
            lease_expires_at = NULL,
            lifecycle_status = 'BASELINE_ACTIVE',
            updated_at = NOW()
        WHERE scope_key = ${scopeKey}
          AND lease_owner = ${this.workerId}
          AND evaluation_version = ${lease.evaluationVersion}
      `;
      throw err;
    }
  }

  /** Atomically rolls back an active GEMINI scope to EMPIRICAL_STATISTICS with cooldown. */
  async rollbackScope(
    doctorProfileId: string,
    visitCategory: string,
    reason: string,
  ): Promise<PersistedLifecycleSnapshot | null> {
    if (!this.db) return null;
    const scopeKey = this.buildScopeKey(doctorProfileId, visitCategory);
    const now = new Date();
    const cooldownUntil = new Date(now.getTime() + this.cooldownMs);

    const existing = await this.db.smartQueuePredictionState.findUnique({ where: { scopeKey } });
    const prevMode = existing?.activeMode ?? 'DETERMINISTIC_BASELINE';

    const updated = await this.db.smartQueuePredictionState.upsert({
      where: { scopeKey },
      create: {
        scopeKey,
        activeMode: 'DETERMINISTIC_BASELINE',
        lifecycleStatus: 'ROLLBACK_COOLDOWN',
        rolledBackAt: now,
        rollbackReason: reason,
        cooldownUntil,
      },
      update: {
        activeMode: 'EMPIRICAL_STATISTICS',
        lifecycleStatus: 'ROLLBACK_COOLDOWN',
        rolledBackAt: now,
        rollbackReason: reason,
        cooldownUntil,
        leaseOwner: null,
        leaseExpiresAt: null,
      },
    });

    await this.db.smartQueuePredictionAudit.create({
      data: {
        scopeKey,
        eventType: 'GEMINI_AUTO_ROLLBACK',
        previousMode: prevMode,
        newMode: updated.activeMode,
        sampleCount: updated.validSampleCount,
        baselineMae: updated.baselineMae,
        geminiMae: updated.geminiMae,
        modelVersion: updated.modelVersion,
        reason,
        workerId: this.workerId,
      },
    });

    return this.mapSnapshot(updated);
  }

  async runPeriodicSweep(): Promise<number> {
    if (!this.db) return 0;
    this.lastCycleAt = new Date();
    this.lastCycleError = null;

    // Evaluate distinct doctor+category scopes from active schedules/appointments
    const rows = await this.db.$queryRaw<Array<{ doctor_profile_id: string; visit_category: string }>>`
      SELECT DISTINCT doctor_profile_id, visit_category
      FROM appointments
      WHERE is_deleted = false
        AND status = 'COMPLETED'
      LIMIT 25
    `;
    let evaluated = 0;
    for (const r of rows) {
      const res = await this.evaluateScopeWithLease(r.doctor_profile_id, r.visit_category || 'GENERAL');
      if (res.executed) evaluated++;
    }
    return evaluated;
  }

  /** Reads persisted lifecycle mode for SmartQueue ETA engine (survives restarts). */
  async getPersistedActiveMode(
    doctorProfileId: string,
    visitCategory = 'GENERAL',
  ): Promise<PredictionSourceMode> {
    if (!this.db) return 'DETERMINISTIC_BASELINE';
    const scopeKey = this.buildScopeKey(doctorProfileId, visitCategory);
    const row = await this.db.smartQueuePredictionState.findUnique({
      where: { scopeKey },
      select: { activeMode: true },
    });
    if (row?.activeMode === 'GEMINI' || row?.activeMode === 'EMPIRICAL_STATISTICS') {
      return row.activeMode;
    }
    return 'DETERMINISTIC_BASELINE';
  }

  async getGlobalSummary() {
    const base = this.geminiPrediction.getOperationalMetrics();
    let states: any[] = [];
    if (this.db) {
      states = await this.db.smartQueuePredictionState.findMany({
        orderBy: { updatedAt: 'desc' },
        take: 10,
      });
    }
    const primary = states[0] ?? null;
    return {
      activeMode: primary?.activeMode ?? 'DETERMINISTIC_BASELINE',
      lifecycleStatus: primary?.lifecycleStatus ?? 'GEMINI_READY_AWAITING_VALIDATION_DATA',
      validSampleCount: primary?.validSampleCount ?? 0,
      minimumRequiredSamples: base.thresholds.minGeminiEvalSamples,
      lastEvaluationAt: primary?.lastEvaluationAt?.toISOString?.() ?? null,
      nextEvaluationAt: primary?.nextEvaluationAt?.toISOString?.() ?? null,
      baselineMae: primary?.baselineMae ?? null,
      geminiMae: primary?.geminiMae ?? null,
      lastRollbackReason: primary?.rollbackReason ?? null,
      workerHealthy: !this.lastCycleError,
      workerId: this.workerId,
      lastSweepAt: this.lastCycleAt?.toISOString() ?? null,
      autoEvaluationEnabled: this.enabled,
      evaluationIntervalMinutes: this.intervalMinutes,
      persistedScopesCount: states.length,
      ...base,
    };
  }

  private mapSnapshot(row: any): PersistedLifecycleSnapshot {
    return {
      scopeKey: row.scopeKey,
      activeMode: (row.activeMode as PredictionSourceMode) ?? 'DETERMINISTIC_BASELINE',
      lifecycleStatus: row.lifecycleStatus ?? 'GEMINI_READY_AWAITING_VALIDATION_DATA',
      validSampleCount: row.validSampleCount ?? 0,
      baselineMae: row.baselineMae ?? null,
      empiricalMae: row.empiricalMae ?? null,
      geminiMae: row.geminiMae ?? null,
      intervalCoverage: row.intervalCoverage ?? null,
      lastEvaluationAt: row.lastEvaluationAt?.toISOString?.() ?? null,
      nextEvaluationAt: row.nextEvaluationAt?.toISOString?.() ?? null,
      activatedAt: row.activatedAt?.toISOString?.() ?? null,
      rolledBackAt: row.rolledBackAt?.toISOString?.() ?? null,
      rollbackReason: row.rollbackReason ?? null,
      cooldownUntil: row.cooldownUntil?.toISOString?.() ?? null,
      modelVersion: row.modelVersion ?? null,
      evaluationVersion: row.evaluationVersion ?? 0,
      workerHealthy: !this.lastCycleError,
    };
  }
}
