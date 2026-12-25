import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import { QueueGateway, QueueRealtimeEventType } from './queue.gateway';
import { QueueNotificationService } from './queue-notification.service';
import { QueueAdvisoryService } from './queue-advisory.service';
import { GeminiEvaluationWorkerService } from './gemini-evaluation-worker.service';
import {
  DEFAULT_SENIOR_AGE_THRESHOLD,
  isSeniorEligibleOnDate,
} from '../utils/senior-eligibility.util';
import {
  ApplyOptimizationDto,
  BookWindowDto,
  LockQueueEntryDto,
  PatientQueueStatusDto,
  QueueEntryViewDto,
  QueueSessionResponseDto,
  ReorderQueueEntryDto,
  SetQueuePriorityDto,
  UpdateQueueDelayDto,
  UpdateQueuePolicyDto,
  UpdateQueueStateDto,
  WalkInQueueDto,
} from '../../presentation/dto/queue.dto';

export const DEFAULT_VISIT_DURATION_MINUTES: Record<string, number> = {
  GENERAL: 12,
  FOLLOW_UP: 8,
  COMPLEX: 20,
};

export interface QueueCalcEntry {
  id: string;
  queueNumber: number;
  currentPosition: number | null;
  isPositionLocked: boolean;
  priorityLevel: 'ROUTINE' | 'DOCTOR_PRIORITY' | string;
  status: string;
  durationMinutes: number;
  visitCategory?: string;
  consultationStartAt?: Date | null;
  checkedInAt?: Date | null;
  displacedCount?: number;
}

export interface BreakInterval {
  startUtc: Date;
  endUtc: Date;
}

export interface QueueCalcResult {
  id: string;
  currentPosition: number;
  patientsAhead: number;
  etaStartUtc: Date;
  etaEndUtc: Date;
  extendsBeyondWindow: boolean;
}

const ACTIVE_WAITING_STATUSES = ['SCHEDULED', 'CONFIRMED', 'CHECKED_IN', 'RESCHEDULED'];
const TERMINAL_STATUSES = ['COMPLETED', 'CANCELLED', 'NO_SHOW'];
const ETA_DISCLAIMER =
  'Estimated consultation time range. Actual start time may shift based on consultation duration and urgent clinical needs.';

/**
 * Pure, deterministic ETA & queue position calculator.
 * Independent of Gemini / any external AI service.
 */
export function calculateQueueEtas(params: {
  entries: QueueCalcEntry[];
  windowStartUtc: Date;
  windowEndUtc: Date;
  nowUtc: Date;
  delayMinutes?: number;
  breaks?: BreakInterval[];
  maxStarvationDisplacements?: number;
}): QueueCalcResult[] {
  const {
    entries,
    windowStartUtc,
    windowEndUtc,
    nowUtc,
    delayMinutes = 0,
    breaks = [],
    maxStarvationDisplacements = 2,
  } = params;

  const activeEntries = entries.filter((e) => !TERMINAL_STATUSES.includes(e.status));
  const inProgress = activeEntries.filter((e) => e.status === 'IN_PROGRESS');
  const waiting = activeEntries.filter((e) => !inProgress.includes(e));

  // Separate locked vs unlocked waiting entries so locked entries never auto-move
  const lockedPositions = new Map<number, QueueCalcEntry>();
  const unlockedRoutine: QueueCalcEntry[] = [];
  const unlockedPriority: QueueCalcEntry[] = [];

  for (const entry of waiting) {
    if (entry.isPositionLocked && entry.currentPosition && entry.currentPosition > 0) {
      lockedPositions.set(entry.currentPosition, entry);
    } else if (entry.priorityLevel === 'DOCTOR_PRIORITY') {
      unlockedPriority.push(entry);
    } else {
      unlockedRoutine.push(entry);
    }
  }

  const byOrder = (a: QueueCalcEntry, b: QueueCalcEntry) => {
    const posA = a.currentPosition ?? Number.MAX_SAFE_INTEGER;
    const posB = b.currentPosition ?? Number.MAX_SAFE_INTEGER;
    if (posA !== posB) return posA - posB;
    return a.queueNumber - b.queueNumber;
  };
  unlockedRoutine.sort(byOrder);
  unlockedPriority.sort(byOrder);

  // Merge priority with starvation protection: a routine patient displaced >= cap goes ahead
  const orderedUnlocked: QueueCalcEntry[] = [];
  let rIdx = 0;
  let pIdx = 0;
  while (pIdx < unlockedPriority.length || rIdx < unlockedRoutine.length) {
    if (rIdx < unlockedRoutine.length && (unlockedRoutine[rIdx].displacedCount ?? 0) >= maxStarvationDisplacements) {
      orderedUnlocked.push(unlockedRoutine[rIdx++]);
    } else if (pIdx < unlockedPriority.length) {
      orderedUnlocked.push(unlockedPriority[pIdx++]);
    } else {
      orderedUnlocked.push(unlockedRoutine[rIdx++]);
    }
  }

  const finalOrder: QueueCalcEntry[] = [];
  for (const entry of inProgress) {
    finalOrder.push(entry);
  }

  let slotIndex = finalOrder.length + 1;
  let uIdx = 0;
  const totalCount = inProgress.length + waiting.length;
  while (slotIndex <= totalCount) {
    if (lockedPositions.has(slotIndex)) {
      finalOrder.push(lockedPositions.get(slotIndex)!);
      lockedPositions.delete(slotIndex);
    } else if (uIdx < orderedUnlocked.length) {
      finalOrder.push(orderedUnlocked[uIdx++]);
    } else {
      // Fallback for any locked position beyond totalCount
      const remaining = Array.from(lockedPositions.values()).sort(byOrder);
      finalOrder.push(...remaining);
      lockedPositions.clear();
      break;
    }
    slotIndex++;
  }
  if (lockedPositions.size > 0) {
    finalOrder.push(...Array.from(lockedPositions.values()).sort(byOrder));
  }

  const advancePastBreaks = (cursorMs: number, durationMs: number): number => {
    let startMs = cursorMs;
    const sortedBreaks = [...breaks].sort((a, b) => a.startUtc.getTime() - b.startUtc.getTime());
    for (const brk of sortedBreaks) {
      const bStart = brk.startUtc.getTime();
      const bEnd = brk.endUtc.getTime();
      if (startMs < bEnd && startMs + durationMs > bStart) {
        startMs = bEnd;
      }
    }
    return startMs;
  };

  let cursorMs =
    Math.max(nowUtc.getTime(), windowStartUtc.getTime()) + Math.max(0, delayMinutes) * 60_000;

  // Account for remaining time of any currently IN_PROGRESS consultation
  for (const active of inProgress) {
    const durMin =
      active.durationMinutes ||
      DEFAULT_VISIT_DURATION_MINUTES[active.visitCategory || 'GENERAL'] ||
      12;
    const startMs = active.consultationStartAt?.getTime() ?? nowUtc.getTime();
    const expectedEndMs = Math.max(nowUtc.getTime(), startMs + durMin * 60_000);
    if (expectedEndMs > cursorMs) {
      cursorMs = expectedEndMs;
    }
  }

  const results: QueueCalcResult[] = [];
  for (let i = 0; i < finalOrder.length; i++) {
    const entry = finalOrder[i];
    const position = i + 1;
    const durMin =
      entry.durationMinutes ||
      DEFAULT_VISIT_DURATION_MINUTES[entry.visitCategory || 'GENERAL'] ||
      12;
    const durMs = durMin * 60_000;
    const bufferMin = durMin >= 20 ? 8 : 5;

    let etaStartMs: number;
    let etaEndMs: number;
    if (entry.status === 'IN_PROGRESS') {
      etaStartMs = entry.consultationStartAt?.getTime() ?? nowUtc.getTime();
      etaEndMs = Math.max(nowUtc.getTime(), etaStartMs + durMs);
    } else {
      etaStartMs = advancePastBreaks(cursorMs, durMs);
      etaEndMs = etaStartMs + (durMin + bufferMin) * 60_000;
      cursorMs = etaStartMs + durMs;
    }

    results.push({
      id: entry.id,
      currentPosition: position,
      patientsAhead: i,
      etaStartUtc: new Date(etaStartMs),
      etaEndUtc: new Date(etaEndMs),
      extendsBeyondWindow: etaEndMs > windowEndUtc.getTime(),
    });
  }

  return results;
}

