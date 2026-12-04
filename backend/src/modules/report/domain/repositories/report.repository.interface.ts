import { MedicalReportEntity, ReportAttachmentEntity, ReportVersionEntity, ReportAuditLogEntity } from '../entities/report.entity';

export interface IReportRepository {
  findProfileByUserId(userId: string): Promise<{ id: string } | null>;
  findProfileById?(id: string): Promise<{ id: string; userId: string } | null>;

  createReport(data: any): Promise<MedicalReportEntity>;
  findReportById(id: string, includeDeleted?: boolean): Promise<MedicalReportEntity | null>;
  findReportsByProfile(patientProfileId: string, category?: string, familyMemberId?: string | null): Promise<MedicalReportEntity[]>;
  findAllReports?(category?: string, limit?: number): Promise<MedicalReportEntity[]>;
  updateReport(id: string, data: any): Promise<MedicalReportEntity>;
  softDeleteReport(id: string): Promise<void>;
  restoreReport(id: string): Promise<MedicalReportEntity>;

  searchReports(patientProfileId: string, query: string, familyMemberId?: string | null): Promise<MedicalReportEntity[]>;
  getCategoriesCount(patientProfileId: string, familyMemberId?: string | null): Promise<Record<string, number>>;
  getTimeline(patientProfileId: string, familyMemberId?: string | null): Promise<any[]>;

  createAttachment(reportId: string, data: any): Promise<ReportAttachmentEntity>;
  createReportVersion(data: any): Promise<ReportVersionEntity>;
  findReportVersions(medicalReportId: string): Promise<ReportVersionEntity[]>;

  createAuditLog(data: {
    medicalReportId: string;
    action: string;
    performedBy?: string;
    details?: string;
  }): Promise<ReportAuditLogEntity>;
}
