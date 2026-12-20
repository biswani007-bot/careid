import { Injectable } from '@nestjs/common';

export interface QueueAdvisorySummary {
  source: 'GEMINI' | 'DETERMINISTIC_FALLBACK';
  averageMinutesPerPatient: number;
  estimatedClearMinutes: number;
  delaySummary: string;
  recommendation: string;
}

export interface OptimizationCandidateEntry {
  appointmentId: string;
  queueNumber: number;
  currentPosition: number;
  isPositionLocked: boolean;
  priorityLevel: string;
  visitCategory: string;
  seniorEligible: boolean;
  accessibilityFlag: boolean;
  displacedCount: number;
  status: string;
}

export interface QueueOptimizationPlan {
  source: 'DETERMINISTIC_POLICY' | 'GEMINI_ADVISORY';
  queueVersion: number;
  recommendedOrder: Array<{
    appointmentId: string;
    queueNumber: number;
    fromPosition: number;
    toPosition: number;
    reasonCode: string;
  }>;
  changedCount: number;
  confidenceMinutes: number;
  warnings: string[];
}

export interface OptimizationValidationResult {
  valid: boolean;
  errors: string[];
}

@Injectable()
export class QueueAdvisoryService {
  /**
   * Validates any proposed queue ordering against hard clinical safety rules:
   * - Exact same set of active non-terminal appointments (no drops/duplicates/foreign IDs).
   * - Locked positions cannot be moved.
   * - Expected queueVersion must match current version.
   */
  validateOptimizationPlan(params: {
    currentEntries: OptimizationCandidateEntry[];
    proposedOrderedIds: string[];
    expectedQueueVersion: number;
    currentQueueVersion: number;
    maxChanges?: number;
  }): OptimizationValidationResult {
    const errors: string[] = [];
    if (params.expectedQueueVersion !== params.currentQueueVersion) {
      errors.push(`Stale queueVersion: expected ${params.expectedQueueVersion}, current ${params.currentQueueVersion}`);
    }
    const active = params.currentEntries.filter(
      (e) => !['COMPLETED', 'CANCELLED', 'NO_SHOW', 'IN_PROGRESS'].includes(e.status),
    );
    const activeIds = new Set(active.map((e) => e.appointmentId));
    const proposedSet = new Set(params.proposedOrderedIds);

    if (params.proposedOrderedIds.length !== active.length || proposedSet.size !== active.length) {
      errors.push('Proposed order must contain each active waiting appointment exactly once.');
    }
    for (const id of params.proposedOrderedIds) {
      if (!activeIds.has(id)) {
        errors.push(`Unknown or non-waiting appointmentId in proposal: ${id}`);
      }
    }
    const inProgressOffset = params.currentEntries.filter((e) => e.status === 'IN_PROGRESS').length;
    const byId = new Map(active.map((e) => [e.appointmentId, e]));
    let changed = 0;
    params.proposedOrderedIds.forEach((id, idx) => {
      const entry = byId.get(id);
      if (!entry) return;
      const targetPos = inProgressOffset + idx + 1;
      if (entry.isPositionLocked && entry.currentPosition !== targetPos) {
        errors.push(`Cannot move locked appointment ${id} from position ${entry.currentPosition} to ${targetPos}`);
      }
      if (entry.currentPosition !== targetPos) changed++;
    });
    if (params.maxChanges !== undefined && changed > params.maxChanges) {
      errors.push(`Proposed move count (${changed}) exceeds maximum permissible changes (${params.maxChanges})`);
    }
    return { valid: errors.length === 0, errors };
  }

