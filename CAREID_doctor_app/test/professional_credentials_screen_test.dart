import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/profile_settings/professional_credentials_screen.dart';

void main() {
  test('professional_credentials_screen has no mock upload portal SnackBar or hardcoded Full Access Approved', () {
    final source = File('lib/features/profile_settings/professional_credentials_screen.dart')
        .readAsStringSync();

    expect(source.contains('Credential upload portal initiated!'), isFalse);
    expect(source.contains('Verification Status: Full Access Approved'), isFalse);
    expect(source.contains('pickCredentialDocument'), isTrue);
    expect(source.contains('uploadCredentialDocument'), isTrue);
  });

  testWidgets('ProfessionalCredentialsScreen shows Submitted Documents and real upload modal', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProfessionalCredentialsScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Submitted Documents'), findsOneWidget);
    expect(find.text('No credential documents uploaded yet.'), findsOneWidget);
    expect(find.text('Update Credentials'), findsOneWidget);

    await tester.ensureVisible(find.text('Update Credentials'));
    await tester.tap(find.text('Update Credentials'));
    await tester.pumpAndSettle();

    expect(find.text('Update Clinical Credentials'), findsOneWidget);
    expect(find.text('Document Type'), findsOneWidget);
    expect(find.text('Upload Document'), findsOneWidget);
  });
}
