import { http } from './http-client.ts';
import { PROTECTED_PREEXISTING_IDS } from './fixtures.ts';

interface TrackedItem {
  id: string;
  token: string;
  parentId?: string;
}

function assertNotProtected(id: string, kind: string): void {
  if (!id) return;
  if (PROTECTED_PREEXISTING_IDS.has(id)) {
    throw new Error(`SAFETY ABORT: Refusing to track or mutate protected pre-existing ${kind} ID "${id}"`);
  }
}

export class CleanupRegistry {
  private readonly prescriptions: TrackedItem[] = [];
  private readonly appointments: TrackedItem[] = [];
  private readonly attachments: TrackedItem[] = [];
  private readonly records: TrackedItem[] = [];
  private readonly reports: TrackedItem[] = [];
  private readonly consents: TrackedItem[] = [];
  private readonly grants: TrackedItem[] = [];
  private readonly familyMembers: TrackedItem[] = [];

  trackPrescription(id: string, doctorToken: string): void {
    assertNotProtected(id, 'prescription');
    if (id && !this.prescriptions.some((x) => x.id === id)) {
      this.prescriptions.push({ id, token: doctorToken });
    }
  }

  trackAppointment(id: string, patientOrDoctorToken: string): void {
    assertNotProtected(id, 'appointment');
    if (id && !this.appointments.some((x) => x.id === id)) {
      this.appointments.push({ id, token: patientOrDoctorToken });
    }
  }

  trackAttachment(id: string, patientToken: string): void {
    assertNotProtected(id, 'attachment');
    if (id && !this.attachments.some((x) => x.id === id)) {
      this.attachments.push({ id, token: patientToken });
    }
  }

  trackRecord(id: string, patientToken: string): void {
    assertNotProtected(id, 'record');
    if (id && !this.records.some((x) => x.id === id)) {
      this.records.push({ id, token: patientToken });
    }
  }

  trackReport(id: string, patientToken: string): void {
    assertNotProtected(id, 'report');
    if (id && !this.reports.some((x) => x.id === id)) {
      this.reports.push({ id, token: patientToken });
    }
  }

  trackConsent(id: string, patientToken: string): void {
    assertNotProtected(id, 'consent');
    if (id && !this.consents.some((x) => x.id === id)) {
      this.consents.push({ id, token: patientToken });
    }
  }

  trackGrant(memberId: string, grantId: string, patientToken: string): void {
    assertNotProtected(memberId, 'familyMember');
    assertNotProtected(grantId, 'grant');
    if (grantId && !this.grants.some((x) => x.id === grantId)) {
      this.grants.push({ id: grantId, parentId: memberId, token: patientToken });
    }
  }

  trackFamilyMember(id: string, patientToken: string): void {
    assertNotProtected(id, 'familyMember');
    if (id && !this.familyMembers.some((x) => x.id === id)) {
      this.familyMembers.push({ id, token: patientToken });
    }
  }

  async cleanupAll(): Promise<{ cleaned: number; warnings: string[] }> {
    let cleaned = 0;
    const warnings: string[] = [];

    const safeExec = async (label: string, fn: () => Promise<{ status: number; raw?: unknown }>) => {
      try {
        const res = await fn();
        if (res.status >= 200 && res.status < 300) {
          cleaned += 1;
        } else {
          warnings.push(`${label}: HTTP ${res.status}`);
        }
      } catch (err: unknown) {
        const msg = err instanceof Error ? err.message : String(err);
        warnings.push(`${label}: ${msg}`);
      }
    };

    for (const rx of [...this.prescriptions].reverse()) {
      assertNotProtected(rx.id, 'prescription');
      await safeExec(`discontinue rx ${rx.id}`, () =>
        http.patch(
          `/prescriptions/${rx.id}/discontinue`,
          { reason: '[E2E-TEST] Automated teardown cleanup' },
          { token: rx.token },
        ),
      );
    }

    for (const att of [...this.attachments].reverse()) {
      assertNotProtected(att.id, 'attachment');
      await safeExec(`delete attachment ${att.id}`, () =>
        http.del(`/attachments/${att.id}`, { token: att.token }),
      );
    }

    for (const rec of [...this.records].reverse()) {
      assertNotProtected(rec.id, 'record');
      await safeExec(`delete record ${rec.id}`, () =>
        http.del(`/records/${rec.id}`, { token: rec.token }),
      );
    }

    for (const rep of [...this.reports].reverse()) {
      assertNotProtected(rep.id, 'report');
      await safeExec(`delete report ${rep.id}`, () =>
        http.del(`/reports/${rep.id}`, { token: rep.token }),
      );
    }

    for (const grant of [...this.grants].reverse()) {
      assertNotProtected(grant.id, 'grant');
      await safeExec(`revoke grant ${grant.id}`, () =>
        http.del(`/family/members/${grant.parentId}/grants/${grant.id}`, { token: grant.token }),
      );
    }

    for (const consent of [...this.consents].reverse()) {
      assertNotProtected(consent.id, 'consent');
      await safeExec(`revoke consent ${consent.id}`, () =>
        http.del(`/family/consents/${consent.id}`, { token: consent.token }),
      );
    }

    for (const appt of [...this.appointments].reverse()) {
      assertNotProtected(appt.id, 'appointment');
      await safeExec(`cancel appointment ${appt.id}`, () =>
        http.patch(
          `/appointments/${appt.id}/cancel`,
          { cancellationReason: '[E2E-TEST] Automated teardown cleanup' },
          { token: appt.token },
        ),
      );
    }

    for (const fm of [...this.familyMembers].reverse()) {
      assertNotProtected(fm.id, 'familyMember');
      await safeExec(`archive family member ${fm.id}`, () =>
        http.del(`/family/members/${fm.id}`, { token: fm.token }),
      );
    }

    return { cleaned, warnings };
  }
}
