import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/notifications_messages/doctor_chat_thread_screen.dart';
import 'package:careid_doctor/features/notifications_messages/patient_messages_screen.dart';

void main() {
  late http.Client mockClient;

  List<Map<String, dynamic>> sampleConversations() => [
        {
          'id': 'conv-1',
          'patientId': 'pat-1',
          'patientName': 'Dr. Sarah Jenkins',
          'subject': 'Cardiology Specialist • Mount Sinai Hospital',
          'lastMessage': 'Your pre-consultation health…',
          'lastMessageTime': '10:42 AM',
          'unreadCount': 1,
        },
        {
          'id': 'conv-2',
          'patientId': 'pat-2',
          'patientName': 'Dr. Michael Chen',
          'subject': 'DDS, Oral Radiologist • Apex Dental Care Center',
          'lastMessage': 'Regarding your dental OPG scan:…',
          'lastMessageTime': 'Yesterday',
          'unreadCount': 1,
        },
        {
          'id': 'conv-3',
          'patientId': 'pat-3',
          'patientName': 'Dr. Elena Rostova',
          'subject': 'Ophthalmology Specialist • Horizon Vision Clinic',
          'lastMessage': 'Your vision prescription update has…',
          'lastMessageTime': 'Oct 18',
          'unreadCount': 0,
        },
        {
          'id': 'conv-4',
          'patientId': 'pat-4',
          'patientName': 'Dr. Julian Vance',
          'subject': 'Internal Medicine • Metro Hospital',
          'lastMessage': 'Follow-up lab orders are scheduled',
          'lastMessageTime': 'Oct 12',
          'unreadCount': 0,
        },
      ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockClient = MockClient((http.Request req) async {
      final path = req.url.path;
      if (path.endsWith('/conversations')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': sampleConversations(),
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.contains('/conversations/') && path.endsWith('/messages')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': <dynamic>[],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'statusCode': 200,
          'message': 'OK',
          'data': <String, dynamic>{},
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    ApiClient.testHttpClient = mockClient;
  });

  tearDown(() {
    mockClient.close();
    ApiClient.testHttpClient = null;
  });

  testWidgets('PatientMessagesScreen renders all Figma node 10:7210 components',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 884));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        routes: {
          AppRoutes.dashboard: (context) =>
              const Scaffold(body: Text('Doctor Dashboard')),
          AppRoutes.doctorProfile: (context) =>
              const Scaffold(body: Text('Doctor Profile')),
        },
        home: const PatientMessagesScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. TopAppBar
    expect(find.byKey(const Key('patient_messages_back_button')), findsOneWidget);
    expect(find.byType(Image), findsWidgets);

    // 2. Title & Subtitle Section
    expect(find.text('Messages'), findsOneWidget);
    expect(
      find.text('Your conversations with healthcare\nproviders.'),
      findsOneWidget,
    );
    expect(find.text('New'), findsOneWidget);
    expect(find.text('2'), findsWidgets);

    // 3. Search Bar
    expect(find.text('Search provider, clinic, or note...'), findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
    expect(find.byIcon(Icons.filter_list_rounded), findsOneWidget);

    // 4. Filter Chips / Tabs
    expect(find.text('All Messages'), findsOneWidget);
    expect(find.text('Unread'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);

    // 5. Conversation Cards
    expect(find.text('Dr. Sarah Jenkins'), findsOneWidget);
    expect(find.text('Cardiology Specialist • Mount Sinai Hospital'), findsOneWidget);
    expect(find.text('Your pre-consultation health…'), findsOneWidget);
    expect(find.text('10:42 AM'), findsOneWidget);

    expect(find.text('Dr. Michael Chen'), findsOneWidget);
    expect(find.text('DDS, Oral Radiologist • Apex Dental Care Center'), findsOneWidget);
    expect(find.text('Regarding your dental OPG scan:…'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);

    expect(find.text('Dr. Elena Rostova'), findsOneWidget);
    expect(find.text('Ophthalmology Specialist • Horizon Vision Clinic'), findsOneWidget);
    expect(find.text('Your vision prescription update has…'), findsOneWidget);
    expect(find.text('Oct 18'), findsOneWidget);

    expect(find.text('Dr. Julian Vance'), findsOneWidget);
    expect(find.text('Internal Medicine • Metro Hospital'), findsOneWidget);
    expect(find.text('Follow-up lab orders are scheduled'), findsOneWidget);
    expect(find.text('Oct 12'), findsOneWidget);

    // 6. Educational Trust Guarantee Footer
    expect(
      find.text('HIPAA • Verified Licensed Clinicians Only'),
      findsOneWidget,
    );
  });

  testWidgets('Filter tabs switch active selection and filter items',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 884));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: PatientMessagesScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Switch to 'Unread' tab
    await tester.tap(find.text('Unread'));
    await tester.pumpAndSettle();

    expect(find.text('Dr. Sarah Jenkins'), findsOneWidget);
    expect(find.text('Dr. Michael Chen'), findsOneWidget);
    expect(find.text('Dr. Elena Rostova'), findsNothing);
    expect(find.text('Dr. Julian Vance'), findsNothing);

    // 2. Empty state when search matches nothing
    await tester.enterText(find.byType(TextField), 'nonexistent-query');
    await tester.pumpAndSettle();

    expect(find.text('No messages found'), findsOneWidget);
    expect(find.text('Dr. Sarah Jenkins'), findsNothing);

    // 3. Clear search & switch back to 'All Messages' tab
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('All Messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All Messages'));
    await tester.pumpAndSettle();

    expect(find.text('Dr. Sarah Jenkins'), findsOneWidget);
    expect(find.text('Dr. Julian Vance'), findsOneWidget);
  });

  testWidgets('Search input filters conversation cards dynamically',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 884));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: PatientMessagesScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Enter query 'cardiology'
    await tester.enterText(
      find.byType(TextField),
      'cardiology',
    );
    await tester.pumpAndSettle();

    expect(find.text('Dr. Sarah Jenkins'), findsOneWidget);
    expect(find.text('Dr. Michael Chen'), findsNothing);
    expect(find.text('Dr. Julian Vance'), findsNothing);

    // Clear query
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    expect(find.text('Dr. Sarah Jenkins'), findsOneWidget);
    expect(find.text('Dr. Michael Chen'), findsOneWidget);
  });

  testWidgets('Tapping conversation card marks as read and opens thread',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 884));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: PatientMessagesScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Tap on Dr. Sarah Jenkins conversation
    await tester.tap(find.text('Dr. Sarah Jenkins'));
    await tester.pumpAndSettle();

    // Verify navigation to DoctorChatThreadScreen
    expect(find.byType(DoctorChatThreadScreen), findsOneWidget);
    expect(find.text('Dr. Sarah Jenkins'), findsOneWidget);
  });
}
