import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/upload_medical_record_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/choose_record_category_page.dart';

void main() {
  testWidgets('UploadMedicalRecordPage enforces Medical Record, Dental Record, Vision Record, Pet Record with exact subcategories', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 1920));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: UploadMedicalRecordPage(),
      ),
    );
    await tester.pumpAndSettle();

    // Old top-level UPLOAD MODE switch must be completely absent
    expect(find.text('UPLOAD MODE'), findsNothing);
    expect(find.text('Reports'), findsNothing);

    // Top-level categories: Medical Record, Dental Record, Vision Record, Pet Record
    expect(find.text('Medical Record'), findsOneWidget);
    expect(find.text('Dental Record'), findsOneWidget);
    expect(find.text('Vision Record'), findsOneWidget);
    expect(find.text('Pet Record'), findsOneWidget);

    // Medical Record uses exact 3 subcategories: Lab Report, Prescription, Immunization
    expect(find.text('Lab Report'), findsWidgets);
    expect(find.text('Prescription'), findsWidgets);
    expect(find.text('Immunization'), findsWidgets);
    expect(find.text('Clinical Note'), findsNothing);
  });

  testWidgets('ChooseRecordCategoryPage renders SELF, FAMILY MEMBER, PET destinations with pickers', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChooseRecordCategoryPage(
          initialData: const {
            'title': 'Chest X-Ray',
            'category': 'IMAGING_RECORD',
          },
          familyLoaderOverride: () async => [
            {'id': 'fam-a', 'fullName': 'Family A', 'relationship': 'SPOUSE'},
            {'id': 'fam-b', 'fullName': 'Family B', 'relationship': 'CHILD'},
          ],
          petLoaderOverride: () async => [
            {'id': 'pet-1', 'name': 'Barnaby', 'species': 'DOG'},
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Record • Report • Imaging Record'), findsOneWidget);
    expect(find.byKey(const Key('destination_option_self')), findsOneWidget);
    expect(find.byKey(const Key('destination_option_family_member')), findsOneWidget);
    expect(find.byKey(const Key('destination_option_pet')), findsOneWidget);
    expect(find.text('Dental Records'), findsNothing);
    expect(find.text('Vision Records'), findsNothing);

    final familyOption = find.byKey(const Key('destination_option_family_member'));
    await tester.ensureVisible(familyOption);
    await tester.pumpAndSettle();
    await tester.tap(familyOption);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('destination_family_member_fam-a')), findsOneWidget);
    expect(find.byKey(const Key('destination_family_member_fam-b')), findsOneWidget);

    final petOption = find.byKey(const Key('destination_option_pet'));
    await tester.ensureVisible(petOption);
    await tester.pumpAndSettle();
    await tester.tap(petOption);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('destination_pet_pet-1')), findsOneWidget);
  });
}
