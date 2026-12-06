import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/utils/document_picker_helper.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_form_page.dart';

void main() {
  testWidgets('select, replace and remove supporting PDF and image', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); DocumentPickerHelper.testDocumentFixture = null; });
    void fixture(String name, String mime) {
      final bytes = Uint8List.fromList([1, 2, 3]);
      DocumentPickerHelper.testDocumentFixture = PickedDocument(bytes: bytes, name: name, path: '', mimeType: mime, size: bytes.length);
    }
    fixture('synthetic.pdf', 'application/pdf');
    await tester.pumpWidget(const MaterialApp(home: AddFamilyMemberFormPage()));
    final browse = find.text('Browse Files');
    await tester.ensureVisible(browse);
    await tester.tap(browse);
    await tester.pumpAndSettle();
    expect(find.text('synthetic.pdf'), findsOneWidget);
    fixture('synthetic.png', 'image/png');
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(find.text('synthetic.png'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Browse Files'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
