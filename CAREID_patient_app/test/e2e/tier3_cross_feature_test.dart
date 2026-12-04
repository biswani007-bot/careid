import 'dart:convert';
import 'dart:ui' as ui;

import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/insurance/data/insurance_service.dart';
import 'package:care_id_patient_app/features/insurance/data/insurance_share_service.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/add_insurance_select_method_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_card_details_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_dashboard_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_manual_review_page.dart';
import 'package:care_id_patient_app/features/qr/presentation/pages/qr_dashboard_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'helpers/e2e_api_client.dart';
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
        : (find.byType(Scaffold).evaluate().isNotEmpty
            ? find.descendant(
                of: find.byType(Scaffold).last,
                matching: find.byType(Scrollable),
              )
            : find.byType(Scrollable));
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

  Future<void> scrollAndTap(
    WidgetTester tester,
    E2eAppHarness harness,
    Finder finder, {
    Finder? scrollableScope,
  }) async {
    await scrollUntilVisibleOrEnd(
      tester,
      finder,
      scrollableScope: scrollableScope,
    );
    await tester.tap(finder);
    await harness.pumpFrames(tester, count: 8);
  }

  Finder fieldBelowLabel(WidgetTester tester, String labelText) {
    final formScope = find.byType(Form);
    final hasForm = formScope.evaluate().isNotEmpty;
    final labelFinder = hasForm
        ? find.descendant(
            of: formScope.last,
            matching: find.textContaining(labelText),
          )
        : find.textContaining(labelText);
    expect(labelFinder, findsWidgets, reason: 'Expected label "$labelText" on form');
    final labelTopLeft = tester.getTopLeft(labelFinder.first);

    final fieldFinder = hasForm
        ? find.descendant(
            of: formScope.last,
            matching: find.byType(TextFormField),
          )
        : find.byType(TextFormField);

    Element? bestElement;
    var bestDy = double.infinity;
    for (final element in fieldFinder.evaluate()) {
      final box = element.renderObject as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final topLeft = box.localToGlobal(Offset.zero);
      final dy = topLeft.dy - labelTopLeft.dy;
      if (dy > 0 && dy < bestDy) {
        bestDy = dy;
        bestElement = element;
      }
    }
    expect(
      bestElement,
      isNotNull,
      reason: 'Expected TextFormField below label "$labelText"',
    );
    return find.byWidget(bestElement!.widget);
  }

  Future<void> fillAndSubmitManualForm(
    WidgetTester tester,
    E2eAppHarness harness, {
    required SyntheticPolicySpec spec,
    bool pickDate = true,
  }) async {
    final providerField = fieldBelowLabel(tester, 'Provider Name');
    await tester.ensureVisible(providerField);
    await tester.enterText(providerField, spec.providerName);
    await harness.pumpFrames(tester, count: 2);

    final policyField = fieldBelowLabel(tester, 'Policy');
    await tester.ensureVisible(policyField);
    await tester.enterText(policyField, spec.policyNumber);
    await harness.pumpFrames(tester, count: 2);

    if (spec.insuranceType != 'Health') {
      final dropdown = find.byType(DropdownButtonFormField<String>);
      await scrollAndTap(tester, harness, dropdown);
      await tester.tap(find.text(spec.insuranceType).last);
      await harness.pumpFrames(tester, count: 4);
    }

    if (pickDate) {
      final expiryField = fieldBelowLabel(tester, 'Valid Up To');
      await scrollAndTap(tester, harness, expiryField);
      final okButton = findFirstPresent(<Finder>[
        find.text('OK'),
        find.text('SAVE'),
      ]);
      expect(okButton, findsOneWidget, reason: 'Expected Material DatePickerDialog');
      await tester.tap(okButton);
      await harness.pumpFrames(tester, count: 4);
    }

    if (spec.groupNumber != null && spec.groupNumber!.isNotEmpty) {
      final groupField = fieldBelowLabel(tester, 'Group Number');
      await tester.ensureVisible(groupField);
      await tester.enterText(groupField, spec.groupNumber!);
      await harness.pumpFrames(tester, count: 2);
    }

    if (spec.isPrimary == true) {
      final checkbox = find.byType(Checkbox);
      if (checkbox.evaluate().isNotEmpty) {
        final cbWidget = tester.widget<Checkbox>(checkbox.first);
        if (cbWidget.value != true) {
          await scrollAndTap(tester, harness, checkbox.first);
        }
      }
    }

    await scrollAndTap(tester, harness, find.text('Save Insurance').last);
    await harness.pumpFrames(tester, count: 8);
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

  void expectNoHardcodedDemoStrings(WidgetTester tester) {
    final visible = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .join('\n');
    expect(visible, isNot(contains('Global Shield Healthcare')));
    expect(visible, isNot(contains('GSH-992-8842-X')));
    expect(visible, isNot(contains('Blue Shield Premier Health')));
    expect(visible, isNot(contains('Sarah lyyo')));
  }

  String maskSuffix(String policyNumber) {
    final clean = policyNumber.trim();
    if (clean.length <= 4) return clean;
    return clean.substring(clean.length - 4);
  }

  void expectZeroLeakedTokensOrPrivateUrls(CapturedShareInvocation share) {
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
    expect(haystack, isNot(contains(FakeCareIdBackend.patientBToken)));
    expect(haystack, isNot(contains('Bearer ')));
    expect(haystack, isNot(contains('localhost:3001')));
    expect(haystack, isNot(contains('127.0.0.1:3001')));
    expect(haystack, isNot(contains('/api/v1/')));
  }

  ({bool? checked, Finder tapTarget}) inspectDisclosureToggle(
    WidgetTester tester,
    Finder modal,
    Finder labelFinder,
  ) {
    expect(
      labelFinder,
      findsAtLeastNWidgets(1),
      reason: 'Expected disclosure toggle label inside share modal',
    );
    final target = labelFinder.first;

    final cbTile = find.ancestor(
      of: target,
      matching: find.byType(CheckboxListTile),
    );
    if (cbTile.evaluate().isNotEmpty) {
      return (
        checked: tester.widget<CheckboxListTile>(cbTile.first).value,
        tapTarget: cbTile.first,
      );
    }

    final swTile = find.ancestor(
      of: target,
      matching: find.byType(SwitchListTile),
    );
    if (swTile.evaluate().isNotEmpty) {
      return (
        checked: tester.widget<SwitchListTile>(swTile.first).value,
        tapTarget: swTile.first,
      );
    }

    final filterChip = find.ancestor(
      of: target,
      matching: find.byType(FilterChip),
    );
    if (filterChip.evaluate().isNotEmpty) {
      return (
        checked: tester.widget<FilterChip>(filterChip.first).selected,
        tapTarget: filterChip.first,
      );
    }

    final choiceChip = find.ancestor(
      of: target,
      matching: find.byType(ChoiceChip),
    );
    if (choiceChip.evaluate().isNotEmpty) {
      return (
        checked: tester.widget<ChoiceChip>(choiceChip.first).selected,
        tapTarget: choiceChip.first,
      );
    }

    final modalElement = modal.evaluate().first;
    ({bool? checked, Finder tapTarget})? rowMatch;
    tester.element(target).visitAncestorElements((ancestor) {
      if (ancestor == modalElement) return false;
      final scope = find.byElementPredicate((e) => e == ancestor);
      final switches = find.descendant(
        of: scope,
        matching: find.byType(Switch),
      );
      final checkboxes = find.descendant(
        of: scope,
        matching: find.byType(Checkbox),
      );
      final total = switches.evaluate().length + checkboxes.evaluate().length;
      if (total == 1) {
        if (switches.evaluate().length == 1) {
          rowMatch = (
            checked: tester.widget<Switch>(switches.first).value,
            tapTarget: switches.first,
          );
        } else {
          rowMatch = (
            checked: tester.widget<Checkbox>(checkboxes.first).value,
            tapTarget: checkboxes.first,
          );
        }
        return false;
      }
      if (total > 1) return false;
      return true;
    });
    if (rowMatch != null) return rowMatch!;

    final semData = tester.getSemantics(target).getSemanticsData();
    if (semData.flagsCollection.isChecked != ui.CheckedState.none) {
      return (
        checked: semData.flagsCollection.isChecked == ui.CheckedState.isTrue,
        tapTarget: target,
      );
    }
    if (semData.flagsCollection.isToggled != ui.Tristate.none) {
      return (
        checked: semData.flagsCollection.isToggled == ui.Tristate.isTrue,
        tapTarget: target,
      );
    }
    return (checked: null, tapTarget: target);
  }

  Future<void> ensureDisclosureToggleState(
    WidgetTester tester,
    E2eAppHarness harness,
    Finder modal,
    Finder labelFinder, {
    required bool desired,
    required String labelName,
  }) async {
    final before = inspectDisclosureToggle(tester, modal, labelFinder);
    expect(
      before.checked,
      isNotNull,
      reason: '$labelName toggle must expose inspectable checked state',
    );
    if (before.checked != desired) {
      await tester.ensureVisible(before.tapTarget);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(before.tapTarget);
      await harness.pumpFrames(tester, count: 2);
    }
    final after = inspectDisclosureToggle(tester, modal, labelFinder);
    expect(
      after.checked,
      equals(desired),
      reason: '$labelName toggle state must be $desired before sharing',
    );
  }

  void expectQrShareIsolatedFromInsurance(
    WidgetTester tester,
    CapturedShareInvocation qrShare, {
    required String forbiddenPolicyNumber,
    required String forbiddenProviderName,
    String? forbiddenGroupNumber,
  }) {
    final qrVisible = pageVisibleText<QrDashboardPage>(tester);
    final qrCombined = <String>[
      qrShare.text ?? '',
      qrShare.subject ?? '',
      qrShare.title ?? '',
      qrShare.uri?.toString() ?? '',
      ...qrShare.paths,
      qrVisible,
    ].join('\n');
    expect(qrCombined, isNot(contains(forbiddenPolicyNumber)));
    expect(qrCombined, isNot(contains(forbiddenProviderName)));
    if (forbiddenGroupNumber != null && forbiddenGroupNumber.isNotEmpty) {
      expect(qrCombined, isNot(contains(forbiddenGroupNumber)));
    }
    expectZeroLeakedTokensOrPrivateUrls(qrShare);
  }

  group('E2E-M4 Tier 3 — Pairwise Cross-Feature Integration (P1–P11)', () {
    // -------------------------------------------------------------------------
    // P1: F1 + F2 + F3 + F5 + F7 + F8
    // -------------------------------------------------------------------------
    testWidgets(
      'P1 (F1+F2+F3+F5+F7+F8): Camera capture -> OCR 503 fallback -> Manual form -> Masked Virtual Card -> Details -> Share PNG',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.fakeBackend.ocrServiceAvailable = false;

        var uploadCategoryHeader = '';
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'POST' && uri.path.endsWith('/attachments')) {
            uploadCategoryHeader = latin1.decode(bodyBytes);
          }
          return null;
        };

        harness.queueCameraImage(
          bytes: SyntheticData.validJpegBytes(),
          filename: 'p1_camera_front.jpg',
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );

        expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));
        expect(find.text('Start Scan'), findsOneWidget);

        await scrollAndTap(tester, harness, find.text('Start Scan'));
        expect(harness.imagePickerCalls, hasLength(1));
        expect(
          harness.imagePickerCalls.single.source,
          equals(ImageSource.camera),
        );
        expect(
          find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
          findsAtLeastNWidgets(1),
          reason: 'Camera capture must show real MemoryImage preview before Continue',
        );
        expect(find.text('Continue'), findsOneWidget);

        await scrollAndTap(tester, harness, find.text('Continue'));
        await harness.pumpFrames(tester, count: 6);

        expect(
          uploadCategoryHeader,
          contains('INSURANCE_DOCUMENT'),
          reason: 'Attachment upload must send category=INSURANCE_DOCUMENT',
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        final providerEditable = tester.widget<EditableText>(
          find.descendant(
            of: fieldBelowLabel(tester, 'Provider Name'),
            matching: find.byType(EditableText),
          ),
        );
        final policyEditable = tester.widget<EditableText>(
          find.descendant(
            of: fieldBelowLabel(tester, 'Policy'),
            matching: find.byType(EditableText),
          ),
        );
        expect(
          providerEditable.controller.text,
          isEmpty,
          reason: 'OCR 503 fallback must never invent provider name',
        );
        expect(
          policyEditable.controller.text,
          isEmpty,
          reason: 'OCR 503 fallback must never invent policy number',
        );

        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.healthPolicy,
        );

        expect(harness.fakeBackend.storedPolicies, hasLength(1));
        final saved = harness.fakeBackend.storedPolicies.single;
        expect(saved['attachmentId'], isNotNull);
        expect(saved['verificationStatus'], equals('PENDING'));
        expect(saved['isVerified'], isNot(true));

        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        final dashText = pageVisibleText<InsuranceDashboardPage>(tester);
        expect(dashText, contains(SyntheticData.healthProvider));
        expect(dashText, contains('Health'));
        expect(dashText, contains(maskSuffix(SyntheticData.healthPolicyNumber)));
        expect(
          dashText,
          isNot(contains(SyntheticData.healthPolicyNumber)),
          reason: 'Virtual card on dashboard must mask policy number',
        );
        expect(find.byIcon(Icons.verified_outlined), findsNothing);
        expect(find.byIcon(Icons.verified), findsNothing);

        await scrollAndTap(
          tester,
          harness,
          find.text(SyntheticData.healthProvider),
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        final detailsText = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(detailsText, contains(SyntheticData.healthProvider));
        expect(detailsText, contains(SyntheticData.healthPolicyNumber));
        expect(detailsText, isNot(contains('Verified Provider')));

        final shareTrigger = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollAndTap(tester, harness, shareTrigger);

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
          final confirm = findFirstPresentInScope(modal, <Finder>[
            find.text('Share Now'),
            find.text('Share Card'),
            find.text('Share'),
          ]);
          if (confirm.evaluate().isNotEmpty && harness.capturedShares.isEmpty) {
            await tester.ensureVisible(confirm.last);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(confirm.last);
            await harness.pumpFrames(tester, count: 8);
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
        expectZeroLeakedTokensOrPrivateUrls(share);
        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // P2: F4 + F5 + F6 + F7
    // -------------------------------------------------------------------------
    testWidgets(
      'P2 (F4+F5+F6+F7): Gallery PDF -> Replace PNG -> Multi-Card ordering -> Exact secondary Details & preview',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.fakeBackend.ocrServiceAvailable = false;

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy, // isPrimary: true
        );

        harness.queueFilePickerDocument(
          bytes: SyntheticData.validPdfBytes(),
          filename: 'p2_initial.pdf',
        );
        harness.queueFilePickerDocument(
          bytes: SyntheticData.validPngBytes(),
          filename: 'p2_replaced.png',
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );

        await scrollAndTap(tester, harness, find.text('Browse Files'));
        expect(find.textContaining('p2_initial.pdf'), findsWidgets);
        expect(find.text('Replace'), findsOneWidget);

        await scrollAndTap(tester, harness, find.text('Replace'));
        expect(harness.filePickerCalls, hasLength(2));
        expect(find.textContaining('p2_replaced.png'), findsWidgets);
        expect(
          find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
          findsAtLeastNWidgets(1),
        );

        await scrollAndTap(tester, harness, find.text('Continue'));
        await harness.pumpFrames(tester, count: 6);

        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.dentalPolicy, // isPrimary: false
        );

        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);

        final dashText = pageVisibleText<InsuranceDashboardPage>(tester);
        final primaryCount = dashText
            .split('\n')
            .where((line) => line.toLowerCase().contains('primary'))
            .length;
        expect(
          primaryCount,
          equals(1),
          reason: 'Only the isPrimary=true Health card should show Primary badge',
        );

        await scrollAndTap(
          tester,
          harness,
          find.text(SyntheticData.dentalProvider),
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);

        final detailsText = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(detailsText, contains(SyntheticData.dentalProvider));
        expect(detailsText, contains(SyntheticData.dentalPolicyNumber));
        expect(detailsText, contains('Dental'));
        expect(detailsText, isNot(contains(SyntheticData.healthProvider)));
        expect(detailsText, isNot(contains(SyntheticData.healthPolicyNumber)));

        final detailsScope = find.byType(InsuranceCardDetailsPage);
        final hasMemoryImage = find
            .descendant(of: detailsScope, matching: find.byType(Image))
            .evaluate()
            .any((element) {
          final img = element.widget as Image;
          return img.image is MemoryImage &&
              (img.image as MemoryImage).bytes.isNotEmpty;
        });
        final hasFilename = find
            .descendant(
              of: detailsScope,
              matching: find.textContaining('p2_replaced.png'),
            )
            .evaluate()
            .isNotEmpty;
        expect(
          hasMemoryImage || hasFilename,
          isTrue,
          reason: 'Secondary Details screen must display uploaded PNG attachment preview',
        );

        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // P3 (F9+F10 Live API) is grouped below with P7b and P8a to share OTP setup.

    // -------------------------------------------------------------------------
    // P4: F1 + F8 + F11 (1.2x TextScale on Redmi 8A + Share PDF + QR Separate)
    // -------------------------------------------------------------------------
    testWidgets(
      'P4 (F1+F8+F11): 360x760 at 1.2x text scale — 3-option method screen, per-card PDF share, and separate QR share',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        tester.platformDispatcher.textScaleFactorTestValue = 1.2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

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

        await scrollAndTap(tester, harness, find.text('Add Insurance'));
        expect(find.byType(AddInsuranceSelectMethodPage), findsOneWidget);
        expect(find.text('Start Scan'), findsOneWidget);
        expect(find.text('Browse Files'), findsOneWidget);
        expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));
        harness.expectNoOverflows(
          reason: 'Overflow on AddInsuranceSelectMethodPage at 1.2x scale',
        );

        await tester.binding.handlePopRoute();
        await harness.pumpFrames(tester, count: 6);
        expect(find.byType(InsuranceDashboardPage), findsOneWidget);

        final cardShareTrigger = findFirstPresent(<Finder>[
          find.text('Share Card'),
          find.text('Share'),
          find.byIcon(Icons.share),
          find.byIcon(Icons.share_outlined),
        ]);
        expect(
          cardShareTrigger,
          findsAtLeastNWidgets(1),
          reason: 'Dashboard virtual card must expose per-card Share action',
        );
        await scrollAndTap(tester, harness, cardShareTrigger.first);

        final modal = findActiveModalOverlay();
        expect(
          modal,
          isNotNull,
          reason: 'Share action must open disclosure/format modal',
        );
        final pdfOption = find.descendant(
          of: modal!,
          matching: find.textContaining('PDF'),
        );
        expect(pdfOption, findsAtLeastNWidgets(1));
        await tester.ensureVisible(pdfOption.first);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(pdfOption.first);
        await harness.pumpFrames(tester, count: 4);

        final confirmShare = findFirstPresentInScope(modal, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        if (confirmShare.evaluate().isNotEmpty && harness.capturedShares.isEmpty) {
          await tester.ensureVisible(confirmShare.last);
          await tester.pump(const Duration(milliseconds: 50));
          await tester.tap(confirmShare.last);
          await harness.pumpFrames(tester, count: 8);
        }

        expect(harness.capturedShares, hasLength(1));
        final pdfShare = harness.capturedShares.first;
        expect(pdfShare.mimeTypes, contains('application/pdf'));
        final pdfBytes = pdfShare.fileBytesByPath[pdfShare.paths.first]!;
        final header = ascii.decode(pdfBytes.sublist(0, 8), allowInvalid: true);
        final tail = ascii.decode(
          pdfBytes.sublist(pdfBytes.length - 16),
          allowInvalid: true,
        );
        expect(header, startsWith('%PDF-1.'));
        expect(tail.trim(), endsWith('%%EOF'));
        expectZeroLeakedTokensOrPrivateUrls(pdfShare);

        // Verify separate CareID Digital Health ID sharing remains intact
        await scrollAndTap(tester, harness, find.text('Share Digital ID'));
        expect(find.text('QR Sharing'), findsAtLeastNWidgets(1));

        await scrollAndTap(tester, harness, find.text('Share QR'));
        final shareQrImageOpt = find.byKey(const Key('share_qr_image_option'));
        expect(shareQrImageOpt, findsOneWidget);
        await tester.tap(shareQrImageOpt);
        await tester.pump();
        for (var i = 0; i < 10 && harness.capturedShares.length < 2; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await harness.pumpFrames(tester, count: 4);

        expect(harness.capturedShares, hasLength(2));
        final qrShare = harness.capturedShares.last;
        expect(qrShare.mimeTypes, contains('image/png'));
        expect(qrShare.paths.single, contains('careid_qr_'));
        expectQrShareIsolatedFromInsurance(
          tester,
          qrShare,
          forbiddenPolicyNumber: SyntheticData.healthPolicyNumber,
          forbiddenProviderName: SyntheticData.healthProvider,
          forbiddenGroupNumber: SyntheticData.healthPolicy.groupNumber,
        );

        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // P5: F2 + F7 (Manual/Edit Form <-> View Details Round-Trip)
    // -------------------------------------------------------------------------
    testWidgets(
      'P5 (F2+F7): Details Edit -> validation blocks empty PUT -> Cancel preserves -> valid PUT updates Details & Dashboard',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.visionPolicy,
        );
        await MockInsuranceRepository.instance.syncWithBackend();

        var putCount = 0;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'PUT' &&
              (uri.path.endsWith('/insurance/policies/${seeded['id']}') ||
                  uri.path.endsWith('/insurance-cards/${seeded['id']}'))) {
            putCount++;
          }
          return null;
        };

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceCardDetails,
          arguments: seeded['id'],
          settleFrames: 8,
        );

        final editBtn = findFirstPresent(<Finder>[
          find.text('Edit Details'),
          find.text('Edit'),
        ]);
        expect(
          editBtn,
          findsOneWidget,
          reason:
              'Details screen for exact policy ID must render Edit action',
        );
        await scrollAndTap(tester, harness, editBtn);

        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);
        final prefillText = pageVisibleText<InsuranceManualReviewPage>(tester);
        expect(
          prefillText,
          contains(SyntheticData.visionProvider),
          reason: 'Edit form must prefill provider name',
        );
        expect(
          prefillText,
          contains(SyntheticData.visionPolicyNumber),
          reason: 'Edit form must prefill policy number',
        );

        // Clear Provider Name -> Save blocked, 0 PUTs
        final providerField = fieldBelowLabel(tester, 'Provider Name');
        await tester.enterText(providerField, '');
        await harness.pumpFrames(tester, count: 2);
        await scrollAndTap(
          tester,
          harness,
          find.descendant(
            of: find.byType(InsuranceManualReviewPage),
            matching: find.text('Save Insurance'),
          ),
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        expect(putCount, equals(0));
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        // Cancel discards partial edit and pops back to Details
        await scrollAndTap(
          tester,
          harness,
          find.descendant(
            of: find.byType(InsuranceManualReviewPage),
            matching: find.text('Cancel'),
          ),
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        expect(
          find.byType(InsuranceCardDetailsPage),
          findsOneWidget,
          reason: 'Cancel in Edit mode must pop back to InsuranceCardDetailsPage',
        );
        expect(
          find.byType(InsuranceManualReviewPage),
          findsNothing,
          reason: 'Cancel must close InsuranceManualReviewPage',
        );
        expect(
          harness.fakeBackend.storedPolicies.single['providerName'],
          equals(SyntheticData.visionProvider),
        );

        // Re-open Edit and save valid update
        await scrollAndTap(
          tester,
          harness,
          findFirstPresent(<Finder>[
            find.text('Edit Details'),
            find.text('Edit'),
          ]),
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        const updatedProvider = 'ClearSight Vision Updated';
        await tester.enterText(
          fieldBelowLabel(tester, 'Provider Name'),
          updatedProvider,
        );
        await harness.pumpFrames(tester, count: 2);

        await scrollAndTap(
          tester,
          harness,
          find.descendant(
            of: find.byType(InsuranceManualReviewPage),
            matching: find.text('Save Insurance'),
          ),
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        await harness.pumpFrames(tester, count: 8);

        expect(putCount, equals(1));
        expect(
          harness.fakeBackend.storedPolicies.single['providerName'],
          equals(updatedProvider),
        );

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(
          pageVisibleText<InsuranceDashboardPage>(tester),
          contains(updatedProvider),
        );
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // P6: F3 + F11 (Camera Front/Back + Retake + OCR 503 on Redmi 8A)
    // -------------------------------------------------------------------------
    testWidgets(
      'P6 (F3+F11): Camera Retake + Front & Back capture -> OCR 503 fallback -> Front/Back attachments persisted on 360x760',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.fakeBackend.ocrServiceAvailable = false;

        harness.queueCameraImage(
          bytes: SyntheticData.validPngBytes(r: 0x11),
          filename: 'p6_front_blurry.png',
        );
        harness.queueCameraImage(
          bytes: SyntheticData.validPngBytes(r: 0x22),
          filename: 'p6_front_sharp.png',
        );
        harness.queueCameraImage(
          bytes: SyntheticData.validJpegBytes(),
          filename: 'p6_back_card.jpg',
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );

        await scrollAndTap(tester, harness, find.text('Start Scan'));
        expect(find.text('Retake'), findsOneWidget);

        await scrollAndTap(tester, harness, find.text('Retake'));
        expect(harness.imagePickerCalls, hasLength(2));

        final backTrigger = findFirstPresent(<Finder>[
          find.textContaining('Capture Back'),
          find.textContaining('Add Back'),
          find.textContaining('Back'),
        ]);
        expect(
          backTrigger,
          findsWidgets,
          reason: 'Camera preview must support capturing back of card',
        );
        await scrollAndTap(tester, harness, backTrigger.first);
        expect(harness.imagePickerCalls, hasLength(3));

        await scrollAndTap(tester, harness, find.text('Continue'));
        await harness.pumpFrames(tester, count: 6);

        final visibleAll = harness.collectVisibleStrings(tester).join('\n').toLowerCase();
        expect(visibleAll, isNot(contains('high confidence')));
        expect(visibleAll, isNot(contains('successfully verified')));
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.otherPolicy,
        );

        expect(harness.fakeBackend.storedPolicies, hasLength(1));
        final saved = harness.fakeBackend.storedPolicies.single;
        expect(saved['attachmentId'], isNotNull);
        expect(saved['documentUrl'], isNotNull);
        expect(saved['backAttachmentId'], isNotNull);
        expect(saved['backDocumentUrl'], isNotNull);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // P7: F4 + F9 (Gallery/PDF Picker + Backend Attachment & Card Linkage)
    // -------------------------------------------------------------------------
    testWidgets(
      'P7a (F4+F9 UI): Gallery PDF Remove -> Re-pick PDF -> category INSURANCE_DOCUMENT upload -> linked attachmentId on saved policy',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.fakeBackend.ocrServiceAvailable = false;

        var sawInsuranceDocCategory = false;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'POST' && uri.path.endsWith('/attachments')) {
            sawInsuranceDocCategory =
                latin1.decode(bodyBytes).contains('INSURANCE_DOCUMENT');
          }
          return null;
        };

        harness.queueFilePickerDocument(
          bytes: SyntheticData.validPdfBytes(label: 'Draft Policy'),
          filename: 'p7_draft.pdf',
        );
        harness.queueFilePickerDocument(
          bytes: SyntheticData.validPdfBytes(label: 'Final Policy'),
          filename: 'p7_final.pdf',
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );

        await scrollAndTap(tester, harness, find.text('Browse Files'));
        expect(find.text('Remove'), findsOneWidget);
        await scrollAndTap(tester, harness, find.text('Remove'));
        expect(find.textContaining('p7_draft.pdf'), findsNothing);

        await scrollAndTap(tester, harness, find.text('Browse Files'));
        expect(find.textContaining('p7_final.pdf'), findsWidgets);
        await scrollAndTap(tester, harness, find.text('Continue'));
        await harness.pumpFrames(tester, count: 6);

        expect(sawInsuranceDocCategory, isTrue);
        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.dentalPolicy,
        );

        expect(harness.fakeBackend.storedPolicies, hasLength(1));
        final saved = harness.fakeBackend.storedPolicies.single;
        expect(saved['attachmentId'], isNotNull);
        expect(saved['documentUrl'], isNotNull);
        expect(saved['documentMimeType'], equals('application/pdf'));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // P7b & P8a live API tests grouped below to share OTP sessions.

    testWidgets(
      'P8b (F5+F6+F9 UI): Two non-primary policies show zero fabricated Primary badge; deleting one updates Dashboard',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy, // isPrimary: false
        );
        final visionSeeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.visionPolicy, // isPrimary: false
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        final dashText = pageVisibleText<InsuranceDashboardPage>(tester);
        expect(dashText, contains(SyntheticData.dentalProvider));
        expect(dashText, contains(SyntheticData.visionProvider));
        expect(
          dashText.toLowerCase().contains('primary'),
          isFalse,
          reason: 'Dashboard must not fabricate Primary badge when all cards are non-primary',
        );

        await scrollAndTap(
          tester,
          harness,
          find.text(SyntheticData.visionProvider),
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);

        final deleteTrigger = findFirstPresent(<Finder>[
          find.text('Remove Insurance Record'),
          find.text('Delete Policy'),
          find.text('Delete'),
        ]);
        await scrollAndTap(tester, harness, deleteTrigger);

        final modal = findActiveModalOverlay();
        final confirmBtn = modal != null
            ? findFirstPresentInScope(modal, <Finder>[
                find.text('Remove'),
                find.text('Delete'),
              ])
            : findFirstPresent(<Finder>[
                find.text('Remove'),
                find.text('Delete'),
              ]);
        await tester.tap(confirmBtn.last);
        await harness.pumpFrames(tester, count: 10);

        final remaining = harness.fakeBackend.storedPolicies
            .where((p) => p['isDeleted'] != true)
            .toList();
        expect(remaining, hasLength(1));
        expect(remaining.single['id'], isNot(equals(visionSeeded['id'])));

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
        expect(find.text(SyntheticData.visionProvider), findsNothing);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // P9: F6 + F7 + F10 (Multi-Card + Details + Restart & Patient A/B Isolation)
    // -------------------------------------------------------------------------
    testWidgets(
      'P9 (F6+F7+F10): Multi-card reload after restart -> secondary Details -> switch to Patient B wipes caches with 0 SharedPreferences calls',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        final spCalls = <MethodCall>[];
        const spChannel = MethodChannel('plugins.flutter.io/shared_preferences');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(spChannel, (call) async {
          spCalls.add(call);
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(spChannel, null);
        });

        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy, // index 0, isPrimary: false
        );
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.healthPolicy, // index 1, isPrimary: true
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);

        await harness.simulateAppRestart();
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsOneWidget);

        await scrollAndTap(
          tester,
          harness,
          find.text(SyntheticData.dentalProvider),
        );
        final detailsText = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(detailsText, contains(SyntheticData.dentalPolicyNumber));
        expect(detailsText, isNot(contains(SyntheticData.healthProvider)));

        // Switch session to Patient B (no policies)
        await harness.seedAuthenticatedSession(
          accessToken: FakeCareIdBackend.patientBToken,
          refreshToken: FakeCareIdBackend.patientBRefreshToken,
          phone: SyntheticData.patientB.phone,
          patientId: FakeCareIdBackend.patientBProfileId,
          userId: FakeCareIdBackend.patientBUserId,
        );
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(find.text('No Insurance Added Yet'), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        expect(find.text(SyntheticData.dentalProvider), findsNothing);

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceCardDetails,
          settleFrames: 8,
        );
        final emptyDetails = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(emptyDetails, isNot(contains(SyntheticData.healthPolicyNumber)));
        expect(emptyDetails, isNot(contains(SyntheticData.dentalPolicyNumber)));
        expect(spCalls, isEmpty);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // P10: F3 + F11 (Camera Recovery + Genuine OCR Confirm on Redmi 8A)
    // -------------------------------------------------------------------------
    testWidgets(
      'P10 (F3+F11): Camera permission denied, >10MB oversized, and invalid MZ recovery -> genuine OCR prefill requires user Save',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        var uploadAttempted = false;
        var mzUploadRejected400 = false;
        harness.fakeBackend.onCustomRequest =
            (method, uri, headers, bodyBytes) async {
          if (method == 'POST' && uri.path.contains('/attachments')) {
            uploadAttempted = true;
            if (bodyBytes.length >= 2 &&
                bodyBytes[0] == 0x4D &&
                bodyBytes[1] == 0x5A) {
              mzUploadRejected400 = true;
              return FakeHttpResponse.json(400, <String, dynamic>{
                'success': false,
                'message': 'Invalid file signature',
              });
            }
          }
          return null;
        };

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );

        bool isStaticAddMethodFooter(String text) {
          final lower = text.trim().toLowerCase();
          return lower.startsWith('supported formats:') ||
              lower == 'supported formats' ||
              lower == 'png, jpg, pdf' ||
              lower == 'maximum file size: 10mb';
        }

        List<String> diffVisibleStrings(
          List<String> before,
          List<String> after,
        ) {
          final remaining = <String, int>{};
          for (final s in before) {
            remaining[s] = (remaining[s] ?? 0) + 1;
          }
          final added = <String>[];
          for (final s in after) {
            final count = remaining[s] ?? 0;
            if (count > 0) {
              remaining[s] = count - 1;
            } else {
              added.add(s);
            }
          }
          return added;
        }

        List<String> collectErrorFeedbackStrings(List<String> beforeSnapshot) {
          final result = <String>[];
          for (final overlayType in <Type>[SnackBar, MaterialBanner, Dialog]) {
            final overlay = find.byType(overlayType);
            if (overlay.evaluate().isEmpty) continue;
            for (final element in find
                .descendant(of: overlay, matching: find.byType(Text))
                .evaluate()) {
              final w = element.widget as Text;
              final t = w.data ?? w.textSpan?.toPlainText() ?? '';
              if (t.isNotEmpty && !isStaticAddMethodFooter(t)) {
                result.add(t);
              }
            }
            for (final element in find
                .descendant(of: overlay, matching: find.byType(RichText))
                .evaluate()) {
              final w = element.widget as RichText;
              final t = w.text.toPlainText();
              if (t.isNotEmpty && !isStaticAddMethodFooter(t)) {
                result.add(t);
              }
            }
          }
          final afterSnapshot = harness.collectVisibleStrings(tester);
          for (final s in diffVisibleStrings(beforeSnapshot, afterSnapshot)) {
            if (!isStaticAddMethodFooter(s)) {
              result.add(s);
            }
          }
          return result;
        }

        // 1. Permission denied
        final beforeStep1 = harness.collectVisibleStrings(tester);
        harness.queueImagePickerPermissionDenied();
        await scrollAndTap(tester, harness, find.text('Start Scan'));
        final step1Feedback =
            collectErrorFeedbackStrings(beforeStep1).join('\n').toLowerCase();
        expect(step1Feedback, contains('permission'));
        expect(uploadAttempted, isFalse);
        harness.expectNoOverflows();

        // Let transient SnackBar expire so Step 2 feedback renders immediately
        await tester.pump(const Duration(seconds: 5));
        await harness.pumpFrames(tester, count: 10);

        // 2. Oversized >10MB
        final beforeStep2 = harness.collectVisibleStrings(tester);
        harness.queueCameraImage(
          bytes: SyntheticData.oversized11MbBytes(),
          filename: 'p10_oversized.png',
        );
        await scrollAndTap(tester, harness, find.text('Start Scan'));
        final step2Feedback =
            collectErrorFeedbackStrings(beforeStep2).join('\n').toLowerCase();
        expect(
          step2Feedback,
          matches(RegExp(r'10\s*mb|exceed|size|too large')),
          reason:
              'Oversized >10MB capture must render newly-appeared/overlay error feedback (not static footer)',
        );
        expect(uploadAttempted, isFalse);
        harness.expectNoOverflows();

        // Let transient SnackBar expire before Step 3
        await tester.pump(const Duration(seconds: 5));
        await harness.pumpFrames(tester, count: 10);

        // 3. Invalid MZ executable bytes
        uploadAttempted = false;
        mzUploadRejected400 = false;
        final beforeStep3 = harness.collectVisibleStrings(tester);
        harness.queueCameraImage(
          bytes: SyntheticData.invalidExecutableBytes(),
          filename: 'p10_spoofed.png',
        );
        await scrollAndTap(tester, harness, find.text('Start Scan'));
        if (find.text('Continue').evaluate().isNotEmpty) {
          await scrollAndTap(tester, harness, find.text('Continue'));
        }
        await harness.pumpFrames(tester, count: 6);
        expect(
          find.byType(InsuranceManualReviewPage),
          findsNothing,
          reason: 'Disguised MZ executable must never open manual review form',
        );
        final mzFeedbackLower =
            collectErrorFeedbackStrings(beforeStep3).join('\n').toLowerCase();
        final hasMzRejectionFeedback = RegExp(
          r'\binvalid\b|\bcorrupt|\bsignature|\bunsupported|\bfailed|\berror',
        ).hasMatch(mzFeedbackLower);
        expect(
          hasMzRejectionFeedback,
          isTrue,
          reason:
              'Invalid MZ executable upload must display newly-appeared/overlay rejection feedback (excluding static footer)',
        );
        if (uploadAttempted) {
          expect(mzUploadRejected400, isTrue);
        }
        expect(harness.fakeBackend.storedPolicies, isEmpty);
        harness.expectNoOverflows();

        // 4. Genuine OCR extraction prefill (strict InsuranceOcrScanResponseDto)
        //    -> user selects Insurance Type & Valid Up To via DatePicker -> explicit Save Insurance
        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.addInsuranceMethod,
          settleFrames: 8,
        );
        harness.fakeBackend.ocrServiceAvailable = true;
        harness.fakeBackend.ocrCustomExtraction = <String, dynamic>{
          'ocrId': 'ocr-p10-001',
          'confidence': 0.93,
          'isSimulated': false,
          'extractedData': <String, dynamic>{
            'providerName': SyntheticData.healthProvider,
            'policyNumber': SyntheticData.healthPolicyNumber,
            'coverageDetails': 'Outpatient & Inpatient Medical Coverage',
          },
        };
        harness.queueCameraImage(
          bytes: SyntheticData.validPngBytes(),
          filename: 'p10_valid_front.png',
        );

        await scrollAndTap(tester, harness, find.text('Start Scan'));
        expect(find.text('Continue'), findsOneWidget);
        await scrollAndTap(tester, harness, find.text('Continue'));
        await harness.pumpFrames(tester, count: 8);

        expect(
          harness.fakeBackend.storedPolicies,
          isEmpty,
          reason: 'Genuine OCR prefill must require explicit user confirmation before POST',
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);
        final prefilledProvider = tester.widget<EditableText>(
          find.descendant(
            of: fieldBelowLabel(tester, 'Provider Name'),
            matching: find.byType(EditableText),
          ),
        );
        final prefilledPolicy = tester.widget<EditableText>(
          find.descendant(
            of: fieldBelowLabel(tester, 'Policy'),
            matching: find.byType(EditableText),
          ),
        );
        expect(
          prefilledProvider.controller.text,
          equals(SyntheticData.healthProvider),
          reason: 'DTO providerName must prefill on InsuranceManualReviewPage',
        );
        expect(
          prefilledPolicy.controller.text,
          equals(SyntheticData.healthPolicyNumber),
          reason: 'DTO policyNumber must prefill on InsuranceManualReviewPage',
        );

        final dropdown = find.descendant(
          of: find.byType(InsuranceManualReviewPage),
          matching: find.byType(DropdownButtonFormField<String>),
        );
        expect(dropdown, findsOneWidget);
        await scrollAndTap(
          tester,
          harness,
          dropdown,
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        await tester.tap(find.text('Health').last);
        await harness.pumpFrames(tester, count: 4);

        final expiryField = fieldBelowLabel(tester, 'Valid Up To');
        await scrollAndTap(
          tester,
          harness,
          expiryField,
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        final okButton = findFirstPresent(<Finder>[
          find.text('OK'),
          find.text('SAVE'),
        ]);
        expect(okButton, findsOneWidget, reason: 'Expected Material DatePickerDialog');
        await tester.tap(okButton);
        await harness.pumpFrames(tester, count: 4);

        await scrollAndTap(
          tester,
          harness,
          find.descendant(
            of: find.byType(InsuranceManualReviewPage),
            matching: find.text('Save Insurance'),
          ).last,
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        await harness.pumpFrames(tester, count: 8);

        expect(harness.fakeBackend.storedPolicies, hasLength(1));
        final saved = harness.fakeBackend.storedPolicies.single;
        expect(saved['providerName'], equals(SyntheticData.healthProvider));
        expect(saved['policyNumber'], equals(SyntheticData.healthPolicyNumber));
        expect(saved['insuranceType'], equals('Health'));
        expect(saved['expiryDate']?.toString(), isNotEmpty);
        expect(saved['verificationStatus'], equals('PENDING'));
        expect(saved['isVerified'], isNot(true));
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // P11: F8 + F10 + QR Separation (Disclosure Redaction, Dismissed, & Privacy)
    // -------------------------------------------------------------------------
    testWidgets(
      'P11 (F8+F10+QR): Minimal disclosure omits unselected fields, dismissed share avoids false success, QR share stays separate, clearSession wipes state',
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

        final cardShareTrigger = findFirstPresent(<Finder>[
          find.text('Share Card'),
          find.text('Share'),
          find.byIcon(Icons.share),
          find.byIcon(Icons.share_outlined),
        ]);
        expect(
          cardShareTrigger,
          findsAtLeastNWidgets(1),
          reason: 'Dashboard virtual card must expose per-card Share action',
        );
        await scrollAndTap(tester, harness, cardShareTrigger.first);

        final modal = findActiveModalOverlay();
        expect(
          modal,
          isNotNull,
          reason: 'Minimal disclosure requires modal sheet/dialog',
        );
        expect(
          const InsuranceShareSelection().includeGroupNumber,
          isFalse,
          reason: 'Contract default includeGroupNumber must be false',
        );
        final groupToggle = find.descendant(
          of: modal!,
          matching: find.textContaining('Group'),
        );
        await ensureDisclosureToggleState(
          tester,
          harness,
          modal,
          groupToggle,
          desired: false,
          labelName: 'Group',
        );

        final policyNumberToggle = find.descendant(
          of: modal,
          matching: find.textContaining('Policy Number'),
        );
        final policyInitial = inspectDisclosureToggle(
          tester,
          modal,
          policyNumberToggle,
        );
        expect(
          policyInitial.checked,
          isTrue,
          reason: 'Policy Number disclosure option starts checked by default',
        );
        await ensureDisclosureToggleState(
          tester,
          harness,
          modal,
          policyNumberToggle,
          desired: false,
          labelName: 'Policy Number',
        );
        // Verify Group remains unchecked after toggling Policy Number
        expect(
          inspectDisclosureToggle(tester, modal, groupToggle).checked,
          isFalse,
        );

        final confirmShare = findFirstPresentInScope(modal, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        await tester.ensureVisible(confirmShare.last);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(confirmShare.last);
        await harness.pumpFrames(tester, count: 8);

        expect(harness.capturedShares, hasLength(1));
        final redactedShare = harness.capturedShares.first;
        expect(
          redactedShare.text ?? '',
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
        );
        expect(
          redactedShare.text ?? '',
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );
        expect(
          redactedShare.subject ?? '',
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
        );
        expect(
          redactedShare.subject ?? '',
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );
        final redactedPayload = <String>[
          redactedShare.text ?? '',
          redactedShare.subject ?? '',
          redactedShare.title ?? '',
          ...redactedShare.fileBytesByPath.values
              .map((b) => utf8.decode(b, allowMalformed: true)),
        ].join('\n');
        expect(
          redactedPayload,
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
        );
        expect(redactedPayload, isNot(contains(SyntheticData.healthPolicyNumber)));
        expectZeroLeakedTokensOrPrivateUrls(redactedShare);

        // Dismissed share must not claim false success
        harness.nextShareStatus = ShareResultStatus.dismissed;
        await scrollAndTap(tester, harness, cardShareTrigger.first);
        final modal2 = findActiveModalOverlay();
        expect(
          modal2,
          isNotNull,
          reason: 'Re-tapping card Share must open disclosure modal',
        );
        final confirm2 = findFirstPresentInScope(modal2!, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        expect(
          confirm2,
          findsAtLeastNWidgets(1),
          reason: 'Disclosure modal must expose Share confirmation button',
        );
        await tester.ensureVisible(confirm2.last);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(confirm2.last);
        await harness.pumpFrames(tester, count: 8);
        expect(
          harness.capturedShares,
          hasLength(2),
          reason: 'Dismissed share must record a 2nd SharePlus invocation',
        );
        expect(
          harness.collectVisibleStrings(tester).join('\n'),
          isNot(contains('Shared successfully')),
        );

        // Digital Health ID QR share remains separate
        harness.nextShareStatus = ShareResultStatus.success;
        await scrollAndTap(tester, harness, find.text('Share Digital ID'));
        await scrollAndTap(tester, harness, find.text('Share QR'));
        final qrOption = find.byKey(const Key('share_qr_image_option'));
        expect(qrOption, findsOneWidget);
        await tester.tap(qrOption);
        await tester.pump();
        for (var i = 0; i < 10 && harness.capturedShares.length < 3; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await harness.pumpFrames(tester, count: 4);

        expect(
          harness.capturedShares,
          hasLength(3),
          reason: 'QR share must record a 3rd SharePlus invocation',
        );
        final qrShare = harness.capturedShares.last;
        expect(qrShare.paths.single, contains('careid_qr_'));
        expectQrShareIsolatedFromInsurance(
          tester,
          qrShare,
          forbiddenPolicyNumber: SyntheticData.healthPolicyNumber,
          forbiddenProviderName: SyntheticData.healthProvider,
          forbiddenGroupNumber: SyntheticData.healthPolicy.groupNumber,
        );

        // Logout / clearSession wipes repository and blocks API calls
        await SessionManager.instance.clearSession();
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
        final unauthRes = await InsuranceService.instance.getPolicies();
        expect(unauthRes.isSuccess, isFalse);
        expect(unauthRes.statusCode, equals(401));

        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );
  });

  group('E2E-M4 Tier 3 — Live Backend API Pairwise Integration (P7b, P8a, P3)',
      () {
    late E2eApiClient api;
    late E2eAuthenticatedSession sessionA;
    late E2eAuthenticatedSession sessionB;

    setUpAll(() async {
      api = E2eApiClient();
      expect(
        await api.isBackendReachable(),
        isTrue,
        reason:
            'Local integration backend http://localhost:3001/api/v1 must be reachable',
      );
      sessionA = await api.authenticateSyntheticPatient(SyntheticData.patientA);
      sessionB = await api.authenticateSyntheticPatient(SyntheticData.patientB);
    });

    tearDown(() async {
      await api.cleanupTracked(sessionA.accessToken);
      await api.cleanupTracked(sessionB.accessToken);
    });

    tearDownAll(() {
      api.close();
    });

    test(
      'P7b (F4+F9 Live API): PDF attachment upload -> policy hydration -> download parity & cross-patient attachmentId 403',
      () async {
        final pdfBytes = SyntheticData.validPdfBytes(label: 'P7 Live PDF');
        final uploadRes = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: pdfBytes,
          filename: 'p7_live_card.pdf',
          mimeType: 'application/pdf',
          category: 'INSURANCE_DOCUMENT',
        );
        expect(uploadRes.statusCode, equals(201));
        final attId = uploadRes.dataMap?['id']?.toString() ?? '';
        final storageUrl = uploadRes.dataMap?['storageUrl']?.toString() ?? '';
        expect(attId, isNotEmpty);

        final createRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.visionPolicy.toBackendPayload(
            attachmentId: attId,
            documentUrl: storageUrl,
            documentName: 'p7_live_card.pdf',
            documentMimeType: 'application/pdf',
          ),
        );
        expect(createRes.statusCode, equals(201));
        final policyId = createRes.dataMap?['id']?.toString() ?? '';
        expect(createRes.dataMap?['attachmentId'], equals(attId));
        expect(createRes.dataMap?['documentMimeType'], equals('application/pdf'));

        final cardsRes = await api.listPatientInsuranceCards(
          sessionA.accessToken,
          'me',
        );
        final matchedCard = (cardsRes.dataList ?? <Map<String, dynamic>>[])
            .firstWhere((c) => c['id'] == policyId);
        expect(matchedCard['attachmentId'], equals(attId));

        final downloadRes = await api.downloadAttachmentFile(
          sessionA.accessToken,
          storageUrl,
        );
        expect(downloadRes.statusCode, equals(200));
        expect(downloadRes.bodyBytes, equals(pdfBytes));

        // Patient B cannot link Patient A's attachmentId
        final crossLink = await api.createPolicy(
          sessionB.accessToken,
          SyntheticData.otherPolicy.toBackendPayload(
            attachmentId: attId,
            documentUrl: storageUrl,
            documentName: 'p7_live_card.pdf',
            documentMimeType: 'application/pdf',
          ),
        );
        expect(crossLink.statusCode, equals(403));
      },
    );

    test(
      'P8a (F5+F6+F9 Live API): Create 3 policies without 409, delete 1, and verify /policies & /insurance-cards parity',
      () async {
        final r1 = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.dentalPolicy.toBackendPayload(),
        );
        final r2 = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.visionPolicy.toBackendPayload(),
        );
        final r3 = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(r1.statusCode, equals(201));
        expect(r2.statusCode, equals(201));
        expect(r3.statusCode, equals(201));

        final visionId = r2.dataMap!['id'].toString();
        final del = await api.deletePolicy(sessionA.accessToken, visionId);
        expect(del.statusCode, equals(200));

        final policiesAfter = await api.listPolicies(sessionA.accessToken);
        final cardsAfter = await api.listPatientInsuranceCards(
          sessionA.accessToken,
          sessionA.patientProfileId,
        );
        final pIds = (policiesAfter.dataList ?? <Map<String, dynamic>>[])
            .map((e) => e['id'])
            .toSet();
        final cIds = (cardsAfter.dataList ?? <Map<String, dynamic>>[])
            .map((e) => e['id'])
            .toSet();
        expect(pIds, isNot(contains(visionId)));
        expect(cIds, isNot(contains(visionId)));
        expect(
          pIds,
          containsAll(<Object?>[r1.dataMap!['id'], r3.dataMap!['id']]),
        );
        expect(cIds, equals(pIds));
      },
    );

    test(
      'P3 (F9+F10 Live API): Multi-policy & attachment persistence across fresh login + cross-patient 403 IDOR + DELETE parity',
      () async {
        final pngBytes = SyntheticData.validPngBytes();
        final uploadRes = await api.uploadAttachment(
          sessionA.accessToken,
          bytes: pngBytes,
          filename: 'p3_live_card.png',
          mimeType: 'image/png',
          category: 'INSURANCE_DOCUMENT',
        );
        expect(
          uploadRes.statusCode,
          equals(201),
          reason: 'Upload failed (${uploadRes.statusCode}): ${uploadRes.rawBody}',
        );
        final attachmentId = uploadRes.dataMap?['id']?.toString() ?? '';
        final storageUrl = uploadRes.dataMap?['storageUrl']?.toString() ?? '';
        expect(attachmentId, isNotEmpty);
        expect(storageUrl, isNotEmpty);

        final cardCreateRes = await api.createPatientInsuranceCard(
          sessionA.accessToken,
          'me',
          SyntheticData.dentalPolicy.toBackendPayload(
            attachmentId: attachmentId,
            documentUrl: storageUrl,
            documentName: 'p3_live_card.png',
            documentMimeType: 'image/png',
          ),
        );
        expect(
          cardCreateRes.statusCode,
          equals(201),
          reason: 'Card create failed: ${cardCreateRes.rawBody}',
        );
        final id1 = cardCreateRes.dataMap?['id']?.toString() ?? '';
        expect(id1, isNotEmpty);

        final policyCreateRes = await api.createPolicy(
          sessionA.accessToken,
          SyntheticData.healthPolicy.toBackendPayload(),
        );
        expect(
          policyCreateRes.statusCode,
          equals(201),
          reason: 'Policy create failed: ${policyCreateRes.rawBody}',
        );
        final id2 = policyCreateRes.dataMap?['id']?.toString() ?? '';
        expect(id2, isNotEmpty);

        await api.logout(
          sessionA.accessToken,
          refreshToken: sessionA.refreshToken,
        );
        sessionA = await api.authenticateSyntheticPatient(
          SyntheticData.patientA,
        );

        final listPolicies = await api.listPolicies(sessionA.accessToken);
        final listCards = await api.listPatientInsuranceCards(
          sessionA.accessToken,
          sessionA.patientProfileId,
        );
        expect(listPolicies.statusCode, equals(200));
        expect(listCards.statusCode, equals(200));

        final policyIds = (listPolicies.dataList ?? <Map<String, dynamic>>[])
            .map((e) => e['id']?.toString())
            .toSet();
        final cardIds = (listCards.dataList ?? <Map<String, dynamic>>[])
            .map((e) => e['id']?.toString())
            .toSet();
        expect(policyIds, containsAll(<String>[id1, id2]));
        expect(cardIds, containsAll(<String>[id1, id2]));

        final getCreated = await api.getPolicy(sessionA.accessToken, id1);
        expect(getCreated.statusCode, equals(200));
        expect(getCreated.dataMap?['verificationStatus'], equals('PENDING'));
        expect(getCreated.dataMap?['isVerified'], isNot(true));

        final downloadA = await api.downloadAttachmentFile(
          sessionA.accessToken,
          storageUrl,
        );
        expect(downloadA.statusCode, equals(200));
        expect(downloadA.bodyBytes, equals(pngBytes));

        // Cross-patient 403 IDOR enforcement
        final idorCards = await api.listPatientInsuranceCards(
          sessionB.accessToken,
          sessionA.patientProfileId,
        );
        expect(idorCards.statusCode, equals(403));

        final idorPolicy = await api.getPolicy(sessionB.accessToken, id1);
        expect(idorPolicy.statusCode, equals(403));

        final idorCard = await api.getInsuranceCard(sessionB.accessToken, id1);
        expect(idorCard.statusCode, equals(403));

        final idorDownload = await api.downloadAttachmentFile(
          sessionB.accessToken,
          storageUrl,
        );
        expect(idorDownload.statusCode, equals(403));

        // Delete one via DELETE /insurance/policies/:id and verify parity
        final delRes = await api.deletePolicy(sessionA.accessToken, id1);
        expect(delRes.statusCode, equals(200));

        final afterPolicies = await api.listPolicies(sessionA.accessToken);
        final afterCards = await api.listPatientInsuranceCards(
          sessionA.accessToken,
          'me',
        );
        expect(
          (afterPolicies.dataList ?? <Map<String, dynamic>>[])
              .map((e) => e['id']),
          isNot(contains(id1)),
        );
        expect(
          (afterCards.dataList ?? <Map<String, dynamic>>[])
              .map((e) => e['id']),
          isNot(contains(id1)),
        );
      },
    );
  });
}
