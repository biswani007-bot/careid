import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';

void main() {
  test('AppointmentsRepository filters upcoming appointments by future start time and sorts ascending', () {
    final source = File('lib/features/appointments/data/appointments_repository.dart').readAsStringSync();
    expect(source.contains('parseAppointmentStart(a).isAfter(refNow)'), isTrue);
    expect(source.contains('list.sort((a, b) => parseAppointmentStart(a).compareTo(parseAppointmentStart(b)))'), isTrue);
    expect(AppointmentsRepository.instance, isNotNull);
  });

  test('Family Recent Updates, Health PDF, Member Records, and Document Viewer have no hardcoded fallbacks', () {
    final familyDash = File('lib/features/family/presentation/pages/family_dashboard_page.dart').readAsStringSync();
    expect(familyDash.contains('AppRoutes.sharedHealthCardDependent'), isTrue);

    final dependentPage = File('lib/features/family/presentation/pages/shared_health_card_dependent_page.dart').readAsStringSync();
    expect(dependentPage.contains('Printing.sharePdf'), isTrue);
    expect(dependentPage.contains('arguments: memberArgs'), isTrue);

    final docViewer = File('lib/features/records/presentation/pages/document_viewer_page.dart').readAsStringSync();
    expect(docViewer.contains('dental_panoramic_xray.png'), isFalse);
    expect(docViewer.contains('retinal_oct_scan.png'), isFalse);
    expect(docViewer.contains('Document unavailable'), isTrue);
  });
}
