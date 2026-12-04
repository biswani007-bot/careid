import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/appointments/appointment_details_screen.dart';
import 'package:careid_doctor/features/appointments/cancel_appointment_screen.dart';

void main() {
  test('appointment_details_screen has no hardcoded mock strings or MockData fallback', () {
    final source = File('lib/features/appointments/appointment_details_screen.dart')
        .readAsStringSync();

    const forbidden = [
      'Dr. Sarah Jenkins',
      'Mount Sinai',
      'Room 412',
      'Sarah Sterling',
      'BlueCross',
      'REF-4491',
      'APT-88204-NY',
      'Lumbar Spine MRI',
      'Cardiology SOAP Note',
      '5 Shared',
      'MockData.appointments',
      'In 2 Hours',
      '45-minute In-Person Evaluation',
    ];
    for (final s in forbidden) {
      expect(source.contains(s), isFalse, reason: 'Found forbidden mock string: $s');
    }

    expect(source.contains('Direct Booking'), isTrue);
    expect(source.contains('No recorded critical clinical alerts'), isTrue);
    expect(source.contains('No records shared for this appointment'), isTrue);
    expect(source.contains('PatientAvatarHelper.buildAvatar'), isTrue);
  });

  test('cancel_appointment_screen starts with empty explanation and no hardcoded Mount Sinai / Sarah Jenkins', () {
    final source = File('lib/features/appointments/cancel_appointment_screen.dart')
        .readAsStringSync();

    expect(
      source.contains('Physician called to emergency cardiac catheterization lab.'),
      isFalse,
    );
    expect(source.contains('Mount Sinai'), isFalse);
    expect(source.contains('Dr. Sarah Jenkins'), isFalse);
  });

  testWidgets('AppointmentDetailsScreen shows error when no appointment is provided', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AppointmentDetailsScreen()),
    );
    await tester.pump();
    expect(find.text('No appointment selected.'), findsOneWidget);
  });

  testWidgets('CancelAppointmentScreen explanation field starts empty', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: CancelAppointmentScreen()),
    );
    await tester.pump();
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    for (final f in fields) {
      expect(f.controller?.text ?? '', isEmpty);
    }
  });
}
