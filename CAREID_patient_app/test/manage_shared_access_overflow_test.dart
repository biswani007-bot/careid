import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/qr/presentation/pages/manage_shared_access_page.dart';

void main() {
  testWidgets('ManageSharedAccessPage renders without RenderFlex overflow on 360dp Redmi 8A viewport', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(1.2)),
        child: MaterialApp(home: ManageSharedAccessPage()),
      ),
    );
    await tester.pump();

    expect(find.text('Manage Access'), findsOneWidget);
    expect(find.text('Add Doctor'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