@Injectable()
export class QueueEngineService {
  constructor(
    @Optional() private readonly db?: DatabaseService,
    @Optional() private readonly gateway?: QueueGateway,
    @Optional() private readonly notifier?: QueueNotificationService,
    @Optional() private readonly advisory?: QueueAdvisoryService,
    @Optional() private readonly geminiWorker?: GeminiEvaluationWorkerService,
  ) {}

  private normalizePolicy(raw: any): {
    enableSeniorPriority: boolean;
    seniorAgeThreshold: number;
    enableAccessibilityPriority: boolean;
    enableFollowUpOptimization: boolean;
    maxStarvationDisplacements: number;
    categoryDurations: Record<string, number>;
  } {
    const p = raw && typeof raw === 'object' ? raw : {};
    const durs = p.categoryDurations && typeof p.categoryDurations === 'object' ? p.categoryDurations : {};
    return {
      enableSeniorPriority:
        typeof p.enableSeniorPriority === 'boolean' ? p.enableSeniorPriority : true,
      seniorAgeThreshold: Math.max(
        55,
        Math.min(90, Number(p.seniorAgeThreshold ?? DEFAULT_SENIOR_AGE_THRESHOLD)),
      ),
      enableAccessibilityPriority: Boolean(p.enableAccessibilityPriority),
      enableFollowUpOptimization: Boolean(p.enableFollowUpOptimization),
      maxStarvationDisplacements: Math.max(1, Math.min(5, Number(p.maxStarvationDisplacements ?? 2))),
      categoryDurations: {
        GENERAL: Math.max(5, Math.min(90, Number(durs.GENERAL ?? DEFAULT_VISIT_DURATION_MINUTES.GENERAL))),
        FOLLOW_UP: Math.max(5, Math.min(90, Number(durs.FOLLOW_UP ?? DEFAULT_VISIT_DURATION_MINUTES.FOLLOW_UP))),
        COMPLEX: Math.max(5, Math.min(90, Number(durs.COMPLEX ?? DEFAULT_VISIT_DURATION_MINUTES.COMPLEX))),
      },
    };
  }

  /**
   * Resolves automatic age-based senior eligibility strictly from the
   * authoritative clinical subject's DOB on the facility-local consultation date.
   *
   * - SELF: reads patientProfile.dateOfBirth for the appointment's patientProfileId.
   * - FAMILY_MEMBER: reads familyMember.dateOfBirth strictly scoped to
   *   { id: familyMemberId, patientProfileId }. Never borrows the booking
   *   account holder's DOB. Returns false if DOB is missing/invalid or
   *   ownership does not match.
   * - PET: human senior policy does not apply. Returns false.
   * - Never trusts client-supplied seniorEligible/age values.
   */
  private async resolveAuthoritativeSeniorEligibility(
    tx: any,
    params: {
      recipientType: string;
      patientProfileId: string;
      familyMemberId?: string | null;
      petId?: string | null;
      consultationDate: Date | string;
      timeZone?: string;
      seniorAgeThreshold: number;
    },
  ): Promise<boolean> {
    if (Boolean(params.petId) || params.recipientType === 'PET' || !params.patientProfileId) {
      return false;
    }

    if (params.recipientType === 'FAMILY_MEMBER' || Boolean(params.familyMemberId)) {
      if (!params.familyMemberId) {
        return false;
      }
      const fmFinder = tx?.familyMember?.findFirst ?? tx?.familyMember?.findUnique;
      if (typeof fmFinder !== 'function') {
        return false;
      }
      const member = await fmFinder.call(tx.familyMember, {
        where: { id: params.familyMemberId },
        select: { id: true, patientProfileId: true, dateOfBirth: true, status: true },
      });
      if (
        !member ||
        member.patientProfileId !== params.patientProfileId ||
        (member.status && member.status !== 'ACTIVE')
      ) {
        return false;
      }
      return isSeniorEligibleOnDate(
        member.dateOfBirth,
        params.consultationDate,
        params.timeZone,
        params.seniorAgeThreshold,
      );
    }

    const finder = tx?.patientProfile?.findUnique ?? tx?.patientProfile?.findFirst;
    if (typeof finder !== 'function') {
      return false;
    }

    const profile = await finder.call(tx.patientProfile, {
      where: { id: params.patientProfileId },
      select: { dateOfBirth: true },
    });

    return isSeniorEligibleOnDate(
      profile?.dateOfBirth,
      params.consultationDate,
      params.timeZone,
      params.seniorAgeThreshold,
    );
  }

  private async broadcastQueueUpdate(slotId: string, eventType: QueueRealtimeEventType) {
    if (!this.db) return;
    try {
      const slot = await (this.db as any).generatedSlot.findUnique({
        where: { id: slotId },
        select: { id: true, delayMinutes: true, queueStatus: true },
      });
      const appts = await this.db.appointment.findMany({
        where: { slotId, isDeleted: false },
        include: { patientProfile: { select: { userId: true } } },
        orderBy: [{ currentPosition: 'asc' }, { queueNumber: 'asc' }],
      });
      const maxVersion = appts.reduce((m: number, a: any) => Math.max(m, Number(a.queueVersion ?? 0)), 0);
      this.gateway?.emitSessionEvent(slotId, eventType, maxVersion, {
        delayMinutes: Number(slot?.delayMinutes ?? 0),
        queueStatus: slot?.queueStatus || 'NOT_STARTED',
      });
      for (const a of appts) {
        const pos = a.currentPosition ?? a.queueNumber ?? 1;
        this.gateway?.emitPatientAppointmentUpdate(a.id, eventType, {
          queueNumber: a.queueNumber ?? null,
          currentPosition: pos,
          patientsAhead: Math.max(0, pos - 1),
          status: a.status,
          etaStartUtc: a.etaStartUtc ? new Date(a.etaStartUtc).toISOString() : null,
          etaEndUtc: a.etaEndUtc ? new Date(a.etaEndUtc).toISOString() : null,
          delayMinutes: Number(slot?.delayMinutes ?? 0),
          queueVersion: Number(a.queueVersion ?? maxVersion),
        });
        if (
          this.notifier &&
          a.etaStartUtc &&
          a.patientProfile?.userId &&
          !TERMINAL_STATUSES.includes(a.status) &&
          a.status !== 'IN_PROGRESS'
        ) {
          await this.notifier.rescheduleDynamicReminder({
            appointmentId: a.id,
            userId: a.patientProfile.userId,
            etaStartUtc: new Date(a.etaStartUtc),
            queueNumber: a.queueNumber ?? pos,
            delayMinutes: Number(slot?.delayMinutes ?? 0),
          });
        }
      }
    } catch {
      // Never break queue mutation if real-time emit or notification fails
    }
  }

