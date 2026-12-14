import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/data/services/careid_api_services.dart';
import 'package:careid_doctor/features/appointments/appointments_overview_screen.dart';

void main() {
  testWidgets('AppointmentsOverviewScreen loads vet appointments from real backend payload',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionService();
    await session.saveUserProfile(
      userId: 'vet-user-1',
      phone: '+918114794703',
      roles: ['VETERINARIAN'],
    );
    await session.saveDoctorProfile(
      doctorId: 'vet-doc-1',
      fullName: 'Dr. Biswann Prhan',
      specialization: 'Veterinary Medicine',
      facility: 'CareID Clinic',
      licenseNumber: 'VET-123',
      practiceType: 'VETERINARY_MEDICINE',
    );
    await session.saveAuthTokens(accessToken: 'fake-token', refreshToken: 'fake-refresh');

    const backendPayload = {
      'success': true,
      'statusCode': 200,
      'message': 'Operation executed successfully',
      'data': {
        'items': [
          {
            'id': 'f232c8f9-0c9b-4265-bc04-6af54a5bc01e',
            'petId': '04de6a65-63a3-4d52-b348-d23140db6ead',
            'petName': 'Luna Vet E2E',
            'species': 'DOG',
            'guardianName': 'PhaseThreeA Synthetic54928981',
            'appointmentDate': '2026-12-14',
            'startTime': '09:00',
            'endTime': '09:30',
            'timezone': 'America/New_York',
            'reason': 'test',
            'status': 'SCHEDULED',
          },
          {
            'id': '0c205591-901a-4afd-aaa2-9129ca4fc2f9',
            'petId': '97523ee8-1488-4ff2-a3ab-ebacc6335aed',
            'petName': 'Test',
            'species': 'BIRD',
            'guardianName': 'biswaswagat',
            'appointmentDate': '2026-12-02',
            'startTime': '13:35',
            'endTime': '14:05',
            'timezone': 'America/New_York',
            'reason': 'test',
            'status': 'SCHEDULED',
          },
          {
            'id': 'eb40beaf-424a-47e3-baf8-4b6ccb649312',
            'petId': 'fc553a05-5fcc-4b3f-a0ab-052c75e27a9e',
            'petName': 'Rrrr',
            'species': 'DOG',
            'guardianName': 'biswaswagat',
            'appointmentDate': '2026-11-30',
            'startTime': '16:30',
            'endTime': '17:00',
            'timezone': 'America/New_York',
            'reason': null,
            'status': 'SCHEDULED',
          },
        ],
        'hasMore': false,
        'total': 3,
        'remaining': 3,
      },
    };

    ApiClient.testHttpClient = MockClient((req) async {
      if (req.url.path.contains('/doctors/pets/appointments')) {
        return http.Response(
          jsonEncode(backendPayload),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    });

    final direct = await PetService().getAssignedPetAppointments(limit: 50);
    expect(direct.length, 3);
    expect(direct.first.petName, 'Luna Vet E2E');

    await tester.pumpWidget(const MaterialApp(home: AppointmentsOverviewScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load veterinary appointments.'), findsNothing);
    expect(find.textContaining('Luna Vet E2E'), findsOneWidget);
  });
}
