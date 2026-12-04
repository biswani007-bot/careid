import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/home/presentation/pages/home_page.dart';
import 'package:care_id_patient_app/features/home/presentation/pages/smart_digital_health_card_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/qr/data/qr_pdf_and_share_service.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';
import 'package:care_id_patient_app/features/qr/presentation/pages/qr_dashboard_page.dart';
import 'package:care_id_patient_app/features/qr/presentation/pages/qr_preview_page.dart';
import 'package:care_id_patient_app/features/qr/presentation/pages/share_options_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/qr_patient_e2e_backend.dart';
import '../support/qr_patient_e2e_fixtures.dart';

void main() {
  Future<void> scrollUntilVisible(
    WidgetTester tester,
    Finder finder, {
    double delta = 240,
    int maxScrolls = 12,
  }) async {
    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isEmpty) return;
    for (var i = 0; i < maxScrolls && finder.evaluate().isEmpty; i++) {
      await tester.drag(scrollable.first, Offset(0, -delta));
      await tester.pump(const Duration(milliseconds: 50));
    }
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder.first);
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('Patient App Opaque-Box App Journey (M2/M4 Acceptance Suite)', () {
    testWidgets(
      'AJ-1 [F6 | R6 #1,#8]: QrDashboardPage renders Key(careid_active_qr_image) from canonical qrPayload (qrUrl=null) with QrPainter parity & zero static placeholder SVGs',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Backend returns canonical qrPayload and qrUrl=null (M2 contract)
        expect(harness.qrBackend.patientARecord.qrUrl, isNull);
        expect(
          harness.qrBackend.patientARecord.qrPayload,
          equals(QrPatientE2eFixtures.patientACanonicalPayload),
        );

        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.qrDashboard,
          settleFrames: 10,
        );

        expect(find.byType(QrDashboardPage), findsOneWidget);
        harness.appHarness.expectNoOverflows();
        harness.appHarness.expectNoForbiddenDemoStrings(tester);

        // Active QR widget must be rendered with canonical payload
        final qrFinder = find.byKey(const Key('careid_active_qr_image'));
        expect(
          qrFinder,
          findsOneWidget,
          reason:
              'M2 must render active QR from backend qrPayload even when qrUrl is null',
        );

        final actualRgba = await QrPatientE2eFixtures.renderDescendantQrPainterRgba(
          tester,
          qrFinder,
          size: 200,
        );
        final expectedRgba = await QrPatientE2eFixtures.renderExpectedQrRgba(
          tester,
          QrPatientE2eFixtures.patientACanonicalPayload,
          size: 200,
        );
        expect(
          actualRgba,
          equals(expectedRgba),
          reason: 'Rendered QrImageView pixels must encode Patient A canonical payload',
        );

        // Zero static placeholder QR SVGs on QrDashboardPage
        final renderedSvgs =
            QrPatientE2eFixtures.collectRenderedSvgAssetNames(tester);
        for (final forbiddenSvg
            in QrPatientE2eFixtures.forbiddenStaticQrPlaceholderSvgAssets) {
          expect(renderedSvgs, isNot(contains(forbiddenSvg)));
        }
      },
    );

    testWidgets(
      'AJ-2 [F6 | R6 #1,#8]: Active digital card surfaces (HomePage, SmartDigitalHealthCardPage, QrPreviewPage) do not render static placeholder QR SVGs',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(
          tester: tester,
          suppressOverflowForwarding: true,
        );
        await harness.loginAsPatientA();

        // 1. HomePage (bypass pre-existing HomePage._initLiveSync <-> AppointmentsRepository loop without seeding demo appointments)
        DemoPatientProfileStore.instance.isTestMode = true;
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          DemoPatientProfileStore.instance.isTestMode = false;
        });
        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.home,
          settleFrames: 10,
        );
        DemoPatientProfileStore.instance.isTestMode = false;
        expect(find.byType(HomePage), findsOneWidget);
        harness.appHarness.expectNoForbiddenDemoStrings(tester);
        final homeSvgs =
            QrPatientE2eFixtures.collectRenderedSvgAssetNames(tester);
        for (final forbiddenSvg
            in QrPatientE2eFixtures.forbiddenStaticQrPlaceholderSvgAssets) {
          expect(
            homeSvgs,
            isNot(contains(forbiddenSvg)),
            reason: 'HomePage must not render static placeholder SVG $forbiddenSvg',
          );
        }

        // 2. SmartDigitalHealthCardPage
        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.smartHealthCard,
          settleFrames: 10,
        );
        expect(find.byType(SmartDigitalHealthCardPage), findsOneWidget);
        harness.appHarness.expectNoForbiddenDemoStrings(tester);
        final cardSvgs =
            QrPatientE2eFixtures.collectRenderedSvgAssetNames(tester);
        for (final forbiddenSvg
            in QrPatientE2eFixtures.forbiddenStaticQrPlaceholderSvgAssets) {
          expect(
            cardSvgs,
            isNot(contains(forbiddenSvg)),
            reason:
                'SmartDigitalHealthCardPage must not render static placeholder SVG $forbiddenSvg',
          );
        }

        // 3. ShareOptionsPage -> QrPreviewPage
        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.shareOptions,
          settleFrames: 8,
        );
        expect(find.byType(ShareOptionsPage), findsOneWidget);
        await scrollUntilVisible(tester, find.text('Generate Secure QR'));
        await tester.tap(find.text('Generate Secure QR'));
        await harness.appHarness.pumpFrames(tester, count: 10);

        expect(find.byType(QrPreviewPage), findsOneWidget);
        harness.appHarness.expectNoForbiddenDemoStrings(tester);
        final previewSvgs =
            QrPatientE2eFixtures.collectRenderedSvgAssetNames(tester);
        for (final forbiddenSvg
            in QrPatientE2eFixtures.forbiddenStaticQrPlaceholderSvgAssets) {
          expect(
            previewSvgs,
            isNot(contains(forbiddenSvg)),
            reason:
                'QrPreviewPage must not render static placeholder SVG $forbiddenSvg',
          );
        }
      },
    );

    testWidgets(
      'AJ-3 [F6 | R6 #15]: 409 QR_SHARING_DISABLED displays meaningful error message and disabled state on QrDashboardPage',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Start active, then simulate sharing disabled on backend before Generate New tap
        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.qrDashboard,
          settleFrames: 10,
        );

        harness.qrBackend.patientARecord.qrSharingEnabled = false;
        harness.qrBackend.patientARecord.status = 'DISABLED';
        harness.qrBackend.queueFaultForNextQrCall(
          QrBackendFaultMode.sharingDisabled409,
        );

        final generateBtn = find.byKey(const Key('bento_generate_new'));
        await scrollUntilVisible(tester, generateBtn);
        await tester.tap(generateBtn);
        await harness.appHarness.pumpFrames(tester, count: 8);

        final visibleText =
            harness.appHarness.collectVisibleStrings(tester).join('\n');
        expect(
          visibleText.toLowerCase(),
          anyOf(
            contains('sharing is disabled'),
            contains('public sharing disabled'),
          ),
          reason:
              '409 QR_SHARING_DISABLED must display a meaningful disabled-sharing message',
        );
        expect(find.byKey(const Key('careid_active_qr_image')), findsNothing);

        // Verify QrService itself forwards response.data on 409 so extractErrorCode works (M2 fix)
        harness.qrBackend.queueFaultForNextQrCall(
          QrBackendFaultMode.sharingDisabled409,
        );
        final serviceRes = await QrService.instance.ensureMyQr();
        expect(serviceRes.isSuccess, isFalse);
        expect(serviceRes.statusCode, equals(409));
        expect(
          QrService.instance.extractErrorCode(serviceRes),
          equals(QrPatientE2eFixtures.sharingDisabledCode),
          reason:
              'M2 QrService must preserve error response.data so extractErrorCode returns QR_SHARING_DISABLED',
        );
      },
    );

    testWidgets(
      'AJ-4 [F6 | R6 #4]: Live expiry timer transitions active QR out of active state without manual refresh',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        // Issue active canonical QR expiring in 2 seconds
        harness.qrBackend.patientARecord.expiresAt =
            DateTime.now().toUtc().add(const Duration(seconds: 2));

        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.qrDashboard,
          settleFrames: 10,
        );

        expect(
          find.byKey(const Key('careid_active_qr_image')),
          findsOneWidget,
          reason: 'QR should start in active state before expiry',
        );

        // Wait past the 2-second expiry boundary without tapping Refresh
        await tester.pump(const Duration(seconds: 3));
        await harness.appHarness.pumpFrames(tester, count: 6);

        expect(
          find.byKey(const Key('careid_active_qr_image')),
          findsNothing,
          reason: 'Expired QR must transition out of active state automatically',
        );
        expect(find.textContaining('Expired'), findsWidgets);
      },
    );

    testWidgets(
      'AJ-5 [F6, F7 | R6 #12]: Replace QR on QrDashboardPage rotates rendered QR & invalidates stale PDF cache',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.qrDashboard,
          settleFrames: 10,
        );

        final qrFinder = find.byKey(const Key('careid_active_qr_image'));
        expect(qrFinder, findsOneWidget);

        // Download PDF before replace
        final downloadBtn = find.byKey(const Key('bento_download_pdf'));
        await scrollUntilVisible(tester, downloadBtn);
        await tester.tap(downloadBtn);
        await harness.appHarness.pumpFrames(tester, count: 8);
        expect(QrService.instance.lastDownloadedPdfPath, isNotNull);

        // Tap Replace QR -> confirm dialog
        final replaceBtn = find.byKey(const Key('replace_qr_button'));
        await scrollUntilVisible(tester, replaceBtn);
        await tester.tap(replaceBtn);
        await harness.appHarness.pumpFrames(tester, count: 6);

        final confirmReplace = find.text('Replace QR').last;
        await tester.tap(confirmReplace);
        await harness.appHarness.pumpFrames(tester, count: 10);

        expect(QrService.instance.lastDownloadedPdfPath, isNull);
        final rotatedRgba = await QrPatientE2eFixtures.renderDescendantQrPainterRgba(
          tester,
          qrFinder,
          size: 200,
        );
        final expectedRotatedRgba =
            await QrPatientE2eFixtures.renderExpectedQrRgba(
          tester,
          QrPatientE2eFixtures.patientARotatedPayload,
          size: 200,
        );
        expect(rotatedRgba, equals(expectedRotatedRgba));
      },
    );

    testWidgets(
      'AJ-6 [F7 | R6 #9,#13]: Patient A -> Logout / Account Switch to Patient B clears in-memory QrService state AND deletes all cached CareID_QR_*.pdf & careid_qr_*.png files on disk',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.qrDashboard,
          settleFrames: 10,
        );

        expect(find.byKey(const Key('careid_active_qr_image')), findsOneWidget);

        // Create both cached PDF & cached PNG on disk as Patient A
        final pdfBtn = find.byKey(const Key('bento_download_pdf'));
        await scrollUntilVisible(tester, pdfBtn);
        await tester.tap(pdfBtn);
        await harness.appHarness.pumpFrames(tester, count: 8);

        await tester.runAsync(
          () => QrPdfAndShareService.instance.shareQrImage(
            qrUrl: QrPatientE2eFixtures.patientACanonicalPayload,
            careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
          ),
        );

        expect(
          harness.listCachedQrFilesOnDisk().length,
          greaterThanOrEqualTo(2),
          reason: 'Expected both PDF and PNG files cached on disk for Patient A',
        );
        expect(QrService.instance.cachedQrMe, isNotNull);

        // Logout / switch account to Patient B
        await harness.loginAsPatientB();
        await harness.appHarness.pumpFrames(tester, count: 6);

        expect(QrService.instance.cachedQrMe, isNull);
        expect(QrService.instance.lastDownloadedPdfPath, isNull);
        expect(
          harness.listCachedQrFilesOnDisk(),
          isEmpty,
          reason:
              'M2 SessionCleanup must delete all CareID_QR_*.pdf and careid_qr_*.png files on account switch / logout',
        );

        // Pumping QrDashboardPage as Patient B must show Patient B canonical QR only
        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.qrDashboard,
          settleFrames: 10,
        );
        final qrFinderB = find.byKey(const Key('careid_active_qr_image'));
        expect(qrFinderB, findsOneWidget);
        final actualRgbaB =
            await QrPatientE2eFixtures.renderDescendantQrPainterRgba(
          tester,
          qrFinderB,
          size: 200,
        );
        final expectedRgbaB = await QrPatientE2eFixtures.renderExpectedQrRgba(
          tester,
          QrPatientE2eFixtures.patientBCanonicalPayload,
          size: 200,
        );
        expect(actualRgbaB, equals(expectedRgbaB));
      },
    );

    testWidgets(
      'AJ-7 [F6 | R6 #14,#15]: QrDashboardPage surfaces backend 500/408 error with Retry button and recovers canonical QR on retry',
      (WidgetTester tester) async {
        final harness = QrPatientE2eHarness();
        await harness.install(tester: tester);
        await harness.loginAsPatientA();

        harness.qrBackend.queueFaultForNextQrCall(QrBackendFaultMode.server500);

        await harness.appHarness.pumpRoute(
          tester,
          initialRoute: AppRoutes.qrDashboard,
          settleFrames: 10,
        );

        expect(find.text('Connection Error'), findsOneWidget);
        final retryBtn = find.byKey(const Key('qr_retry_button'));
        expect(retryBtn, findsOneWidget);

        await tester.tap(retryBtn);
        await harness.appHarness.pumpFrames(tester, count: 10);

        expect(find.byKey(const Key('careid_active_qr_image')), findsOneWidget);
        harness.appHarness.expectNoOverflows();
        harness.appHarness.expectNoForbiddenDemoStrings(tester);
      },
    );
  });
}
