import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/utils/document_picker_helper.dart';
import 'package:care_id_patient_app/features/family/data/family_service.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_form_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_review_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/edit_family_member_page.dart';
import 'package:care_id_patient_app/features/family/presentation/widgets/family_member_avatar.dart';

// Minimal valid 1x1 transparent PNG
final Uint8List _validPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);
// Second distinct 1x1 PNG
final Uint8List _validPngBytes2 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void _resetOverrides() {
  final svc = FamilyService.instance;
  svc.createFamilyMemberOverride = null;
  svc.uploadMemberPhotoOverride = null;
  svc.deleteMemberPhotoOverride = null;
  svc.getMemberPhotoBytesOverride = null;
  svc.updateFamilyMemberOverride = null;
  svc.getMemberByIdOverride = null;
  svc.getMembersOverride = null;
  svc.grantConsentOverride = null;
  svc.clearPhotoCache();
  DocumentPickerHelper.testDocumentFixture = null;
}

void main() {
  tearDown(_resetOverrides);

  group('FamilyService photo validation & cache', () {
    test('rejects unsupported format and >5 MiB before network call', () async {
      final resBad = await FamilyService.instance.uploadMemberPhoto(
        'fm-1',
        fileBytes: [1, 2, 3],
        filename: 'notes.txt',
        mimeType: 'text/plain',
      );
      expect(resBad.isSuccess, isFalse);
      expect(resBad.statusCode, 400);

      final bigBytes = Uint8List(5 * 1024 * 1024 + 1);
      final resBig = await FamilyService.instance.uploadMemberPhoto(
        'fm-1',
        fileBytes: bigBytes,
        filename: 'huge.png',
        mimeType: 'image/png',
      );
      expect(resBig.isSuccess, isFalse);
      expect(resBig.statusCode, 413);
    });

    test('stale image cache refreshes after clearPhotoCache / uploadMemberPhoto', () async {
      var fetchCount = 0;
      FamilyService.instance.getMemberPhotoBytesOverride = (url, {bool forceRefresh = false}) async {
        fetchCount++;
        return ApiResponse.success(200, fetchCount == 1 ? _validPngBytes : _validPngBytes2);
      };
      FamilyService.instance.uploadMemberPhotoOverride = (id, {required fileBytes, required filename, required mimeType}) async {
        return ApiResponse.success(200, {'id': id, 'photoUrl': '/api/v1/family/members/$id/photo'});
      };

      final first = await FamilyService.instance.getMemberPhotoBytes('/api/v1/family/members/fm-cache/photo');
      expect(first.data, _validPngBytes);
      expect(fetchCount, 1);

      // Cached hit without forceRefresh
      final cached = await FamilyService.instance.getMemberPhotoBytes('/api/v1/family/members/fm-cache/photo');
      expect(cached.data, _validPngBytes);
      expect(fetchCount, 1);

      // Replace photo evicts cache
      await FamilyService.instance.uploadMemberPhoto(
        'fm-cache',
        fileBytes: _validPngBytes2,
        filename: 'new.png',
        mimeType: 'image/png',
      );
      final refreshed = await FamilyService.instance.getMemberPhotoBytes('/api/v1/family/members/fm-cache/photo');
      expect(refreshed.data, _validPngBytes2);
      expect(fetchCount, 2);
    });
  });

  group('FamilyMemberAvatar authenticated retrieval & neutral fallback', () {
    testWidgets('renders neutral fallback when photoUrl is null and renders authenticated bytes when present', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FamilyMemberAvatar(memberId: 'fm-1', photoUrl: null, size: 64),
          ),
        ),
      );
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);

      String? requestedUrl;
      FamilyService.instance.getMemberPhotoBytesOverride = (url, {bool forceRefresh = false}) async {
        requestedUrl = url;
        return ApiResponse.success(200, _validPngBytes);
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FamilyMemberAvatar(
              memberId: 'fm-1',
              photoUrl: '/api/v1/family/members/fm-1/photo',
              size: 64,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requestedUrl, '/api/v1/family/members/fm-1/photo');
      expect(requestedUrl!.contains('token='), isFalse);
      expect(find.byType(Image), findsOneWidget);
    });
  });

  group('AddFamilyMemberReviewPage save sequence', () {
    Widget _buildReviewHost(Map<String, dynamic> args, {List<String>? routesPushed}) {
      return MaterialApp(
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.familyMemberList || settings.name == AppRoutes.editFamilyMember) {
            routesPushed?.add(settings.name!);
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => Scaffold(body: Text('Route: ${settings.name}')),
            );
          }
          return MaterialPageRoute(
            settings: RouteSettings(name: AppRoutes.addFamilyMemberReview, arguments: args),
            builder: (_) => const AddFamilyMemberReviewPage(),
          );
        },
      );
    }

    testWidgets('1. creates member without photo', (tester) async {
      final calls = <String>[];
      FamilyService.instance.createFamilyMemberOverride = ({
        required fullName, required phone, required relationship,
        relationshipType, isPrimary, isGuardian, isDependent, isCaregiver, notes,
      }) async {
        calls.add('create:$fullName');
        return ApiResponse.success(201, {'id': 'fm-no-photo'});
      };
      FamilyService.instance.uploadMemberPhotoOverride = (id, {required fileBytes, required filename, required mimeType}) async {
        calls.add('photo:$id');
        return ApiResponse.success(200, {'id': id});
      };
      FamilyService.instance.grantConsentOverride = ({required familyMemberId, required category, expiresAt, notes}) async {
        calls.add('consent:$familyMemberId:$category');
        return ApiResponse.success(201, {});
      };

      final routes = <String>[];
      await tester.pumpWidget(_buildReviewHost({
        'name': 'NoPhoto Child',
        'relationship': 'Child / Minor',
        'phone': '+15550001111',
      }, routesPushed: routes));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ElevatedButton, 'Send Invitation'), 300);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      final addBtn = find.widgetWithText(ElevatedButton, 'Add Family Member');
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(calls.where((c) => c.startsWith('create:')), hasLength(1));
      expect(calls.where((c) => c.startsWith('photo:')), isEmpty);
      expect(routes, contains(AppRoutes.familyMemberList));
    });

    testWidgets('2 & 5. creates member first, then uploads photo to exact returned familyMemberId', (tester) async {
      final calls = <String>[];
      FamilyService.instance.createFamilyMemberOverride = ({
        required fullName, required phone, required relationship,
        relationshipType, isPrimary, isGuardian, isDependent, isCaregiver, notes,
      }) async {
        calls.add('create');
        return ApiResponse.success(201, {'id': 'fm-exact-999'});
      };
      FamilyService.instance.uploadMemberPhotoOverride = (id, {required fileBytes, required filename, required mimeType}) async {
        calls.add('photo:$id:$mimeType');
        return ApiResponse.success(200, {'id': id, 'photoUrl': '/api/v1/family/members/$id/photo'});
      };
      FamilyService.instance.grantConsentOverride = ({required familyMemberId, required category, expiresAt, notes}) async {
        return ApiResponse.success(201, {});
      };

      await tester.pumpWidget(_buildReviewHost({
        'name': 'Photo Child',
        'relationship': 'Child / Minor',
        'phone': '+15550002222',
        'photoBytes': _validPngBytes,
        'photoName': 'avatar.png',
        'photoMime': 'image/png',
      }));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ElevatedButton, 'Send Invitation'), 300);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      final addBtn = find.widgetWithText(ElevatedButton, 'Add Family Member');
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(calls[0], 'create');
      expect(calls[1], 'photo:fm-exact-999:image/png');
    });

    testWidgets('3. create failure does not upload photo', (tester) async {
      var photoCalled = false;
      FamilyService.instance.createFamilyMemberOverride = ({
        required fullName, required phone, required relationship,
        relationshipType, isPrimary, isGuardian, isDependent, isCaregiver, notes,
      }) async => ApiResponse.error(400, 'Bad member');
      FamilyService.instance.uploadMemberPhotoOverride = (id, {required fileBytes, required filename, required mimeType}) async {
        photoCalled = true;
        return ApiResponse.success(200, {});
      };

      await tester.pumpWidget(_buildReviewHost({
        'name': 'Fail Child',
        'relationship': 'Child / Minor',
        'phone': '+15550003333',
        'photoBytes': _validPngBytes,
        'photoName': 'avatar.png',
        'photoMime': 'image/png',
      }));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ElevatedButton, 'Send Invitation'), 300);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      final addBtn = find.widgetWithText(ElevatedButton, 'Add Family Member');
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(photoCalled, isFalse);
      expect(find.text('Bad member'), findsOneWidget);
    });

    testWidgets('4 & 13. photo upload failure keeps created member and opens EditFamilyMemberPage without duplicate create', (tester) async {
      var createCount = 0;
      FamilyService.instance.createFamilyMemberOverride = ({
        required fullName, required phone, required relationship,
        relationshipType, isPrimary, isGuardian, isDependent, isCaregiver, notes,
      }) async {
        createCount++;
        return ApiResponse.success(201, {'id': 'fm-retry-1'});
      };
      FamilyService.instance.uploadMemberPhotoOverride = (id, {required fileBytes, required filename, required mimeType}) async {
        return ApiResponse.error(500, 'Photo upload failed');
      };
      FamilyService.instance.grantConsentOverride = ({required familyMemberId, required category, expiresAt, notes}) async {
        return ApiResponse.success(201, {});
      };

      final routes = <String>[];
      await tester.pumpWidget(_buildReviewHost({
        'name': 'Retry Child',
        'relationship': 'Child / Minor',
        'phone': '+15550004444',
        'photoBytes': _validPngBytes,
        'photoName': 'avatar.png',
        'photoMime': 'image/png',
      }, routesPushed: routes));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ElevatedButton, 'Send Invitation'), 300);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      final addBtn = find.widgetWithText(ElevatedButton, 'Add Family Member');
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(createCount, 1);
      expect(routes, contains(AppRoutes.editFamilyMember));
    });
  });

  group('EditFamilyMemberPage replace, remove & isolation', () {
    testWidgets('6, 7, 12. replaces photo, removes photo to neutral fallback, and does not create duplicate or touch docs', (tester) async {
      var createCount = 0;
      FamilyService.instance.createFamilyMemberOverride = ({
        required fullName, required phone, required relationship,
        relationshipType, isPrimary, isGuardian, isDependent, isCaregiver, notes,
      }) async {
        createCount++;
        return ApiResponse.success(201, {'id': 'dup'});
      };
      FamilyService.instance.getMemberByIdOverride = (id) async => ApiResponse.success(200, {
        'id': id,
        'fullName': 'Edit Child',
        'relationship': 'Child / Minor',
        'phone': '+15550005555',
        'photoUrl': '/api/v1/family/members/$id/photo',
      });
      FamilyService.instance.getMemberPhotoBytesOverride = (url, {bool forceRefresh = false}) async {
        return ApiResponse.success(200, _validPngBytes);
      };
      FamilyService.instance.uploadMemberPhotoOverride = (id, {required fileBytes, required filename, required mimeType}) async {
        return ApiResponse.success(200, {'id': id, 'photoUrl': '/api/v1/family/members/$id/photo'});
      };
      FamilyService.instance.deleteMemberPhotoOverride = (id) async {
        return ApiResponse.success(200, {'id': id, 'photoUrl': null});
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: EditFamilyMemberPage(
            initialMember: {
              'id': 'fm-edit-1',
              'fullName': 'Edit Child',
              'relationship': 'Child / Minor',
              'phone': '+15550005555',
              'photoUrl': '/api/v1/family/members/fm-edit-1/photo',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Replace Photo'), findsOneWidget);
      expect(find.text('Remove Photo'), findsOneWidget);

      // Replace photo
      DocumentPickerHelper.testDocumentFixture = PickedDocument(
        bytes: _validPngBytes2,
        name: 'replacement.webp',
        path: 'replacement.webp',
        mimeType: 'image/webp',
        size: _validPngBytes2.length,
      );
      await tester.tap(find.text('Replace Photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from Gallery / Files'));
      await tester.pumpAndSettle();
      expect(find.text('Profile photo updated.'), findsOneWidget);

      // Remove photo -> neutral fallback
      await tester.tap(find.text('Remove Photo'));
      await tester.pumpAndSettle();
      expect(find.text('Profile photo removed.'), findsOneWidget);
      expect(find.text('Upload Photo'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      expect(createCount, 0);
    });
  });

  group('AddFamilyMemberFormPage optional photo picker', () {
    testWidgets('picks and clears optional profile photo', (tester) async {
      DocumentPickerHelper.testDocumentFixture = PickedDocument(
        bytes: _validPngBytes,
        name: 'child.jpg',
        path: 'child.jpg',
        mimeType: 'image/jpeg',
        size: _validPngBytes.length,
      );

      await tester.pumpWidget(const MaterialApp(home: AddFamilyMemberFormPage()));
      await tester.pumpAndSettle();

      expect(find.text('Add Photo'), findsOneWidget);
      await tester.tap(find.text('Add Photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from Gallery / Files'));
      await tester.pumpAndSettle();

      expect(find.text('Change Photo'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Add Photo'), findsOneWidget);
    });
  });
}
