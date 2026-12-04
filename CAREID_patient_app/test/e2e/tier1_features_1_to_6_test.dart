import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'helpers/e2e_app_harness.dart';
import 'helpers/synthetic_data.dart';

class _RouteRecord {
  final String? name;
  final Object? arguments;

  const _RouteRecord(this.name, this.arguments);
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<_RouteRecord> pushed = <_RouteRecord>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(_RouteRecord(route.settings.name, route.settings.arguments));
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) {
      pushed.add(_RouteRecord(newRoute.settings.name, newRoute.settings.arguments));
    }
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

/// Collects visible [Text] strings on the top active [Scaffold] without double-counting [RichText].
List<String> _visibleTexts(WidgetTester tester) {
  final scaffolds = find.byType(Scaffold);
  final textFinder = scaffolds.evaluate().isNotEmpty
      ? find.descendant(of: scaffolds.last, matching: find.byType(Text))
      : find.byType(Text);
  final result = <String>[];
  for (final element in textFinder.evaluate()) {
    final widget = element.widget as Text;
    if (widget.data != null && widget.data!.isNotEmpty) {
      result.add(widget.data!);
    } else if (widget.textSpan != null) {
      final plain = widget.textSpan!.toPlainText();
      if (plain.isNotEmpty) result.add(plain);
    }
  }
  return result;
}

