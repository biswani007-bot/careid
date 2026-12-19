import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_profile_page.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_records_page.dart';

import 'features/insurance/_fake_http_client.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDown(() {
    ApiClient.instance.resetHttpClientForTesting();
  });

  final roxy = {
    'id': 'pet-1',
    'name': 'Roxy',
    'species': 'DOG',
    'breed': 'Rottweiler',
    'gender': 'FEMALE',
    'weight': 35.0,
  };
  final milo = {
    'id': 'pet-2',
    'name': 'Milo',
    'species': 'CAT',
    'breed': 'Siamese',
    'gender': 'MALE',
    'weight': 5.0,
  };

  testWidgets('1-3. PetProfilePage shows Delete Pet button, Cancel aborts deletion, Confirm deletes via API', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeClient = FakeHttpClient((call) {
      if (call.method == 'DELETE' && call.uri.path.endsWith('/pets/pet-1')) {
        return StubHttpResponse.json(200, {'success': true});
      }
      return StubHttpResponse.json(200, {'data': {}});
    });
    ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

    await tester.pumpWidget(
      MaterialApp(
        home: PetProfilePage(
          initialPet: roxy,
          loadPetDetail: (_) async => roxy,
          loadPetRecords: (_) async => const [],
          loadPetAppointments: (_) async => const [],
          loadPetQr: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final deleteBtn = find.byKey(const Key('pet_profile_delete_button'));
    expect(deleteBtn, findsOneWidget);

    // Tap Delete Pet -> dialog appears
    await tester.tap(deleteBtn);
    await tester.pumpAndSettle();
    expect(find.text('Delete Pet?'), findsOneWidget);
    expect(
      find.textContaining('This action will remove the pet from your registered companions.'),
      findsOneWidget,
    );

    // Cancel aborts deletion
    await tester.tap(find.byKey(const Key('delete_pet_cancel_button')));
    await tester.pumpAndSettle();
    expect(find.text('Delete Pet?'), findsNothing);
    expect(fakeClient.calls.where((c) => c.method == 'DELETE'), isEmpty);

    // Confirm deletes via DELETE /api/v1/pets/pet-1
    await tester.tap(deleteBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_pet_confirm_button')));
    await tester.pumpAndSettle();

    expect(
      fakeClient.calls.where((c) => c.method == 'DELETE' && c.uri.path.endsWith('/pets/pet-1')),
      hasLength(1),
    );
  });

  testWidgets('4. API failure (403/500) keeps PetProfilePage open and allows retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    int attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PetProfilePage(
          initialPet: roxy,
          loadPetDetail: (_) async => roxy,
          loadPetRecords: (_) async => const [],
          loadPetAppointments: (_) async => const [],
          loadPetQr: (_) async => null,
          deletePetOverride: (_) async {
            attempts++;
            return ApiResponse.error(403, 'You do not have permission to delete this pet record');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pet_profile_delete_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_pet_confirm_button')));
    await tester.pumpAndSettle();

    expect(attempts, equals(1));
    expect(find.byType(PetProfilePage), findsOneWidget);
    expect(find.text('Roxy'), findsWidgets);
    expect(
      find.text('You do not have permission to delete this pet record'),
      findsOneWidget,
    );
  });

  testWidgets('5. PetRecordsPage has no one-tap delete on cards and refreshes list & Companions on File count after delete', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final pets = <Map<String, dynamic>>[roxy, milo];
    await tester.pumpWidget(
      MaterialApp(
        home: PetRecordsPage(
          loadPetsOverride: () async => ApiResponse.success(200, List.from(pets)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No delete button on main Pet Management cards
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    expect(find.text('02'), findsOneWidget);
    expect(find.text('Roxy'), findsOneWidget);
    expect(find.text('Milo'), findsOneWidget);

    // Simulate returning true from PetProfilePage after deleting Roxy
    final fakeClient = FakeHttpClient((call) {
      if (call.method == 'DELETE' && call.uri.path.endsWith('/pets/pet-1')) {
        pets.removeWhere((p) => p['id'] == 'pet-1');
        return StubHttpResponse.json(200, {'success': true});
      }
      return StubHttpResponse.json(200, {'data': {}});
    });
    ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

    await tester.tap(find.text('View Pet Details').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pet_profile_delete_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_pet_confirm_button')));
    await tester.pumpAndSettle();

    expect(find.byType(PetRecordsPage), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('Roxy'), findsNothing);
    expect(find.text('Milo'), findsOneWidget);
  });

  testWidgets('6. Responsive layout of PetProfilePage at 360dp, 393dp, and 412dp has zero overflow', (
    tester,
  ) async {
    for (final width in [360.0, 393.0, 412.0]) {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('pet_prof_$width'),
          home: PetProfilePage(
            initialPet: roxy,
            loadPetDetail: (_) async => roxy,
            loadPetRecords: (_) async => const [],
            loadPetAppointments: (_) async => const [],
            loadPetQr: (_) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('pet_profile_delete_button')), findsOneWidget);
    }
    tester.view.resetPhysicalSize();
  });
}
