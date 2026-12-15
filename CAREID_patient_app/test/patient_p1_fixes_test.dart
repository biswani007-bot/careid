import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/doctor_profile_page.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/medical_information_summary_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/record_details_hub_page.dart';

void main() {
  testWidgets('P1-01 & P1-02: Medical Information shows neutral empty states',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: MedicalInformationSummaryPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dr. Julian Vance', skipOffstage: false), findsNothing);
    expect(find.text('Endocrinology Specialist', skipOffstage: false), findsNothing);
    expect(find.text('No primary physician assigned', skipOffstage: false), findsOneWidget);

    expect(find.text('Up-to-date', skipOffstage: false), findsNothing);
    expect(find.text('Verified Digital Record', skipOffstage: false), findsNothing);
    expect(find.text('No vaccination records available', skipOffstage: false), findsOneWidget);
    expect(find.text('Not yet recorded', skipOffstage: false), findsOneWidget);
  });

  testWidgets('P1-03: Record Details does not render hardcoded doctor avatar',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: RecordDetailsHubPage()),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final assetImages = tester
        .widgetList<Image>(find.byType(Image))
        .where((img) => img.image is AssetImage)
        .map((img) => (img.image as AssetImage).assetName)
        .toList();
    expect(assetImages.contains('assets/images/patient_avatar.png'), isFalse);
  });

  testWidgets('P1-04: Doctor Profile renders actual Oncology doctor data',
      (WidgetTester tester) async {
    const oncologyDoctor = Doctor(
      id: 'doc-onc-1',
      name: 'Dr. Swagat Prakash',
      specialty: 'Oncology',
      category: 'Medical',
      clinicalPracticeType: 'HUMAN_HEALTHCARE',
      clinic: '',
      address: '',
      rating: null,
      reviewsCount: 0,
      yearsExperience: 0,
      patientsCount: '0',
      successRate: '',
      isVerified: true,
      isPrimary: false,
      avatarAsset: '',
      bio: '',
      education: [],
      languages: [],
      acceptedInsurances: [],
      copayAmount: '',
    );

    await tester.pumpWidget(
      const MaterialApp(home: DoctorProfilePage(doctor: oncologyDoctor)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Dr. Swagat Prakash'), findsWidgets);
    expect(find.text('Oncology'), findsWidgets);
    expect(find.textContaining('Mount Sinai'), findsNothing);
    expect(find.textContaining('Preventive Cardiology'), findsNothing);
    expect(find.textContaining('Aug 15, 2023'), findsNothing);
    expect(find.textContaining('5 Care Documents'), findsNothing);
    expect(find.textContaining('View Shared Records (5)'), findsNothing);
    expect(find.text('View Health Records'), findsOneWidget);
    expect(find.text('No prior visits'), findsOneWidget);
    expect(find.text('0 Care Documents'), findsOneWidget);
  });
}
