import 'dart:convert';
import 'dart:io';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/core/utils/document_picker_helper.dart';
import 'package:care_id_patient_app/features/insurance/data/insurance_service.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_card_details_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_dashboard_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_manual_review_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'helpers/e2e_app_harness.dart';
import 'helpers/synthetic_data.dart';

void main() {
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

  String pageVisibleText<T extends Widget>(WidgetTester tester) {
    final scope = find.byType(T);
    final out = <String>[];
    for (final el
        in find.descendant(of: scope, matching: find.byType(Text)).evaluate()) {
      final w = el.widget as Text;
      if (w.data != null && w.data!.isNotEmpty) {
        out.add(w.data!);
      } else if (w.textSpan != null) {
        final t = w.textSpan!.toPlainText();
        if (t.isNotEmpty) out.add(t);
      }
    }
    for (final el in find
        .descendant(of: scope, matching: find.byType(RichText))
        .evaluate()) {
      final w = el.widget as RichText;
      final t = w.text.toPlainText();
      if (t.isNotEmpty) out.add(t);
    }
    for (final el in find
        .descendant(of: scope, matching: find.byType(EditableText))
        .evaluate()) {
      final w = el.widget as EditableText;
      if (w.controller.text.isNotEmpty) out.add(w.controller.text);
    }
    return out.join('\n');
  }

  Future<void> scrollUntilVisibleOrEnd(
    WidgetTester tester,
    Finder finder, {
    double delta = 250,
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

  String visibleText(WidgetTester tester) {
    final out = <String>[];
    for (final el in find.byType(Text).evaluate()) {
      final w = el.widget as Text;
      if (w.data != null && w.data!.isNotEmpty) {
        out.add(w.data!);
      } else if (w.textSpan != null) {
        final t = w.textSpan!.toPlainText();
        if (t.isNotEmpty) out.add(t);
      }
    }
    for (final el in find.byType(RichText).evaluate()) {
      final w = el.widget as RichText;
      final t = w.text.toPlainText();
      if (t.isNotEmpty) out.add(t);
    }
    for (final el in find.byType(EditableText).evaluate()) {
      final w = el.widget as EditableText;
      if (w.controller.text.isNotEmpty) out.add(w.controller.text);
    }
    return out.join('\n');
  }

  // =========================================================================
  // FEATURE 7 BOUNDARIES (5 Tier 2 Tests)
  // =========================================================================
  group('Tier 2 — Feature 7 Boundaries: View Insurance Details', () {
    testWidgets(
      'F7.T2.1: Unknown/missing policy ID shows graceful error/empty state with zero crash or overflow',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        // Seed another valid policy so repository isn't empty; Details must still
        // not silently fall back to primaryPolicy when asked for an unknown ID!
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: 'pol-nonexistent-99999',
          settleFrames: 8,
        );

        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        final text = visibleText(tester);
        // Must NOT silently render the primary policy when an unknown ID was requested
        expect(text, isNot(contains(SyntheticData.healthProvider)));
        expect(text, isNot(contains('Global Shield Healthcare')));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T2.2: Null arguments with empty repository handles missing card gracefully without crash',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: null,
          settleFrames: 8,
        );

        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        expect(find.text('No Insurance Card Available'), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T2.3: Long 60+ char provider name and long policy number wrap cleanly on 360x760 with zero overflow',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        // Seed a distinct primary policy first so routing by longSpec['id'] is genuinely exercised
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
          verificationStatus: 'PENDING',
        );

        const longProvider =
            'Northwestern Mutual Comprehensive Care & Specialty Health Network Incorporated';
        const longPolicyNumber = 'APX-2026-LONG-00419-8822-9911-XYZ987';
        const longSpec = SyntheticPolicySpec(
          providerName: longProvider,
          policyNumber: longPolicyNumber,
          insuranceType: 'Health',
          expiryDate: SyntheticData.futureExpiryIso,
          isPrimary: false,
          groupNumber: 'GRP-LONG-BOUNDARY-1234567890',
        );
        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: longSpec,
          verificationStatus: 'PENDING',
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        final text = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(text, contains(longProvider));
        expect(text, contains(longPolicyNumber));
        expect(text, isNot(contains(SyntheticData.healthProvider)));
        expect(text, isNot(contains('•••• •••• •••• 8842')));
        expect(text, isNot(contains('Verified Provider')));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T2.4: Attachment preview 404/403 error degrades gracefully without unhandled codec exception',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        var return403 = false;
        var fetchCount404 = 0;
        var fetchCount403 = 0;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'GET' && uri.path.contains('/attachments/file/')) {
            if (return403) {
              fetchCount403++;
            } else {
              fetchCount404++;
            }
            return FakeHttpResponse.json(
              return403 ? 403 : 404,
              <String, dynamic>{
                'success': false,
                'message': return403 ? 'Forbidden' : 'Not Found',
              },
            );
          }
          return null;
        };

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
          attachmentId: 'att-missing-404',
          documentUrl: '/api/v1/attachments/file/missing_doc.png',
          documentName: 'missing_doc.png',
          documentMimeType: 'image/png',
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        // 404 case
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 10,
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        expect(
          fetchCount404,
          greaterThanOrEqualTo(1),
          reason:
              'Details screen must attempt GET /attachments/file/... to exercise 404 boundary',
        );
        expect(visibleText(tester), contains(SyntheticData.healthProvider));
        expect(
          harness.capturedFlutterErrors
              .where((e) => e.exceptionAsString().contains('ImageCodecException')),
          isEmpty,
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();

        // 403 case
        return403 = true;
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 10,
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        expect(
          fetchCount403,
          greaterThanOrEqualTo(1),
          reason:
              'Details screen must attempt GET /attachments/file/... to exercise 403 boundary',
        );
        expect(
          harness.capturedFlutterErrors
              .where((e) => e.exceptionAsString().contains('ImageCodecException')),
          isEmpty,
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F7.T2.5: Policy with PDF attachment renders PDF preview indicator without feeding PDF bytes to Image.memory',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final uploadRes = await InsuranceService.instance.uploadAttachment(
          fileBytes: SyntheticData.validPdfBytes(label: 'Synthetic Policy PDF'),
          filename: 'synthetic_policy.pdf',
          mimeType: 'application/pdf',
        );
        final attData = (uploadRes.data as Map)['data'] as Map;

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy,
          attachmentId: attData['id'].toString(),
          documentUrl: attData['storageUrl'].toString(),
          documentName: 'synthetic_policy.pdf',
          documentMimeType: 'application/pdf',
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        var pdfAttachmentFetched = false;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'GET' && uri.path.contains('/attachments/file/')) {
            pdfAttachmentFetched = true;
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
        final text = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(text, contains(SyntheticData.dentalProvider));
        final textWithoutDownloadButton = text.replaceAll('Download PDF', '');
        expect(
          text.contains('synthetic_policy.pdf') ||
              textWithoutDownloadButton.contains('PDF'),
          isTrue,
          reason:
              'PDF attachment must show synthetic_policy.pdf or a dedicated PDF preview indicator distinct from Download PDF',
        );
        expect(
          pdfAttachmentFetched || text.contains('synthetic_policy.pdf'),
          isTrue,
          reason:
              'Details screen must fetch GET /attachments/file/... or display synthetic_policy.pdf preview',
        );
        // Must NEVER pass PDF bytes into Image.memory causing an ImageCodecException
        expect(
          harness.capturedFlutterErrors
              .where((e) => e.exceptionAsString().contains('ImageCodecException')),
          isEmpty,
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );
  });

  // =========================================================================
  // FEATURE 8 BOUNDARIES (5 Tier 2 Tests)
  // =========================================================================
  group('Tier 2 — Feature 8 Boundaries: Share Digital Insurance Card', () {
    testWidgets(
      'F8.T2.1: Share dismissed (ShareResultStatus.dismissed) handled gracefully without false success claim',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.nextShareStatus = ShareResultStatus.dismissed;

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

        final shareBtn = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollUntilVisibleOrEnd(tester, shareBtn);
        await tester.tap(shareBtn);
        await harness.pumpFrames(tester, count: 6);

        final modal = findActiveModalOverlay();
        if (modal != null) {
          final confirm = findFirstPresentInScope(modal, <Finder>[
            find.text('Share Now'),
            find.text('Share Card'),
            find.text('Share'),
          ]);
          if (confirm.evaluate().isNotEmpty && harness.capturedShares.isEmpty) {
            await tester.ensureVisible(confirm.last);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(confirm.last);
            await harness.pumpFrames(tester, count: 10);
          }
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(
          share.paths,
          isNotEmpty,
          reason:
              'Card share must generate PNG/PDF artifact via InsuranceShareService',
        );
        expect(visibleText(tester), isNot(contains('Shared successfully')));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T2.2: Share unavailable (ShareResultStatus.unavailable) handled gracefully without crash',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.nextShareStatus = ShareResultStatus.unavailable;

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

        final shareBtn = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollUntilVisibleOrEnd(tester, shareBtn);
        await tester.tap(shareBtn);
        await harness.pumpFrames(tester, count: 6);

        final modal = findActiveModalOverlay();
        if (modal != null) {
          final confirm = findFirstPresentInScope(modal, <Finder>[
            find.text('Share Now'),
            find.text('Share Card'),
            find.text('Share'),
          ]);
          if (confirm.evaluate().isNotEmpty && harness.capturedShares.isEmpty) {
            await tester.ensureVisible(confirm.last);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(confirm.last);
            await harness.pumpFrames(tester, count: 10);
          }
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(
          share.paths,
          isNotEmpty,
          reason:
              'Card share must generate PNG/PDF artifact via InsuranceShareService',
        );
        expect(visibleText(tester), isNot(contains('Shared successfully')));
        final snackBarText = find
            .descendant(of: find.byType(SnackBar), matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).data ?? '')
            .join(' ');
        expect(snackBarText.toLowerCase(), isNot(contains('success')));
        expect(tester.takeException(), isNull);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T2.3: Minimal disclosure omits unselected sensitive fields',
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

        final shareBtn = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollUntilVisibleOrEnd(tester, shareBtn);
        await tester.tap(shareBtn);
        await harness.pumpFrames(tester, count: 6);

        final modal = findActiveModalOverlay();
        expect(
          modal,
          isNotNull,
          reason:
              'Minimal disclosure requires a share modal sheet/dialog with selectable fields',
        );

        final groupToggle = find.descendant(
          of: modal!,
          matching: find.textContaining('Group'),
        );
        expect(
          groupToggle,
          findsAtLeastNWidgets(1),
          reason: 'Share disclosure UI must expose Group toggle',
        );
        await tester.ensureVisible(groupToggle.first);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(groupToggle.first);
        await harness.pumpFrames(tester, count: 2);

        final policyNumberToggle = find.descendant(
          of: modal,
          matching: find.textContaining('Policy Number'),
        );
        expect(
          policyNumberToggle,
          findsAtLeastNWidgets(1),
          reason: 'Share disclosure UI must expose Policy Number toggle',
        );
        await tester.ensureVisible(policyNumberToggle.first);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(policyNumberToggle.first);
        await harness.pumpFrames(tester, count: 2);

        final confirm = findFirstPresentInScope(modal, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        expect(confirm, findsAtLeastNWidgets(1));
        await tester.ensureVisible(confirm.last);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(confirm.last);
        await harness.pumpFrames(tester, count: 10);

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
        expect(
          combined,
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
          reason: 'Unselected groupNumber must be omitted from share text and file bytes',
        );
        expect(
          combined,
          isNot(contains(SyntheticData.healthPolicyNumber)),
          reason: 'Unselected policyNumber must be omitted from share text and file bytes',
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T2.4: Per-card Share on secondary non-primary card shares exact secondary card, not primary',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy, // isPrimary: true
        );
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy, // isPrimary: false
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);

        final shareButtons = findFirstPresent(<Finder>[
          find.text('Share Card'),
          find.byIcon(Icons.share),
          find.byIcon(Icons.share_outlined),
        ]);
        expect(
          shareButtons,
          findsAtLeastNWidgets(2),
          reason: 'Each card on dashboard must have its own Share action',
        );

        await scrollUntilVisibleOrEnd(tester, shareButtons.at(1));
        await tester.tap(shareButtons.at(1));
        await harness.pumpFrames(tester, count: 6);

        final modal = findActiveModalOverlay();
        if (modal != null) {
          final confirm = findFirstPresentInScope(modal, <Finder>[
            find.text('Share Now'),
            find.text('Share Card'),
            find.text('Share'),
          ]);
          if (confirm.evaluate().isNotEmpty && harness.capturedShares.isEmpty) {
            await tester.ensureVisible(confirm.last);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(confirm.last);
            await harness.pumpFrames(tester, count: 10);
          }
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(share.paths, isNotEmpty);
        final combined = <String>[
          share.text ?? '',
          share.subject ?? '',
          share.title ?? '',
          ...share.paths,
        ].join('\n');
        expect(combined, contains(SyntheticData.dentalProvider));
        expect(combined, isNot(contains(SyntheticData.healthProvider)));
        expect(combined, isNot(contains(SyntheticData.healthPolicyNumber)));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F8.T2.5: Special characters in policy fields produce valid PDF/PNG and leak zero tokens or private URLs',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        const specialSpec = SyntheticPolicySpec(
          providerName: 'Apex & Care (Plus) — Santé',
          policyNumber: 'APX-(2026)/&0099',
          insuranceType: 'Other',
          expiryDate: SyntheticData.futureExpiryIso,
          isPrimary: true,
        );
        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: specialSpec,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        final shareBtn = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollUntilVisibleOrEnd(tester, shareBtn);
        await tester.tap(shareBtn);
        await harness.pumpFrames(tester, count: 6);

        final modal = findActiveModalOverlay();
        expect(
          modal,
          isNotNull,
          reason: 'Share flow must open a modal sheet/dialog for format selection',
        );
        final pdfOpt = find.descendant(
          of: modal!,
          matching: find.textContaining('PDF'),
        );
        expect(
          pdfOpt,
          findsAtLeastNWidgets(1),
          reason: 'Share modal must expose PDF format option',
        );
        await tester.ensureVisible(pdfOpt.first);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(pdfOpt.first);
        await harness.pumpFrames(tester, count: 4);

        final confirm = findFirstPresentInScope(modal, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        if (confirm.evaluate().isNotEmpty && harness.capturedShares.isEmpty) {
          await tester.ensureVisible(confirm.last);
          await tester.pump(const Duration(milliseconds: 50));
          await tester.tap(confirm.last);
          await harness.pumpFrames(tester, count: 10);
        }

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(share.paths, isNotEmpty);
        final sharedBytes = share.fileBytesByPath[share.paths.first]!;
        expect(sharedBytes, isNotEmpty);
        final isPdf = sharedBytes.length >= 8 &&
            ascii.decode(sharedBytes.sublist(0, 7), allowInvalid: true) ==
                '%PDF-1.' &&
            ascii
                .decode(
                  sharedBytes.sublist(sharedBytes.length - 16),
                  allowInvalid: true,
                )
                .trim()
                .endsWith('%%EOF');
        final isPng = sharedBytes.length >= 8 &&
            sharedBytes[0] == 0x89 &&
            sharedBytes[1] == 0x50 &&
            sharedBytes[2] == 0x4E &&
            sharedBytes[3] == 0x47;
        expect(
          isPdf || isPng,
          isTrue,
          reason:
              'Shared artifact must contain valid %PDF-1.x..%%EOF or PNG magic bytes',
        );

        final payloadStr = <String>[
          share.text ?? '',
          share.subject ?? '',
          share.title ?? '',
          share.uri?.toString() ?? '',
          ...share.fileBytesByPath.values
              .map((b) => utf8.decode(b, allowMalformed: true)),
        ].join('\n');

        expect(payloadStr, isNot(contains(FakeCareIdBackend.patientAToken)));
        expect(
          payloadStr,
          isNot(contains(FakeCareIdBackend.patientARefreshToken)),
        );
        expect(payloadStr, isNot(contains('Bearer ')));
        expect(payloadStr, isNot(contains('localhost:3001')));
        expect(payloadStr, isNot(contains('/api/v1/')));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );
  });

  // =========================================================================
  // FEATURE 9 BOUNDARIES (5 Tier 2 Tests)
  // =========================================================================
  group('Tier 2 — Feature 9 Boundaries: Backend Integration & Validation', () {
    testWidgets(
      'F9.T2.1: 401 unauthenticated rejection fails cleanly without mutating repository',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await SessionManager.instance.clearSession();

        final listRes = await InsuranceService.instance.getPolicies();
        expect(listRes.isSuccess, isFalse);
        expect(listRes.statusCode, equals(401));

        final createRes = await InsuranceService.instance.createPolicy(
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(createRes.isSuccess, isFalse);
        expect(createRes.statusCode, equals(401));

        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
        expect(MockInsuranceRepository.instance.primaryPolicy, isNull);
      },
    );

    testWidgets(
      'F9.T2.2: 500 server error on save surfaces error gracefully without losing form input or crashing',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'POST' &&
              (uri.path.endsWith('/insurance-cards') ||
                  uri.path.endsWith('/insurance/policies'))) {
            return FakeHttpResponse.json(500, <String, dynamic>{
              'success': false,
              'message': 'Simulated upstream server error',
            });
          }
          return null;
        };

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceManualReview,
          settleFrames: 8,
        );

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), SyntheticData.healthProvider);
        await tester.enterText(fields.at(1), SyntheticData.healthPolicyNumber);
        await scrollUntilVisibleOrEnd(tester, fields.at(2));
        await tester.tap(fields.at(2));
        await harness.pumpFrames(tester, count: 6);
        final okBtn = findFirstPresent(<Finder>[
          find.text('OK'),
          find.text('SAVE'),
        ]);
        await tester.tap(okBtn);
        await harness.pumpFrames(tester, count: 4);

        final saveBtn = find.text('Save Insurance');
        await scrollUntilVisibleOrEnd(tester, saveBtn);
        await tester.tap(saveBtn);
        await harness.pumpFrames(tester, count: 8);

        // Must stay on form with user inputs preserved and show error feedback
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);
        expect(visibleText(tester), contains(SyntheticData.healthProvider));
        expect(visibleText(tester), contains(SyntheticData.healthPolicyNumber));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F9.T2.3: Oversized >15MB attachment rejected by picker and backend boundary',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final hugeBytes = SyntheticData.oversized16MbBytes();
        harness.queueFilePickerDocument(
          bytes: hugeBytes,
          filename: 'oversized_16mb.pdf',
        );
        final picked = await DocumentPickerHelper.instance.pickDocument(
          maxSizeBytes: DocumentPickerHelper.maxInsuranceFileSizeBytes,
        );
        expect(picked.isSuccess, isFalse);
        expect(picked.errorMessage, isNotNull);

        final uploadRes = await InsuranceService.instance.uploadAttachment(
          fileBytes: hugeBytes,
          filename: 'oversized_16mb.pdf',
          mimeType: 'application/pdf',
        );
        expect(uploadRes.isSuccess, isFalse);
        expect(uploadRes.statusCode, anyOf(equals(400), equals(413)));
      },
    );

    testWidgets(
      'F9.T2.4: Invalid magic bytes (MZ executable & plaintext disguised as PNG) rejected cleanly',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        // Client-side picker magic-byte guard check if supported, plus empty/bad bytes
        harness.queueFilePickerDocument(
          bytes: SyntheticData.invalidExecutableBytes(),
          filename: 'malicious.png',
        );
        final pickedExe = await DocumentPickerHelper.instance.pickDocument(
          maxSizeBytes: DocumentPickerHelper.maxInsuranceFileSizeBytes,
        );
        expect(pickedExe.isSuccess, isFalse);

        harness.queueFilePickerDocument(
          bytes: SyntheticData.invalidTextPayloadBytes(),
          filename: 'plain.png',
        );
        final pickedTxt = await DocumentPickerHelper.instance.pickDocument(
          maxSizeBytes: DocumentPickerHelper.maxInsuranceFileSizeBytes,
        );
        expect(pickedTxt.isSuccess, isFalse);
      },
    );

    testWidgets(
      'F9.T2.5: 404 delete non-existent ID, 400 malformed payload, and cross-patient 403 IDOR blocked cleanly',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final delMissing =
            await InsuranceService.instance.deletePolicy('pol-missing-404');
        expect(delMissing.isSuccess, isFalse);
        expect(delMissing.statusCode, equals(404));

        final badCreate = await InsuranceService.instance.createPolicy(
          <String, dynamic>{
            'providerName': '',
            'policyNumber': '',
            'expiryDate': '',
          },
        );
        expect(badCreate.isSuccess, isFalse);
        expect(badCreate.statusCode, equals(400));

        // Seed policy for Patient A, attempt IDOR on /insurance-cards/:id as Patient B
        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientBToken,
          refreshToken: FakeCareIdBackend.patientBRefreshToken,
          phone: SyntheticData.patientB.phone,
          patientId: FakeCareIdBackend.patientBProfileId,
          userId: FakeCareIdBackend.patientBUserId,
        );

        expect(
          (await ApiClient.instance.get('/insurance-cards/${seeded['id']}'))
              .statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.put(
            '/insurance-cards/${seeded['id']}',
            body: <String, dynamic>{'providerName': 'Tampered'},
          ))
              .statusCode,
          equals(403),
        );
        expect(
          (await ApiClient.instance.delete('/insurance-cards/${seeded['id']}'))
              .statusCode,
          equals(403),
        );
      },
    );
  });

  // =========================================================================
  // FEATURE 10 BOUNDARIES (5 Tier 2 Tests)
  // =========================================================================
  group('Tier 2 — Feature 10 Boundaries: Privacy & Persistence', () {
    testWidgets(
      'F10.T2.1: simulateAppRestart() with missing or corrupted tokens clears session and shows zero cards',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );

        // Corrupt keystore by removing access token
        harness.secureStorage.remove('careid_access_token');
        await harness.simulateAppRestart();

        expect(SessionManager.instance.isAuthenticated, isFalse);
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F10.T2.2: Expired access token + invalid refresh token (401) wipes session and caches',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession(
          accessToken: 'expired-access-token',
          refreshToken: 'revoked-refresh-token',
        );

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );

        final res = await InsuranceService.instance.getPolicies();
        expect(res.isSuccess, isFalse);
        expect(res.statusCode, equals(401));
        expect(SessionManager.instance.isAuthenticated, isFalse);
        expect(harness.secureStorage, isEmpty);
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
      },
    );

    testWidgets(
      'F10.T2.3: Logout and account switch mid-session wipes state cleanly across restart',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientBProfileId,
          spec: SyntheticData.visionPolicy,
        );

        await harness.seedAuthenticatedSession();
        await MockInsuranceRepository.instance.syncWithBackend();
        expect(
          MockInsuranceRepository.instance.allPolicies.single.providerName,
          equals(SyntheticData.healthProvider),
        );

        // Logout mid-session -> switch to Patient B -> restart
        await SessionManager.instance.clearSession();
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);

        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientBToken,
          refreshToken: FakeCareIdBackend.patientBRefreshToken,
          phone: SyntheticData.patientB.phone,
          patientId: FakeCareIdBackend.patientBProfileId,
          userId: FakeCareIdBackend.patientBUserId,
        );
        await harness.simulateAppRestart();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.visionProvider), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F10.T2.4: Soft-deleted (ARCHIVED) policy stays absent across simulateAppRestart()',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();
        expect(MockInsuranceRepository.instance.allPolicies, hasLength(1));

        final delRes = await InsuranceService.instance
            .deletePolicy(seeded['id'].toString());
        expect(delRes.isSuccess, isTrue);

        await harness.simulateAppRestart();
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        expect(find.text('No Insurance Added Yet'), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F10.T2.5: Unauthenticated cold start on InsuranceDashboardPage shows zero leaked cards',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        expect(SessionManager.instance.isAuthenticated, isFalse);

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        expect(find.text('No Insurance Added Yet'), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );
  });

  // =========================================================================
  // FEATURE 11 BOUNDARIES (5 Tier 2 Tests)
  // =========================================================================
  group('Tier 2 — Feature 11 Boundaries: Redmi 8A & Stress Edge Cases', () {
    testWidgets(
      'F11.T2.1: Ultra-narrow 320x568 viewport renders Dashboard & Details with zero RenderFlex overflow',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester, configureRedmi8A: false);
        tester.view.physicalSize = const Size(640, 1136);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await harness.seedAuthenticatedSession();
        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(reason: 'Overflow on 320x568 Dashboard');

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        expect(
          pageVisibleText<InsuranceCardDetailsPage>(tester),
          contains(SyntheticData.healthProvider),
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows(reason: 'Overflow on 320x568 Details');
      },
    );

    testWidgets(
      'F11.T2.2: Empty-state (0 cards) and 10-card stress scroll on 360x760 have zero overflows',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        // 0 cards
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text('No Insurance Added Yet'), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();

        // 10 synthetic cards
        for (var i = 0; i < 10; i++) {
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticPolicySpec(
              providerName: 'Synthetic Plan #$i',
              policyNumber: 'SYN-2026-${1000 + i}',
              insuranceType: SyntheticData.allowedInsuranceTypes[i % 4],
              expiryDate: SyntheticData.futureExpiryIso,
              isPrimary: i == 0,
            ),
          );
        }

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text('Synthetic Plan #0'), findsOneWidget);
        await scrollUntilVisibleOrEnd(
          tester,
          find.text('Synthetic Plan #9'),
          delta: 450,
          maxScrolls: 14,
        );
        expect(find.text('Synthetic Plan #9'), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F11.T2.3: EXPIRED policy rendered honestly as expired (never Active or Verified)',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        const expiredSpec = SyntheticPolicySpec(
          providerName: SyntheticData.otherProvider,
          policyNumber: SyntheticData.otherPolicyNumber,
          insuranceType: 'Other',
          expiryDate: SyntheticData.pastExpiryIso,
          status: 'EXPIRED',
          isPrimary: false,
        );
        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: expiredSpec,
          verificationStatus: 'PENDING',
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        final text = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(text.toUpperCase(), contains('EXPIRED'));
        expect(
          text.toUpperCase(),
          isNot(contains('ACTIVE')),
          reason: 'EXPIRED policy must never be labeled ACTIVE/Active',
        );
        expect(text, isNot(contains('Verified Provider')));
        expect(
          text,
          isNot(contains('Coverage is currently active and fully verified.')),
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F11.T2.4: Offline external host (fonts.gstatic.com -> 404) blocked without crash during full insurance flow',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final client = HttpClient();
        final req = await client.getUrl(
          Uri.parse('https://fonts.gstatic.com/s/plusjakartasans/v1/test.ttf'),
        );
        final resp = await req.close();
        expect(resp.statusCode, equals(404));
        client.close(force: true);

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy,
        );
        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        harness.expectNoForbiddenDemoStrings(tester);
        expect(tester.takeException(), isNull);
        harness.expectNoOverflows();
      },
    );

    testWidgets(
      'F11.T2.5: SharedPreferences MethodChannel spy confirms 0 invocations during save, reload, and switch',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);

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

        await harness.seedAuthenticatedSession();
        final createRes = await InsuranceService.instance.createPolicy(
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(createRes.isSuccess, isTrue);
        await MockInsuranceRepository.instance.syncWithBackend();
        expect(MockInsuranceRepository.instance.allPolicies, hasLength(1));
        expect(
          MockInsuranceRepository.instance.allPolicies.single.providerName,
          equals(SyntheticData.healthProvider),
        );

        await harness.simulateAppRestart();
        await MockInsuranceRepository.instance.syncWithBackend();
        expect(MockInsuranceRepository.instance.allPolicies, hasLength(1));

        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientBToken,
          refreshToken: FakeCareIdBackend.patientBRefreshToken,
          phone: SyntheticData.patientB.phone,
          patientId: FakeCareIdBackend.patientBProfileId,
          userId: FakeCareIdBackend.patientBUserId,
        );
        await MockInsuranceRepository.instance.syncWithBackend();
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);

        expect(spCalls, isEmpty);
      },
    );
  });
}
