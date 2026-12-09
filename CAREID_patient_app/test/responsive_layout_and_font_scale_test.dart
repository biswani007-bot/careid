import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:care_id_patient_app/core/theme/app_responsive.dart';
import 'package:care_id_patient_app/core/theme/app_theme.dart';
import 'package:care_id_patient_app/core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/dental_record_detail_page.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/care_id_wallet_document_card.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  const widths = <double>[320, 360, 393, 412, 480];
  const scales = <double>[1.0, 1.3, 1.6, 2.0];

  Widget wrapViewport({
    required Widget child,
    required Size size,
    required double textScale,
  }) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: child),
      ),
    );
  }

  testWidgets('AppResponsive helpers reflect viewport width and textScaler', (tester) async {
    late bool compact;
    late bool large;
    late bool largeText;

    await tester.pumpWidget(
      wrapViewport(
        size: const Size(320, 640),
        textScale: 1.6,
        child: Builder(
          builder: (context) {
            compact = AppResponsive.isCompactPhone(context);
            large = AppResponsive.isLargePhone(context);
            largeText = AppResponsive.isLargeText(context);
            return const SizedBox();
          },
        ),
      ),
    );

    expect(compact, isTrue);
    expect(large, isFalse);
    expect(largeText, isTrue);
  });

  testWidgets('CareIDBottomNavBar renders without overflow across 320-480dp and 1.0-2.0x textScale', (tester) async {
    for (final width in widths) {
      for (final scale in scales) {
        await tester.binding.setSurfaceSize(Size(width, 780));
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 780),
                textScaler: TextScaler.linear(scale),
              ),
              child: const Scaffold(
                bottomNavigationBar: CareIDBottomNavBar(currentIndex: 1),
                body: Center(child: Text('Body')),
              ),
            ),
          ),
        );
        await tester.pump();
        // Let flutter_test surface exact RenderFlex stack if any
      }
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('CareIdWalletDocumentCard renders without overflow across 320-480dp and 1.0-2.0x textScale', (tester) async {
    for (final width in widths) {
      for (final scale in scales) {
        await tester.binding.setSurfaceSize(Size(width, 780));
        await tester.pumpWidget(
          wrapViewport(
            size: Size(width, 780),
            textScale: scale,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: CareIdWalletDocumentCard(
                title: 'Cardiology Consultation & Prescription Follow-Up Report',
                category: 'HEALTH_RECORD',
                subtitle: 'Metro General Hospital & Heart Center',
                documentDate: '2026-12-08',
                issuer: 'Dr. Sarah Jenkins, MD',
                confidence: 0.94,
                fields: const [
                  {'label': 'Diagnosis', 'value': 'Hypertension Follow-Up', 'isSensitive': false, 'isUncertain': false},
                  {'label': 'Medication', 'value': 'Lisinopril 10mg Oral Once Daily', 'isSensitive': false, 'isUncertain': false},
                ],
                onSave: () {},
                onEdit: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        // Let flutter_test surface exact RenderFlex stack if any
      }
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('DentalRecordDetailPage (Prescription & Consultation) renders without overflow across widths and landscape', (tester) async {
    final rxData = RecordDetailData.fromPrescriptionJson({
      'id': '387dc9eb-36d5-4b72-9679-3b92e93cb173',
      'status': 'ACTIVE',
      'doctorName': 'Dr. Sarah Jenkins, MD - Senior Cardiology Specialist',
      'facilityName': 'Metro General Hospital & Heart Center',
      'clinicalSubjectName': 'PhaseThreeA Synthetic54928981',
      'patientNumber': 'PT-1796362434908',
      'prescribedAt': '2026-12-08T12:28:46.111Z',
      'items': [
        {
          'drugName': 'Amoxicillin Clavulanate',
          'strength': '500mg/125mg',
          'formulation': 'Tablet',
          'route': 'ORAL',
          'frequency': 'Twice Daily (BID)',
          'durationDays': 10,
          'instructions': 'Take with meals and complete the full course.',
        },
      ],
    });

    final testSizes = <Size>[
      const Size(320, 640),
      const Size(360, 740),
      const Size(393, 851),
      const Size(412, 915),
      const Size(480, 960),
      const Size(800, 390), // landscape
    ];

    for (final size in testSizes) {
      for (final scale in const [1.0, 1.3, 1.6, 2.0]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: DentalRecordDetailPage(recordData: rxData),
            ),
          ),
        );
        await tester.pump();
        // Let flutter_test surface exact RenderFlex stack if any
      }
    }
    await tester.binding.setSurfaceSize(null);
  });
}
