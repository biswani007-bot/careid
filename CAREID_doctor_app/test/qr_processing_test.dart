import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/qr_scan/camera_permission_screen.dart';
import 'package:careid_doctor/features/qr_scan/qr_error_screen.dart';
import 'package:careid_doctor/features/qr_scan/qr_processing_screen.dart';

void main() {
  Widget createTestWidget({
    bool autoNavigate = false,
    bool? shouldFail,
    String? qrData,
    String? failureTitle,
    String? failureMessage,
    Future<dynamic> Function()? onProcess,
  }) {
    return MaterialApp(
      routes: {
        AppRoutes.cameraPermission: (context) => const CameraPermissionScreen(),
        AppRoutes.liveQrScanner: (context) =>
            const Scaffold(body: Text('Live QR Scanner Screen')),
        AppRoutes.qrProcessing: (context) => QrProcessingScreen(
          autoNavigate: autoNavigate,
          processingDuration: const Duration(milliseconds: 50),
          shouldFail: shouldFail,
          qrData: qrData,
          failureTitle: failureTitle,
          failureMessage: failureMessage,
          onProcess: onProcess,
        ),
        AppRoutes.qrVerificationSuccess: (context) =>
            const Scaffold(body: Text('Verification Success Screen')),
        AppRoutes.qrError: (context) => const QrErrorScreen(),
        AppRoutes.patientSearch: (context) =>
            const Scaffold(body: Text('Patient Search Screen')),
        AppRoutes.dashboard: (context) =>
            const Scaffold(body: Text('Dashboard Screen')),
        AppRoutes.patientDirectory: (context) =>
            const Scaffold(body: Text('Patient Directory Screen')),
        AppRoutes.appointmentsOverview: (context) =>
            const Scaffold(body: Text('Appointments Overview Screen')),
        AppRoutes.doctorProfile: (context) =>
            const Scaffold(body: Text('Doctor Profile Screen')),
        AppRoutes.notificationCenter: (context) =>
            const Scaffold(body: Text('Notification Center Screen')),
      },
      home: QrProcessingScreen(
        autoNavigate: autoNavigate,
        processingDuration: const Duration(milliseconds: 50),
        shouldFail: shouldFail,
        qrData: qrData,
        failureTitle: failureTitle,
        failureMessage: failureMessage,
        onProcess: onProcess,
      ),
    );
  }

  testWidgets('QrProcessingScreen renders exact Figma node 10:633 components', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget(autoNavigate: false));
    await tester.pump();

    expect(find.text('Verifying Secure QR'), findsOneWidget);
    expect(find.text('Reading QR'), findsOneWidget);
    expect(find.text('Verifying Identity'), findsOneWidget);
    expect(find.text('Checking Access\nPermission'), findsOneWidget);
    expect(find.text('IN\nPROGRESS'), findsOneWidget);
    expect(find.text('Loading Patient Summary'), findsOneWidget);
    expect(find.byIcon(Icons.qr_code_2_rounded), findsOneWidget);
  });

  testWidgets(
    'Empty/missing qrData routes to Invalid or Unsupported QR Code (non-retryable)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const permissionChannel = MethodChannel('com.careid.doctor/permissions');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissionChannel, (call) async {
        if (call.method == 'requestCameraPermission') {
          return 'granted';
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissionChannel, null);
      });

      await tester.pumpWidget(createTestWidget(autoNavigate: true));
      expect(find.text('Verifying Secure QR'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
      expect(find.text('Try Again'), findsNothing);
      expect(find.text('Manual Patient Search'), findsOneWidget);
      expect(find.text('Verification Success Screen'), findsNothing);
    },
  );

  testWidgets(
    'When successful verification is specified, navigates to qrVerificationSuccess',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const permissionChannel = MethodChannel('com.careid.doctor/permissions');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissionChannel, (call) async {
        if (call.method == 'requestCameraPermission') {
          return 'granted';
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissionChannel, null);
      });

      await tester.pumpWidget(
        createTestWidget(autoNavigate: true, shouldFail: false),
      );
      expect(find.text('Verifying Secure QR'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Verification Success Screen'), findsOneWidget);
    },
  );

  testWidgets(
    'Processing exception maps to Verification Failed with message details',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const permissionChannel = MethodChannel('com.careid.doctor/permissions');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissionChannel, (call) async {
        if (call.method == 'requestCameraPermission') {
          return 'granted';
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissionChannel, null);
      });

      await tester.pumpWidget(
        createTestWidget(
          autoNavigate: true,
          onProcess: () async {
            throw Exception('Cryptographic verification gateway timeout');
          },
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Verification Failed'), findsOneWidget);
      expect(
        find.text('Cryptographic verification gateway timeout'),
        findsOneWidget,
      );
      expect(find.text('Try Again'), findsOneWidget);
    },
  );

  testWidgets(
    'Retryable error: Tapping Try Again navigates to CameraPermission -> LiveQrScannerScreen',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const permissionChannel = MethodChannel('com.careid.doctor/permissions');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissionChannel, (call) async {
        if (call.method == 'requestCameraPermission') {
          return 'granted';
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissionChannel, null);
      });

      await tester.pumpWidget(
        createTestWidget(
          autoNavigate: true,
          shouldFail: true,
          failureTitle: 'Service Unavailable',
          failureMessage: 'Temporary backend outage.',
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Service Unavailable'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);

      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();
      expect(find.text('Camera Access\nRequired'), findsOneWidget);

      await tester.tap(find.text('Allow Camera'));
      await tester.pumpAndSettle();
      expect(find.text('Live QR Scanner Screen'), findsOneWidget);
    },
  );

  testWidgets(
    'QrProcessingScreen navigates to Notification Center on bell tap',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const permissionChannel = MethodChannel('com.careid.doctor/permissions');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissionChannel, (call) async {
        if (call.method == 'requestCameraPermission') {
          return 'granted';
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissionChannel, null);
      });

      await tester.pumpWidget(createTestWidget(autoNavigate: false));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Notification Center Screen'), findsOneWidget);
    },
  );
}
