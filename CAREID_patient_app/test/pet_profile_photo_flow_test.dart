import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/core/widgets/care_id_avatar_image.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_profile_page.dart';

void main() {
  final validPng = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]);

  testWidgets('CareIDAvatarImage attaches Bearer header and sets ValueKey on network URL',
      (tester) async {
    SessionManager.instance.setSession(
      accessToken: 'test-jwt-token',
      refreshToken: 'test-refresh-token',
      userId: 'user-1',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CareIDAvatarImage(
            avatarUrl: '/api/v1/pets/pet-1/photo?v=k1.png',
            width: 48,
            height: 48,
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as NetworkImage;
    expect(provider.url, contains('/api/v1/pets/pet-1/photo?v=k1.png'));
    expect(provider.headers?['authorization'], 'Bearer test-jwt-token');
    expect(image.key, isA<ValueKey<String>>());
  });

  testWidgets('PetProfilePage Edit Pet Details uploads new photo and returns true on pop',
      (tester) async {
    String? uploadedPetId;
    String? uploadedFile;
    bool? popResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () async {
              popResult = await Navigator.of(ctx).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => PetProfilePage(
                    initialPet: const {
                      'id': 'pet-1',
                      'name': 'Test',
                      'species': 'CAT',
                      'breed': 'Persian',
                    },
                    loadPetDetail: (_) async => const {
                      'id': 'pet-1',
                      'name': 'Test',
                      'species': 'CAT',
                      'breed': 'Persian',
                      'photoUrl': null,
                    },
                    loadPetRecords: (_) async => const [],
                    loadPetAppointments: (_) async => const [],
                    loadPetQr: (_) async => null,
                    testPhotoPicker: (_) async => (
                      bytes: validPng,
                      filename: 'cat.png',
                      mimeType: 'image/png',
                    ),
                    updatePetOverride: (petId, fields) async =>
                        ApiResponse.success(200, {'id': petId, ...fields}),
                    uploadPetPhotoOverride: (petId, bytes, filename, mime) async {
                      uploadedPetId = petId;
                      uploadedFile = filename;
                      return ApiResponse.success(200, {
                        'id': petId,
                        'photoUrl': '/api/v1/pets/pet-1/photo?v=new.png',
                      });
                    },
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('edit_pet_details_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('edit_pet_photo_gallery_button')));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(uploadedPetId, 'pet-1');
    expect(uploadedFile, 'cat.png');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(popResult, isTrue);
  });
}
