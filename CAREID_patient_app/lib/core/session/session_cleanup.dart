import 'dart:async';

import '../../features/appointments/data/appointments_repository.dart';
import '../../features/appointments/data/mock_appointments_repository.dart';
import '../../features/insurance/data/mock_insurance_repository.dart';
import '../../features/profile/data/demo_patient_profile_store.dart';
import '../../features/qr/data/qr_pdf_and_share_service.dart';
import '../../features/qr/data/qr_service.dart';
import '../../features/notifications/data/notifications_service.dart';
import '../../features/records/data/health_records_service.dart';
import '../../features/records/data/record_background_manager.dart';
import '../../features/records/data/records_sync_tracker.dart';
import '../state/app_data_sync_manager.dart';

/// Centralized user-scoped cache cleanup coordinator.
/// Invoked on logout, token revocation/expiration, and account switches.
class SessionCleanup {
  SessionCleanup._();

  static void _clearInMemoryCaches() {
    DemoPatientProfileStore.instance.clearProfile();
    AppointmentsRepository.instance.reset();
    MockAppointmentsRepository.instance.reset();
    MockInsuranceRepository.instance.reset();
    QrService.instance.reset();
    NotificationsService.instance.clearCache();
    HealthRecordsService.instance.clearCache();
    RecordBackgroundManager.instance.clearActiveSession();
    RecordsSyncTracker.instance.clearAccountSyncs();
    AppDataSyncManager.instance.invalidateAndRefreshAll();
  }

  static void clearAllUserCaches() {
    _clearInMemoryCaches();
    unawaited(QrPdfAndShareService.instance.purgeCachedQrFilesOnDisk());
  }

  static Future<void> clearAllUserCachesAsync() async {
    _clearInMemoryCaches();
    await QrPdfAndShareService.instance.purgeCachedQrFilesOnDisk();
  }
}
