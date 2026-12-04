import 'dart:convert';
import 'dart:ui' as ui;

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/core/theme/app_theme.dart';
import 'package:care_id_patient_app/features/insurance/data/insurance_service.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/add_insurance_select_method_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_card_details_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_dashboard_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_manual_review_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/e2e_app_harness.dart';
import 'helpers/synthetic_data.dart';

void main() {
  void expectNoHardcodedCardDemoStrings(WidgetTester tester) {
    final visible = harnessVisibleText(tester);
    expect(visible, isNot(contains('Global Shield Healthcare')));
    expect(visible, isNot(contains('GSH-992-8842-X')));
  }

  Finder findFirstPresent(List<Finder> candidates) {
    for (final finder in candidates) {
      if (finder.evaluate().isNotEmpty) return finder;
    }
    return candidates.first;
  }

  Finder? findActiveModalOverlay() {
    final bottomSheet = find.byType(BottomSheet);
    if (bottomSheet.evaluate().isNotEmpty) return bottomSheet.last;
    final dialog = find.byType(Dialog);
    if (dialog.evaluate().isNotEmpty) return dialog.last;
    return null;
  }

  Finder findFirstPresentInScope(Finder scope, List<Finder> candidates) {
    for (final finder in candidates) {
      final scoped = find.descendant(of: scope, matching: finder);
      if (scoped.evaluate().isNotEmpty) return scoped;
    }
    return find.descendant(of: scope, matching: candidates.first);
  }

  Future<void> scrollUntilVisibleOrEnd(
    WidgetTester tester,
    Finder finder, {
    Finder? scrollableScope,
    double delta = 250,
    int maxScrolls = 12,
  }) async {
    final scrollable = scrollableScope != null
        ? find.descendant(
            of: scrollableScope,
            matching: find.byType(Scrollable),
          )
        : find.byType(Scrollable);
    if (scrollable.evaluate().isEmpty) return;
    for (var i = 0; i < maxScrolls && finder.evaluate().isEmpty; i++) {
      await tester.drag(scrollable.first, Offset(0, -delta));
      await tester.pump(const Duration(milliseconds: 50));
    }
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder.first);
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 4; i++) {
        final centerY = tester.getCenter(finder.first).dy;
        if (centerY <= 620 && centerY >= 90) break;
        final dy = centerY > 620 ? -160.0 : 160.0;
        await tester.drag(scrollable.first, Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
  }

  Future<void> pumpFreshRoute(
    WidgetTester tester,
    E2eAppHarness harness, {
    required String initialRoute,
    Object? arguments,
    Map<String, WidgetBuilder>? routeOverrides,
    int settleFrames = 8,
  }) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await harness.pumpRoute(
      tester,
      initialRoute: initialRoute,
      arguments: arguments,
      routeOverrides: routeOverrides,
      settleFrames: settleFrames,
    );
  }

  // =========================================================================
  // FEATURE 7: View Insurance Details (5 Tier 1 Tests)
  // =========================================================================
  group('Tier 1 — Feature 7: View Insurance Details', () {
    testWidgets(
      'F7.T1.1: Tapping secondary card on dashboard opens Details for that exact backend policy ID',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final primary = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        final secondary = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy,
        );
        expect(secondary['id'], isNot(equals(primary['id'])));

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);

        await scrollUntilVisibleOrEnd(
          tester,
          find.text(SyntheticData.dentalProvider),
        );
        await tester.tap(find.text(SyntheticData.dentalProvider));
        await harness.pumpFrames(tester, count: 8);

        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        final visible = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(visible, contains(SyntheticData.dentalProvider));
        expect(visible, contains(SyntheticData.dentalPolicyNumber));
        expect(visible, contains('Dental'));
        expect(visible, contains(SyntheticData.dentalPolicy.expiryDate));
        // Must display selected secondary policy, NOT primary policy
        expect(visible, isNot(contains(SyntheticData.healthProvider)));
        expect(visible, isNot(contains(SyntheticData.healthPolicyNumber)));
        harness.expectNoForbiddenDemoStrings(tester);
        expectNoHardcodedCardDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T1.2: View Details shows provider, policy number, type, expiry, status, and zero false Verified badge on PENDING',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.visionPolicy,
          verificationStatus: 'PENDING',
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        final viewDetailsFinder = find.text('View Details');
        await scrollUntilVisibleOrEnd(tester, viewDetailsFinder);
        await tester.tap(viewDetailsFinder);
        await harness.pumpFrames(tester, count: 8);

        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        final visible = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(visible, contains(SyntheticData.visionProvider));
        expect(visible, contains(SyntheticData.visionPolicyNumber));
        expect(visible, contains('Vision'));
        expect(visible, contains(SyntheticData.visionPolicy.expiryDate));
        expect(visible.toUpperCase(), contains('ACTIVE'));
        // Never label manually entered / PENDING policy as Verified Provider
        expect(visible, isNot(contains('Verified Provider')));
        harness.expectNoForbiddenDemoStrings(tester);
        expectNoHardcodedCardDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T1.3: Uploaded document preview fetches authenticated attachment bytes when attachment exists',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final uploadRes = await InsuranceService.instance.uploadAttachment(
          fileBytes: SyntheticData.validPngBytes(),
          filename: 'synthetic_front_card.png',
          mimeType: 'image/png',
        );
        expect(uploadRes.isSuccess, isTrue);
        final attData = (uploadRes.data as Map)['data'] as Map;
        final storageUrl = attData['storageUrl'].toString();
        final attachmentId = attData['id'].toString();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
          attachmentId: attachmentId,
          documentUrl: storageUrl,
          documentName: 'synthetic_front_card.png',
          documentMimeType: 'image/png',
        );

        var attachmentFetched = false;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'GET' && uri.path.contains('/attachments/file/')) {
            attachmentFetched = true;
          }
          return null;
        };

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 10,
        );

        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        expect(
          attachmentFetched,
          isTrue,
          reason:
              'Details screen must fetch authenticated attachment preview via GET /attachments/file/...',
        );
        final detailsScope = find.byType(InsuranceCardDetailsPage);
        final hasMemoryImage = find
            .descendant(of: detailsScope, matching: find.byType(Image))
            .evaluate()
            .any((element) {
          final img = element.widget as Image;
          final provider = img.image;
          return provider is MemoryImage && provider.bytes.isNotEmpty;
        });
        final hasDocLabel = find
            .descendant(
              of: detailsScope,
              matching: find.textContaining('synthetic_front_card.png'),
            )
            .evaluate()
            .isNotEmpty;
        expect(
          hasDocLabel || hasMemoryImage,
          isTrue,
          reason:
              'Details screen must render uploaded document filename or non-empty MemoryImage preview',
        );
        harness.expectNoForbiddenDemoStrings(tester);
        expectNoHardcodedCardDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T1.4: Conditional coverage fields appear ONLY when backend provides them and are omitted when absent',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        const minimalId = 'pol-minimal-001';
        const verifiedId = 'pol-verified-002';
        var serveVerified = false;

        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'GET' && uri.path.endsWith('/insurance/policies')) {
            final record = serveVerified
                ? <String, dynamic>{
                    'id': verifiedId,
                    'patientProfileId': FakeCareIdBackend.patientAProfileId,
                    'providerName': SyntheticData.healthProvider,
                    'policyNumber': SyntheticData.healthPolicyNumber,
                    'insuranceType': 'Health',
                    'expiryDate': SyntheticData.futureExpiryIso,
                    'status': 'ACTIVE',
                    'verificationStatus': 'VERIFIED',
                    'isVerified': true,
                    'isPrimary': true,
                    'deductibleAmount': 500,
                    'inpatientCoveragePercent': 90,
                    'prescriptionCoveragePercent': 80,
                    'payerId': 'PAYER-E2E-701',
                  }
                : <String, dynamic>{
                    'id': minimalId,
                    'patientProfileId': FakeCareIdBackend.patientAProfileId,
                    'providerName': SyntheticData.otherProvider,
                    'policyNumber': SyntheticData.otherPolicyNumber,
                    'insuranceType': 'Other',
                    'expiryDate': SyntheticData.futureExpiryIso,
                    'status': 'ACTIVE',
                    'verificationStatus': 'PENDING',
                    'isVerified': false,
                    'isPrimary': true,
                  };
            return FakeHttpResponse.json(200, <String, dynamic>{
              'success': true,
              'data': <Map<String, dynamic>>[record],
            });
          }
          if (method == 'GET' &&
              (uri.path.endsWith('/insurance/policies/$minimalId') ||
                  uri.path.endsWith('/insurance-cards/$minimalId'))) {
            return FakeHttpResponse.json(200, <String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'id': minimalId,
                'patientProfileId': FakeCareIdBackend.patientAProfileId,
                'providerName': SyntheticData.otherProvider,
                'policyNumber': SyntheticData.otherPolicyNumber,
                'insuranceType': 'Other',
                'expiryDate': SyntheticData.futureExpiryIso,
                'status': 'ACTIVE',
                'verificationStatus': 'PENDING',
                'isVerified': false,
                'isPrimary': true,
              },
            });
          }
          if (method == 'GET' &&
              (uri.path.endsWith('/insurance/policies/$verifiedId') ||
                  uri.path.endsWith('/insurance-cards/$verifiedId'))) {
            return FakeHttpResponse.json(200, <String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'id': verifiedId,
                'patientProfileId': FakeCareIdBackend.patientAProfileId,
                'providerName': SyntheticData.healthProvider,
                'policyNumber': SyntheticData.healthPolicyNumber,
                'insuranceType': 'Health',
                'expiryDate': SyntheticData.futureExpiryIso,
                'status': 'ACTIVE',
                'verificationStatus': 'VERIFIED',
                'isVerified': true,
                'isPrimary': true,
                'deductibleAmount': 500,
                'inpatientCoveragePercent': 90,
                'prescriptionCoveragePercent': 80,
                'payerId': 'PAYER-E2E-701',
              },
            });
          }
          return null;
        };

        // Case A: Minimal policy without coverage fields -> zero fabricated 90%/80%/$250
        await MockInsuranceRepository.instance.syncWithBackend();
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: minimalId,
          settleFrames: 8,
        );
        final minimalVisible = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(minimalVisible, contains(SyntheticData.otherProvider));
        expect(minimalVisible, isNot(contains('90%')));
        expect(minimalVisible, isNot(contains(r'$250.00 / Year')));
        expect(minimalVisible, isNot(contains('Verified Provider')));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();

        // Case B: Backend-verified policy with explicit coverage fields -> displayed
        serveVerified = true;
        await MockInsuranceRepository.instance.syncWithBackend();
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: verifiedId,
          settleFrames: 8,
        );
        final verifiedVisible =
            pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(verifiedVisible, contains(SyntheticData.healthProvider));
        expect(verifiedVisible, contains('90%'));
        expect(verifiedVisible, contains('500'));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T1.5: Details exposes Edit, Share, and Delete actions; Edit PUTs and Delete removes from backend',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        var putOccurred = false;
        var deleteOccurred = false;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'PUT' &&
              (uri.path.endsWith('/insurance/policies/${seeded['id']}') ||
                  uri.path.endsWith('/insurance-cards/${seeded['id']}'))) {
            putOccurred = true;
          }
          if (method == 'DELETE' &&
              (uri.path.endsWith('/insurance/policies/${seeded['id']}') ||
                  uri.path.endsWith('/insurance-cards/${seeded['id']}'))) {
            deleteOccurred = true;
          }
          return null;
        };

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        // Verify Share & Edit controls exist
        final shareBtn = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        final editBtn = findFirstPresent(<Finder>[
          find.text('Edit Details'),
          find.text('Edit'),
        ]);
        await scrollUntilVisibleOrEnd(tester, editBtn);
        expect(shareBtn, findsOneWidget);
        expect(editBtn, findsOneWidget);

        // Tap Edit -> navigates to Manual/Edit form prefilled with exact policy (scoped to InsuranceManualReviewPage)
        await tester.tap(editBtn);
        await harness.pumpFrames(tester, count: 8);
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);
        final editFormText = pageVisibleText<InsuranceManualReviewPage>(tester);
        expect(
          editFormText,
          contains(SyntheticData.healthProvider),
          reason:
              'Edit form must genuinely prefill provider name inside InsuranceManualReviewPage',
        );
        expect(
          editFormText,
          contains(SyntheticData.healthPolicyNumber),
          reason:
              'Edit form must genuinely prefill policy number inside InsuranceManualReviewPage',
        );

        const updatedProvider = 'Apex Mutual Health Updated';
        final editFields = find.descendant(
          of: find.byType(InsuranceManualReviewPage),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(editFields.at(0), updatedProvider);
        await harness.pumpFrames(tester, count: 2);

        final saveBtn = find.descendant(
          of: find.byType(InsuranceManualReviewPage),
          matching: find.text('Save Insurance'),
        );
        await scrollUntilVisibleOrEnd(
          tester,
          saveBtn,
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        await tester.tap(saveBtn);
        await harness.pumpFrames(tester, count: 10);

        expect(
          putOccurred,
          isTrue,
          reason: 'Saving edited policy must send PUT to backend',
        );
        final updatedRecord = harness.fakeBackend.storedPolicies.firstWhere(
          (p) => p['id'] == seeded['id'],
        );
        expect(updatedRecord['providerName'], equals(updatedProvider));

        // Navigate back to Details and test Delete persistence
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );
        final removeTrigger = findFirstPresent(<Finder>[
          find.text('Remove Insurance Record'),
          find.text('Delete Policy'),
          find.text('Delete'),
        ]);
        await scrollUntilVisibleOrEnd(tester, removeTrigger);
        expect(removeTrigger, findsOneWidget);
        await tester.tap(removeTrigger);
        await harness.pumpFrames(tester, count: 6);

        final dialogScope = findActiveModalOverlay();
        final confirmBtn = dialogScope != null
            ? findFirstPresentInScope(dialogScope, <Finder>[
                find.text('Remove'),
                find.text('Delete'),
              ])
            : findFirstPresent(<Finder>[
                find.text('Remove'),
                find.text('Delete'),
              ]);
        await tester.tap(confirmBtn);
        await harness.pumpFrames(tester, count: 10);

        expect(
          deleteOccurred,
          isTrue,
          reason: 'Delete confirmation must send DELETE to backend',
        );
        final activeAfterDelete = harness.fakeBackend.storedPolicies
            .where((p) => p['id'] == seeded['id'] && p['isDeleted'] != true)
            .toList();
        expect(
          activeAfterDelete,
          isEmpty,
          reason: 'Delete action must soft-delete policy on backend',
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );
  });

  // =========================================================================
  // FEATURE 8: Share Digital Insurance Card (5 Tier 1 Tests)
  // =========================================================================
  group('Tier 1 — Feature 8: Share Digital Insurance Card', () {
    testWidgets(
      'F8.T1.1: Per-card Share with PNG format invokes SharePlus with real PNG signature bytes from backend policy',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        // Must have a per-card Share action on the dashboard card itself
        final perCardShareFinder = findFirstPresent(<Finder>[
          find.text('Share Card'),
          find.text('Share'),
          find.byIcon(Icons.share),
          find.byIcon(Icons.share_outlined),
        ]);
        await scrollUntilVisibleOrEnd(tester, perCardShareFinder);
        expect(
          perCardShareFinder,
          findsAtLeastNWidgets(1),
          reason: 'Each saved virtual insurance card must expose a Share action',
        );

        await tester.tap(perCardShareFinder.first);
        await harness.pumpFrames(tester, count: 6);

        // Select PNG format if disclosure/format sheet opens
        final modal = findActiveModalOverlay();
        if (modal != null) {
          final pngOption = findFirstPresentInScope(modal, <Finder>[
            find.textContaining('PNG'),
            find.textContaining('Image'),
          ]);
          if (pngOption.evaluate().isNotEmpty) {
            await tester.ensureVisible(pngOption.first);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(pngOption.first);
            await harness.pumpFrames(tester, count: 4);
          }

          final shareConfirm = findFirstPresentInScope(modal, <Finder>[
            find.text('Share Now'),
            find.text('Share Card'),
            find.text('Share'),
          ]);
          if (shareConfirm.evaluate().isNotEmpty &&
              harness.capturedShares.isEmpty) {
            await tester.ensureVisible(shareConfirm.last);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(shareConfirm.last);
            await harness.pumpFrames(tester, count: 10);
          }
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(share.paths, isNotEmpty);
        expect(share.mimeTypes, contains('image/png'));
        final sharedBytes = share.fileBytesByPath[share.paths.first]!;
        expect(
          sharedBytes.sublist(0, 8),
          equals(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
        );
        final codec = await ui.instantiateImageCodec(sharedBytes);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, greaterThan(0));
        expect(frame.image.height, greaterThan(0));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T1.2: Share with PDF format generates genuine %PDF-1.4..%%EOF artifact from backend policy',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        final shareTrigger = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollUntilVisibleOrEnd(tester, shareTrigger);
        await tester.tap(shareTrigger);
        await harness.pumpFrames(tester, count: 6);

        final modal = findActiveModalOverlay();
        expect(
          modal,
          isNotNull,
          reason:
              'Share flow must open a modal sheet/dialog for format & disclosure selection',
        );
        final pdfOption = find.descendant(
          of: modal!,
          matching: find.textContaining('PDF'),
        );
        expect(
          pdfOption,
          findsAtLeastNWidgets(1),
          reason: 'Share modal must allow choosing PDF format',
        );
        await tester.ensureVisible(pdfOption.first);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(pdfOption.first);
        await harness.pumpFrames(tester, count: 4);

        final shareConfirm = findFirstPresentInScope(modal, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        if (shareConfirm.evaluate().isNotEmpty &&
            harness.capturedShares.isEmpty) {
          await tester.ensureVisible(shareConfirm.last);
          await tester.pump(const Duration(milliseconds: 50));
          await tester.tap(shareConfirm.last);
          await harness.pumpFrames(tester, count: 10);
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(share.paths, isNotEmpty);
        expect(share.mimeTypes, contains('application/pdf'));
        final pdfBytes = share.fileBytesByPath[share.paths.first]!;
        final header = ascii.decode(pdfBytes.sublist(0, 8), allowInvalid: true);
        final tail = ascii.decode(
          pdfBytes.sublist(pdfBytes.length - 16),
          allowInvalid: true,
        );
        expect(header, startsWith('%PDF-1.'));
        expect(tail.trim(), endsWith('%%EOF'));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T1.3: User-controlled minimal disclosure omits excluded sensitive fields from shared payload',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        final shareTrigger = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollUntilVisibleOrEnd(tester, shareTrigger);
        await tester.tap(shareTrigger);
        await harness.pumpFrames(tester, count: 6);

        // User unchecks optional/sensitive disclosure toggle (e.g., Group Number / Member Name)
        final modal = findActiveModalOverlay();
        expect(
          modal,
          isNotNull,
          reason:
              'User must be able to explicitly choose which fields to disclose before sharing',
        );
        final groupToggle = find.descendant(
          of: modal!,
          matching: find.textContaining('Group'),
        );
        expect(
          groupToggle,
          findsAtLeastNWidgets(1),
          reason:
              'User must be able to explicitly choose which fields to disclose before sharing',
        );
        await tester.ensureVisible(groupToggle.first);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(groupToggle.first);
        await harness.pumpFrames(tester, count: 4);

        final shareConfirm = findFirstPresentInScope(modal, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        if (shareConfirm.evaluate().isNotEmpty &&
            harness.capturedShares.isEmpty) {
          await tester.ensureVisible(shareConfirm.last);
          await tester.pump(const Duration(milliseconds: 50));
          await tester.tap(shareConfirm.last);
          await harness.pumpFrames(tester, count: 10);
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(share.paths, isNotEmpty);
        final combined = <String>[
          share.text ?? '',
          share.subject ?? '',
          share.title ?? '',
          ...share.fileBytesByPath.values
              .map((b) => utf8.decode(b, allowMalformed: true)),
        ].join('\n');
        expect(combined, isNot(contains(SyntheticData.healthPolicy.groupNumber!)));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T1.4: Share payload leaks zero access tokens, refresh tokens, or private backend URLs',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        final shareTrigger = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollUntilVisibleOrEnd(tester, shareTrigger);
        await tester.tap(shareTrigger);
        await harness.pumpFrames(tester, count: 6);

        final modal = findActiveModalOverlay();
        if (modal != null) {
          final shareConfirm = findFirstPresentInScope(modal, <Finder>[
            find.text('Share Now'),
            find.text('Share Card'),
            find.text('Share'),
          ]);
          if (shareConfirm.evaluate().isNotEmpty &&
              harness.capturedShares.isEmpty) {
            await tester.ensureVisible(shareConfirm.last);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(shareConfirm.last);
            await harness.pumpFrames(tester, count: 10);
          }
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(share.paths, isNotEmpty, reason: 'Must share PNG or PDF card file');

        final haystack = <String>[
          share.text ?? '',
          share.subject ?? '',
          share.title ?? '',
          share.uri?.toString() ?? '',
          ...share.paths,
          ...share.fileBytesByPath.values
              .map((b) => utf8.decode(b, allowMalformed: true)),
        ].join('\n');

        expect(haystack, isNot(contains(FakeCareIdBackend.patientAToken)));
        expect(haystack, isNot(contains(FakeCareIdBackend.patientARefreshToken)));
        expect(haystack, isNot(contains('Bearer ')));
        expect(haystack, isNot(contains('localhost:3001')));
        expect(haystack, isNot(contains('127.0.0.1:3001')));
        expect(haystack, isNot(contains('/api/v1/')));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T1.5: General CareID Digital Health ID QR sharing (Share Digital ID -> QrDashboardPage) stays separate and intact',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'GET' && uri.path.endsWith('/qr/preferences')) {
            return FakeHttpResponse.json(200, <String, dynamic>{
              'success': true,
              'data': <String, dynamic>{
                'qrSharingEnabled': true,
                'fields': <String, dynamic>{
                  'fullName': true,
                  'careIdNumber': true,
                },
              },
            });
          }
          return null;
        };

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        final shareDigitalId = find.text('Share Digital ID');
        await scrollUntilVisibleOrEnd(tester, shareDigitalId);
        expect(shareDigitalId, findsOneWidget);
        await tester.tap(shareDigitalId);
        await harness.pumpFrames(tester, count: 10);

        expect(find.text('QR Sharing'), findsAtLeastNWidgets(1));
        final shareQrFinder = find.text('Share QR');
        await scrollUntilVisibleOrEnd(tester, shareQrFinder);
        expect(shareQrFinder, findsOneWidget);
        await tester.tap(shareQrFinder);
        await harness.pumpFrames(tester, count: 6);

        final shareQrImageOpt = find.byKey(const Key('share_qr_image_option'));
        expect(shareQrImageOpt, findsOneWidget);
        await tester.tap(shareQrImageOpt);
        await tester.pump();
        for (var i = 0; i < 10 && harness.capturedShares.isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await harness.pumpFrames(tester, count: 4);

        expect(harness.capturedShares, hasLength(1));
        final qrShare = harness.capturedShares.single;
        expect(qrShare.mimeTypes, contains('image/png'));
        expect(qrShare.paths.single, contains('careid_qr_'));
        // Insurance policy details must not be mixed into CareID Digital ID share
        expect(qrShare.text ?? '', isNot(contains(SyntheticData.healthPolicyNumber)));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );
  });

  // =========================================================================
  // FEATURE 9: Backend Integration & Approved Fixes (5 Tier 1 Tests)
  // =========================================================================
  group('Tier 1 — Feature 9: Backend Integration & Approved Fixes', () {
    testWidgets(
      'F9.T1.1: /insurance/policies and /patients/:id/insurance-cards parity reflected on dashboard',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy,
        );

        final polRes = await InsuranceService.instance.getPolicies();
        final cardRes = await InsuranceService.instance.getInsuranceCards();

        expect(polRes.isSuccess, isTrue);
        expect(cardRes.isSuccess, isTrue);
        expect(polRes.data, hasLength(2));
        expect(cardRes.data, hasLength(2));
        expect(
          polRes.data!.map((e) => e['id']).toSet(),
          equals(cardRes.data!.map((e) => e['id']).toSet()),
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F9.T1.2: Attachment upload sends category INSURANCE_DOCUMENT and links to policy preview',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        String? observedCategory;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'POST' && uri.path.endsWith('/attachments')) {
            final bodyStr = latin1.decode(bodyBytes);
            if (bodyStr.contains('INSURANCE_DOCUMENT')) {
              observedCategory = 'INSURANCE_DOCUMENT';
            }
          }
          return null;
        };

        final png = SyntheticData.validPngBytes();
        final uploadRes = await InsuranceService.instance.uploadAttachment(
          fileBytes: png,
          filename: 'insurance_front.png',
          mimeType: 'image/png',
        );
        expect(uploadRes.isSuccess, isTrue);
        expect(uploadRes.statusCode, equals(201));
        expect(
          observedCategory,
          equals('INSURANCE_DOCUMENT'),
          reason:
              'Insurance attachment uploads must explicitly pass category: INSURANCE_DOCUMENT',
        );

        final attData = (uploadRes.data as Map)['data'] as Map;
        expect(attData['category'], equals('INSURANCE_DOCUMENT'));
        final storageUrl = attData['storageUrl'].toString();
        final createRes = await InsuranceService.instance.createInsuranceCard(
          SyntheticData.healthPolicy.toBackendPayload(
            attachmentId: attData['id'].toString(),
            documentUrl: storageUrl,
            documentName: 'insurance_front.png',
            documentMimeType: 'image/png',
          ),
        );
        expect(createRes.isSuccess, isTrue);

        final downloadRes = await ApiClient.instance.downloadBytes(storageUrl);
        expect(downloadRes.isSuccess, isTrue);
        expect(downloadRes.data, equals(png));
      },
    );

    testWidgets(
      'F9.T1.3: Edit PUT persistence updates policy fields and survives backend reload',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final createRes = await InsuranceService.instance.createPolicy(
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(createRes.isSuccess, isTrue);
        final id = (createRes.data as Map)['data']['id'].toString();

        final putRes = await ApiClient.instance.put(
          '/insurance/policies/$id',
          body: <String, dynamic>{
            'providerName': SyntheticData.otherProvider,
            'insuranceType': 'Other',
            'expiryDate': '2030-05-20',
          },
        );
        expect(putRes.isSuccess, isTrue);

        await MockInsuranceRepository.instance.syncWithBackend();
        expect(
          MockInsuranceRepository.instance.allPolicies.single.providerName,
          equals(SyntheticData.otherProvider),
        );
        expect(
          MockInsuranceRepository.instance.allPolicies.single.insuranceType,
          equals('Other'),
        );

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.otherProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F9.T1.4: OCR 503 worker-off graceful fallback (no fake claims) & Delete removes policy',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        expect(harness.fakeBackend.ocrServiceAvailable, isFalse);

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceOcrProcessing,
          arguments: <String, dynamic>{
            'fileBytes': SyntheticData.validPngBytes(),
            'filename': 'ocr_front.png',
          },
          settleFrames: 8,
        );

        // Must never claim extraction succeeded when OCR returns 503 and must
        // surface manual fallback action (not stay stuck on loading)
        final visible = harnessVisibleText(tester);
        expect(visible, isNot(contains('Extraction Complete')));
        expect(visible, isNot(contains('Extracting Insurance Information...')));
        final hasManualFallback =
            find.textContaining('Enter Details Manually').evaluate().isNotEmpty ||
                find.byType(InsuranceManualReviewPage).evaluate().isNotEmpty;
        expect(
          hasManualFallback,
          isTrue,
          reason:
              'OCR 503 fallback must offer Enter Details Manually action or navigate to manual review',
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();

        // Delete removes policy cleanly
        final createRes = await InsuranceService.instance.createPolicy(
          SyntheticData.visionPolicy.toBackendPayload(),
        );
        final id = (createRes.data as Map)['data']['id'].toString();
        final delRes = await InsuranceService.instance.deletePolicy(id);
        expect(delRes.isSuccess, isTrue);
        final listRes = await InsuranceService.instance.getPolicies();
        expect(listRes.data, isEmpty);
      },
    );

    testWidgets(
      'F9.T1.5: Cross-patient 403 IDOR enforced on policies, cards, and attachment downloads',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final uploadRes = await InsuranceService.instance.uploadAttachment(
          fileBytes: SyntheticData.validPngBytes(),
          filename: 'patient_a_doc.png',
          mimeType: 'image/png',
        );
        final attData = (uploadRes.data as Map)['data'] as Map;
        final storageUrl = attData['storageUrl'].toString();

        final createRes = await InsuranceService.instance.createPolicy(
          SyntheticData.healthPolicy.toBackendPayload(
            attachmentId: attData['id'].toString(),
            documentUrl: storageUrl,
          ),
        );
        final policyId = (createRes.data as Map)['data']['id'].toString();

        // Switch to Patient B
        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientBToken,
          refreshToken: FakeCareIdBackend.patientBRefreshToken,
          phone: SyntheticData.patientB.phone,
          patientId: FakeCareIdBackend.patientBProfileId,
          userId: FakeCareIdBackend.patientBUserId,
        );

        expect(
          (await InsuranceService.instance.getInsuranceCards(
            patientId: FakeCareIdBackend.patientAProfileId,
          ))
              .statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.get('/insurance/policies/$policyId')).statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.put(
            '/insurance/policies/$policyId',
            body: <String, dynamic>{'providerName': 'Tampered'},
          ))
              .statusCode,
          equals(403),
        );
        expect(
          (await InsuranceService.instance.deletePolicy(policyId)).statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.get('/insurance-cards/$policyId')).statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.put(
            '/insurance-cards/$policyId',
            body: <String, dynamic>{'providerName': 'Tampered'},
          ))
              .statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.delete('/insurance-cards/$policyId')).statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.downloadBytes(storageUrl)).statusCode,
          equals(403),
        );
      },
    );
  });

  // =========================================================================
  // FEATURE 10: Account Privacy & Persistence (5 Tier 1 Tests)
  // =========================================================================
  group('Tier 1 — Feature 10: Account Privacy & Persistence', () {
    testWidgets(
      'F10.T1.1: simulateAppRestart() reloads persisted policies from backend',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);

        await harness.simulateAppRestart();
        expect(SessionManager.instance.isAuthenticated, isTrue);
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F10.T1.2: Logout wipes secureStorage, SessionManager, and MockInsuranceRepository and routes to login',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(
          tester: tester,
          suppressOverflowForwarding: true,
        );
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();
        expect(MockInsuranceRepository.instance.allPolicies, hasLength(1));

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.profileSettingsHub,
          routeOverrides: <String, WidgetBuilder>{
            AppRoutes.login: (_) =>
                const Scaffold(body: Center(child: Text('LoginScreenRoute'))),
          },
          settleFrames: 8,
        );

        final scrollable = find.byType(Scrollable);
        for (var i = 0;
            i < 12 &&
                find.text('Log Out').evaluate().isEmpty &&
                find.text('Logout').evaluate().isEmpty;
            i++) {
          await tester.drag(scrollable.first, const Offset(0, -300));
          await tester.pump(const Duration(milliseconds: 50));
        }
        final logOutTile = findFirstPresent(<Finder>[
          find.text('Log Out'),
          find.text('Logout'),
        ]);
        await scrollUntilVisibleOrEnd(tester, logOutTile);
        expect(logOutTile, findsOneWidget);
        await tester.tap(logOutTile);
        await harness.pumpFrames(tester, count: 6);

        final confirmLogout = find.text('Logout');
        expect(confirmLogout, findsAtLeastNWidgets(1));
        await tester.tap(confirmLogout.last);
        await harness.pumpFrames(tester, count: 8);

        expect(SessionManager.instance.isAuthenticated, isFalse);
        expect(harness.secureStorage, isEmpty);
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
        expect(MockInsuranceRepository.instance.primaryPolicy, isNull);
        expect(find.text('LoginScreenRoute'), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
      },
    );

    testWidgets(
      'F10.T1.3: Account switch Patient A -> Patient B clears caches and Patient B sees zero Patient A cards',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientBProfileId,
          spec: SyntheticData.dentalPolicy,
        );

        // Patient A session
        await harness.seedAuthenticatedSession();
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        expect(find.text(SyntheticData.dentalProvider), findsNothing);

        // Switch to Patient B
        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientBToken,
          refreshToken: FakeCareIdBackend.patientBRefreshToken,
          phone: SyntheticData.patientB.phone,
          patientId: FakeCareIdBackend.patientBProfileId,
          userId: FakeCareIdBackend.patientBUserId,
        );
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        expect(
          harnessVisibleText(tester),
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F10.T1.4: Zero SharedPreferences used (behavioral backend mutation across restart + MethodChannel spy)',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final spCalls = <MethodCall>[];
        const spChannel =
            MethodChannel('plugins.flutter.io/shared_preferences');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(spChannel, (call) async {
          spCalls.add(call);
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(spChannel, null);
        });

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);

        // Restart & mutate backend directly (simulating server truth update)
        await harness.simulateAppRestart();
        await ApiClient.instance.put(
          '/insurance/policies/${seeded['id']}',
          body: <String, dynamic>{'providerName': SyntheticData.otherProvider},
        );

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.otherProvider), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        expect(spCalls, isEmpty);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F10.T1.5: secureStorage stores only auth/session keys and never caches insurance policy payloads',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        expect(
          harness.secureStorage.keys,
          everyElement(startsWith('careid_')),
        );
        final serializedStorage = harness.secureStorage.values.join('\n');
        expect(serializedStorage, isNot(contains(SyntheticData.healthProvider)));
        expect(
          serializedStorage,
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );
      },
    );
  });

  // =========================================================================
  // FEATURE 11: Testing & Redmi 8A Verification (5 Tier 1 Tests)
  // =========================================================================
  group('Tier 1 — Feature 11: Testing & Redmi 8A Verification', () {
    testWidgets(
      'F11.T1.1: 360x760 Redmi 8A viewport renders all 4 insurance screens with zero RenderFlex overflow',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        final secondary = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy,
        );

        // 1. InsuranceDashboardPage
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(reason: 'Overflow on InsuranceDashboardPage');

        // 2. AddInsuranceSelectMethodPage
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );
        expect(find.byType(AddInsuranceSelectMethodPage), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(
          reason: 'Overflow on AddInsuranceSelectMethodPage',
        );

        // 3. InsuranceManualReviewPage
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceManualReview,
          settleFrames: 8,
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(
          reason: 'Overflow on InsuranceManualReviewPage',
        );

        // 4. InsuranceCardDetailsPage
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: secondary['id'],
          settleFrames: 8,
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(
          reason: 'Overflow on InsuranceCardDetailsPage',
        );
      },
    );

    testWidgets(
      'F11.T1.2: Synthetic policy saved via Manual UI persists via backend API and reloads after app restart',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );

        await scrollUntilVisibleOrEnd(
          tester,
          find.text('Enter Details Manually').last,
        );
        await tester.tap(find.text('Enter Details Manually').last);
        await harness.pumpFrames(tester, count: 8);

        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), SyntheticData.healthProvider);
        await tester.enterText(fields.at(1), SyntheticData.healthPolicyNumber);
        await harness.pumpFrames(tester, count: 2);

        // Open Expiry DatePicker & confirm valid future initialDate
        await scrollUntilVisibleOrEnd(tester, fields.at(2));
        await tester.tap(fields.at(2));
        await harness.pumpFrames(tester, count: 6);
        final okBtn = findFirstPresent(<Finder>[
          find.text('OK'),
          find.text('SAVE'),
        ]);
        await tester.tap(okBtn);
        await harness.pumpFrames(tester, count: 6);

        final saveBtn = find.text('Save Insurance');
        await scrollUntilVisibleOrEnd(tester, saveBtn);
        await tester.tap(saveBtn);
        await harness.pumpFrames(tester, count: 10);

        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(InsuranceDashboardPage),
            matching: find.text(SyntheticData.healthProvider),
          ),
          findsOneWidget,
        );

        // Cold restart -> reload from backend
        await harness.simulateAppRestart();
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F11.T1.3: Zero forbidden demo strings and zero false verification or coverage claims across screens',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
          verificationStatus: 'PENDING',
        );

        for (final route in <String>[
          AppRoutes.insuranceDashboard,
          AppRoutes.addInsuranceMethod,
          AppRoutes.insuranceManualReview,
          AppRoutes.insuranceCardDetails,
        ]) {
          await pumpFreshRoute(
            tester,
            harness,
            initialRoute: route,
            arguments: route == AppRoutes.insuranceCardDetails ? seeded['id'] : null,
            settleFrames: 8,
          );
          harness.expectNoForbiddenDemoStrings(tester);
          expectNoHardcodedCardDemoStrings(tester);
          final visible = harnessVisibleText(tester);
          expect(visible, isNot(contains('Verified Provider')));
          expect(visible, isNot(contains('Insurer Verified')));
          harness.expectNoOverflows(reason: 'Overflow on $route');
        }
      },
    );

    testWidgets(
      'F11.T1.4: OCR-off (503) produces zero fake extraction claims and zero overflows on Redmi 8A',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceOcrProcessing,
          arguments: <String, dynamic>{
            'fileBytes': Uint8List.fromList(SyntheticData.validPngBytes()),
            'filename': 'redmi_scan.png',
          },
          settleFrames: 10,
        );

        final visible = harnessVisibleText(tester);
        expect(visible, isNot(contains('AI Extraction Complete')));
        expect(visible, isNot(contains('Sarah lyyo')));
        expect(visible, isNot(contains('Extracting Insurance Information...')));
        final hasManualFallback =
            find.textContaining('Enter Details Manually').evaluate().isNotEmpty ||
                find.byType(InsuranceManualReviewPage).evaluate().isNotEmpty;
        expect(
          hasManualFallback,
          isTrue,
          reason:
              'OCR 503 fallback must offer Enter Details Manually action or navigate to manual review',
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F11.T1.5: Accessibility TextScaler.linear(1.2) on 360x760 renders Dashboard & Details with zero overflow',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  textScaler: const TextScaler.linear(1.2),
                ),
                child: const InsuranceDashboardPage(),
              ),
            ),
          ),
        );
        await harness.pumpFrames(tester, count: 8);
        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(
          reason: 'Overflow on InsuranceDashboardPage at 1.2x text scale',
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            initialRoute: AppRoutes.insuranceCardDetails,
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(
                textScaler: const TextScaler.linear(1.2),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            onGenerateInitialRoutes: (_) => <Route<dynamic>>[
              MaterialPageRoute<dynamic>(
                settings: RouteSettings(
                  name: AppRoutes.insuranceCardDetails,
                  arguments: seeded['id'],
                ),
                builder: (_) => const InsuranceCardDetailsPage(),
              ),
            ],
            routes: AppRoutes.routes,
          ),
        );
        await harness.pumpFrames(tester, count: 8);
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        expect(
          pageVisibleText<InsuranceCardDetailsPage>(tester),
          contains(SyntheticData.healthProvider),
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(
          reason: 'Overflow on InsuranceCardDetailsPage at 1.2x text scale',
        );
      },
    );
  });
}

