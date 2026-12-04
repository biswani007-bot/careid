import 'dart:convert';

import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/session/session_cleanup.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
  group('E2E-M2 Tier 2 Boundaries, Negatives & Edge Cases — Features 1 to 6', () {
    // -----------------------------------------------------------------------
    // Feature 1 Boundaries (5 tests)
    // -----------------------------------------------------------------------
    group('Feature 1 Boundaries', () {
      testWidgets(
        'T2-F1-01: Method selection at 360x760 with 1.3x text scaling has zero RenderFlex overflows',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );

          expect(find.text('Start Scan'), findsOneWidget);
          expect(find.text('Browse Files'), findsOneWidget);
          expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F1-02: Rapid double-tap on "Enter Details Manually" does not push duplicate form routes',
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

          final manualBtn = find.text('Enter Details Manually').last;
          await tester.ensureVisible(manualBtn);
          await harness.pumpFrames(tester, count: 2);

          await tester.tap(manualBtn);
          await tester.tap(manualBtn, warnIfMissed: false);
          await harness.pumpFrames(tester, count: 6);

          final manualPushes = observer.pushed
              .where((r) => r.name == AppRoutes.insuranceManualReview)
              .length;
          expect(
            manualPushes,
            equals(1),
            reason: 'Double-tap must not push duplicate manual form routes',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F1-03: Back navigation when canPop() is false falls back to InsuranceDashboard',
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

          // Top-left back target in AppBar area
          await tester.tapAt(const Offset(34, 32));
          await harness.pumpFrames(tester, count: 8);

          expect(
            observer.pushed.any((r) => r.name == AppRoutes.insuranceDashboard),
            isTrue,
          );
          expect(find.text('No Insurance Added Yet'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F1-04: Unauthenticated 401 session on save from method flow fails safely without phantom card',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          // Intentionally clear auth session so backend returns 401
          await SessionManager.instance.clearSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(
            tester,
            harness,
            find.text('Enter Details Manually').last,
          );

          await tester.enterText(
            _fieldBelowLabel(tester, 'Provider Name'),
            SyntheticData.healthProvider,
          );
          await tester.enterText(
            _fieldBelowLabel(tester, 'Policy'),
            SyntheticData.healthPolicyNumber,
          );
          await _scrollAndTap(tester, harness, _fieldBelowLabel(tester, 'Valid Up To'));
          await tester.tap(find.text('OK'));
          await harness.pumpFrames(tester, count: 4);

          await _scrollAndTap(tester, harness, find.text('Save Insurance'));
          await harness.pumpFrames(tester, count: 6);

          expect(harness.fakeBackend.storedPolicies, isEmpty);
          expect(find.text('Save Insurance'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F1-05: AddInsuranceSelectMethodPage renders zero forbidden demo strings',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );

          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 2 Boundaries (6 tests)
    // -----------------------------------------------------------------------
    group('Feature 2 Boundaries', () {
      testWidgets(
        'T2-F2-01: Empty form submit blocks POST and shows required validation errors',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          await _scrollAndTap(tester, harness, find.text('Save Insurance'));

          expect(harness.fakeBackend.storedPolicies, isEmpty);
          expect(find.text('Please enter provider name'), findsOneWidget);
          expect(find.text('Please enter policy number'), findsOneWidget);
          expect(find.text('Please select expiry date'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F2-02: Whitespace-only provider name and policy number are rejected',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          await tester.enterText(_fieldBelowLabel(tester, 'Provider Name'), '   ');
          await tester.enterText(_fieldBelowLabel(tester, 'Policy'), '   ');
          await _scrollAndTap(tester, harness, _fieldBelowLabel(tester, 'Valid Up To'));
          await tester.tap(find.text('OK'));
          await harness.pumpFrames(tester, count: 4);

          await _scrollAndTap(tester, harness, find.text('Save Insurance'));

          expect(harness.fakeBackend.storedPolicies, isEmpty);
          expect(find.text('Please enter provider name'), findsOneWidget);
          expect(find.text('Please enter policy number'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F2-03: Missing expiry date alone blocks submission even when provider and policy are valid',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          await tester.enterText(
            _fieldBelowLabel(tester, 'Provider Name'),
            SyntheticData.healthProvider,
          );
          await tester.enterText(
            _fieldBelowLabel(tester, 'Policy'),
            SyntheticData.healthPolicyNumber,
          );

          await _scrollAndTap(tester, harness, find.text('Save Insurance'));

          expect(harness.fakeBackend.storedPolicies, isEmpty);
          expect(find.text('Please select expiry date'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F2-04: Past expiry date (2020-01-15) is rejected by form validation',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
            arguments: <String, dynamic>{
              'initialData': <String, dynamic>{
                'providerName': SyntheticData.healthProvider,
                'policyNumber': SyntheticData.healthPolicyNumber,
                'insuranceType': 'Health',
                'expiryDate': SyntheticData.pastExpiryIso,
              },
            },
          );

          await _scrollAndTap(tester, harness, find.text('Save Insurance'));

          expect(
            harness.fakeBackend.storedPolicies,
            isEmpty,
            reason: 'Past expiry date ${SyntheticData.pastExpiryIso} must not be saved',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F2-05: "Cancel" discards unsaved inputs without creating backend policy',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );
          await _scrollAndTap(tester, harness, find.text('Add Insurance Card'));
          await _scrollAndTap(
            tester,
            harness,
            find.text('Enter Details Manually').last,
          );

          await tester.enterText(
            _fieldBelowLabel(tester, 'Provider Name'),
            SyntheticData.healthProvider,
          );
          await tester.enterText(
            _fieldBelowLabel(tester, 'Policy'),
            SyntheticData.healthPolicyNumber,
          );

          await _scrollAndTap(tester, harness, find.text('Cancel'));

          expect(harness.fakeBackend.storedPolicies, isEmpty);
          expect(find.text('Enter Details Manually'), findsAtLeastNWidgets(1));
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F2-06: Backend 500 error on Save surfaces error, resets spinner, and preserves form state',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.onCustomRequest = (method, uri, headers, body) async {
            if (method == 'POST' &&
                (uri.path.contains('/insurance/policies') ||
                    uri.path.contains('/insurance-cards'))) {
              return FakeHttpResponse.json(500, <String, dynamic>{
                'success': false,
                'message': 'Database unavailable',
              });
            }
            return null;
          };

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceManualReview,
          );

          await tester.enterText(
            _fieldBelowLabel(tester, 'Provider Name'),
            SyntheticData.healthProvider,
          );
          await tester.enterText(
            _fieldBelowLabel(tester, 'Policy'),
            SyntheticData.healthPolicyNumber,
          );
          await _scrollAndTap(tester, harness, _fieldBelowLabel(tester, 'Valid Up To'));
          await tester.tap(find.text('OK'));
          await harness.pumpFrames(tester, count: 4);

          await _scrollAndTap(tester, harness, find.text('Save Insurance'));
          await harness.pumpFrames(tester, count: 6);

          expect(harness.fakeBackend.storedPolicies, isEmpty);
          expect(find.text('Save Insurance'), findsOneWidget);
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(find.textContaining('Database unavailable'), findsWidgets);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 3 Boundaries (6 tests)
    // -----------------------------------------------------------------------
    group('Feature 3 Boundaries', () {
      testWidgets(
        'T2-F3-01: Camera cancellation stays on screen with 0 uploads and 0 policies',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueImagePickerCancel();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(find.text('Start Scan'), findsOneWidget);
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F3-02: Camera permission denied displays user-friendly permission error without crash',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueImagePickerPermissionDenied();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(find.textContaining('Camera permission'), findsOneWidget);
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F3-03: Oversized >10MB camera capture is rejected client-side before upload',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          var uploadAttempted = false;
          harness.fakeBackend.onCustomRequest = (method, uri, headers, body) async {
            if (method == 'POST' && uri.path.contains('/attachments')) {
              uploadAttempted = true;
            }
            return null;
          };
          harness.queueCameraImage(
            bytes: SyntheticData.oversized11MbBytes(),
            filename: 'oversized_camera.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          expect(uploadAttempted, isFalse);
          expect(find.textContaining('10MB'), findsWidgets);
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F3-04: Disguised executable (MZ bytes) or empty camera capture is rejected before policy creation',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          var uploadAttempted = false;
          harness.fakeBackend.onCustomRequest = (method, uri, headers, body) async {
            if (method == 'POST' && uri.path.contains('/attachments')) {
              uploadAttempted = true;
              return FakeHttpResponse.json(400, <String, dynamic>{
                'success': false,
                'message': 'Invalid file signature',
              });
            }
            return null;
          };
          harness.queueCameraImage(
            bytes: SyntheticData.invalidExecutableBytes(),
            filename: 'spoofed.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          if (find.text('Continue').evaluate().isNotEmpty) {
            await _scrollAndTap(tester, harness, find.text('Continue'));
          }
          await harness.pumpFrames(tester, count: 6);

          // Must either reject client-side before upload OR reject on /attachments upload without attaching
          if (uploadAttempted) {
            expect(find.textContaining('Invalid'), findsWidgets);
          } else {
            expect(find.text('Save Insurance'), findsNothing);
          }
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F3-05: OCR 503/500 never shows fake laser animations or false "AI extraction succeeded" claims',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.ocrServiceAvailable = false;
          harness.queueCameraImage(
            bytes: SyntheticData.validPngBytes(),
            filename: 'ocr_503_front.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Start Scan'));

          // Must present preview first, then Continue through OCR 503 -> manual form
          expect(find.text('Continue'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Continue'));
          await harness.pumpFrames(tester, count: 8);

          final allText = harness.collectVisibleStrings(tester).join('\n').toLowerCase();
          expect(allText, isNot(contains('high confidence')));
          expect(allText, isNot(contains('cross-referenced with national databases')));
          expect(allText, isNot(contains('successfully verified')));
          expect(find.text('Save Insurance'), findsOneWidget);
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F3-06: InsuranceOcrProcessingPage opened with null arguments handles missing document safely',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceOcrProcessing,
            arguments: null,
          );

          expect(find.textContaining('No Document'), findsWidgets);
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 4 Boundaries (6 tests)
    // -----------------------------------------------------------------------
    group('Feature 4 Boundaries', () {
      testWidgets(
        'T2-F4-01: File picker cancellation leaves state intact with 0 uploads',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerCancel();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.text('Browse Files'), findsOneWidget);
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F4-02: Storage permission denied shows user-friendly message without crash',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerPermissionDenied();

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.textContaining('permission'), findsWidgets);
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F4-03: Empty 0-byte file from picker is rejected before upload',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerDocument(
            bytes: SyntheticData.emptyBytes(),
            filename: 'zero_bytes.pdf',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.textContaining('empty'), findsWidgets);
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F4-04: Oversized >10MB PDF file is rejected client-side before upload',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          var uploadAttempted = false;
          harness.fakeBackend.onCustomRequest = (method, uri, headers, body) async {
            if (method == 'POST' && uri.path.contains('/attachments')) {
              uploadAttempted = true;
            }
            return null;
          };
          harness.queueFilePickerDocument(
            bytes: SyntheticData.oversized11MbBytes(withPngHeader: false),
            filename: 'oversized.pdf',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(uploadAttempted, isFalse);
          expect(find.textContaining('10MB'), findsWidgets);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F4-05: Unsupported extension (.txt / .exe) is rejected before upload',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          var uploadAttempted = false;
          harness.fakeBackend.onCustomRequest = (method, uri, headers, body) async {
            if (method == 'POST' && uri.path.contains('/attachments')) {
              uploadAttempted = true;
            }
            return null;
          };
          harness.queueFilePickerDocument(
            bytes: SyntheticData.invalidTextPayloadBytes(),
            filename: 'notes.txt',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(uploadAttempted, isFalse);
          expect(find.text('Continue'), findsNothing);
          expect(find.text('Save Insurance'), findsNothing);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F4-06: Removing selected document clears attachment so policy saves with null attachmentId',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPngBytes(),
            filename: 'to_remove.png',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.text('Remove'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Remove'));

          // Proceed manually via Enter Details Manually after removing file
          await _scrollAndTap(
            tester,
            harness,
            find.text('Enter Details Manually').last,
          );
          await tester.enterText(
            _fieldBelowLabel(tester, 'Provider Name'),
            SyntheticData.healthProvider,
          );
          await tester.enterText(
            _fieldBelowLabel(tester, 'Policy'),
            SyntheticData.healthPolicyNumber,
          );
          await _scrollAndTap(tester, harness, _fieldBelowLabel(tester, 'Valid Up To'));
          await tester.tap(find.text('OK'));
          await harness.pumpFrames(tester, count: 4);
          await _scrollAndTap(tester, harness, find.text('Save Insurance'));
          await harness.pumpFrames(tester, count: 8);

          expect(harness.fakeBackend.storedPolicies, hasLength(1));
          expect(harness.fakeBackend.storedPolicies.single['attachmentId'], isNull);
          expect(harness.fakeBackend.storedPolicies.single['documentUrl'], isNull);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 5 Boundaries (5 tests)
    // -----------------------------------------------------------------------
    group('Feature 5 Boundaries', () {
      testWidgets(
        'T2-F5-01: Short (3-char) and long (28-char) policy numbers mask safely without RangeError or overflow',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: const SyntheticPolicySpec(
              providerName: SyntheticData.healthProvider,
              policyNumber: 'A12',
              insuranceType: 'Health',
              expiryDate: '2028-12-31',
              isPrimary: true,
            ),
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: const SyntheticPolicySpec(
              providerName: SyntheticData.dentalProvider,
              policyNumber: 'VRD-2026-LONG-00000000008822',
              insuranceType: 'Dental',
              expiryDate: '2029-06-30',
              isPrimary: false,
            ),
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final allText = harness.collectVisibleStrings(tester).join('\n');
          expect(allText, contains('8822'));
          expect(
            allText,
            isNot(contains('VRD-2026-LONG-00000000008822')),
            reason: 'Long policy number must be masked on virtual card',
          );
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F5-02: Long 65+ char provider name wraps/ellipsizes cleanly on 360x760 with 1.3x text scale',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          const longProvider =
              'Apex Mutual Comprehensive Regional Health & Wellness Assurance Cooperative';
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: const SyntheticPolicySpec(
              providerName: longProvider,
              policyNumber: SyntheticData.healthPolicyNumber,
              insuranceType: 'Health',
              expiryDate: '2028-12-31',
              isPrimary: true,
            ),
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          expect(find.textContaining('Apex Mutual'), findsWidgets);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F5-03: Backend 500 on GET /insurance/policies shows empty/error state without demo card leak',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.onCustomRequest = (method, uri, headers, body) async {
            if (method == 'GET' &&
                (uri.path.contains('/insurance/policies') ||
                    uri.path.contains('/insurance-cards'))) {
              return FakeHttpResponse.json(500, <String, dynamic>{
                'success': false,
                'message': 'Upstream policy store error',
              });
            }
            return null;
          };

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final allText = harness.collectVisibleStrings(tester).join('\n');
          expect(allText.toLowerCase(), isNot(contains('bluecross')));
          expect(allText, isNot(contains('Claim #920-X')));
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F5-04: Policy with null optional fields renders cleanly without literal "null" text',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: const SyntheticPolicySpec(
              providerName: SyntheticData.otherProvider,
              policyNumber: SyntheticData.otherPolicyNumber,
              insuranceType: 'Other',
              expiryDate: '2030-01-31',
              groupNumber: null,
              coverageDetails: null,
            ),
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          final visible = harness.collectVisibleStrings(tester);
          expect(
            visible.where((s) => s.toLowerCase().contains('null')),
            isEmpty,
            reason: 'Dashboard must never render literal "null" for optional fields',
          );
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F5-05: POST /attachments failure prevents silent creation of policy with broken attachment linkage',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();
          harness.fakeBackend.onCustomRequest = (method, uri, headers, body) async {
            if (method == 'POST' && uri.path.contains('/attachments')) {
              return FakeHttpResponse.json(500, <String, dynamic>{
                'success': false,
                'message': 'Attachment storage failed',
              });
            }
            return null;
          };
          harness.queueFilePickerDocument(
            bytes: SyntheticData.validPdfBytes(),
            filename: 'broken_upload.pdf',
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.addInsuranceMethod,
          );
          await _scrollAndTap(tester, harness, find.text('Browse Files'));

          expect(find.text('Continue'), findsOneWidget);
          await _scrollAndTap(tester, harness, find.text('Continue'));
          await harness.pumpFrames(tester, count: 6);

          expect(find.textContaining('Attachment storage failed'), findsWidgets);
          expect(harness.fakeBackend.storedPolicies, isEmpty);
          harness.expectNoOverflows();
        },
      );
    });

    // -----------------------------------------------------------------------
    // Feature 6 Boundaries (5 tests)
    // -----------------------------------------------------------------------
    group('Feature 6 Boundaries', () {
      testWidgets(
        'T2-F6-01: Zero-policy portfolio renders empty state with zero phantom cards or BlueCross activities',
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
          final allText = harness.collectVisibleStrings(tester).join('\n');
          expect(allText.toLowerCase(), isNot(contains('bluecross')));
          expect(allText, isNot(contains('Claim #920-X')));
          expect(allText.toLowerCase(), isNot(contains('policy verified')));
          harness.expectNoForbiddenDemoStrings(tester);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F6-02: Portfolio with 5 policies across all 4 types scrolls cleanly on 360x760',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          for (final spec in SyntheticData.allTypePolicies) {
            harness.fakeBackend.seedPolicyForPatient(
              patientId: FakeCareIdBackend.patientAProfileId,
              spec: spec,
            );
          }
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: const SyntheticPolicySpec(
              providerName: 'Cascade Supplemental Plan',
              policyNumber: 'CSC-2027-00555',
              insuranceType: 'Other',
              expiryDate: '2031-03-15',
              isPrimary: false,
            ),
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          for (final spec in SyntheticData.allTypePolicies) {
            await tester.ensureVisible(find.text(spec.providerName));
            await harness.pumpFrames(tester, count: 2);
            expect(find.text(spec.providerName), findsOneWidget);
          }
          await tester.ensureVisible(find.text('Cascade Supplemental Plan'));
          await harness.pumpFrames(tester, count: 2);
          expect(find.text('Cascade Supplemental Plan'), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F6-03: Soft-deleted policy is excluded from dashboard cards on reload',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          final health = harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.healthPolicy,
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.dentalPolicy,
          );

          // Soft-delete Health policy directly on backend
          await harness.fakeBackend.handle(
            'DELETE',
            Uri.parse('http://localhost:3001/api/v1/insurance/policies/${health['id']}'),
            <String, String>{
              'authorization': 'Bearer ${FakeCareIdBackend.patientAToken}',
            },
            utf8.encode(''),
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          expect(find.text(SyntheticData.healthProvider), findsNothing);
          expect(find.text(SyntheticData.dentalProvider), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F6-04: Account switch Patient A -> clearSession -> Patient B isolates dashboard cards completely',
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

          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: SyntheticData.healthPolicy,
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientBProfileId,
            spec: SyntheticData.visionPolicy,
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );
          expect(find.text(SyntheticData.healthProvider), findsOneWidget);
          expect(find.text(SyntheticData.visionProvider), findsNothing);

          // Logout & clear caches, unmount Patient A tree, then log in as Patient B
          await tester.pumpWidget(const SizedBox.shrink());
          await harness.pumpFrames(tester, count: 2);
          await SessionManager.instance.clearSession();
          SessionCleanup.clearAllUserCaches();
          await harness.seedAuthenticatedSession(
            accessToken: FakeCareIdBackend.patientBToken,
            refreshToken: FakeCareIdBackend.patientBRefreshToken,
            phone: SyntheticData.patientB.phone,
            patientId: FakeCareIdBackend.patientBProfileId,
            userId: FakeCareIdBackend.patientBUserId,
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          expect(find.text(SyntheticData.healthProvider), findsNothing);
          expect(find.text(SyntheticData.visionProvider), findsOneWidget);
          harness.expectNoOverflows();
        },
      );

      testWidgets(
        'T2-F6-05: Duplicate providerName with distinct policy IDs render separately and open distinct details',
        (WidgetTester tester) async {
          final harness = E2eAppHarness();
          await harness.install(tester: tester);
          await harness.seedAuthenticatedSession();

          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: const SyntheticPolicySpec(
              providerName: SyntheticData.healthProvider,
              policyNumber: 'APX-2026-11111',
              insuranceType: 'Health',
              expiryDate: '2028-12-31',
              isPrimary: true,
            ),
          );
          harness.fakeBackend.seedPolicyForPatient(
            patientId: FakeCareIdBackend.patientAProfileId,
            spec: const SyntheticPolicySpec(
              providerName: SyntheticData.healthProvider,
              policyNumber: 'APX-2026-22222',
              insuranceType: 'Dental',
              expiryDate: '2029-12-31',
              isPrimary: false,
            ),
          );

          await harness.pumpRoute(
            tester,
            initialRoute: AppRoutes.insuranceDashboard,
            settleFrames: 10,
          );

          expect(find.text(SyntheticData.healthProvider), findsNWidgets(2));
          expect(find.textContaining('2222'), findsWidgets);

          await _scrollAndTap(
            tester,
            harness,
            find.text(SyntheticData.healthProvider).last,
          );

          final detailsText = _visibleTexts(tester).join('\n');
          expect(detailsText, contains('APX-2026-22222'));
          expect(detailsText, isNot(contains('APX-2026-11111')));
          harness.expectNoOverflows();
        },
      );
    });
  });
}
