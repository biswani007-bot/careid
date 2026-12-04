import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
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

  /// Extracts readable text from a generated PDF, decompressing any
  /// FlateDecode (`zlib`) `stream ... endstream` payloads (with `\r\n` or `\n`
  /// delimiters) while safely preserving uncompressed streams, and joining
  /// per-word PDF literal tokens `(...)` so multi-word fields are searchable.
  String extractSearchablePdfText(Uint8List pdfBytes) {
    final rawLatin1 = latin1.decode(pdfBytes);
    final chunks = <String>[
      rawLatin1,
      utf8.decode(pdfBytes, allowMalformed: true),
    ];
    final streamStartPattern = RegExp(r'(?:^|[\r\n\s>])stream(\r\n|\n)');
    final literalChunks = <String>[];

    var searchFrom = 0;
    while (searchFrom < rawLatin1.length) {
      final matches = streamStartPattern.allMatches(rawLatin1, searchFrom);
      if (matches.isEmpty) break;
      final startMatch = matches.first;

      final contentStart = startMatch.end;
      final endIndex = rawLatin1.indexOf('endstream', contentStart);
      if (endIndex < 0) break;

      var contentEnd = endIndex;
      if (contentEnd >= contentStart + 2 &&
          pdfBytes[contentEnd - 2] == 0x0D &&
          pdfBytes[contentEnd - 1] == 0x0A) {
        contentEnd -= 2;
      } else if (contentEnd >= contentStart + 1 &&
          (pdfBytes[contentEnd - 1] == 0x0A ||
              pdfBytes[contentEnd - 1] == 0x0D)) {
        contentEnd -= 1;
      }

      final streamSlice = pdfBytes.sublist(contentStart, contentEnd);
      List<int> decodedBytes;
      var wasDecompressed = false;
      try {
        decodedBytes = zlib.decode(streamSlice);
        wasDecompressed = true;
      } catch (_) {
        try {
          decodedBytes = zlib.decode(pdfBytes.sublist(contentStart, endIndex));
          wasDecompressed = true;
        } catch (_) {
          decodedBytes = streamSlice;
        }
      }

      final decodedLatin1 = latin1.decode(decodedBytes);
      chunks.add(decodedLatin1);
      chunks.add(utf8.decode(decodedBytes, allowMalformed: true));

      if (wasDecompressed ||
          decodedLatin1.contains('Tj') ||
          decodedLatin1.contains('TJ')) {
        final buf = StringBuffer();
        var i = 0;
        while (i < decodedLatin1.length) {
          if (decodedLatin1[i] == '(') {
            i++;
            final token = StringBuffer();
            var depth = 1;
            while (i < decodedLatin1.length && depth > 0) {
              final ch = decodedLatin1[i];
              if (ch == r'\' && i + 1 < decodedLatin1.length) {
                final next = decodedLatin1[i + 1];
                if (next == 'n') {
                  token.write('\n');
                } else if (next == 'r') {
                  token.write('\r');
                } else if (next == 't') {
                  token.write('\t');
                } else {
                  token.write(next);
                }
                i += 2;
              } else if (ch == '(') {
                depth++;
                token.write(ch);
                i++;
              } else if (ch == ')') {
                depth--;
                if (depth > 0) token.write(ch);
                i++;
              } else {
                token.write(ch);
                i++;
              }
            }
            final s = token.toString().trim();
            if (s.isNotEmpty) {
              if (buf.isNotEmpty) buf.write(' ');
              buf.write(s);
            }
          } else {
            i++;
          }
        }
        if (buf.isNotEmpty) {
          literalChunks.add(buf.toString());
        }
      }

      searchFrom = endIndex + 'endstream'.length;
    }

    if (literalChunks.isNotEmpty) {
      chunks.add(literalChunks.join(' '));
    }
    return chunks.join('\n');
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

  group('E2E-M4 Tier 4 — Real-World End-to-End Scenarios (S1–S6)', () {
    // -------------------------------------------------------------------------
    // S1: First-Time Manual Insurance Onboarding -> Card -> Details -> Share
    // -------------------------------------------------------------------------
    testWidgets(
      'S1: Uninsured patient manual onboarding -> virtual card -> exact Details -> Share PNG on Redmi 8A',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        expect(find.text('No Insurance Added Yet'), findsOneWidget);
        await scrollAndTap(tester, harness, find.text('Add Insurance Card'));

        expect(find.byType(AddInsuranceSelectMethodPage), findsOneWidget);
        expect(find.text('Capture using Camera'), findsOneWidget);
        expect(find.text('Upload from Gallery'), findsOneWidget);
        expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));

        await scrollAndTap(
          tester,
          harness,
          find.text('Enter Details Manually').last,
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.healthPolicy,
        );

        expect(harness.fakeBackend.storedPolicies, hasLength(1));
        final created = harness.fakeBackend.storedPolicies.single;
        expect(created['verificationStatus'], equals('PENDING'));
        expect(created['isVerified'], isNot(true));

        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        final dashText = pageVisibleText<InsuranceDashboardPage>(tester);
        expect(dashText, contains(SyntheticData.healthProvider));
        expect(dashText, contains('Health'));
        expect(dashText, contains(maskSuffix(SyntheticData.healthPolicyNumber)));
        expect(
          dashText,
          isNot(contains(SyntheticData.healthPolicyNumber)),
          reason: 'Dashboard virtual card must mask policy number',
        );
        final dashLower = dashText.toLowerCase();
        expect(
          dashLower.contains('pending') ||
              dashLower.contains('self-reported') ||
              dashLower.contains('unverified') ||
              dashLower.contains('not verified') ||
              dashLower.contains('active'),
          isTrue,
          reason:
              'Manually entered card must show accurate non-verified / PENDING / ACTIVE status',
        );
        expect(
          dashLower,
          isNot(contains('verified provider')),
          reason: 'Manually entered PENDING card must never claim verified provider',
        );
        expect(
          dashLower,
          isNot(contains('insurer-verified')),
          reason: 'Manually entered PENDING card must never claim insurer-verified',
        );
        expect(
          RegExp(r'(?<!un)(?<!not )\bverified\b').hasMatch(dashLower),
          isFalse,
          reason: 'Manually entered PENDING card must never display standalone Verified claim',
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
        expect(detailsText, contains('Health'));
        expect(detailsText, isNot(contains('Verified Provider')));

        final shareBtn = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollAndTap(tester, harness, shareBtn);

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
        final pngBytes = share.fileBytesByPath[share.paths.first]!;
        expect(
          pngBytes.sublist(0, 8),
          equals(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
        );
        final codec = await ui.instantiateImageCodec(pngBytes);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, greaterThan(0));
        expectZeroLeakedTokensOrPrivateUrls(share);

        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // S2: Camera Front & Back Capture -> OCR-Off 503 Fallback -> Manual Review -> Share PDF
    // -------------------------------------------------------------------------
    testWidgets(
      'S2: Camera front/back capture with Retake -> OCR 503 fallback -> manual review -> save & share redacted PDF',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.fakeBackend.ocrServiceAvailable = false;

        harness.queueCameraImage(
          bytes: SyntheticData.validJpegBytes(),
          filename: 's2_front.jpg',
        );
        harness.queueCameraImage(
          bytes: SyntheticData.validPngBytes(r: 0x15),
          filename: 's2_back_blurry.png',
        );
        harness.queueCameraImage(
          bytes: SyntheticData.validPngBytes(r: 0x44),
          filename: 's2_back_sharp.png',
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        await scrollAndTap(tester, harness, find.text('Add Insurance Card'));
        await scrollAndTap(tester, harness, find.text('Start Scan'));

        expect(harness.imagePickerCalls, hasLength(1));
        expect(
          harness.imagePickerCalls.single.source,
          equals(ImageSource.camera),
        );
        expect(
          find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
          findsAtLeastNWidgets(1),
        );

        final backTrigger = findFirstPresent(<Finder>[
          find.textContaining('Capture Back'),
          find.textContaining('Add Back'),
          find.textContaining('Back'),
        ]);
        expect(
          backTrigger,
          findsWidgets,
          reason: 'Camera flow must support front and back card capture',
        );
        await scrollAndTap(tester, harness, backTrigger.first);
        expect(harness.imagePickerCalls, hasLength(2));

        expect(find.text('Retake'), findsOneWidget);
        await scrollAndTap(tester, harness, find.text('Retake'));
        expect(harness.imagePickerCalls, hasLength(3));

        await scrollAndTap(tester, harness, find.text('Continue'));
        await harness.pumpFrames(tester, count: 6);

        final ocrText = harness.collectVisibleStrings(tester).join('\n').toLowerCase();
        expect(ocrText, isNot(contains('ai extraction complete')));
        expect(ocrText, isNot(contains('high confidence')));
        expect(ocrText, isNot(contains('successfully verified')));
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.dentalPolicy,
        );

        expect(harness.fakeBackend.storedPolicies, hasLength(1));
        final saved = harness.fakeBackend.storedPolicies.single;
        expect(saved['attachmentId'], isNotNull);
        expect(saved['documentUrl'], isNotNull);
        expect(saved['backAttachmentId'], isNotNull);
        expect(saved['backDocumentUrl'], isNotNull);

        await scrollAndTap(
          tester,
          harness,
          find.text(SyntheticData.dentalProvider),
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);

        final shareBtn = findFirstPresent(<Finder>[
          find.text('Share Policy'),
          find.text('Share'),
        ]);
        await scrollAndTap(tester, harness, shareBtn);

        final modal = findActiveModalOverlay();
        expect(modal, isNotNull);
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

        final pdfOption = find.descendant(
          of: modal,
          matching: find.textContaining('PDF'),
        );
        expect(pdfOption, findsAtLeastNWidgets(1));
        await tester.ensureVisible(pdfOption.first);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(pdfOption.first);
        await harness.pumpFrames(tester, count: 4);

        final confirm = findFirstPresentInScope(modal, <Finder>[
          find.text('Share Now'),
          find.text('Share Card'),
          find.text('Share'),
        ]);
        await tester.ensureVisible(confirm.last);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(confirm.last);
        await harness.pumpFrames(tester, count: 8);

        expect(harness.capturedShares, hasLength(1));
        final share = harness.capturedShares.single;
        expect(share.mimeTypes, contains('application/pdf'));
        final pdfBytes = share.fileBytesByPath[share.paths.first]!;
        final header = ascii.decode(pdfBytes.sublist(0, 8), allowInvalid: true);
        final tail = ascii.decode(
          pdfBytes.sublist(pdfBytes.length - 16),
          allowInvalid: true,
        );
        expect(header, startsWith('%PDF-1.'));
        expect(tail.trim(), endsWith('%%EOF'));

        final pdfStreamText = extractSearchablePdfText(pdfBytes);
        expect(
          pdfStreamText,
          contains(SyntheticData.dentalProvider),
          reason:
              'Decompressed FlateDecode PDF stream must contain disclosed provider name',
        );
        expect(
          pdfStreamText,
          isNot(contains(SyntheticData.dentalPolicy.groupNumber!)),
          reason:
              'Decompressed FlateDecode PDF stream must omit unselected Group Number',
        );

        expect(
          share.text ?? '',
          isNot(contains(SyntheticData.dentalPolicy.groupNumber!)),
        );
        expect(
          share.subject ?? '',
          isNot(contains(SyntheticData.dentalPolicy.groupNumber!)),
        );
        expect(
          share.subject ?? '',
          isNot(contains(SyntheticData.dentalPolicyNumber)),
        );
        expect(
          share.title ?? '',
          isNot(contains(SyntheticData.dentalPolicy.groupNumber!)),
        );
        final combined = <String>[
          share.text ?? '',
          share.subject ?? '',
          share.title ?? '',
          pdfStreamText,
        ].join('\n');
        expect(
          combined,
          isNot(contains(SyntheticData.dentalPolicy.groupNumber!)),
        );
        expectZeroLeakedTokensOrPrivateUrls(share);

        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // S3: Multi-Card Portfolio via Gallery PDF Upload & Secondary-Before-Primary Ordering
    // -------------------------------------------------------------------------
    testWidgets(
      'S3: Secondary card at index 0 -> Gallery PDF Remove/Re-pick -> Primary Health card -> exact per-card Details',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();
        harness.fakeBackend.ocrServiceAvailable = false;

        // Seed secondary Dental card at index 0
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy, // isPrimary: false
        );

        harness.queueFilePickerDocument(
          bytes: SyntheticData.validPdfBytes(label: 'Initial Unwanted'),
          filename: 's3_initial_pick.pdf',
        );
        harness.queueFilePickerDocument(
          bytes: SyntheticData.validPdfBytes(label: 'Final Health PDF'),
          filename: 's3_final_health.pdf',
        );

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
        expect(
          pageVisibleText<InsuranceDashboardPage>(tester)
              .toLowerCase()
              .contains('primary'),
          isFalse,
          reason: 'Must not assume index-0 secondary Dental card is primary',
        );

        await scrollAndTap(tester, harness, find.text('Add Insurance'));
        await scrollAndTap(tester, harness, find.text('Browse Files'));
        expect(find.textContaining('s3_initial_pick.pdf'), findsWidgets);
        expect(find.text('Remove'), findsOneWidget);

        await scrollAndTap(tester, harness, find.text('Remove'));
        expect(find.textContaining('s3_initial_pick.pdf'), findsNothing);

        await scrollAndTap(tester, harness, find.text('Browse Files'));
        expect(find.textContaining('s3_final_health.pdf'), findsWidgets);
        await scrollAndTap(tester, harness, find.text('Continue'));
        await harness.pumpFrames(tester, count: 6);

        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.healthPolicy, // isPrimary: true
        );

        expect(find.byType(InsuranceDashboardPage), findsOneWidget);
        final dentalFinder = find.text(SyntheticData.dentalProvider);
        final healthFinder = find.text(SyntheticData.healthProvider);
        expect(dentalFinder, findsOneWidget);
        expect(healthFinder, findsOneWidget);

        final dashLines = pageVisibleText<InsuranceDashboardPage>(tester)
            .split('\n')
            .where((line) => line.toLowerCase().contains('primary'))
            .toList();
        expect(dashLines, hasLength(1));

        final dentalTop = tester.getTopLeft(dentalFinder).dy;
        final healthTop = tester.getTopLeft(healthFinder).dy;
        final primaryDy =
            tester.getTopLeft(find.text(dashLines.single, findRichText: true).first).dy;
        expect(
          (primaryDy - healthTop).abs(),
          lessThan((primaryDy - dentalTop).abs()),
          reason: 'Single Primary badge must sit on Health card, not index-0 Dental',
        );

        // Open Dental card Details -> must show Dental only
        await scrollAndTap(tester, harness, dentalFinder);
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        final dentalDetails = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(dentalDetails, contains(SyntheticData.dentalProvider));
        expect(dentalDetails, contains(SyntheticData.dentalPolicyNumber));
        expect(dentalDetails, isNot(contains(SyntheticData.healthProvider)));

        // Navigate back -> open Health card Details -> must show Health + PDF attachment
        await tester.binding.handlePopRoute();
        await harness.pumpFrames(tester, count: 6);
        expect(find.byType(InsuranceDashboardPage), findsOneWidget);

        await scrollAndTap(
          tester,
          harness,
          find.text(SyntheticData.healthProvider),
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);
        final healthDetails = pageVisibleText<InsuranceCardDetailsPage>(tester);
        expect(healthDetails, contains(SyntheticData.healthProvider));
        expect(healthDetails, contains(SyntheticData.healthPolicyNumber));
        expect(
          healthDetails.contains('s3_final_health.pdf') ||
              healthDetails.toUpperCase().contains('PDF'),
          isTrue,
          reason: 'Health Details must display uploaded PDF preview indicator',
        );
        expect(tester.takeException(), isNull);

        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // S4: Cold App Restart Persistence & Cross-Patient Account Switch Isolation
    // -------------------------------------------------------------------------
    testWidgets(
      'S4a (UI): Cold restart reloads Patient A policies without SharedPreferences; logout/switch to Patient B wipes state',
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

        await harness.pumpRoute(
          tester,
          initialRoute: AppRoutes.insuranceManualReview,
          settleFrames: 8,
        );
        await fillAndSubmitManualForm(
          tester,
          harness,
          spec: SyntheticData.healthPolicy,
        );
        harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: SyntheticData.dentalPolicy,
        );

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
        expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
        expect(
          harness.secureStorage.keys,
          everyElement(startsWith('careid_')),
        );
        expect(
          harness.secureStorage.values.join('\n'),
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );

        // Logout & verify repository wiped
        await SessionManager.instance.clearSession();
        expect(SessionManager.instance.isAuthenticated, isFalse);
        expect(harness.secureStorage, isEmpty);
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
        expect(MockInsuranceRepository.instance.primaryPolicy, isNull);

        // Log in as Patient B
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

        expect(find.text('No Insurance Added Yet'), findsOneWidget);
        expect(find.text(SyntheticData.healthProvider), findsNothing);
        expect(find.text(SyntheticData.dentalProvider), findsNothing);
        expect(spCalls, isEmpty);

        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    test(
      'S4b (Live API): Backend persistence across fresh OTP login and strict 403 cross-patient IDOR isolation',
      () async {
        final api = E2eApiClient();
        expect(
          await api.isBackendReachable(),
          isTrue,
          reason: 'Local integration backend http://localhost:3001/api/v1 must be reachable',
        );

        final sessionA = await api.authenticateSyntheticPatient(
          SyntheticData.patientA,
        );
        final sessionB = await api.authenticateSyntheticPatient(
          SyntheticData.patientB,
        );

        try {
          final uploadRes = await api.uploadAttachment(
            sessionA.accessToken,
            bytes: SyntheticData.validPngBytes(),
            filename: 's4_patient_a.png',
            mimeType: 'image/png',
            category: 'INSURANCE_DOCUMENT',
          );
          expect(uploadRes.statusCode, equals(201));
          final attId = uploadRes.dataMap?['id']?.toString() ?? '';
          final storageUrl = uploadRes.dataMap?['storageUrl']?.toString() ?? '';

          final createRes = await api.createPolicy(
            sessionA.accessToken,
            SyntheticData.healthPolicy.toBackendPayload(
              attachmentId: attId,
              documentUrl: storageUrl,
              documentName: 's4_patient_a.png',
              documentMimeType: 'image/png',
            ),
          );
          expect(createRes.statusCode, equals(201));
          final policyId = createRes.dataMap?['id']?.toString() ?? '';
          expect(policyId, isNotEmpty);

          await api.logout(
            sessionA.accessToken,
            refreshToken: sessionA.refreshToken,
          );
          final freshA = await api.authenticateSyntheticPatient(
            SyntheticData.patientA,
          );

          final policiesA = await api.listPolicies(freshA.accessToken);
          expect(policiesA.statusCode, equals(200));
          expect(
            (policiesA.dataList ?? <Map<String, dynamic>>[])
                .map((e) => e['id']),
            contains(policyId),
          );

          final cardsA = await api.listPatientInsuranceCards(
            freshA.accessToken,
            freshA.patientProfileId,
          );
          expect(cardsA.statusCode, equals(200));
          expect(
            (cardsA.dataList ?? <Map<String, dynamic>>[]).map((e) => e['id']),
            contains(policyId),
          );

          // Patient B sees zero Patient A policies and gets 403 on direct access
          final policiesB = await api.listPolicies(sessionB.accessToken);
          expect(policiesB.statusCode, equals(200));
          expect(
            (policiesB.dataList ?? <Map<String, dynamic>>[])
                .map((e) => e['id']),
            isNot(contains(policyId)),
          );

          expect(
            (await api.listPatientInsuranceCards(
              sessionB.accessToken,
              freshA.patientProfileId,
            ))
                .statusCode,
            equals(403),
          );
          expect(
            (await api.getPolicy(sessionB.accessToken, policyId)).statusCode,
            equals(403),
          );
          expect(
            (await api.getInsuranceCard(sessionB.accessToken, policyId))
                .statusCode,
            equals(403),
          );
          expect(
            (await api.downloadAttachmentFile(
              sessionB.accessToken,
              storageUrl,
            ))
                .statusCode,
            equals(403),
          );

          await api.cleanupTracked(freshA.accessToken);
        } finally {
          await api.cleanupTracked(sessionA.accessToken);
          api.close();
        }
      },
    );

    // -------------------------------------------------------------------------
    // S5: Edit Existing Policy & Validation Recovery on 360x760
    // -------------------------------------------------------------------------
    testWidgets(
      'S5: Edit existing policy -> validation blocks invalid submit -> Cancel preserves -> valid PUT updates Details & Dashboard',
      (WidgetTester tester) async {
        final harness = E2eAppHarness();
        await harness.install(tester: tester);
        await harness.seedAuthenticatedSession();

        const expiredVisionSpec = SyntheticPolicySpec(
          providerName: SyntheticData.visionProvider,
          policyNumber: SyntheticData.visionPolicyNumber,
          insuranceType: 'Vision',
          expiryDate: SyntheticData.pastExpiryIso,
          isPrimary: false,
          groupNumber: 'GRP-NSV-703',
        );
        final seeded = harness.fakeBackend.seedPolicyForPatient(
          patientId: FakeCareIdBackend.patientAProfileId,
          spec: expiredVisionSpec,
        );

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
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );

        await scrollAndTap(
          tester,
          harness,
          find.text(SyntheticData.visionProvider),
        );
        expect(find.byType(InsuranceCardDetailsPage), findsOneWidget);

        await scrollAndTap(
          tester,
          harness,
          findFirstPresent(<Finder>[
            find.text('Edit Details'),
            find.text('Edit'),
          ]),
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        final prefilled = pageVisibleText<InsuranceManualReviewPage>(tester);
        expect(prefilled, contains(SyntheticData.visionProvider));
        expect(prefilled, contains(SyntheticData.visionPolicyNumber));
        expect(prefilled, contains(SyntheticData.pastExpiryIso));

        // 1. Clear required Provider Name -> Save blocked, 0 PUT requests
        await tester.enterText(fieldBelowLabel(tester, 'Provider Name'), '');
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

        // 2. Cancel discards edits and pops cleanly back to InsuranceCardDetailsPage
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
        expect(
          harness.fakeBackend.storedPolicies.single['expiryDate'],
          equals(SyntheticData.pastExpiryIso),
        );

        // 3. Re-tap Edit, fix Provider Name while past expiry (2020-01-15) remains -> blocked
        await scrollAndTap(
          tester,
          harness,
          findFirstPresent(<Finder>[
            find.text('Edit Details'),
            find.text('Edit'),
          ]),
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);

        const renamedProvider = 'ClearSight Vision Premier';
        await tester.enterText(
          fieldBelowLabel(tester, 'Provider Name'),
          renamedProvider,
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
        expect(
          putCount,
          equals(0),
          reason:
              'Invalid past expiry date (${SyntheticData.pastExpiryIso}) must block PUT on Save Insurance',
        );
        expect(find.byType(InsuranceManualReviewPage), findsOneWidget);
        expect(
          harness.fakeBackend.storedPolicies.single['providerName'],
          equals(SyntheticData.visionProvider),
        );

        // 4. Recover by selecting valid non-past date via DatePicker -> Save Insurance succeeds
        final expiryField = fieldBelowLabel(tester, 'Valid Up To');
        await scrollAndTap(
          tester,
          harness,
          expiryField,
          scrollableScope: find.byType(InsuranceManualReviewPage),
        );
        final okBtn = findFirstPresent(<Finder>[
          find.text('OK'),
          find.text('SAVE'),
        ]);
        expect(okBtn, findsOneWidget);
        await tester.tap(okBtn);
        await harness.pumpFrames(tester, count: 4);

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
          equals(renamedProvider),
        );
        expect(
          harness.fakeBackend.storedPolicies.single['expiryDate'],
          isNot(equals(SyntheticData.pastExpiryIso)),
        );

        await pumpFreshRoute(
          tester,
          harness,
          initialRoute: AppRoutes.insuranceDashboard,
          settleFrames: 8,
        );
        expect(
          pageVisibleText<InsuranceDashboardPage>(tester),
          contains(renamedProvider),
        );

        await scrollAndTap(tester, harness, find.text(renamedProvider));
        expect(
          pageVisibleText<InsuranceCardDetailsPage>(tester),
          contains(renamedProvider),
        );

        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );

    // -------------------------------------------------------------------------
    // S6: Insurance Card Share vs Separate CareID Digital Health ID Sharing
    // -------------------------------------------------------------------------
    testWidgets(
      'S6: Minimal-disclosure Insurance Card PNG share vs independent CareID Digital Health ID QR share',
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

        // 1. Per-card Insurance Share with minimal disclosure (exclude Group)
        final cardShareTrigger = findFirstPresent(<Finder>[
          find.text('Share Card'),
          find.text('Share'),
          find.byIcon(Icons.share),
          find.byIcon(Icons.share_outlined),
        ]);
        expect(cardShareTrigger, findsAtLeastNWidgets(1));
        await scrollAndTap(tester, harness, cardShareTrigger.first);

        final modal = findActiveModalOverlay();
        expect(
          modal,
          isNotNull,
          reason: 'Insurance card Share must open disclosure/format modal',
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
        await ensureDisclosureToggleState(
          tester,
          harness,
          modal,
          policyNumberToggle,
          desired: false,
          labelName: 'Policy Number',
        );
        expect(
          inspectDisclosureToggle(tester, modal, groupToggle).checked,
          isFalse,
        );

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
        final cardShare = harness.capturedShares[0];
        expect(cardShare.mimeTypes, contains('image/png'));
        final cardPngBytes = cardShare.fileBytesByPath[cardShare.paths.first]!;
        expect(
          cardPngBytes.sublist(0, 8),
          equals(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
        );
        final cardCodec = await ui.instantiateImageCodec(cardPngBytes);
        final cardFrame = await cardCodec.getNextFrame();
        expect(cardFrame.image.width, greaterThan(0));
        expect(
          cardShare.text ?? '',
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
        );
        expect(
          cardShare.text ?? '',
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );
        expect(
          cardShare.subject ?? '',
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
        );
        expect(
          cardShare.subject ?? '',
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );
        expect(
          cardShare.title ?? '',
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
        );
        final cardCombined = <String>[
          cardShare.text ?? '',
          cardShare.subject ?? '',
          cardShare.title ?? '',
          utf8.decode(cardPngBytes, allowMalformed: true),
        ].join('\n');
        expect(
          cardCombined,
          isNot(contains(SyntheticData.healthPolicy.groupNumber!)),
        );
        expect(
          cardCombined,
          isNot(contains(SyntheticData.healthPolicyNumber)),
        );
        expectZeroLeakedTokensOrPrivateUrls(cardShare);

        // 2. Separate CareID Digital Health ID sharing (QrDashboardPage)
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
        final qrShare = harness.capturedShares[1];
        expect(qrShare.mimeTypes, contains('image/png'));
        expect(qrShare.paths.single, contains('careid_qr_'));
        expectQrShareIsolatedFromInsurance(
          tester,
          qrShare,
          forbiddenPolicyNumber: SyntheticData.healthPolicyNumber,
          forbiddenProviderName: SyntheticData.healthProvider,
          forbiddenGroupNumber: SyntheticData.healthPolicy.groupNumber,
        );

        expectNoHardcodedDemoStrings(tester);
        harness.expectNoForbiddenDemoStrings(tester);
        harness.expectNoOverflows();
      },
    );
  });
}