String pageVisibleText<T extends Widget>(WidgetTester tester) {
  final scope = find.byType(T);
  final result = <String>[];
  for (final element
      in find.descendant(of: scope, matching: find.byType(Text)).evaluate()) {
    final w = element.widget as Text;
    if (w.data != null && w.data!.isNotEmpty) {
      result.add(w.data!);
    } else if (w.textSpan != null) {
      final t = w.textSpan!.toPlainText();
      if (t.isNotEmpty) result.add(t);
    }
  }
  for (final element in find
      .descendant(of: scope, matching: find.byType(RichText))
      .evaluate()) {
    final w = element.widget as RichText;
    final t = w.text.toPlainText();
    if (t.isNotEmpty) result.add(t);
  }
  for (final element in find
      .descendant(of: scope, matching: find.byType(EditableText))
      .evaluate()) {
    final w = element.widget as EditableText;
    if (w.controller.text.isNotEmpty) result.add(w.controller.text);
  }
  return result.join('\n');
}

String harnessVisibleText(WidgetTester tester) {
  final result = <String>[];
  for (final element in find.byType(Text).evaluate()) {
    final w = element.widget as Text;
    if (w.data != null && w.data!.isNotEmpty) {
      result.add(w.data!);
    } else if (w.textSpan != null) {
      final t = w.textSpan!.toPlainText();
      if (t.isNotEmpty) result.add(t);
    }
  }
  for (final element in find.byType(RichText).evaluate()) {
    final w = element.widget as RichText;
    final t = w.text.toPlainText();
    if (t.isNotEmpty) result.add(t);
  }
  for (final element in find.byType(EditableText).evaluate()) {
    final w = element.widget as EditableText;
    if (w.controller.text.isNotEmpty) result.add(w.controller.text);
  }
  return result.join('\n');
}
