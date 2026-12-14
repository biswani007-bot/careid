import 'dart:async';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_records_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('PetRecordsPage distinguishes loading, failure (--), retry recovery, and empty (00)', (tester) async {
    int attempt = 0;
    Completer<ApiResponse<List<Map<String, dynamic>>>>? pending;

    await tester.pumpWidget(
      MaterialApp(
        home: PetRecordsPage(
          loadPetsOverride: () {
            attempt++;
            if (attempt == 1) {
              pending = Completer<ApiResponse<List<Map<String, dynamic>>>>();
              return pending!.future;
            }
            if (attempt == 2) {
              return Future.value(
                ApiResponse.success(200, [
                  {
                    'id': '04de6a65-63a3-4d52-b348-d23140db6ead',
                    'name': 'Luna Vet E2E',
                    'species': 'DOG',
                    'breed': 'Golden Retriever',
                    'gender': 'MALE',
                    'weight': 24.5,
                  },
                ]),
              );
            }
            return Future.value(ApiResponse.success(200, const []));
          },
        ),
      ),
    );

    // 1. Loading state must not show 00
    expect(find.text('--'), findsOneWidget);
    expect(find.text('00'), findsNothing);

    // Complete first request with network failure
    pending!.complete(
      ApiResponse.error(0, 'Unable to reach CareID server. Please check your connection and try again.', const []),
    );
    await tester.pumpAndSettle();

    // 2. Network failure must NOT display 00
    expect(find.text('--'), findsOneWidget);
    expect(find.text('00'), findsNothing);
    expect(find.text('Retry Connection'), findsOneWidget);

    // 3. Retry Connection recovers to actual pet count
    await tester.tap(find.text('Retry Connection'));
    await tester.pumpAndSettle();
    expect(find.text('01'), findsOneWidget);
    expect(find.text('Luna Vet E2E'), findsOneWidget);
  });

  testWidgets('PetRecordsPage displays 00 only on successful empty API response and Sign In Again on 401', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PetRecordsPage(
          loadPetsOverride: () async => ApiResponse.success(200, const []),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('00'), findsOneWidget);
    expect(find.text('No Companion Animals Registered'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: PetRecordsPage(
          key: const ValueKey('unauthorized'),
          loadPetsOverride: () async => ApiResponse.error(401, 'Session expired', const []),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('--'), findsOneWidget);
    expect(find.text('00'), findsNothing);
    expect(find.text('Sign In Again'), findsOneWidget);
  });
}