/// Finds the [TextFormField] visually positioned directly beneath [labelText].
Finder _fieldBelowLabel(WidgetTester tester, String labelText) {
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

Future<void> _scrollAndTap(
  WidgetTester tester,
  E2eAppHarness harness,
  Finder finder,
) async {
  await tester.ensureVisible(finder);
  await harness.pumpFrames(tester, count: 2);
  await tester.tap(finder);
  await harness.pumpFrames(tester, count: 8);
}

Future<void> _fillAndSubmitManualForm(
  WidgetTester tester,
  E2eAppHarness harness, {
  required String providerName,
  required String policyNumber,
  String insuranceType = 'Health',
  String? groupNumber,
  bool setAsPrimary = false,
  bool pickDate = true,
}) async {
  final providerField = _fieldBelowLabel(tester, 'Provider Name');
  await tester.ensureVisible(providerField);
  await tester.enterText(providerField, providerName);
  await harness.pumpFrames(tester, count: 2);

  final policyField = _fieldBelowLabel(tester, 'Policy');
  await tester.ensureVisible(policyField);
  await tester.enterText(policyField, policyNumber);
  await harness.pumpFrames(tester, count: 2);

  if (insuranceType != 'Health') {
    final dropdown = find.byType(DropdownButtonFormField<String>);
    await _scrollAndTap(tester, harness, dropdown);
    final item = find.text(insuranceType).last;
    await tester.tap(item);
    await harness.pumpFrames(tester, count: 4);
  }

  if (pickDate) {
    final expiryField = _fieldBelowLabel(tester, 'Valid Up To');
    await _scrollAndTap(tester, harness, expiryField);
    final okButton = find.text('OK');
    expect(okButton, findsOneWidget, reason: 'Expected Material DatePickerDialog');
    await tester.tap(okButton);
    await harness.pumpFrames(tester, count: 4);
  }

  if (groupNumber != null) {
    final groupField = _fieldBelowLabel(tester, 'Group Number');
    await tester.ensureVisible(groupField);
    await tester.enterText(groupField, groupNumber);
    await harness.pumpFrames(tester, count: 2);
  }

  if (setAsPrimary) {
    final checkbox = find.byType(Checkbox);
    if (checkbox.evaluate().isNotEmpty) {
      await _scrollAndTap(tester, harness, checkbox.first);
    }
  }

  await _scrollAndTap(tester, harness, find.text('Save Insurance'));
  await harness.pumpFrames(tester, count: 8);
}

String _maskSuffix(String policyNumber) {
  final clean = policyNumber.trim();
  if (clean.length <= 4) return clean;
  return clean.substring(clean.length - 4);
}

void main() {
  group('E2E-M2 Tier 1 Core Flows — Features 1 to 6', () {
    // -----------------------------------------------------------------------
    // Feature 1: Third Insurance Registration Option (5 tests)
    // -----------------------------------------------------------------------
    group('Feature 1: Third Insurance Registration Option', () {
      testWidgets(
        'T1-F1-01: AddInsuranceSelectMethodPage renders all 3 registration options visibly on 360x760',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );

          expect(find.text('Capture using Camera'), findsOneWidget);
          expect(find.text('Start Scan'), findsOneWidget);
          expect(find.text('Upload from Gallery'), findsOneWidget);
          expect(find.text('Browse Files'), findsOneWidget);

          final manualCta = find.text('Enter Details Manually').last;
          await tester.ensureVisible(manualCta);
          await harness.pumpFrames(tester, count: 2);
          expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));

          harness.expectNoOverflows();
          harness.expectNoForbiddenDemoStrings(tester);
        },
      );

      testWidgets(
        'T1-F1-02: Tapping "Enter Details Manually" opens dedicated manual insurance form',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          final observer = _RecordingNavigatorObserver();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
            navigatorObservers: <NavigatorObserver>[observer],
          );

          await _scrollAndTap(
            tester,
            harness,
            find.text('Enter Details Manually').last,
          );

          expect(
            observer.pushed.any((r) => r.name == AppRoutes.insuranceManualReview),
            isTrue,
          );
          expect(find.text('Save Insurance'), findsOneWidget);
          expect(find.text('Cancel'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F1-03: Uninsured Dashboard "Add Insurance Card" routes to 3-option method screen',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          expect(find.text('No Insurance Added Yet'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Add Insurance Card'));

          expect(find.text('Start Scan'), findsOneWidget);
          expect(find.text('Browse Files'), findsOneWidget);
          expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F1-04: Insured Dashboard Quick Action "Add Insurance" navigates to 3-option screen',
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
            settleFrames: 10,
          );

          await _scrollAndTap(tester, harness, find.text('Add Insurance'));

          expect(find.text('Capture using Camera'), findsOneWidget);
          expect(find.text('Upload from Gallery'), findsOneWidget);
          expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F1-05: Method selection screen avoids misleading "No manual typing required" claim',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );

          final allText = harness.collectVisibleStrings(tester).join(' ');
          expect(
            allText.toLowerCase(),
            isNot(contains('no manual typing required')),
            reason:
                'Must not claim zero manual typing when OCR is unavailable/optional',
          );
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 2: Manual Insurance Form (6 tests)
    // -----------------------------------------------------------------------
    group('Feature 2: Manual Insurance Form', () {
      testWidgets(
        'T1-F2-01: Manual form displays required fields, Insurance Type options, Save Insurance & Cancel',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          expect(find.textContaining('Provider Name'), findsOneWidget);
          expect(find.textContaining('Policy'), findsWidgets);
          expect(find.textContaining('Insurance Type'), findsOneWidget);
          expect(find.textContaining('Valid Up To'), findsOneWidget);
          expect(find.text('Save Insurance'), findsOneWidget);
          expect(find.text('Cancel'), findsOneWidget);

          // Open Insurance Type selector and verify all 4 categories
          await _scrollAndTap(
            tester,
            harness,
            find.byType(DropdownButtonFormField<String>),
          );
          for (final category in SyntheticData.allowedInsuranceTypes) {
            expect(find.text(category), findsWidgets);
          }
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F2-02: Tapping Valid Up To opens Material DatePickerDialog and populates YYYY-MM-DD',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          final expiryField = _fieldBelowLabel(tester, 'Valid Up To');
          await _scrollAndTap(tester, harness, expiryField);

          expect(find.byType(DatePickerDialog), findsOneWidget);
          await tester.tap(find.text('OK'));
          await harness.pumpFrames(tester, count: 6);

          final updatedExpiryField = _fieldBelowLabel(tester, 'Valid Up To');
          final editable = tester.widget<EditableText>(
            find.descendant(
              of: updatedExpiryField,
              matching: find.byType(EditableText),
            ),
          );
          expect(
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(editable.controller.text),
            isTrue,
            reason: 'Expected YYYY-MM-DD formatted date after DatePicker confirmation',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F2-03: Valid manual Health submission saves via API, keeps PENDING status, and refreshes Dashboard',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          await _fillAndSubmitManualForm(
            tester,
            harness,
            providerName: SyntheticData.healthProvider,
            policyNumber: SyntheticData.healthPolicyNumber,
            insuranceType: 'Health',
          );

          expect(harness.fakeBackend.storedPolicies, hasLength(1));
          final saved = harness.fakeBackend.storedPolicies.single;
          expect(saved['providerName'], equals(SyntheticData.healthProvider));
          expect(saved['policyNumber'], equals(SyntheticData.healthPolicyNumber));
          expect(saved['insuranceType'], equals('Health'));
          expect(saved['verificationStatus'], equals('PENDING'));
          expect(saved['isVerified'], isFalse);

          expect(find.text(SyntheticData.healthProvider), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F2-04: Manual form persists Dental, Vision, and Other Insurance Types accurately',
        (WidgetTester tester) async {
          final specs = <SyntheticPolicySpec>[
            SyntheticData.dentalPolicy,
            SyntheticData.visionPolicy,
            SyntheticData.otherPolicy,
          ];

          for (final spec in specs) {
            final harness = E2eAppHarness();
            await harness.install(tester: tester);
            await harness.seedAuthenticatedSession();

            await harness.pumpRoute(
              tester,
              initialRoute: AppRoutes.insuranceManualReview,
            );

            await _fillAndSubmitManualForm(
              tester,
              harness,
              providerName: spec.providerName,
              policyNumber: spec.policyNumber,
              insuranceType: spec.insuranceType,
            );

            expect(harness.fakeBackend.storedPolicies, hasLength(1));
            expect(
              harness.fakeBackend.storedPolicies.single['insuranceType'],
              equals(spec.insuranceType),
              reason: 'Backend record must persist ${spec.insuranceType}',
            );
            harness.expectNoOverflows();
            await tester.pumpWidget(const SizedBox.shrink());
            await harness.pumpFrames(tester, count: 2);
            await harness.dispose();
          }
        },
      );

      testWidgets(
        'T1-F2-05: Optional Group Number and Primary checkbox persist to backend on Save',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          await _fillAndSubmitManualForm(
            tester,
            harness,
            providerName: SyntheticData.healthProvider,
            policyNumber: SyntheticData.healthPolicyNumber,
            groupNumber: 'GRP-APX-901',
            setAsPrimary: true,
          );

          expect(harness.fakeBackend.storedPolicies, hasLength(1));
          final saved = harness.fakeBackend.storedPolicies.single;
          expect(saved['groupNumber'], equals('GRP-APX-901'));
          expect(saved['isPrimary'], isTrue);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F2-06: Manual form labels and input hintText contain zero forbidden demo strings',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          harness.expectNoForbiddenDemoStrings(tester);
          for (final element in find.byType(TextField).evaluate()) {
            final tf = element.widget as TextField;
            final hint = tf.decoration?.hintText ?? '';
            expect(
              SyntheticData.findForbiddenDemoStrings(hint),
              isEmpty,
              reason: 'Form hintText must not contain demo strings: "$hint"',
            );
          }
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 3: Camera Integration (6 tests)
    // -----------------------------------------------------------------------
    group('Feature 3: Camera Integration', () {
      testWidgets(
        'T1-F3-01: Tapping "Start Scan" opens native device camera via ImageSource.camera',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueCameraImage(
            bytes: SyntheticData.validPngBytes(),
            filename: 'front_card.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );

          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(harness.imagePickerCalls, hasLength(1));
          expect(
            harness.imagePickerCalls.single.source,
            equals(ImageSource.camera),
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F3-02: Camera capture shows real image preview and supports front/back capture',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueCameraImage(
            bytes: SyntheticData.validPngBytes(),
            filename: 'card_front.png',
          );
          harness.queueCameraImage(
            bytes: SyntheticData.validJpegBytes(),
            filename: 'card_back.jpg',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          // Real memory image preview + front/back option must be shown before form submission
          expect(
            find.byWidgetPredicate(
              (w) => w is Image && w.image is MemoryImage,
            ),
            findsAtLeastNWidgets(1),
            reason: 'Expected real MemoryImage preview of captured camera photo',
          );
          expect(find.text('Retake'), findsOneWidget);
          expect(find.text('Continue'), findsOneWidget);
          expect(
            find.textContaining('Back', findRichText: true),
            findsWidgets,
            reason: 'Expected optional back-of-card capture option',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F3-03: Camera preview allows "Retake" to re-capture before "Continue"',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueCameraImage(
            bytes: SyntheticData.validPngBytes(r: 0x10),
            filename: 'blurry_front.png',
          );
          harness.queueCameraImage(
            bytes: SyntheticData.validJpegBytes(),
            filename: 'sharp_front.jpg',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(find.text('Retake'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Retake'));

          expect(harness.imagePickerCalls, hasLength(2));
          expect(
            harness.imagePickerCalls.every((c) => c.source == ImageSource.camera),
            isTrue,
          );
          expect(find.text('Continue'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F3-04: "Continue" uploads captured photo via POST /attachments and attaches ID to saved policy',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.ocrServiceAvailable = false;
          harness.queueCameraImage(
            bytes: SyntheticData.validPngBytes(),
            filename: 'camera_front.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(find.text('Continue'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Continue'));
          await harness.pumpFrames(tester, count: 6);

          // Should reach manual review with uploaded attachment preserved
          expect(find.text('Save Insurance'), findsOneWidget);
          await _fillAndSubmitManualForm(
            tester,
            harness,
            providerName: SyntheticData.healthProvider,
            policyNumber: SyntheticData.healthPolicyNumber,
          );

          expect(harness.fakeBackend.storedPolicies, hasLength(1));
          final saved = harness.fakeBackend.storedPolicies.single;
          expect(saved['attachmentId'], isNotNull);
          expect(saved['attachmentId'].toString(), isNotEmpty);
          expect(saved['documentUrl'], isNotNull);
          expect(saved['documentUrl'].toString(), isNotEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F3-05: OCR 503 fallback opens manual form with captured image attached and zero invented values',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.ocrServiceAvailable = false;
          harness.queueCameraImage(
            bytes: SyntheticData.validPngBytes(),
            filename: 'ocr_off_front.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(find.text('Continue'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Continue'));
          await harness.pumpFrames(tester, count: 6);

          // Must be on manual review with empty provider & policy (no invented data)
          final providerField = _fieldBelowLabel(tester, 'Provider Name');
          final policyField = _fieldBelowLabel(tester, 'Policy');
          final providerEditable = tester.widget<EditableText>(
            find.descendant(of: providerField, matching: find.byType(EditableText)),
          );
          final policyEditable = tester.widget<EditableText>(
            find.descendant(of: policyField, matching: find.byType(EditableText)),
          );
          expect(providerEditable.controller.text, isEmpty);
          expect(policyEditable.controller.text, isEmpty);
          expect(find.textContaining('ocr_off_front.png'), findsWidgets);
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F3-06: Genuine OCR result prefills form and requires explicit user review before saving as PENDING',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.ocrServiceAvailable = true;
          harness.fakeBackend.ocrCustomExtraction = <String, dynamic>{
            'ocrId': 'ocr-e2e-vision-01',
            'confidence': 0.94,
            'isSimulated': false,
            'engine': 'PP-OCRv4-Mobile-CPU',
            'extractedData': <String, dynamic>{
              'providerName': SyntheticData.visionProvider,
              'policyNumber': SyntheticData.visionPolicyNumber,
              'insuranceType': 'Vision',
              'expiryDate': SyntheticData.futureExpiryIso,
            },
          };
          harness.queueCameraImage(
            bytes: SyntheticData.validPngBytes(),
            filename: 'ocr_vision.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(find.text('Continue'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Continue'));
          await harness.pumpFrames(tester, count: 8);

          // Must NOT auto-save before user confirmation
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          expect(find.textContaining(SyntheticData.visionProvider), findsWidgets);
          expect(
            find.textContaining(SyntheticData.visionPolicyNumber),
            findsWidgets,
          );
          harness.expectNoForbiddenDemoStrings(tester);

          // User reviews and taps Save Insurance (or Confirm)
          await _scrollAndTap(tester, harness, find.text('Save Insurance'));
          await harness.pumpFrames(tester, count: 8);

          expect(harness.fakeBackend.storedPolicies, hasLength(1));
          expect(
            harness.fakeBackend.storedPolicies.single['verificationStatus'],
            equals('PENDING'),
          );
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 4: Gallery & File Picker (6 tests)
    // -----------------------------------------------------------------------
    group('Feature 4: Gallery & File Picker', () {
      testWidgets(
        'T1-F4-01: Tapping "Browse Files" opens picker supporting PNG, JPG, WEBP, and PDF',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPdfBytes(),
            filename: 'policy_card.pdf',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(harness.filePickerCalls, hasLength(1));
          final allowed = harness.filePickerCalls.single.allowedExtensions ?? <String>[];
          expect(allowed, containsAll(<String>['pdf', 'png', 'jpg', 'jpeg', 'webp']));
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F4-02: Selecting a valid PNG image shows real image preview and filename on 360x760',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPngBytes(),
            filename: 'gallery_card.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(
            find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
            findsAtLeastNWidgets(1),
            reason: 'Selected gallery PNG must show real MemoryImage preview',
          );
          expect(find.textContaining('gallery_card.png'), findsWidgets);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F4-03: Selecting a valid PDF shows PDF document preview indicator and filename',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPdfBytes(),
            filename: 'synthetic_card.pdf',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.textContaining('synthetic_card.pdf'), findsWidgets);
          expect(find.textContaining('PDF'), findsWidgets);
          expect(find.text('Continue'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F4-04: Gallery/file preview allows "Replace" and "Remove" of selected file',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPngBytes(),
            filename: 'first_pick.png',
          );
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPdfBytes(),
            filename: 'second_pick.pdf',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.text('Replace'), findsOneWidget);
          expect(find.text('Remove'), findsOneWidget);

          await _scrollAndTap(tester, harness, find.text('Replace'));
          expect(harness.filePickerCalls, hasLength(2));
          expect(find.textContaining('second_pick.pdf'), findsWidgets);

          await _scrollAndTap(tester, harness, find.text('Remove'));
          expect(find.textContaining('second_pick.pdf'), findsNothing);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F4-05: Selected PDF uploads securely via POST /attachments and links attachmentId on Save',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.ocrServiceAvailable = false;
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPdfBytes(),
            filename: 'dental_card.pdf',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.text('Continue'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Continue'));
          await harness.pumpFrames(tester, count: 6);

          await _fillAndSubmitManualForm(
            tester,
            harness,
            providerName: SyntheticData.dentalProvider,
            policyNumber: SyntheticData.dentalPolicyNumber,
            insuranceType: 'Dental',
          );

          expect(harness.fakeBackend.storedPolicies, hasLength(1));
          final saved = harness.fakeBackend.storedPolicies.single;
          expect(saved['attachmentId'], isNotNull);
          expect(saved['documentUrl'], isNotNull);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F4-06: Gallery/file flow never substitutes demo insurance images or demo policy text',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validJpegBytes(),
            filename: 'real_upload.jpg',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.text('Continue'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Continue'));
          await harness.pumpFrames(tester, count: 6);

          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 5: Virtual Insurance Card Creation (5 tests)
    // -----------------------------------------------------------------------
    group('Feature 5: Virtual Insurance Card Creation', () {
      testWidgets(
        'T1-F5-01: Saving policy retains backend ID and refreshes Dashboard from API',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          await _fillAndSubmitManualForm(
            tester,
            harness,
            providerName: SyntheticData.healthProvider,
            policyNumber: SyntheticData.healthPolicyNumber,
            insuranceType: 'Health',
          );

          expect(harness.fakeBackend.storedPolicies, hasLength(1));
          final backendId =
              harness.fakeBackend.storedPolicies.single['id']?.toString() ?? '';
          expect(backendId, isNotEmpty);
          expect(find.text(SyntheticData.healthProvider), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F5-02: Virtual card displays CareID branding, provider, masked policy number, type, and valid-up-to',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.dentalPolicy,
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final allText = harness.collectVisibleStrings(tester).join('\n');
          expect(allText, contains(SyntheticData.dentalProvider));
          expect(allText, contains('Dental'));
          expect(allText, contains(SyntheticData.dentalPolicy.expiryDate));
          expect(
            allText,
            contains(_maskSuffix(SyntheticData.dentalPolicyNumber)),
          );
          expect(
            allText,
            isNot(contains(SyntheticData.dentalPolicyNumber)),
            reason: 'Policy number on virtual card must be masked',
          );
          expect(
            allText.contains('CareID') ||
                find.byType(Image).evaluate().isNotEmpty,
            isTrue,
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F5-03: Manual/PENDING policy shows non-verified status and never claims insurer-verified',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.healthPolicy,
            verificationStatus: 'PENDING',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final allText = harness.collectVisibleStrings(tester).join('\n');
          expect(
            allText.toLowerCase(),
            isNot(contains('verified')),
            reason: 'PENDING policy must never claim insurer-verified',
          );
          expect(find.byIcon(Icons.verified_outlined), findsNothing);
          expect(find.byIcon(Icons.verified), findsNothing);
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F5-04: Verified indicator displays only when backend returns VERIFIED status',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.healthPolicy,
            verificationStatus: 'VERIFIED',
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.dentalPolicy,
            verificationStatus: 'PENDING',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          expect(find.text(SyntheticData.healthProvider), findsOneWidget);
          expect(find.text(SyntheticData.dentalProvider), findsOneWidget);

          // At most 1 verified icon for the 1 VERIFIED policy (never 2)
          final verifiedCount =
              find.byIcon(Icons.verified_outlined).evaluate().length +
                  find.byIcon(Icons.verified).evaluate().length;
          expect(verifiedCount, equals(1));
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F5-05: Virtual card renders directly from backend GET record without hardcoded local data',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          const customSpec = SyntheticPolicySpec(
            providerName: 'Northstar Mutual Assurance',
            policyNumber: 'NMA-2027-99312',
            insuranceType: 'Vision',
            expiryDate: '2029-11-20',
            isPrimary: true,
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: customSpec,
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final allText = harness.collectVisibleStrings(tester).join('\n');
          expect(allText, contains('Northstar Mutual Assurance'));
          expect(allText, contains('Vision'));
          expect(allText, contains('2029-11-20'));
          expect(allText, contains('9312'));
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 6: Multiple Insurance Cards (5 tests)
    // -----------------------------------------------------------------------
    group('Feature 6: Multiple Insurance Cards', () {
      testWidgets(
        'T1-F6-01: Dashboard renders all 3 saved policies (Health, Dental, Vision) on 360x760',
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
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.visionPolicy,
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          expect(find.text(SyntheticData.healthProvider), findsOneWidget);
          expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
          await tester.ensureVisible(find.text(SyntheticData.visionProvider));
          await harness.pumpFrames(tester, count: 2);
          expect(find.text(SyntheticData.visionProvider), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F6-02: Primary and Secondary labels follow backend isPrimary rather than hardcoding PRIMARY PROVIDER',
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
            settleFrames: 10,
          );

          final allText = _visibleTexts(tester);
          final primaryBadges = allText
              .where((t) => t.toLowerCase().contains('primary'))
              .length;
          expect(
            primaryBadges,
            equals(1),
            reason: 'Only the card with isPrimary=true should display Primary badge',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F6-03: Secondary-first ordering (index 0 isPrimary=false, index 1 isPrimary=true) never assumes index 0 is primary',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          // Seed secondary card at index 0, primary card at index 1
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.dentalPolicy, // isPrimary: false
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.healthPolicy, // isPrimary: true
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final dentalFinder = find.text(SyntheticData.dentalProvider);
          final healthFinder = find.text(SyntheticData.healthProvider);
          expect(dentalFinder, findsOneWidget);
          expect(healthFinder, findsOneWidget);

          // Dental (seeded first, isPrimary=false) must not carry Primary badge,
          // regardless of whether dashboard preserves API order or sorts isPrimary first.
          final dentalTop = tester.getTopLeft(dentalFinder).dy;
          final healthTop = tester.getTopLeft(healthFinder).dy;

          final primaryBadges = _visibleTexts(tester)
              .where((t) => t.toLowerCase().contains('primary'))
              .toList();
          expect(primaryBadges, hasLength(1));

          // The single Primary badge must be closer to Health (index 1) than Dental (index 0)
          final primaryFinder = find.text(primaryBadges.single, findRichText: true);
          final primaryDy = tester.getTopLeft(primaryFinder.first).dy;
          expect(
            (primaryDy - healthTop).abs(),
            lessThan((primaryDy - dentalTop).abs()),
            reason: 'Primary badge must belong to isPrimary=true Health card, not index-0 Dental',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F6-04: When NO policy has isPrimary=true, dashboard does not fabricate a Primary badge',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.dentalPolicy, // isPrimary: false
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.visionPolicy, // isPrimary: false
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final primaryBadges = _visibleTexts(tester)
              .where((t) => t.toLowerCase().contains('primary'))
              .toList();
          expect(
            primaryBadges,
            isEmpty,
            reason: 'Must not assume index 0 is primary when no policy has isPrimary=true',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T1-F6-05: Tapping a specific secondary card opens Details for that exact backend policy ID',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          final observer = _RecordingNavigatorObserver();

          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.healthPolicy,
          );
          final dentalRecord = harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.dentalPolicy,
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            navigatorObservers: <NavigatorObserver>[observer],
            settleFrames: 10,
          );

          await _scrollAndTap(
            tester,
            harness,
            find.text(SyntheticData.dentalProvider),
          );

          final detailsPush = observer.pushed.where(
            (r) => r.name == AppRoutes.insuranceCardDetails,
          );
          expect(detailsPush, isNotEmpty);

          final detailsText = _visibleTexts(tester).join('\n');
          expect(detailsText, contains(SyntheticData.dentalProvider));
          expect(detailsText, contains(SyntheticData.dentalPolicyNumber));
          expect(detailsText, contains(SyntheticData.dentalPolicy.expiryDate));
          expect(detailsText, isNot(contains(SyntheticData.healthProvider)));
          expect(detailsText, isNot(contains(SyntheticData.healthPolicyNumber)));
          expect(detailsText, isNot(contains('Global Shield Healthcare')));
          final passedArgs = detailsPush.last.arguments;
          if (passedArgs != null) {
            if (passedArgs is InsurancePolicy) {
              expect(passedArgs.id, equals(dentalRecord['id']));
            } else if (passedArgs is Map) {
              expect(passedArgs['id'] ?? passedArgs['policyId'], equals(dentalRecord['id']));
            } else {
              fail('Unexpected route arguments: $passedArgs');
            }
          }
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );
    });
  });
}
