import 'package:care_id_patient_app/features/profile/data/patient_export_service.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/security_privacy_controls_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Patient Data Export PDF UI & Service', () {
    testWidgets('SecurityPrivacyControlsPage shows updated PDF export copy', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: SecurityPrivacyControlsPage()),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Download My Data'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      expect(find.text('Download My Data'), findsOneWidget);
      expect(
        find.text('Download a readable PDF containing your personal information, medical history, and available health records.'),
        findsOneWidget,
      );
      expect(find.text('Request Export'), findsOneWidget);
      expect(
        find.textContaining('portable JSON/PDF'),
        findsNothing,
      );
    });

    test('downloadPatientDataExportPdf returns error on failed HTTP response (no false success)', () async {
      final res = await PatientExportService.instance.downloadPatientDataExportPdf();
      expect(res.isSuccess, isFalse);
      expect(res.filePath, isNull);
    });
  });
}
