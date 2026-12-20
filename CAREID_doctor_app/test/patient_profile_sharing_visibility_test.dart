import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';

void main() {
  final basePatient = Patient(
    id: 'syn-p-1',
    name: 'Ada Lovelace',
    age: 36,
    gender: 'Female',
    bloodGroup: 'O+',
    careId: 'CID-SYN-001',
    bookingAccountId: 'syn-p-1',
  );

  Future<void> pumpProfile(
    WidgetTester tester, {
    required double width,
    required Map<String, dynamic> detail,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: PatientProfileScreen(
          patientArg: basePatient,
          initialPatientDetail: detail,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('all 9 ON shows Contact Information at ${width.toInt()}dp', (tester) async {
      await pumpProfile(
        tester,
        width: width,
        detail: {
          'id': 'syn-p-1',
          'firstName': 'Ada',
          'lastName': 'Lovelace',
          'patientNumber': 'CID-SYN-001',
          'dateOfBirth': '1990-05-12',
          'gender': 'FEMALE',
          'bloodGroup': 'O_POSITIVE',
          'phone': '+447700900123',
          'email': 'ada.syn@example.test',
          'currentAddress': {
            'line1': '123 Binary Ln',
            'city': 'London',
            'country': 'UK',
          },
          'sharedFields': {
            'fullName': true,
            'careIdNumber': true,
            'dateOfBirth': true,
            'bloodGroup': true,
            'gender': true,
            'profilePhoto': true,
            'mobileNumber': true,
            'emailAddress': true,
            'residentialAddress': true,
          },
        },
      );

      expect(find.byKey(const Key('contact_information_card')), findsOneWidget);
      expect(find.text('Contact Information'), findsOneWidget);
      expect(find.text('Mobile Number'), findsOneWidget);
      expect(find.text('+447700900123'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('ada.syn@example.test'), findsOneWidget);
      expect(find.text('Residential Address'), findsOneWidget);
      expect(find.text('123 Binary Ln, London, UK'), findsOneWidget);
      expect(find.text('Ada Lovelace'), findsWidgets);
      expect(find.text('CR-CID-SYN-001'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('all 9 OFF hides Contact Information and masks identity at ${width.toInt()}dp', (tester) async {
      await pumpProfile(
        tester,
        width: width,
        detail: {
          'id': 'syn-p-1',
          'sharedFields': {
            'fullName': false,
            'careIdNumber': false,
            'dateOfBirth': false,
            'bloodGroup': false,
            'gender': false,
            'profilePhoto': false,
            'mobileNumber': false,
            'emailAddress': false,
            'residentialAddress': false,
          },
        },
      );

      expect(find.byKey(const Key('contact_information_card')), findsNothing);
      expect(find.text('Contact Information'), findsNothing);
      expect(find.text('Ada Lovelace'), findsNothing);
      expect(find.text('CR-CID-SYN-001'), findsNothing);
      expect(find.text('O+'), findsNothing);
      expect(find.text('Female'), findsNothing);
      expect(find.text('Hidden by patient'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('mixed ON/OFF with missing enabled contact shows Not recorded', (tester) async {
    await pumpProfile(
      tester,
      width: 393.0,
      detail: {
        'id': 'syn-p-1',
        'firstName': 'Ada',
        'lastName': 'Lovelace',
        'phone': null,
        'email': 'ada.syn@example.test',
        'sharedFields': {
          'fullName': true,
          'careIdNumber': false,
          'dateOfBirth': false,
          'bloodGroup': false,
          'gender': false,
          'profilePhoto': false,
          'mobileNumber': true,
          'emailAddress': true,
          'residentialAddress': false,
        },
      },
    );

    expect(find.byKey(const Key('contact_information_card')), findsOneWidget);
    expect(find.text('Mobile Number'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('ada.syn@example.test'), findsOneWidget);
    expect(find.text('Residential Address'), findsNothing);
    expect(find.text('Not recorded'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