  private ensureDb(): DatabaseService {
    if (!this.db) {
      throw new BadRequestException('Database connection required for queue operations');
    }
    return this.db;
  }

  private zonedDateTimeToUtc(dateStr: string, timeStr: string, timeZone: string): Date {
    const [y, m, d] = dateStr.split('-').map(Number);
    const [hh, mm] = timeStr.split(':').map(Number);
    const utcGuess = Date.UTC(y, m - 1, d, hh, mm, 0);
    try {
      const dtf = new Intl.DateTimeFormat('en-US', {
        timeZone: timeZone || 'UTC',
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
        hour12: false,
      });
      const getOffsetMs = (ts: number) => {
        const parts = dtf.formatToParts(new Date(ts));
        const map: Record<string, number> = {};
        for (const p of parts) {
          if (p.type !== 'literal') map[p.type] = Number(p.value);
        }
        const h = map.hour === 24 ? 0 : map.hour;
        const asUtc = Date.UTC(map.year, map.month - 1, map.day, h, map.minute, map.second);
        return asUtc - ts;
      };
      const pass1 = utcGuess - getOffsetMs(utcGuess);
      return new Date(utcGuess - getOffsetMs(pass1));
    } catch {
      return new Date(utcGuess);
    }
  }

  private normalizeRoles(roles: any[] = []): string[] {
    return (roles || []).map((r) => String(r?.name ?? r ?? '').toUpperCase());
  }

