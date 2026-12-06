import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/medical_records/medical_document_viewer_screen.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';

void main() {
  const testRecord = MedicalRecordItem(
    id: 'rec-test-1',
    patientId: 'pat-test-1',
    patientName: 'Doe, John',
    title: 'Annual Cardiac Echo',
    category: 'Diagnostics',
    date: 'Oct 14, 2026',
    facility: 'CareID Heart Center',
    doctor: 'Dr. Test',
    summary: 'Normal left ventricular systolic function.',
  );
  Widget createTestWidget({
    MedicalRecordItem? recordArg,
    NavigatorObserver? observer,
  }) {
    return MaterialApp(
      navigatorObservers: observer != null ? [observer] : [],
      routes: {
        AppRoutes.documentViewer: (context) =>
            MedicalDocumentViewerScreen(recordArg: recordArg),
        AppRoutes.dashboard: (context) => Scaffold(
          appBar: AppBar(title: const Text('Dashboard Page')),
          body: const Text('Dashboard Body'),
        ),
        AppRoutes.doctorProfile: (context) => Scaffold(
          appBar: AppBar(title: const Text('Doctor Profile Page')),
          body: const Text('Doctor Profile Body'),
        ),
      },
      home: MedicalDocumentViewerScreen(recordArg: recordArg),
    );
  }

  group('MedicalDocumentViewerScreen - Figma Node 10:2244 Verification', () {
    testWidgets('renders all core UI elements matching Figma node 10:2244', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(recordArg: testRecord));
      await tester.pumpAndSettle();

      // 1. TopAppBar (Figma Node 10:2245)
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
      expect(find.byType(Image), findsWidgets); // CareID logo & doctor avatar

      // 2. Sub-Header (Figma Node 10:2252)
      expect(find.byIcon(Icons.article_outlined), findsOneWidget);
      expect(find.text(testRecord.title), findsOneWidget);
      expect(find.textContaining('Patient: Doe, John'), findsOneWidget);

      // Sub-Header action buttons
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);

      // 3. Main Viewer Canvas & Floating Controls (Figma Node 10:2272, 10:2275)
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      expect(find.text('1'), findsNWidgets(2));
      expect(find.text('/'), findsOneWidget);
      expect(find.byIcon(Icons.remove_rounded), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.restart_alt_rounded), findsOneWidget);
    });

    testWidgets('zoom in, zoom out, and reset update zoom percentage', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(recordArg: testRecord));
      await tester.pumpAndSettle();

      // Zoom in (+25%)
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(find.text('125%'), findsOneWidget);

      // Zoom in (+25%) -> 150%
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(find.text('150%'), findsOneWidget);

      // Zoom out (-25%) -> 125%
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pumpAndSettle();
      expect(find.text('125%'), findsOneWidget);

      // Reset zoom -> 100%
      await tester.tap(find.byIcon(Icons.restart_alt_rounded));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('shows empty state when no record is provided', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Document Viewer'), findsOneWidget);
      expect(
        find.text('Original document unavailable: no record provided.'),
        findsOneWidget,
      );
    });

    testWidgets('pagination controls remain bounded on single-page document', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(recordArg: testRecord));
      await tester.pumpAndSettle();

      expect(find.text('1'), findsNWidgets(2));

      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsNWidgets(2));

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsNWidgets(2));
    });

    testWidgets('action buttons trigger SnackBar messages', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(recordArg: testRecord));
      await tester.pumpAndSettle();

      // Tap Download
      await tester.tap(find.byIcon(Icons.file_download_outlined));
      await tester.pump();
      expect(
        find.text('Document downloaded to secure hospital vault'),
        findsOneWidget,
      );

      // Dismiss snackbars
      ScaffoldMessenger.of(
        tester.element(find.byType(MedicalDocumentViewerScreen)),
      ).clearSnackBars();
      await tester.pumpAndSettle();

      // Tap Share
      await tester.tap(find.byIcon(Icons.share_outlined));
      await tester.pump();
      expect(find.text('Sharing document...'), findsOneWidget);
    });

    testWidgets('back button pops screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final observer = _MockNavigatorObserver();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          home: const Scaffold(body: Text('Home')),
          routes: {
            '/doc': (context) =>
                const MedicalDocumentViewerScreen(recordArg: testRecord),
          },
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.text('Home'));
      Navigator.pushNamed(context, '/doc');
      await tester.pumpAndSettle();

      expect(find.byType(MedicalDocumentViewerScreen), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      expect(observer.popped, isTrue);
    });
  });
}

class _MockNavigatorObserver extends NavigatorObserver {
  bool popped = false;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    popped = true;
  }
}