  /**
   * Builds a deterministic, explainable queue optimization recommendation
   * using ONLY authorized scheduling metadata (never raw PHI or AI diagnosis).
   */
  buildOptimizationPlan(params: {
    entries: OptimizationCandidateEntry[];
    queueVersion: number;
    enableSeniorPriority: boolean;
    enableAccessibilityPriority: boolean;
    enableFollowUpOptimization: boolean;
    maxStarvationDisplacements: number;
  }): QueueOptimizationPlan {
    const inProgress = params.entries.filter((e) => e.status === 'IN_PROGRESS');
    const waiting = params.entries.filter(
      (e) => !['COMPLETED', 'CANCELLED', 'NO_SHOW', 'IN_PROGRESS'].includes(e.status),
    );
    const lockedByPos = new Map<number, OptimizationCandidateEntry>();
    const unlocked: OptimizationCandidateEntry[] = [];

    for (const e of waiting) {
      if (e.isPositionLocked && e.currentPosition > 0) {
        lockedByPos.set(e.currentPosition, e);
      } else {
        unlocked.push(e);
      }
    }

    const scoreEntry = (e: OptimizationCandidateEntry): { score: number; reason: string } => {
      if (e.displacedCount >= params.maxStarvationDisplacements) {
        return { score: 1000, reason: 'STARVATION_PROTECTION' };
      }
      if (e.priorityLevel === 'DOCTOR_PRIORITY') {
        return { score: 900, reason: 'DOCTOR_APPROVED_PRIORITY' };
      }
      if (params.enableAccessibilityPriority && e.accessibilityFlag) {
        return { score: 700, reason: 'ACCESSIBILITY_POLICY' };
      }
      if (params.enableSeniorPriority && e.seniorEligible) {
        return { score: 600, reason: 'SENIOR_CITIZEN_POLICY' };
      }
      if (params.enableFollowUpOptimization && e.visitCategory === 'FOLLOW_UP') {
        return { score: 400, reason: 'FOLLOW_UP_EFFICIENCY' };
      }
      return { score: 100, reason: 'FIFO_ORDER' };
    };

    unlocked.sort((a, b) => {
      const sa = scoreEntry(a).score;
      const sb = scoreEntry(b).score;
      if (sa !== sb) return sb - sa;
      if (a.currentPosition !== b.currentPosition) return a.currentPosition - b.currentPosition;
      return a.queueNumber - b.queueNumber;
    });

    const ordered: OptimizationCandidateEntry[] = [];
    let uIdx = 0;
    const total = inProgress.length + waiting.length;
    for (let pos = inProgress.length + 1; pos <= total; pos++) {
      if (lockedByPos.has(pos)) {
        ordered.push(lockedByPos.get(pos)!);
        lockedByPos.delete(pos);
      } else if (uIdx < unlocked.length) {
        ordered.push(unlocked[uIdx++]);
      }
    }
    if (lockedByPos.size > 0) {
      ordered.push(...Array.from(lockedByPos.values()));
    }

    const recommendedOrder = ordered.map((e, i) => {
      const toPosition = inProgress.length + i + 1;
      const reasonCode = e.isPositionLocked ? 'LOCKED_PROTECTED' : scoreEntry(e).reason;
      return {
        appointmentId: e.appointmentId,
        queueNumber: e.queueNumber,
        fromPosition: e.currentPosition,
        toPosition,
        reasonCode,
      };
    });

    const changedCount = recommendedOrder.filter((r) => r.fromPosition !== r.toPosition).length;
    const confidenceMinutes = Math.min(15, Math.max(5, Math.round(5 + waiting.length * 0.8)));
    return {
      source: 'DETERMINISTIC_POLICY',
      queueVersion: params.queueVersion,
      recommendedOrder,
      changedCount,
      confidenceMinutes,
      warnings:
        waiting.some((e) => e.displacedCount >= params.maxStarvationDisplacements)
          ? ['Starvation protection active for at least one waiting entry.']
          : [],
    };
  }
  /**
   * Generates a non-PHI, read-only operational insight for a consultation window queue.
   * Falls back deterministically if GEMINI_API_KEY is absent, times out (>3s), or returns invalid output.
   * NEVER alters queue positions, diagnoses patients, or receives PHI.
   */
  async getOperationalAdvisory(input: {
    waitingCount: number;
    completedCount: number;
    delayMinutes: number;
    averageDurationMinutes: number;
    extendsBeyondWindow: boolean;
  }): Promise<QueueAdvisorySummary> {
    const safeAvg = Math.max(5, Math.min(60, Math.round(input.averageDurationMinutes || 12)));
    const safeWaiting = Math.max(0, Math.round(input.waitingCount || 0));
    const safeDelay = Math.max(0, Math.round(input.delayMinutes || 0));
    const estimatedClearMinutes = safeWaiting * safeAvg + safeDelay;

    const fallback: QueueAdvisorySummary = {
      source: 'DETERMINISTIC_FALLBACK',
      averageMinutesPerPatient: safeAvg,
      estimatedClearMinutes,
      delaySummary:
        safeDelay > 0
          ? `Session is running approximately ${safeDelay} min behind schedule.`
          : 'Session is currently on schedule.',
      recommendation: input.extendsBeyondWindow
        ? 'Consider alerting later queue patients or pausing new walk-ins.'
        : 'Current pace fits within the configured consultation window.',
    };

    const apiKey = process.env.GEMINI_API_KEY?.trim();
    if (!apiKey) {
      return fallback;
    }

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 3000);
    try {
      const prompt = [
        'You are a healthcare operations assistant. Return ONLY valid JSON with keys "delaySummary" and "recommendation" (each under 160 chars).',
        'Do not make clinical diagnoses or urgency decisions.',
        `Metrics (no PHI): waiting=${safeWaiting}, completed=${input.completedCount}, delayMinutes=${safeDelay}, avgDurationMin=${safeAvg}, extendsBeyondWindow=${Boolean(input.extendsBeyondWindow)}.`,
      ].join('\n');

      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${encodeURIComponent(apiKey)}`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          signal: controller.signal,
          body: JSON.stringify({
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: { responseMimeType: 'application/json', maxOutputTokens: 200 },
          }),
        },
      );
      if (!res.ok) return fallback;
      const body: any = await res.json();
      const rawText = body?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (typeof rawText !== 'string') return fallback;
      const parsed = JSON.parse(rawText);
      if (
        typeof parsed?.delaySummary !== 'string' ||
        typeof parsed?.recommendation !== 'string' ||
        parsed.delaySummary.length === 0 ||
        parsed.recommendation.length === 0
      ) {
        return fallback;
      }
      return {
        source: 'GEMINI',
        averageMinutesPerPatient: safeAvg,
        estimatedClearMinutes,
        delaySummary: parsed.delaySummary.slice(0, 180),
        recommendation: parsed.recommendation.slice(0, 180),
      };
    } catch {
      return fallback;
    } finally {
      clearTimeout(timer);
    }
  }
}