  private async assertDoctorOrAdminForSlot(user: any, slotId: string): Promise<{ userId: string; slot: any }> {
    const db = this.ensureDb();
    const userId = typeof user === 'object' ? user.userId : user;
    const roles = this.normalizeRoles(typeof user === 'object' ? user.roles : []);
    const isAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));

    const slot = await (db as any).generatedSlot.findUnique({
      where: { id: slotId },
      include: {
        schedule: {
          select: {
            id: true,
            doctorProfileId: true,
            facilityId: true,
            timezone: true,
            workingHours: true,
          },
        },
      },
    });
    if (!slot) {
      throw new NotFoundException(`Consultation window slot '${slotId}' not found`);
    }

    if (!isAdmin) {
      const doctor = await db.doctorProfile.findFirst({
        where: { userId, isDeleted: false },
        select: { id: true, verificationStatus: true },
      });
      if (!doctor || slot.schedule?.doctorProfileId !== doctor.id) {
        throw new ForbiddenException('Forbidden: You do not own this consultation window');
      }
    }

    return { userId, slot };
  }

  private getWindowBoundsUtc(slot: any): { windowStartUtc: Date; windowEndUtc: Date; breaks: BreakInterval[] } {
    const tz = slot.schedule?.timezone || 'UTC';
    const slotDateStr = new Date(slot.slotDate).toISOString().split('T')[0];
    const windowStartUtc = this.zonedDateTimeToUtc(slotDateStr, slot.startTime, tz);
    const windowEndUtc = this.zonedDateTimeToUtc(slotDateStr, slot.endTime, tz);

    const dayOfWeek = new Date(`${slotDateStr}T00:00:00.000Z`).getUTCDay();
    const breaks: BreakInterval[] = [];
    for (const wh of slot.schedule?.workingHours || []) {
      if (wh.dayOfWeek === dayOfWeek && wh.isEnabled && wh.breakStart && wh.breakEnd) {
        breaks.push({
          startUtc: this.zonedDateTimeToUtc(slotDateStr, wh.breakStart, tz),
          endUtc: this.zonedDateTimeToUtc(slotDateStr, wh.breakEnd, tz),
        });
      }
    }
    return { windowStartUtc, windowEndUtc, breaks };
  }

  private async recalculateAndPersist(
    tx: any,
    slot: any,
    performedBy?: string,
    auditAction = 'QUEUE_RECALCULATED',
    reason?: string,
  ): Promise<void> {
    const appointments = await tx.appointment.findMany({
      where: { slotId: slot.id, isDeleted: false },
      orderBy: [{ currentPosition: 'asc' }, { queueNumber: 'asc' }, { createdAt: 'asc' }],
    });

    const policy = this.normalizePolicy(slot.priorityPolicy);
    const isAutonomous = (slot.queueMode || 'MANUAL') === 'AUTONOMOUS';
    const maxVersion = appointments.reduce((m: number, a: any) => Math.max(m, Number(a.queueVersion ?? 0)), 0);
    const nextVersion = maxVersion + 1;

    // In AUTONOMOUS mode, apply all enabled doctor-approved priority policies.
    // In MANUAL mode, apply ONLY automatic age-based senior priority (when
    // enableSeniorPriority is active, default true) without enabling unrelated
    // autonomous optimizations (accessibility / follow-up reordering).
    const isPolicyOrExplicitReorder =
      reason === 'Queue policy updated' || reason === 'Doctor priority changed';
    const hasUnseatedHigherPriority = appointments.some(
      (a: any) =>
        Number(a.queueVersion ?? 0) === 0 &&
        !TERMINAL_STATUSES.includes(a.status) &&
        a.status !== 'IN_PROGRESS' &&
        (a.priorityLevel === 'DOCTOR_PRIORITY' ||
          (policy.enableSeniorPriority && Boolean(a.seniorEligible)) ||
          (isAutonomous && policy.enableAccessibilityPriority && Boolean(a.accessibilityFlag))),
    );
    const shouldReorderForPolicy =
      Boolean(this.advisory) &&
      (isAutonomous || policy.enableSeniorPriority) &&
      (isPolicyOrExplicitReorder || hasUnseatedHigherPriority);
    let workingAppointments = [...appointments];
    let reorderedByPolicy = false;
    const autoMoved: Array<{
      appointmentId: string;
      from: number;
      to: number;
      reasonCode: string;
      auditAction: 'AUTONOMOUS_REORDER' | 'SENIOR_PRIORITY_REORDER';
    }> = [];
    if (shouldReorderForPolicy && this.advisory) {
      const candidateEntries = appointments.map((a: any, idx: number) => ({
        appointmentId: a.id,
        queueNumber: a.queueNumber ?? idx + 1,
        currentPosition: a.currentPosition ?? idx + 1,
        isPositionLocked: Boolean(a.isPositionLocked),
        priorityLevel: a.priorityLevel || 'ROUTINE',
        visitCategory: a.visitCategory || 'GENERAL',
        seniorEligible: Boolean(a.seniorEligible),
        accessibilityFlag: Boolean(a.accessibilityFlag),
        displacedCount: Number(a.displacedCount ?? 0),
        status: a.status,
      }));
      const plan = this.advisory.buildOptimizationPlan({
        entries: candidateEntries,
        queueVersion: maxVersion,
        enableSeniorPriority: policy.enableSeniorPriority,
        enableAccessibilityPriority: isAutonomous ? policy.enableAccessibilityPriority : false,
        enableFollowUpOptimization: isAutonomous ? policy.enableFollowUpOptimization : false,
        maxStarvationDisplacements: policy.maxStarvationDisplacements,
      });
      const validation = this.advisory.validateOptimizationPlan({
        currentEntries: candidateEntries,
        proposedOrderedIds: plan.recommendedOrder
          .filter((r) => {
            const found = appointments.find((a: any) => a.id === r.appointmentId);
            return found && found.status !== 'IN_PROGRESS';
          })
          .map((r) => r.appointmentId),
        expectedQueueVersion: maxVersion,
        currentQueueVersion: maxVersion,
      });
      if (validation.valid) {
        reorderedByPolicy = true;
        const orderMap = new Map(plan.recommendedOrder.map((r) => [r.appointmentId, r.toPosition]));
        for (const r of plan.recommendedOrder) {
          if (r.fromPosition !== r.toPosition) {
            autoMoved.push({
              appointmentId: r.appointmentId,
              from: r.fromPosition,
              to: r.toPosition,
              reasonCode: r.reasonCode,
              auditAction: isAutonomous ? 'AUTONOMOUS_REORDER' : 'SENIOR_PRIORITY_REORDER',
            });
          }
        }
        workingAppointments.sort((a: any, b: any) => {
          const rankA = a.status === 'IN_PROGRESS' ? 0 : (orderMap.get(a.id) ?? 9999);
          const rankB = b.status === 'IN_PROGRESS' ? 0 : (orderMap.get(b.id) ?? 9999);
          return rankA - rankB;
        });
      }
    }

    const { windowStartUtc, windowEndUtc, breaks } = this.getWindowBoundsUtc(slot);
    const calcEntries: QueueCalcEntry[] = workingAppointments.map((a: any, idx: number) => {
      const cat = a.visitCategory || 'GENERAL';
      const dur = policy.categoryDurations[cat] ?? Number(a.durationMinutes || 12);
      return {
        id: a.id,
        queueNumber: a.queueNumber ?? 0,
        currentPosition:
          a.status === 'IN_PROGRESS' || Boolean(a.isPositionLocked)
            ? a.currentPosition ?? idx + 1
            : reorderedByPolicy
              ? idx + 1
              : a.currentPosition ?? null,
        isPositionLocked: Boolean(a.isPositionLocked),
        priorityLevel: a.priorityLevel || 'ROUTINE',
        status: a.status,
        durationMinutes: dur,
        visitCategory: cat,
        consultationStartAt: a.consultationStartAt ? new Date(a.consultationStartAt) : null,
        checkedInAt: a.checkedInAt ? new Date(a.checkedInAt) : null,
        displacedCount: Number(a.displacedCount ?? 0),
      };
    });

    const recalculated = calculateQueueEtas({
      entries: calcEntries,
      windowStartUtc,
      windowEndUtc,
      nowUtc: new Date(),
      delayMinutes: Number(slot.delayMinutes ?? 0),
      breaks,
      maxStarvationDisplacements: policy.maxStarvationDisplacements,
    });

    const waitingCount = workingAppointments.filter((a: any) => !TERMINAL_STATUSES.includes(a.status) && a.status !== 'IN_PROGRESS').length;
    const confidenceMinutes = Math.min(15, Math.max(5, Math.round(5 + waitingCount * 0.8)));

    const prevPosById = new Map<string, number>(appointments.map((a: any) => [a.id, Number(a.currentPosition ?? 0)]));
    for (const r of recalculated) {
      const oldPos = prevPosById.get(r.id) ?? r.currentPosition;
      const wasPushedBack = reorderedByPolicy && r.currentPosition > oldPos && oldPos > 0;
      const prevDisplaced = Number(appointments.find((a: any) => a.id === r.id)?.displacedCount ?? 0);
      await tx.appointment.update({
        where: { id: r.id },
        data: {
          currentPosition: r.currentPosition,
          etaStartUtc: r.etaStartUtc,
          etaEndUtc: r.etaEndUtc,
          etaConfidenceMinutes: confidenceMinutes,
          ...(wasPushedBack ? { displacedCount: prevDisplaced + 1 } : {}),
          queueVersion: nextVersion,
        },
      });
    }

    for (const m of autoMoved) {
      await tx.queueAuditEvent.create({
        data: {
          slotId: slot.id,
          appointmentId: m.appointmentId,
          action: m.auditAction,
          performedBy: 'SMARTQUEUE_POLICY_ENGINE',
          previousPosition: m.from,
          newPosition: m.to,
          reason: m.reasonCode,
          metadata: { queueVersion: nextVersion, queueMode: slot.queueMode || 'MANUAL' },
        },
      });
    }

    await tx.queueAuditEvent.create({
      data: {
        slotId: slot.id,
        action: auditAction,
        performedBy: performedBy || null,
        reason: reason || null,
        metadata: { queueVersion: nextVersion, activeCount: recalculated.length, queueMode: slot.queueMode || 'MANUAL' },
      },
    });
  }

  async bookConsultationWindow(user: any, dto: BookWindowDto): Promise<PatientQueueStatusDto> {
    const db = this.ensureDb();
    const userId = typeof user === 'object' ? user.userId : user;
    const roles = this.normalizeRoles(typeof user === 'object' ? user.roles : []);
    const isAdmin = roles.some((r) => ['ADMIN', 'SUPER_ADMIN', 'FACILITY_ADMIN'].includes(r));

    // Resolve patient profile
    let patientProfileId = dto.patientProfileId;
    if (!patientProfileId) {
      const ownProfile = await db.patientProfile.findFirst({
        where: { userId },
        select: { id: true },
      });
      if (!ownProfile) {
        throw new BadRequestException('Patient profile is required to book a consultation window');
      }
      patientProfileId = ownProfile.id;
    } else if (!isAdmin) {
      const ownProfile = await db.patientProfile.findFirst({
        where: { id: patientProfileId, userId },
        select: { id: true },
      });
      if (!ownProfile) {
        throw new ForbiddenException('You can only book appointments for your own account, family members, or pets');
      }
    }

    // Strict identity isolation for FAMILY_MEMBER and PET
    const recipientType = dto.recipientType || (dto.petId ? 'PET' : dto.familyMemberId ? 'FAMILY_MEMBER' : 'SELF');
    if (recipientType === 'FAMILY_MEMBER' && !dto.familyMemberId) {
      throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
    }
    if (recipientType === 'PET' && !dto.petId) {
      throw new BadRequestException('petId is required when recipientType is PET');
    }
    if (dto.familyMemberId && dto.petId) {
      throw new BadRequestException('Cannot specify both familyMemberId and petId on the same booking');
    }

    // Idempotent retry check
    const idemTag = dto.idempotencyKey ? `[IDEM:${dto.idempotencyKey}]` : null;
    if (idemTag) {
      const existing = await db.appointment.findFirst({
        where: {
          slotId: dto.slotId,
          patientProfileId,
          isDeleted: false,
          notes: { contains: idemTag },
        },
      });
      if (existing) {
        return this.buildPatientStatusFromAppointment(existing, dto.slotId);
      }
    }

    const durationMinutes =
      DEFAULT_VISIT_DURATION_MINUTES[dto.visitCategory || 'GENERAL'] || 12;

    const created = await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${dto.slotId} FOR UPDATE`;
      const slot = await tx.generatedSlot.findUnique({
        where: { id: dto.slotId },
        include: {
          schedule: {
            select: {
              id: true,
              doctorProfileId: true,
              facilityId: true,
              timezone: true,
              workingHours: true,
            },
          },
        },
      });
      if (!slot) {
        throw new NotFoundException(`Consultation window slot '${dto.slotId}' not found`);
      }
      if ((slot.slotMode || 'FIXED_SLOT') !== 'CONSULTATION_WINDOW') {
        throw new BadRequestException('Selected slot is a fixed-time slot, not a consultation window');
      }
      if (slot.status === 'CANCELLED' || slot.status === 'BLOCKED') {
        throw new ConflictException(`Consultation window is not bookable (status: ${slot.status})`);
      }

      const maxCap = Math.max(1, Number(slot.maxCapacity ?? 1));
      const bookedCount = Number(slot.bookedCount ?? 0);
      if (bookedCount >= maxCap) {
        throw new ConflictException('Consultation window is full. Please choose another available window.');
      }

      const maxQueueRow = await tx.appointment.aggregate({
        where: { slotId: slot.id },
        _max: { queueNumber: true },
      });
      const nextQueueNumber = Number(maxQueueRow?._max?.queueNumber ?? 0) + 1;
      const apptNumber = `APT-Q-${Date.now()}-${Math.floor(Math.random() * 1000)}`;

      const mergedNotes = [dto.notes?.trim(), idemTag].filter(Boolean).join(' ') || null;

      const slotPolicy = this.normalizePolicy(slot.priorityPolicy);
      const seniorEligible = await this.resolveAuthoritativeSeniorEligibility(tx, {
        recipientType,
        patientProfileId: patientProfileId!,
        familyMemberId: dto.familyMemberId || null,
        petId: dto.petId || null,
        consultationDate: slot.slotDate,
        timeZone: slot.schedule.timezone || 'UTC',
        seniorAgeThreshold: slotPolicy.seniorAgeThreshold,
      });

      const appt = await tx.appointment.create({
        data: {
          appointmentNumber: apptNumber,
          patientProfileId: patientProfileId!,
          doctorProfileId: slot.schedule.doctorProfileId,
          facilityId: slot.schedule.facilityId || null,
          scheduleId: slot.scheduleId,
          slotId: slot.id,
          consultationServiceId: dto.consultationServiceId || slot.consultationServiceId || null,
          appointmentDate: slot.slotDate,
          startTime: slot.startTime,
          endTime: slot.endTime,
          durationMinutes,
          timezone: slot.schedule.timezone || 'UTC',
          status: 'SCHEDULED',
          reason: dto.reason?.trim() || null,
          notes: mergedNotes,
          bookedBy: userId,
          recipientType,
          familyMemberId: dto.familyMemberId || null,
          petId: dto.petId || null,
          queueNumber: nextQueueNumber,
          currentPosition: nextQueueNumber,
          priorityLevel: 'ROUTINE',
          visitCategory: dto.visitCategory || 'GENERAL',
          seniorEligible,
          accessibilityFlag: Boolean(dto.accessibilityFlag),
          isPositionLocked: false,
        },
      });

      const newBookedCount = bookedCount + 1;
      await tx.generatedSlot.update({
        where: { id: slot.id },
        data: {
          bookedCount: newBookedCount,
          status: newBookedCount >= maxCap ? 'BOOKED' : 'AVAILABLE',
        },
      });

      await tx.queueAuditEvent.create({
        data: {
          slotId: slot.id,
          appointmentId: appt.id,
          action: 'WINDOW_BOOKED',
          performedBy: userId,
          newPosition: nextQueueNumber,
          metadata: { queueNumber: nextQueueNumber, recipientType },
        },
      });

      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED', 'Patient booked window');
      return tx.appointment.findUnique({ where: { id: appt.id } });
    });

    await this.broadcastQueueUpdate(dto.slotId, 'BOOKING_CONFIRMED');
    return this.buildPatientStatusFromAppointment(created, dto.slotId);
  }

  private async buildPatientStatusFromAppointment(appt: any, slotId: string): Promise<PatientQueueStatusDto> {
    const db = this.ensureDb();
    const slot = await (db as any).generatedSlot.findUnique({
      where: { id: slotId },
      include: { schedule: { select: { timezone: true, workingHours: true } } },
    });
    const { windowEndUtc } = slot ? this.getWindowBoundsUtc(slot) : { windowEndUtc: new Date() };
    const position = appt.currentPosition ?? appt.queueNumber ?? 1;
    const etaEnd = appt.etaEndUtc ? new Date(appt.etaEndUtc) : null;
    return {
      appointmentId: appt.id,
      slotId,
      queueNumber: appt.queueNumber ?? null,
      currentPosition: position,
      patientsAhead: Math.max(0, position - 1),
      status: appt.status,
      queueStatus: slot?.queueStatus || 'NOT_STARTED',
      delayMinutes: Number(slot?.delayMinutes ?? 0),
      etaStartUtc: appt.etaStartUtc ? new Date(appt.etaStartUtc).toISOString() : null,
      etaEndUtc: etaEnd ? etaEnd.toISOString() : null,
      etaConfidenceMinutes: Number(appt.etaConfidenceMinutes ?? 5),
      extendsBeyondWindow: etaEnd ? etaEnd.getTime() > windowEndUtc.getTime() : false,
      estimatedRangeDisclaimer: ETA_DISCLAIMER,
      queueVersion: Number(appt.queueVersion ?? 0),
    };
  }

  async getPatientQueueStatus(user: any, appointmentId: string): Promise<PatientQueueStatusDto> {
    const db = this.ensureDb();
    const userId = typeof user === 'object' ? user.userId : user;
    const appt = await db.appointment.findUnique({ where: { id: appointmentId } });
    if (!appt || appt.isDeleted) {
      throw new NotFoundException('Appointment not found');
    }
    const ownProfile = await db.patientProfile.findFirst({
      where: { id: appt.patientProfileId, userId },
      select: { id: true },
    });
    if (!ownProfile) {
      throw new ForbiddenException('You can only view queue status for your own appointments');
    }
    if (!appt.slotId) {
      throw new BadRequestException('This appointment is not linked to a queue window');
    }
    return this.buildPatientStatusFromAppointment(appt, appt.slotId);
  }

  async getDoctorQueueSession(user: any, slotId: string): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    const { windowEndUtc } = this.getWindowBoundsUtc(slot);

    const appointments = await db.appointment.findMany({
      where: { slotId, isDeleted: false },
      include: {
        patientProfile: { select: { firstName: true, lastName: true } },
        familyMember: { select: { fullName: true } },
        pet: { select: { name: true } },
      },
      orderBy: [{ currentPosition: 'asc' }, { queueNumber: 'asc' }, { createdAt: 'asc' }],
    });

    let maxVersion = 0;
    const entries: QueueEntryViewDto[] = appointments.map((a: any, idx: number) => {
      maxVersion = Math.max(maxVersion, Number(a.queueVersion ?? 0));
      const etaEnd = a.etaEndUtc ? new Date(a.etaEndUtc) : null;
      const patientName =
        a.recipientType === 'PET'
          ? a.pet?.name || 'Pet Patient'
          : a.recipientType === 'FAMILY_MEMBER'
            ? a.familyMember?.fullName || 'Family Member'
            : [a.patientProfile?.firstName, a.patientProfile?.lastName].filter(Boolean).join(' ') || 'Patient';
      const pos = a.currentPosition ?? idx + 1;
      return {
        appointmentId: a.id,
        appointmentNumber: a.appointmentNumber,
        queueNumber: a.queueNumber ?? null,
        currentPosition: pos,
        patientsAhead: Math.max(0, pos - 1),
        isPositionLocked: Boolean(a.isPositionLocked),
        priorityLevel: a.priorityLevel || 'ROUTINE',
        status: a.status,
        etaStartUtc: a.etaStartUtc ? new Date(a.etaStartUtc).toISOString() : null,
        etaEndUtc: etaEnd ? etaEnd.toISOString() : null,
        extendsBeyondWindow: etaEnd ? etaEnd.getTime() > windowEndUtc.getTime() : false,
        checkedInAt: a.checkedInAt ? new Date(a.checkedInAt).toISOString() : null,
        consultationStartAt: a.consultationStartAt ? new Date(a.consultationStartAt).toISOString() : null,
        consultationEndAt: a.consultationEndAt ? new Date(a.consultationEndAt).toISOString() : null,
        queueVersion: Number(a.queueVersion ?? 0),
        recipientType: a.recipientType,
        patientName,
        reason: a.reason || null,
        visitCategory: a.visitCategory || 'GENERAL',
        seniorEligible: Boolean(a.seniorEligible),
        accessibilityFlag: Boolean(a.accessibilityFlag),
        etaConfidenceMinutes: Number(a.etaConfidenceMinutes ?? 5),
        displacedCount: Number(a.displacedCount ?? 0),
      };
    });

    const maxCap = Math.max(1, Number(slot.maxCapacity ?? 1));
    const booked = entries.filter((e) => !['CANCELLED', 'NO_SHOW'].includes(e.status)).length;
    return {
      slotId: slot.id,
      scheduleId: slot.scheduleId,
      slotDate: new Date(slot.slotDate).toISOString().split('T')[0],
      startTime: slot.startTime,
      endTime: slot.endTime,
      timezone: slot.schedule?.timezone || 'UTC',
      slotMode: slot.slotMode || 'FIXED_SLOT',
      maxCapacity: maxCap,
      bookedCount: booked,
      remainingCapacity: Math.max(0, maxCap - booked),
      delayMinutes: Number(slot.delayMinutes ?? 0),
      queueStatus: slot.queueStatus || 'NOT_STARTED',
      queueMode: slot.queueMode || 'MANUAL',
      priorityPolicy: this.normalizePolicy(slot.priorityPolicy),
      queueVersion: maxVersion,
      entries,
    };
  }

  async updateQueueState(user: any, slotId: string, dto: UpdateQueueStateDto): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.generatedSlot.update({
        where: { id: slotId },
        data: { queueStatus: dto.queueStatus },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          action: `QUEUE_${dto.queueStatus}`,
          performedBy: userId,
          reason: dto.reason || null,
        },
      });
      await this.recalculateAndPersist(tx, { ...slot, queueStatus: dto.queueStatus }, userId, 'QUEUE_RECALCULATED');
    });
    return this.getDoctorQueueSession(user, slotId);
  }

  async updateDelay(user: any, slotId: string, dto: UpdateQueueDelayDto): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      const updatedSlot = await tx.generatedSlot.update({
        where: { id: slotId },
        data: { delayMinutes: dto.delayMinutes },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          action: 'DELAY_UPDATED',
          performedBy: userId,
          reason: dto.reason || null,
          metadata: { delayMinutes: dto.delayMinutes },
        },
      });
      await this.recalculateAndPersist(
        tx,
        { ...slot, delayMinutes: updatedSlot.delayMinutes },
        userId,
        'QUEUE_RECALCULATED',
        `Delay set to ${dto.delayMinutes} min`,
      );
    });
    await this.broadcastQueueUpdate(slotId, 'DOCTOR_DELAYED');
    return this.getDoctorQueueSession(user, slotId);
  }

  async checkInEntry(user: any, slotId: string, appointmentId: string): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.appointment.update({
        where: { id: appointmentId },
        data: { status: 'CONFIRMED', checkedInAt: new Date() },
      });
      await tx.queueAuditEvent.create({
        data: { slotId, appointmentId, action: 'CHECKED_IN', performedBy: userId },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED', 'Patient checked in');
    });
    return this.getDoctorQueueSession(user, slotId);
  }

  async startConsultation(user: any, slotId: string, appointmentId: string): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.appointment.update({
        where: { id: appointmentId },
        data: { status: 'IN_PROGRESS', consultationStartAt: new Date() },
      });
      await tx.generatedSlot.update({ where: { id: slotId }, data: { queueStatus: 'ACTIVE' } });
      await tx.queueAuditEvent.create({
        data: { slotId, appointmentId, action: 'CONSULTATION_STARTED', performedBy: userId },
      });
      await this.recalculateAndPersist(tx, { ...slot, queueStatus: 'ACTIVE' }, userId, 'QUEUE_RECALCULATED');
    });
    await this.broadcastQueueUpdate(slotId, 'CONSULTATION_STARTED');
    return this.getDoctorQueueSession(user, slotId);
  }

  async completeConsultation(user: any, slotId: string, appointmentId: string): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.appointment.update({
        where: { id: appointmentId },
        data: { status: 'COMPLETED', consultationEndAt: new Date() },
      });
      await tx.queueAuditEvent.create({
        data: { slotId, appointmentId, action: 'CONSULTATION_COMPLETED', performedBy: userId },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED');
    });
    await this.broadcastQueueUpdate(slotId, 'CONSULTATION_COMPLETED');
    // Non-blocking debounced eligibility & evaluation trigger (never delays doctor UI)
    try {
      const doctorProfileId = slot?.schedule?.doctorProfileId;
      if (doctorProfileId) {
        this.geminiWorker?.notifyConsultationCompleted(doctorProfileId, 'GENERAL');
      }
    } catch {
      // Never break consultation completion on background trigger error
    }
    return this.getDoctorQueueSession(user, slotId);
  }

  async markNoShow(user: any, slotId: string, appointmentId: string): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.appointment.update({
        where: { id: appointmentId },
        data: { status: 'NO_SHOW' },
      });
      await tx.queueAuditEvent.create({
        data: { slotId, appointmentId, action: 'NO_SHOW', performedBy: userId },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED');
    });
    return this.getDoctorQueueSession(user, slotId);
  }

  async cancelWindowBooking(
    user: any,
    slotId: string,
    appointmentId: string,
    reason?: string,
  ): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      const appt = await tx.appointment.findUnique({ where: { id: appointmentId } });
      if (!appt || appt.slotId !== slotId) {
        throw new NotFoundException('Appointment not found in this consultation window');
      }
      if (appt.status === 'CANCELLED') return;

      await tx.appointment.update({
        where: { id: appointmentId },
        data: {
          status: 'CANCELLED',
          cancelledAt: new Date(),
          cancelledBy: userId,
          cancellationReason: reason || 'Cancelled from queue',
        },
      });
      const currentBooked = Math.max(0, Number(slot.bookedCount ?? 1) - 1);
      await tx.generatedSlot.update({
        where: { id: slotId },
        data: {
          bookedCount: currentBooked,
          status: slot.status === 'BOOKED' && currentBooked < Number(slot.maxCapacity ?? 1) ? 'AVAILABLE' : slot.status,
        },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          appointmentId,
          action: 'BOOKING_CANCELLED',
          performedBy: userId,
          previousPosition: appt.currentPosition ?? null,
          reason: reason || null,
        },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED', 'Capacity released on cancel');
    });
    await this.broadcastQueueUpdate(slotId, 'BOOKING_CANCELLED');
    return this.getDoctorQueueSession(user, slotId);
  }

  async reorderEntry(
    user: any,
    slotId: string,
    appointmentId: string,
    dto: ReorderQueueEntryDto,
  ): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      const appt = await tx.appointment.findUnique({ where: { id: appointmentId } });
      if (!appt || appt.slotId !== slotId) {
        throw new NotFoundException('Appointment not found in this queue');
      }
      const prevPos = appt.currentPosition ?? null;
      await tx.appointment.update({
        where: { id: appointmentId },
        data: { currentPosition: dto.newPosition, isPositionLocked: true },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          appointmentId,
          action: 'MANUAL_REORDER',
          performedBy: userId,
          previousPosition: prevPos,
          newPosition: dto.newPosition,
          reason: dto.reason || null,
        },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED', 'Manual reorder');
    });
    await this.broadcastQueueUpdate(slotId, 'QUEUE_REORDERED');
    return this.getDoctorQueueSession(user, slotId);
  }

  async setEntryLock(
    user: any,
    slotId: string,
    appointmentId: string,
    dto: LockQueueEntryDto,
  ): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.appointment.update({
        where: { id: appointmentId },
        data: { isPositionLocked: dto.isLocked },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          appointmentId,
          action: dto.isLocked ? 'POSITION_LOCKED' : 'POSITION_UNLOCKED',
          performedBy: userId,
          reason: dto.reason || null,
        },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED');
    });
    return this.getDoctorQueueSession(user, slotId);
  }

  async setEntryPriority(
    user: any,
    slotId: string,
    appointmentId: string,
    dto: SetQueuePriorityDto,
  ): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.appointment.update({
        where: { id: appointmentId },
        data: { priorityLevel: dto.priorityLevel },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          appointmentId,
          action: 'PRIORITY_UPDATED',
          performedBy: userId,
          reason: dto.reason || null,
          metadata: { priorityLevel: dto.priorityLevel },
        },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED', 'Doctor priority changed');
    });
    return this.getDoctorQueueSession(user, slotId);
  }

  async addWalkIn(user: any, slotId: string, dto: WalkInQueueDto): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      const freshSlot = await tx.generatedSlot.findUnique({ where: { id: slotId } });
      const maxCap = Math.max(1, Number(freshSlot?.maxCapacity ?? slot.maxCapacity ?? 1));
      const curBooked = Number(freshSlot?.bookedCount ?? slot.bookedCount ?? 0);
      if (curBooked >= maxCap) {
        throw new ConflictException(`Cannot add walk-in: consultation window is at full capacity (${curBooked}/${maxCap}).`);
      }
      const maxQueueRow = await tx.appointment.aggregate({
        where: { slotId },
        _max: { queueNumber: true },
      });
      const nextQueueNumber = Number(maxQueueRow?._max?.queueNumber ?? 0) + 1;
      const walkInRecipientType =
        dto.recipientType || (dto.petId ? 'PET' : dto.familyMemberId ? 'FAMILY_MEMBER' : 'SELF');
      const slotPolicy = this.normalizePolicy(freshSlot?.priorityPolicy ?? slot.priorityPolicy);
      const seniorEligible = await this.resolveAuthoritativeSeniorEligibility(tx, {
        recipientType: walkInRecipientType,
        patientProfileId: dto.patientProfileId,
        familyMemberId: dto.familyMemberId || null,
        petId: dto.petId || null,
        consultationDate: slot.slotDate,
        timeZone: slot.schedule.timezone || 'UTC',
        seniorAgeThreshold: slotPolicy.seniorAgeThreshold,
      });

      const appt = await tx.appointment.create({
        data: {
          appointmentNumber: `APT-WI-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
          patientProfileId: dto.patientProfileId,
          doctorProfileId: slot.schedule.doctorProfileId,
          facilityId: slot.schedule.facilityId || null,
          scheduleId: slot.scheduleId,
          slotId,
          consultationServiceId: slot.consultationServiceId || null,
          appointmentDate: slot.slotDate,
          startTime: slot.startTime,
          endTime: slot.endTime,
          durationMinutes: 12,
          timezone: slot.schedule.timezone || 'UTC',
          status: 'CONFIRMED',
          bookingSource: 'DIRECT',
          checkedInAt: new Date(),
          reason: dto.reason || 'Walk-in consultation',
          notes: '[WALK_IN]',
          bookedBy: userId,
          recipientType: walkInRecipientType,
          familyMemberId: dto.familyMemberId || null,
          petId: dto.petId || null,
          queueNumber: nextQueueNumber,
          currentPosition: nextQueueNumber,
          priorityLevel: dto.priorityLevel || 'ROUTINE',
          visitCategory: dto.visitCategory || 'GENERAL',
          seniorEligible,
          accessibilityFlag: Boolean(dto.accessibilityFlag),
        },
      });
      const nextBooked = curBooked + 1;
      await tx.generatedSlot.update({
        where: { id: slotId },
        data: {
          bookedCount: nextBooked,
          status: nextBooked >= maxCap ? 'BOOKED' : freshSlot?.status || 'AVAILABLE',
        },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          appointmentId: appt.id,
          action: 'WALK_IN_ADDED',
          performedBy: userId,
          newPosition: nextQueueNumber,
          reason: dto.reason || null,
        },
      });
      await this.recalculateAndPersist(
        tx,
        { ...slot, ...freshSlot, schedule: slot.schedule },
        userId,
        'QUEUE_RECALCULATED',
        'Walk-in added',
      );
    });
    await this.broadcastQueueUpdate(slotId, 'BOOKING_CONFIRMED');
    return this.getDoctorQueueSession(user, slotId);
  }

  async updateQueuePolicy(
    user: any,
    slotId: string,
    dto: UpdateQueuePolicyDto,
  ): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    const mergedPolicy = this.normalizePolicy({
      ...this.normalizePolicy(slot.priorityPolicy),
      ...(dto.enableSeniorPriority !== undefined ? { enableSeniorPriority: dto.enableSeniorPriority } : {}),
      ...(dto.seniorAgeThreshold !== undefined ? { seniorAgeThreshold: dto.seniorAgeThreshold } : {}),
      ...(dto.enableAccessibilityPriority !== undefined
        ? { enableAccessibilityPriority: dto.enableAccessibilityPriority }
        : {}),
      ...(dto.enableFollowUpOptimization !== undefined
        ? { enableFollowUpOptimization: dto.enableFollowUpOptimization }
        : {}),
      ...(dto.maxStarvationDisplacements !== undefined
        ? { maxStarvationDisplacements: dto.maxStarvationDisplacements }
        : {}),
      ...(dto.categoryDurations ? { categoryDurations: { ...this.normalizePolicy(slot.priorityPolicy).categoryDurations, ...dto.categoryDurations } } : {}),
    });
    const nextMode = dto.queueMode || slot.queueMode || 'MANUAL';

    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      await tx.generatedSlot.update({
        where: { id: slotId },
        data: { queueMode: nextMode, priorityPolicy: mergedPolicy },
      });
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          action: 'POLICY_UPDATED',
          performedBy: userId,
          reason: dto.reason || null,
          metadata: { queueMode: nextMode, priorityPolicy: mergedPolicy },
        },
      });
      await this.recalculateAndPersist(
        tx,
        { ...slot, queueMode: nextMode, priorityPolicy: mergedPolicy },
        userId,
        'QUEUE_RECALCULATED',
        'Queue policy updated',
      );
    });
    await this.broadcastQueueUpdate(slotId, 'QUEUE_REORDERED');
    return this.getDoctorQueueSession(user, slotId);
  }

  async previewOptimization(user: any, slotId: string) {
    const session = await this.getDoctorQueueSession(user, slotId);
    const policy = this.normalizePolicy(session.priorityPolicy);
    if (!this.advisory) {
      throw new BadRequestException('Advisory service unavailable');
    }
    return this.advisory.buildOptimizationPlan({
      entries: session.entries.map((e) => ({
        appointmentId: e.appointmentId,
        queueNumber: e.queueNumber ?? 0,
        currentPosition: e.currentPosition ?? 0,
        isPositionLocked: e.isPositionLocked,
        priorityLevel: e.priorityLevel,
        visitCategory: e.visitCategory || 'GENERAL',
        seniorEligible: Boolean(e.seniorEligible),
        accessibilityFlag: Boolean(e.accessibilityFlag),
        displacedCount: Number(e.displacedCount ?? 0),
        status: e.status,
      })),
      queueVersion: session.queueVersion,
      enableSeniorPriority: policy.enableSeniorPriority,
      enableAccessibilityPriority: policy.enableAccessibilityPriority,
      enableFollowUpOptimization: policy.enableFollowUpOptimization,
      maxStarvationDisplacements: policy.maxStarvationDisplacements,
    });
  }

  async applyOptimization(
    user: any,
    slotId: string,
    dto: ApplyOptimizationDto,
  ): Promise<QueueSessionResponseDto> {
    const db = this.ensureDb();
    const { userId, slot } = await this.assertDoctorOrAdminForSlot(user, slotId);
    if (!this.advisory) {
      throw new BadRequestException('Advisory service unavailable');
    }

    await db.$transaction(async (tx: any) => {
      await tx.$executeRaw`SELECT id FROM generated_slots WHERE id = ${slotId} FOR UPDATE`;
      const appointments = await tx.appointment.findMany({
        where: { slotId, isDeleted: false },
        orderBy: [{ currentPosition: 'asc' }, { queueNumber: 'asc' }],
      });
      const currentVersion = appointments.reduce((m: number, a: any) => Math.max(m, Number(a.queueVersion ?? 0)), 0);
      const validation = this.advisory!.validateOptimizationPlan({
        currentEntries: appointments.map((a: any, idx: number) => ({
          appointmentId: a.id,
          queueNumber: a.queueNumber ?? idx + 1,
          currentPosition: a.currentPosition ?? idx + 1,
          isPositionLocked: Boolean(a.isPositionLocked),
          priorityLevel: a.priorityLevel || 'ROUTINE',
          visitCategory: a.visitCategory || 'GENERAL',
          seniorEligible: Boolean(a.seniorEligible),
          accessibilityFlag: Boolean(a.accessibilityFlag),
          displacedCount: Number(a.displacedCount ?? 0),
          status: a.status,
        })),
        proposedOrderedIds: dto.orderedAppointmentIds || [],
        expectedQueueVersion: dto.expectedQueueVersion,
        currentQueueVersion: currentVersion,
      });
      if (!validation.valid) {
        throw new ConflictException(`Optimization plan rejected: ${validation.errors.join('; ')}`);
      }
      const inProgressOffset = appointments.filter((a: any) => a.status === 'IN_PROGRESS').length;
      for (let i = 0; i < dto.orderedAppointmentIds.length; i++) {
        await tx.appointment.update({
          where: { id: dto.orderedAppointmentIds[i] },
          data: { currentPosition: inProgressOffset + i + 1 },
        });
      }
      await tx.queueAuditEvent.create({
        data: {
          slotId,
          action: 'OPTIMIZATION_APPLIED',
          performedBy: userId,
          reason: dto.reason || 'Doctor approved optimization plan',
          metadata: { expectedQueueVersion: dto.expectedQueueVersion, count: dto.orderedAppointmentIds.length },
        },
      });
      await this.recalculateAndPersist(tx, slot, userId, 'QUEUE_RECALCULATED', 'Doctor applied optimization');
    });
    await this.broadcastQueueUpdate(slotId, 'QUEUE_REORDERED');
    return this.getDoctorQueueSession(user, slotId);
  }

  async getQueueAuditEvents(user: any, slotId: string): Promise<any[]> {
    const db = this.ensureDb();
    await this.assertDoctorOrAdminForSlot(user, slotId);
    return (db as any).queueAuditEvent.findMany({
      where: { slotId },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
  }
}
