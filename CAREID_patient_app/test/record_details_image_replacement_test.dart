import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/features/records/data/record_background_manager.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/record_details_hub_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('careid_bg_test_');
    RecordBackgroundManager.instance.resetForTest();
    RecordBackgroundManager.instance.setTestPatientId('syn-patient-1');

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return tempDir.path;
        }
        return null;
      },
    );

    final memStore = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = (call.arguments as Map?) ?? {};
        final key = args['key']?.toString();
        switch (call.method) {
          case 'write':
            if (key != null && args['value'] != null) {
              memStore[key] = args['value'].toString();
            }
            return null;
          case 'read':
            return key != null ? memStore[key] : null;
          case 'delete':
            if (key != null) memStore.remove(key);
            return null;
          default:
            return null;
        }
      },
    );
  });

  tearDown(() async {
    RecordBackgroundManager.instance.resetForTest();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('repeated A -> B -> C replacement without reset works for all 3 cards independently', () async {
    final mgr = RecordBackgroundManager.instance;
    const cards = ['my_health', 'family', 'pets'];
    final bytesA = List<int>.filled(64, 1);
    final bytesB = List<int>.filled(64, 2);
    final bytesC = List<int>.filled(64, 3);

    final finalPaths = <String, String>{};

    for (final card in cards) {
      final pathA = await mgr.setCustomBackground(cardKey: card, imageBytes: bytesA);
      expect(pathA, isNotNull);
      expect(File(pathA!).existsSync(), isTrue);
      expect(mgr.getBackgroundVersion(card), 1);

      // Selecting exact same bytes keeps the active path without duplicate write
      final pathADup = await mgr.setCustomBackground(cardKey: card, imageBytes: bytesA);
      expect(pathADup, pathA);
      expect(mgr.getBackgroundVersion(card), 1);

      // Replace A -> B without reset
      final pathB = await mgr.setCustomBackground(cardKey: card, imageBytes: bytesB);
      expect(pathB, isNotNull);
      expect(pathB, isNot(equals(pathA)));
      expect(File(pathB!).existsSync(), isTrue);
      expect(File(pathA).existsSync(), isFalse);
      expect(mgr.getBackgroundVersion(card), 2);

      // Replace B -> C without reset
      final pathC = await mgr.setCustomBackground(cardKey: card, imageBytes: bytesC);
      expect(pathC, isNotNull);
      expect(pathC, isNot(equals(pathB)));
      expect(File(pathC!).existsSync(), isTrue);
      expect(File(pathB).existsSync(), isFalse);
      expect(mgr.getBackgroundVersion(card), 3);

      finalPaths[card] = pathC;
    }

    // Verify all 3 cards hold independent paths
    for (final card in cards) {
      expect(mgr.getBackgroundPath(card), finalPaths[card]);
    }

    // Persistence reload picks up the latest versioned file for each card
    mgr.clearActiveSession();
    mgr.setTestPatientId('syn-patient-1');
    final reloaded = await mgr.loadBackgroundsForCurrentPatient();
    for (final card in cards) {
      final canonical = RecordBackgroundManager.canonicalizeKey(card);
      expect(reloaded[canonical], finalPaths[card]);
    }

    // Reset removes only the targeted card
    await mgr.restoreDefaultBackground('family');
    expect(mgr.hasCustomBackground('family'), isFalse);
    expect(mgr.hasCustomBackground('my_health'), isTrue);
    expect(mgr.hasCustomBackground('pets'), isTrue);
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('RecordDetailsHubPage renders all 3 cards at ${width.toInt()}dp', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: RecordDetailsHubPage(),
        ),
      );
      await tester.pump();

      expect(find.text('My Health Records'), findsOneWidget);
      expect(find.text('Family Management'), findsOneWidget);
      expect(find.text('Pet Management'), findsOneWidget);
      expect(find.text('Change image'), findsNWidgets(3));
      expect(find.text('Continue'), findsNWidgets(3));
    });
  }
}
