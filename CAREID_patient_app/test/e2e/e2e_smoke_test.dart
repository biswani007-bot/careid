import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/core/utils/document_picker_helper.dart';
import 'package:care_id_patient_app/features/insurance/data/insurance_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'helpers/e2e_api_client.dart';
import 'helpers/e2e_app_harness.dart';
import 'helpers/synthetic_data.dart';

void main() {
  group('E2E-M1 Opaque-Box Harness Smoke Suite', () {
    test('SyntheticData produces valid magic-byte fixtures and zero demo PII',
        () async {
      expect(
        SyntheticData.isValidSyntheticPhone(SyntheticData.patientA.phone),
        isTrue,
      );
      expect(
        SyntheticData.isValidSyntheticPhone(SyntheticData.patientB.phone),
        isTrue,
      );
      final uniquePhone = SyntheticData.uniqueSyntheticPhone(seed: 4242);
      expect(SyntheticData.isValidSyntheticPhone(uniquePhone), isTrue);

      // Verify zero forbidden demo strings across all fixtures
      final serialized = jsonEncode(<String, dynamic>{
        'patientA': SyntheticData.patientA.toDemographicsPayload(),
        'patientB': SyntheticData.patientB.toDemographicsPayload(),
        'policies': SyntheticData.allTypePolicies
            .map((p) => p.toBackendPayload())
            .toList(),
      });
      expect(SyntheticData.findForbiddenDemoStrings(serialized), isEmpty);

      // Valid decodable 1x1 PNG
      final png = SyntheticData.validPngBytes();
      expect(png.sublist(0, 8),
          equals(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]));
      final pngCodec = await ui.instantiateImageCodec(png);
      final pngFrame = await pngCodec.getNextFrame();
      expect(pngFrame.image.width, equals(1));
      expect(pngFrame.image.height, equals(1));

      // Valid decodable 1x1 JPEG
      final jpg = SyntheticData.validJpegBytes();
      expect(jpg.sublist(0, 3), equals(<int>[0xFF, 0xD8, 0xFF]));
      expect(jpg.sublist(jpg.length - 2), equals(<int>[0xFF, 0xD9]));
      final jpgCodec = await ui.instantiateImageCodec(jpg);
      final jpgFrame = await jpgCodec.getNextFrame();
      expect(jpgFrame.image.width, equals(1));
      expect(jpgFrame.image.height, equals(1));

      // Valid %PDF-1.4 document (ASCII and UTF-8 non-ASCII labels)
      final pdf = SyntheticData.validPdfBytes();
      final pdfStr = ascii.decode(pdf);
      expect(pdfStr.startsWith('%PDF-1.4'), isTrue);
      expect(pdfStr.trim().endsWith('%%EOF'), isTrue);

      final utf8Pdf = SyntheticData.validPdfBytes(label: 'Tést ÜTF8 Card');
      final utf8PdfStr = utf8.decode(utf8Pdf);
      final startXrefMatch =
          RegExp(r'startxref\n(\d+)\n%%EOF\n$').firstMatch(utf8PdfStr);
      expect(startXrefMatch, isNotNull);
      final xrefByteOffset = int.parse(startXrefMatch!.group(1)!);
      expect(
        ascii.decode(utf8Pdf.sublist(xrefByteOffset, xrefByteOffset + 5)),
        equals('xref\n'),
      );

      // Oversized & invalid magic-byte fixtures
      expect(SyntheticData.oversized11MbBytes().length,
          greaterThan(10 * 1024 * 1024));
      expect(SyntheticData.oversized16MbBytes().length,
          greaterThan(15 * 1024 * 1024));
      expect(SyntheticData.invalidExecutableBytes().sublist(0, 2),
          equals(<int>[0x4D, 0x5A]));
      expect(SyntheticData.emptyBytes(), isEmpty);
    });

    test('E2eApiClient enforces positive localhost:3001 allowlist & health check',
        () async {
      expect(
        () => E2eApiClient(baseUrl: 'https://360api.vnvision.in/api/v1'),
        throwsStateError,
      );
      expect(
        () => E2eApiClient(baseUrl: 'http://127.0.0.1:9999/api/v1'),
        throwsStateError,
      );
      expect(
        () => E2eApiClient(baseUrl: 'http://localhost:3001/api/v1?x=1'),
        throwsStateError,
      );
      expect(
        () => E2eApiClient(baseUrl: 'http://localhost:3001/api/v1#frag'),
        throwsStateError,
      );
      expect(
        () => E2eApiClient(baseUrl: 'http://user@localhost:3001/api/v1'),
        throwsStateError,
      );

      final api = E2eApiClient();
      try {
        final reachable = await api.isBackendReachable();
        if (reachable) {
          final health = await api.health();
          expect(health.statusCode, equals(200));
          final ready = await api.ready();
          expect(ready.statusCode, equals(200));
        } else {
          // Non-destructive graceful skip if local integration container is stopped
          expect(reachable, isFalse);
        }
      } finally {
        api.close();
      }
    });

    testWidgets(
      'Secure storage persists across simulated app restart and clears on logout',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);

        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientAToken,
          refreshToken: FakeCareIdBackend.patientARefreshToken,
          phone: SyntheticData.patientA.phone,
          patientId: FakeCareIdBackend.patientAProfileId,
          userId: FakeCareIdBackend.patientAUserId,
        );

        expect(SessionManager.instance.isAuthenticated, isTrue);
        expect(
          harness.secureStorage['careid_access_token'],
          equals(FakeCareIdBackend.patientAToken),
        );

        await harness.simulateAppRestart();
        expect(SessionManager.instance.isAuthenticated, isTrue);
        expect(
          SessionManager.instance.accessToken,
          equals(FakeCareIdBackend.patientAToken),
        );
        expect(
          SessionManager.instance.patientId,
          equals(FakeCareIdBackend.patientAProfileId),
        );

        await SessionManager.instance.clearSession();
        expect(SessionManager.instance.isAuthenticated, isFalse);
        expect(harness.secureStorage, isEmpty);
      },
    );

    testWidgets(
      'Dual-layer image_picker, file_picker, path_provider, and share_plus mocks work on Windows',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);

        expect(DocumentPickerHelper.testDocumentFixture, isNull);

        // Camera capture, cancellation, and permission denial
        harness.queueCameraImage(
          bytes: SyntheticData.validPngBytes(),
          filename: 'front_card.png',
        );
        harness.queueImagePickerCancel();
        harness.queueImagePickerPermissionDenied();

        final camOk = await DocumentPickerHelper.instance.captureFromCamera();
        expect(camOk.isSuccess, isTrue);
        expect(camOk.document?.mimeType, equals('image/png'));
        expect(camOk.document?.name, equals('front_card.png'));
        expect(camOk.document?.bytes, equals(SyntheticData.validPngBytes()));

        final camCancel = await DocumentPickerHelper.instance.captureFromCamera();
        expect(camCancel.isCancelled, isTrue);

        final camDenied = await DocumentPickerHelper.instance.captureFromCamera();
        expect(camDenied.errorMessage, contains('Camera permission was denied'));

        // Gallery pick
        harness.queueGalleryImage(
          bytes: SyntheticData.validJpegBytes(),
          filename: 'gallery_card.jpg',
        );
        final galleryOk = await DocumentPickerHelper.instance.pickFromGallery();
        expect(galleryOk.isSuccess, isTrue);
        expect(galleryOk.document?.mimeType, equals('image/jpeg'));
        expect(
          harness.imagePickerCalls.map((c) => c.source).toList(),
          equals(<ImageSource>[
            ImageSource.camera,
            ImageSource.camera,
            ImageSource.camera,
            ImageSource.gallery,
          ]),
        );

        // File picker PDF
        final pdfBytes = SyntheticData.validPdfBytes();
        harness.queueFilePickerDocument(
          bytes: pdfBytes,
          filename: 'synthetic_policy.pdf',
        );
        final pickedDoc = await DocumentPickerHelper.instance.pickDocument();
        expect(pickedDoc.isSuccess, isTrue);
        expect(pickedDoc.document?.mimeType, equals('application/pdf'));
        expect(pickedDoc.document?.bytes, equals(pdfBytes));
        expect(harness.filePickerCalls.single.allowedExtensions,
            contains('pdf'));

        // SharePlus capture (XFile.fromData triggers path_provider + SharePlatform)
        final sharedPng = SyntheticData.validPngBytes();
        final shareResult = await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[
              XFile.fromData(
                sharedPng,
                mimeType: 'image/png',
                name: 'synthetic_card.png',
              ),
            ],
            subject: 'Synthetic Insurance Card',
          ),
        );
        expect(shareResult.status, equals(ShareResultStatus.success));
        expect(harness.capturedShares, hasLength(1));
        final shareCall = harness.capturedShares.single;
        expect(shareCall.subject, equals('Synthetic Insurance Card'));
        expect(shareCall.mimeTypes, equals(<String>['image/png']));
        expect(
          shareCall.fileBytesByPath[shareCall.paths.single],
          equals(sharedPng),
        );
      },
    );

    testWidgets(
      'HttpOverrides routes stubbed CRUD, 503 OCR fallback, 403 IDOR, and blocks external hosts',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);

        await harness.seedAuthenticatedSession();

        // Create synthetic policy through ApiClient
        final createRes = await ApiClient.instance.post(
          '/insurance/policies',
          body: SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(createRes.statusCode, equals(201));
        final createdId =
            (createRes.data as Map)['data']['id']?.toString() ?? '';
        expect(createdId, isNotEmpty);

        // Fetch via InsuranceService
        final listRes = await InsuranceService.instance.getPolicies();
        expect(listRes.isSuccess, isTrue);
        expect(listRes.data, hasLength(1));
        expect(
          listRes.data!.single['policyNumber'],
          equals(SyntheticData.healthPolicyNumber),
        );
        expect(listRes.data!.single['verificationStatus'], equals('PENDING'));

        // OCR defaults to 503 (worker intentionally off)
        final ocrRes = await InsuranceService.instance.scanInsuranceCard(
          fileBytes: SyntheticData.validPngBytes(),
          filename: 'card.png',
        );
        expect(ocrRes.statusCode, equals(503));

        // Switch to Patient B and verify 403 IDOR enforcement
        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientBToken,
          refreshToken: FakeCareIdBackend.patientBRefreshToken,
          phone: SyntheticData.patientB.phone,
          patientId: FakeCareIdBackend.patientBProfileId,
          userId: FakeCareIdBackend.patientBUserId,
        );
        final idorPolicy =
            await ApiClient.instance.get('/insurance/policies/$createdId');
        expect(idorPolicy.statusCode, equals(403));

        final idorCards = await InsuranceService.instance.getInsuranceCards(
          patientId: FakeCareIdBackend.patientAProfileId,
        );
        expect(idorCards.statusCode, equals(403));

        // External host blocked with 404
        final client = HttpClient();
        final extReq = await client.getUrl(
          Uri.parse('https://fonts.gstatic.com/s/test.ttf'),
        );
        final extResp = await extReq.close();
        expect(extResp.statusCode, equals(404));
        client.close(force: true);
      },
    );

    testWidgets(
      'Redmi 8A 360x760 viewport renders InsuranceDashboard without RenderFlex overflow or demo PII and routes to AddInsurance',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        // Note: pre-M2 AddInsuranceSelectMethodPage currently has known RenderFlex
        // overflows at add_insurance_select_method_page.dart:53 and :420 on 360x760,
        // so E2E-M1 verifies InsuranceDashboardPage layout + route push into
        // AppRoutes.addInsuranceMethod, while E2E-M2 enforces zero overflows on M2 pages.
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          routeOverrides: <String, WidgetBuilder>{
            AppRoutes.addInsuranceMethod: (_) => const Scaffold(
                  body: Center(child: Text('AddInsuranceMethodRouteReached')),
                ),
          },
          settleFrames: 8,
        );

        final context = tester.element(find.byType(Scaffold).first);
        final mq = MediaQuery.of(context);
        expect(mq.size, equals(E2eAppHarness.redmi8ALogicalSize));
        expect(mq.devicePixelRatio, equals(E2eAppHarness.redmi8ADevicePixelRatio));

        expect(find.text('No Insurance Added Yet'), findsOneWidget);
        expect(find.text('Add Insurance Card'), findsOneWidget);
        harness.expectNoOverflows();
        harness.expectNoForbiddenDemoStrings(tester);

        await tester.tap(find.text('Add Insurance Card'));
        await harness.pumpFrames(tester, count: 6);

        expect(find.text('AddInsuranceMethodRouteReached'), findsOneWidget);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'RenderFlex overflow trap genuinely detects overflowing widgets on 360x760',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(
          tester: tester,
          suppressOverflowForwarding: true,
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Row(
                children: <Widget>[
                  SizedBox(width: 260, height: 20),
                  SizedBox(width: 260, height: 20),
                ],
              ),
            ),
          ),
        );

        expect(harness.capturedOverflows, isNotEmpty);
      },
    );

    testWidgets(
      'CareIDPatientApp boots past SplashPage without pending timers',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);

        await harness.pumpFullCareIdApp(tester, advancePastSplash: true);
        expect(find.byType(MaterialApp), findsOneWidget);
        harness.expectNoOverflows();
        harness.expectNoForbiddenDemoStrings(tester);
      },
    );

    testWidgets(
      'SharePlus completes without FakeAsync deadlock on disk-backed XFile(path)',
      (WidgetTester tester) async {
        final previousHttpOverrides = HttpOverrides.current;
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        expect(HttpOverrides.current, isNot(same(previousHttpOverrides)));

        final pdfBytes = SyntheticData.validPdfBytes(label: 'Tést ÜTF8 Card');
        final diskFile = File(
          '${harness.tempDirectory.path}${Platform.pathSeparator}card.pdf',
        )..writeAsBytesSync(pdfBytes, flush: true);
        final diskPdfPath = diskFile.path;

        final result = await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[
              XFile(
                diskPdfPath,
                mimeType: 'application/pdf',
                name: 'card.pdf',
              ),
            ],
            subject: 'Synthetic PDF Card',
          ),
        );

        expect(result.status, equals(ShareResultStatus.success));
        expect(harness.capturedShares, hasLength(1));
        expect(
          harness.capturedShares.single.fileBytesByPath[diskPdfPath],
          equals(pdfBytes),
        );

        // Missing path-backed XFile must fail fast with PathNotFoundException
        // inside testWidgets (FakeAsync) without hanging or recording a share.
        final missingPath =
            '${harness.tempDirectory.path}${Platform.pathSeparator}does_not_exist_12345.pdf';
        await expectLater(
          SharePlus.instance.share(
            ShareParams(
              files: <XFile>[
                XFile(missingPath, mimeType: 'application/pdf'),
              ],
            ),
          ),
          throwsA(isA<PathNotFoundException>()),
        );
        expect(harness.capturedShares, hasLength(1));

        // Also verify FakeCareIdBackend requires non-empty expiryDate & collectVisibleStrings reads RichText/EditableText
        await harness.seedAuthenticatedSession();
        final badPolicyRes = await ApiClient.instance.post(
          '/insurance/policies',
          body: <String, dynamic>{
            'providerName': SyntheticData.healthProvider,
            'policyNumber': SyntheticData.healthPolicyNumber,
            'expiryDate': '',
          },
        );
        expect(badPolicyRes.statusCode, equals(400));

        final textController = TextEditingController(text: 'EditablePolicyValue');
        addTearDown(textController.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: <Widget>[
                  RichText(
                    text: const TextSpan(text: 'RichSpanPolicyValue'),
                  ),
                  TextField(controller: textController),
                ],
              ),
            ),
          ),
        );
        final collected = harness.collectVisibleStrings(tester);
        expect(collected, contains('RichSpanPolicyValue'));
        expect(collected, contains('EditablePolicyValue'));

        // Explicit dispose() restores HttpOverrides.current immediately
        await harness.dispose();
        expect(HttpOverrides.current, same(previousHttpOverrides));
        expect(
          HttpOverrides.current.runtimeType.toString(),
          isNot(equals('_E2eHttpOverrides')),
        );
      },
    );

    test(
      'HttpOverrides.current remains restored after E2eAppHarness tearDown',
      () {
        expect(
          HttpOverrides.current.runtimeType.toString(),
          isNot(equals('_E2eHttpOverrides')),
        );
      },
    );
  });
}
