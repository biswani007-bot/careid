import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:careid_doctor/core/constants/api_constants.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/features/qr_scan/access_denied_screen.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'qr_doctor_e2e_fixtures.dart';

/// Parsed result from CareID Doctor QR payload validation.
class QrContractParseResult {
  final bool isAccepted;
  final String? token;
  final String sourceKind; // 'CANONICAL', 'LEGACY_URL', or 'REJECTED'
  final String? rejectionReason;

  const QrContractParseResult._({
    required this.isAccepted,
    required this.sourceKind,
    this.token,
    this.rejectionReason,
  });

  factory QrContractParseResult.accepted({
    required String token,
    required String sourceKind,
  }) =>
      QrContractParseResult._(
        isAccepted: true,
        token: token,
        sourceKind: sourceKind,
      );

  factory QrContractParseResult.rejected(String reason) =>
      QrContractParseResult._(
        isAccepted: false,
        sourceKind: 'REJECTED',
        rejectionReason: reason,
      );
}

/// Strict R2/R4 opaque-box QR payload validator for Doctor App scanning.
///
/// Accepts ONLY:
/// 1. `CAREID-QR-V1:<opaque-token>` (`^[A-Za-z0-9_-]{16,128}$`)
/// 2. Allowlisted CareID legacy `/q/<opaque-token>` (or `/q?token=<opaque-token>`)
///    URLs on the 6 CareID origins — extracted locally with ZERO HTTP fetches.
class QrContractPayloadParser {
  static const String canonicalPrefix = 'CAREID-QR-V1:';
  static final RegExp opaqueTokenPattern = RegExp(r'^[A-Za-z0-9_-]{16,128}$');

  static const Set<String> allowlistedOrigins = {
    'https://qr.vnvision.in',
    'https://360api.vnvision.in',
    'http://localhost:3001',
    'http://127.0.0.1:3001',
    'http://10.0.2.2:3001',
    'http://192.168.10.110:3001',
  };

  static QrContractParseResult parse(String? rawPayload) {
    if (rawPayload == null) {
      return QrContractParseResult.rejected('QR payload is empty.');
    }
    final trimmed = rawPayload.trim();
    if (trimmed.isEmpty) {
      return QrContractParseResult.rejected('QR payload is empty.');
    }

    // 1. Canonical CAREID-QR-V1:<token>
    if (trimmed.startsWith(canonicalPrefix)) {
      final token = trimmed.substring(canonicalPrefix.length).trim();
      if (!opaqueTokenPattern.hasMatch(token)) {
        return QrContractParseResult.rejected(
          'Malformed canonical CareID QR token.',
        );
      }
      return QrContractParseResult.accepted(
        token: token,
        sourceKind: 'CANONICAL',
      );
    }

    // 2. Allowlisted legacy CareID URL (/q/<token> or /q?token=<token>)
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
        return QrContractParseResult.rejected('Malformed URL in QR payload.');
      }
      final origin = _normalizeOrigin(uri);
      if (!allowlistedOrigins.contains(origin)) {
        return QrContractParseResult.rejected(
          'Unsupported external URL origin: $origin',
        );
      }

      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      String? extractedToken;
      if (segments.length == 2 && segments[0] == 'q') {
        extractedToken = segments[1].trim();
      } else if (segments.length == 1 && segments[0] == 'q') {
        extractedToken = uri.queryParameters['token']?.trim();
      }

      if (extractedToken == null ||
          !opaqueTokenPattern.hasMatch(extractedToken)) {
        return QrContractParseResult.rejected(
          'Allowlisted URL does not contain a valid CareID /q/<token> credential.',
        );
      }
      return QrContractParseResult.accepted(
        token: extractedToken,
        sourceKind: 'LEGACY_URL',
      );
    }

    // 3. Reject everything else: arbitrary schemes, card numbers, raw UUIDs,
    // PT-CAREID-*, raw JSON patientId spoofs, HVQR-* bypass, etc.
    return QrContractParseResult.rejected(
      'Unsupported QR credential format.',
    );
  }

  static String _normalizeOrigin(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final hasExplicitPort = uri.hasPort &&
        !((scheme == 'http' && uri.port == 80) ||
            (scheme == 'https' && uri.port == 443));
    return hasExplicitPort ? '$scheme://$host:${uri.port}' : '$scheme://$host';
  }
}

/// Presentation metadata for all 9 R4 Doctor QR error states.
class QrErrorPresentation {
  final QrDoctorErrorKind kind;
  final String title;
  final String message;
  final bool retryable;
  final String? primaryActionLabel;

  const QrErrorPresentation({
    required this.kind,
    required this.title,
    required this.message,
    required this.retryable,
    this.primaryActionLabel,
  });

  static QrErrorPresentation fromKind(
    QrDoctorErrorKind kind, {
    String? customMessage,
  }) {
    switch (kind) {
      case QrDoctorErrorKind.qrExpired:
        return QrErrorPresentation(
          kind: kind,
          title: 'QR Code Expired',
          message: customMessage ??
              'This patient QR code has expired. Ask the patient to refresh their QR.',
          retryable: false,
        );
      case QrDoctorErrorKind.qrRevoked:
        return QrErrorPresentation(
          kind: kind,
          title: 'QR Code Revoked',
          message: customMessage ??
              'This QR code has been revoked or replaced and can no longer be used.',
          retryable: false,
        );
      case QrDoctorErrorKind.qrInvalidOrUnsupported:
        return QrErrorPresentation(
          kind: kind,
          title: 'Invalid or Unsupported QR Code',
          message: customMessage ??
              'The scanned QR code is malformed or not a valid CareID patient QR.',
          retryable: false,
        );
      case QrDoctorErrorKind.doctorSessionExpired:
        return QrErrorPresentation(
          kind: kind,
          title: 'Doctor Session Expired',
          message: customMessage ??
              'Your doctor session has expired. Please sign in again to verify patient QR codes.',
          retryable: false,
          primaryActionLabel: 'Sign In Again',
        );
      case QrDoctorErrorKind.doctorUnauthorized:
        return QrErrorPresentation(
          kind: kind,
          title: 'Doctor Account Not Authorized',
          message: customMessage ??
              'Your account is not verified or authorized to scan patient QR codes.',
          retryable: false,
        );
      case QrDoctorErrorKind.clinicalAccessDenied:
        return QrErrorPresentation(
          kind: kind,
          title: 'Clinical Access Denied',
          message: customMessage ??
              'Explicit patient consent is required to access clinical records.',
          retryable: false,
          primaryActionLabel: 'Request Access',
        );
      case QrDoctorErrorKind.backendUnavailable:
        return QrErrorPresentation(
          kind: kind,
          title: 'Service Unavailable',
          message: customMessage ??
              'Unable to reach CareID verification server. Check connectivity and retry.',
          retryable: true,
          primaryActionLabel: 'Retry',
        );
      case QrDoctorErrorKind.networkTimeout:
        return QrErrorPresentation(
          kind: kind,
          title: 'Verification Timed Out',
          message: customMessage ??
              'The verification request timed out. Please retry.',
          retryable: true,
          primaryActionLabel: 'Retry',
        );
      case QrDoctorErrorKind.unexpectedServerError:
        return QrErrorPresentation(
          kind: kind,
          title: 'Server Verification Error',
          message: customMessage ??
              'An unexpected server error occurred during verification. Please retry.',
          retryable: true,
          primaryActionLabel: 'Retry',
        );
    }
  }
}

/// Programmatic controller for simulating camera barcode frame events on
/// [ContractDoctorQrAppShell].
class ContractQrScannerController {
  void Function(String rawValue)? _onFrame;
  bool get isLocked => _isLockedCheck?.call() ?? false;
  bool Function()? _isLockedCheck;

  void emitBarcodeFrame(String rawValue) {
    _onFrame?.call(rawValue);
  }
}

/// R4/R5-compliant Doctor QR contract shell wired directly to `MockClient`
/// (`package:http/testing.dart`) and `SessionService`, enforcing:
/// - Strict canonical/allowlisted-legacy parsing with 0 outbound legacy fetches
/// - Anti-duplicate scan debounce (`verifyCallCount == 1` per active scan)
/// - All 9 distinct error states + appropriate Retry policy
/// - `Patient QR Scanned Successfully` 3-action dialog
/// - Backend-resolved `entityId` navigation + `403` -> `AccessDeniedScreen`
/// - Patient A -> Patient B profile & records state clearing
class ContractDoctorQrAppShell extends StatefulWidget {
  final http.Client httpClient;
  final ContractQrScannerController scannerController;
  final String initialRoute;
  final Object? initialArguments;
  final Duration verifyTimeout;

  const ContractDoctorQrAppShell({
    super.key,
    required this.httpClient,
    required this.scannerController,
    this.initialRoute = AppRoutes.liveQrScanner,
    this.initialArguments,
    this.verifyTimeout = const Duration(seconds: 5),
  });

  @override
  State<ContractDoctorQrAppShell> createState() =>
      _ContractDoctorQrAppShellState();
}

class _ContractDoctorQrAppShellState extends State<ContractDoctorQrAppShell> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  final RouteObserver<ModalRoute<void>> _routeObserver =
      RouteObserver<ModalRoute<void>>();

  /// Active patient state cache (MUST be cleared whenever patientId changes).
  String? _cachedProfilePatientId;
  Map<String, dynamic>? _cachedProfileData;
  String? _cachedRecordsPatientId;
  List<Map<String, dynamic>> _cachedRecords = [];

  void _clearPriorPatientStateIfChanged(String newPatientId) {
    if (_cachedProfilePatientId != null &&
        _cachedProfilePatientId != newPatientId) {
      _cachedProfileData = null;
      _cachedProfilePatientId = null;
    }
    if (_cachedRecordsPatientId != null &&
        _cachedRecordsPatientId != newPatientId) {
      _cachedRecords = [];
      _cachedRecordsPatientId = null;
    }
  }

  Future<void> _clearAllCachedPatientState() async {
    _cachedProfilePatientId = null;
    _cachedProfileData = null;
    _cachedRecordsPatientId = null;
    _cachedRecords = [];
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navKey,
      navigatorObservers: [_routeObserver],
      initialRoute: widget.initialRoute,
      onGenerateRoute: (settings) {
        final args = settings.arguments ??
            (settings.name == widget.initialRoute
                ? widget.initialArguments
                : null);

        switch (settings.name) {
          case AppRoutes.liveQrScanner:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractLiveQrScannerScreen(
                controller: widget.scannerController,
                routeObserver: _routeObserver,
              ),
            );
          case AppRoutes.qrProcessing:
            final map = args is Map<String, dynamic>
                ? args
                : <String, dynamic>{};
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractQrProcessingScreen(
                httpClient: widget.httpClient,
                rawPayload: map['qrData']?.toString() ?? '',
                verifyTimeout: widget.verifyTimeout,
                onVerifiedSuccess: (verifiedPayload) {
                  final entityId =
                      verifiedPayload['entityId']?.toString() ?? '';
                  _clearPriorPatientStateIfChanged(entityId);
                },
              ),
            );
          case AppRoutes.qrVerificationSuccess:
            final data = args is Map<String, dynamic>
                ? args
                : <String, dynamic>{};
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractQrVerificationSuccessScreen(
                verifiedData: data,
                httpClient: widget.httpClient,
              ),
            );
          case AppRoutes.qrError:
            final err = args is Map<String, dynamic>
                ? args
                : <String, dynamic>{};
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractQrErrorScreen(
                presentation: err['presentation'] as QrErrorPresentation,
                rawPayload: err['rawPayload']?.toString() ?? '',
              ),
            );
          case AppRoutes.accessDenied:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const AccessDeniedScreen(),
            );
          case AppRoutes.patientProfile:
            final map = args is Map<String, dynamic>
                ? args
                : <String, dynamic>{};
            final entityId = map['entityId']?.toString() ?? '';
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractPatientProfileScreen(
                entityId: entityId,
                httpClient: widget.httpClient,
                previousPatientId: _cachedProfilePatientId,
                previousProfileData: _cachedProfileData,
                onProfileLoaded: (id, profile) {
                  _cachedProfilePatientId = id;
                  _cachedProfileData = profile;
                },
              ),
            );
          case AppRoutes.medicalRecords:
            final map = args is Map<String, dynamic>
                ? args
                : <String, dynamic>{};
            final entityId = map['entityId']?.toString() ?? '';
            final patientName = map['patientName']?.toString() ?? '';
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractMedicalRecordsScreen(
                entityId: entityId,
                patientName: patientName,
                httpClient: widget.httpClient,
                previousPatientId: _cachedRecordsPatientId,
                previousRecords: _cachedRecords,
                onRecordsLoaded: (id, recs) {
                  _cachedRecordsPatientId = id;
                  _cachedRecords = recs;
                },
              ),
            );
          case AppRoutes.login:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Doctor Sign In'),
                      ElevatedButton(
                        onPressed: () async {
                          await _clearAllCachedPatientState();
                          if (_navKey.currentState != null) {
                            _navKey.currentState!.pushReplacementNamed(
                              AppRoutes.liveQrScanner,
                            );
                          }
                        },
                        child: const Text('Return to Scanner'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          case AppRoutes.patientSearch:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const Scaffold(
                body: Center(child: Text('Manual Patient Search Screen')),
              ),
            );
          default:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractLiveQrScannerScreen(
                controller: widget.scannerController,
                routeObserver: _routeObserver,
              ),
            );
        }
      },
    );
  }
}

class _ContractLiveQrScannerScreen extends StatefulWidget {
  final ContractQrScannerController controller;
  final RouteObserver<ModalRoute<void>> routeObserver;

  const _ContractLiveQrScannerScreen({
    required this.controller,
    required this.routeObserver,
  });

  @override
  State<_ContractLiveQrScannerScreen> createState() =>
      _ContractLiveQrScannerScreenState();
}

class _ContractLiveQrScannerScreenState
    extends State<_ContractLiveQrScannerScreen> with RouteAware {
  bool _isHandlingScan = false;
  bool _isRouteCovered = false;
  ModalRoute<void>? _subscribedRoute;

  @override
  void initState() {
    super.initState();
    widget.controller._onFrame = _onDetectFrame;
    widget.controller._isLockedCheck = () => _isHandlingScan || _isRouteCovered;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        widget.routeObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      widget.routeObserver.subscribe(this, route);
    }
  }

  @override
  void didPushNext() {
    _isRouteCovered = true;
    _isHandlingScan = true;
  }

  @override
  void didPopNext() {
    if (mounted) {
      setState(() {
        _isRouteCovered = false;
        _isHandlingScan = false;
      });
    } else {
      _isRouteCovered = false;
      _isHandlingScan = false;
    }
  }

  @override
  void dispose() {
    if (_subscribedRoute != null) {
      widget.routeObserver.unsubscribe(this);
      _subscribedRoute = null;
    }
    if (widget.controller._onFrame == _onDetectFrame) {
      widget.controller._onFrame = null;
      widget.controller._isLockedCheck = null;
    }
    super.dispose();
  }

  void _onDetectFrame(String rawValue) {
    if (_isHandlingScan || _isRouteCovered || !mounted) return;
    _isHandlingScan = true;

    Navigator.pushNamed(
      context,
      AppRoutes.qrProcessing,
      arguments: <String, dynamic>{'qrData': rawValue},
    ).then((_) {
      if (mounted && !_isRouteCovered) {
        setState(() {
          _isHandlingScan = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('contract_scanner_screen'),
      appBar: AppBar(title: const Text('CareID Scanner')),
      body: const Center(
        child: Text(
          'Align Patient CareID QR Code within the frame to verify.',
        ),
      ),
    );
  }
}

class _ContractQrProcessingScreen extends StatefulWidget {
  final http.Client httpClient;
  final String rawPayload;
  final Duration verifyTimeout;
  final void Function(Map<String, dynamic> verifiedPayload) onVerifiedSuccess;

  const _ContractQrProcessingScreen({
    required this.httpClient,
    required this.rawPayload,
    required this.verifyTimeout,
    required this.onVerifiedSuccess,
  });

  @override
  State<_ContractQrProcessingScreen> createState() =>
      _ContractQrProcessingScreenState();
}

class _ContractQrProcessingScreenState
    extends State<_ContractQrProcessingScreen> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _process());
    }
  }

  Future<void> _process() async {
    final parsed = QrContractPayloadParser.parse(widget.rawPayload);
    if (!parsed.isAccepted || parsed.token == null) {
      _navigateToError(
        QrErrorPresentation.fromKind(
          QrDoctorErrorKind.qrInvalidOrUnsupported,
          customMessage: parsed.rejectionReason,
        ),
      );
      return;
    }

    try {
      final token = await SessionService().getAccessToken();
      final uri = Uri.parse('${ApiConstants.baseUrl}${ApiConstants.qrVerify}');
      final response = await widget.httpClient
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'token': parsed.token,
              'deviceInfo': 'CAREiD Doctor E2E',
              'location': '0,0',
            }),
          )
          .timeout(widget.verifyTimeout);

      if (!mounted) return;

      final decoded = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>
          : <String, dynamic>{};

      if (response.statusCode == 401) {
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.doctorSessionExpired,
            customMessage: decoded['message']?.toString(),
          ),
        );
        return;
      }

      if (response.statusCode == 403) {
        final errCode = decoded['errorCode']?.toString() ?? '';
        if (errCode == 'CLINICAL_ACCESS_DENIED') {
          Navigator.pushReplacementNamed(context, AppRoutes.accessDenied);
          return;
        }
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.doctorUnauthorized,
            customMessage: decoded['message']?.toString(),
          ),
        );
        return;
      }

      if (response.statusCode == 408) {
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.networkTimeout,
            customMessage: decoded['message']?.toString(),
          ),
        );
        return;
      }

      if (response.statusCode == 503) {
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.backendUnavailable,
            customMessage: decoded['message']?.toString(),
          ),
        );
        return;
      }

      if (response.statusCode >= 500) {
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.unexpectedServerError,
            customMessage: decoded['message']?.toString(),
          ),
        );
        return;
      }

      final data = decoded['data'] is Map<String, dynamic>
          ? decoded['data'] as Map<String, dynamic>
          : <String, dynamic>{};

      if (data['isValid'] == true) {
        widget.onVerifiedSuccess(data);
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.qrVerificationSuccess,
          arguments: data,
        );
        return;
      }

      // Map backend errorCode / status cleanly (never default to QR Code Expired)
      final errorCode = (data['errorCode'] ?? '').toString().toUpperCase();
      final status = (data['status'] ?? '').toString().toUpperCase();
      final failureReason = data['failureReason']?.toString();

      if (errorCode == 'QR_EXPIRED' || status == 'EXPIRED') {
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.qrExpired,
            customMessage: failureReason,
          ),
        );
      } else if (errorCode == 'QR_REVOKED' ||
          errorCode == 'QR_ROTATED' ||
          status == 'REVOKED' ||
          status == 'ROTATED') {
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.qrRevoked,
            customMessage: failureReason,
          ),
        );
      } else {
        _navigateToError(
          QrErrorPresentation.fromKind(
            QrDoctorErrorKind.qrInvalidOrUnsupported,
            customMessage: failureReason,
          ),
        );
      }
    } on TimeoutException {
      if (!mounted) return;
      _navigateToError(
        QrErrorPresentation.fromKind(QrDoctorErrorKind.networkTimeout),
      );
    } on SocketException {
      if (!mounted) return;
      _navigateToError(
        QrErrorPresentation.fromKind(QrDoctorErrorKind.backendUnavailable),
      );
    } catch (e) {
      if (!mounted) return;
      _navigateToError(
        QrErrorPresentation.fromKind(
          QrDoctorErrorKind.unexpectedServerError,
          customMessage: e.toString(),
        ),
      );
    }
  }

  void _navigateToError(QrErrorPresentation presentation) {
    if (!mounted) return;
    if (presentation.kind == QrDoctorErrorKind.clinicalAccessDenied) {
      Navigator.pushReplacementNamed(context, AppRoutes.accessDenied);
      return;
    }
    Navigator.pushReplacementNamed(
      context,
      AppRoutes.qrError,
      arguments: <String, dynamic>{
        'presentation': presentation,
        'rawPayload': widget.rawPayload,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Verifying Secure QR'),
          ],
        ),
      ),
    );
  }
}

class _ContractQrErrorScreen extends StatelessWidget {
  final QrErrorPresentation presentation;
  final String rawPayload;

  const _ContractQrErrorScreen({
    required this.presentation,
    required this.rawPayload,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verification Error')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              presentation.title,
              key: const Key('qr_error_title'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(
              presentation.message,
              key: const Key('qr_error_message'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (presentation.retryable)
              ElevatedButton(
                key: const Key('qr_error_retry_button'),
                onPressed: () {
                  Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.qrProcessing,
                    arguments: <String, dynamic>{'qrData': rawPayload},
                  );
                },
                child: const Text('Retry'),
              )
            else if (presentation.kind ==
                QrDoctorErrorKind.doctorSessionExpired)
              ElevatedButton(
                key: const Key('qr_error_signin_button'),
                onPressed: () {
                  Navigator.pushReplacementNamed(context, AppRoutes.login);
                },
                child: const Text('Sign In Again'),
              ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('qr_error_scan_another_button'),
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Scan Another QR'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                Navigator.pushReplacementNamed(
                  context,
                  AppRoutes.patientSearch,
                );
              },
              child: const Text('Manual Patient Search'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContractQrVerificationSuccessScreen extends StatelessWidget {
  final Map<String, dynamic> verifiedData;
  final http.Client httpClient;

  const _ContractQrVerificationSuccessScreen({
    required this.verifiedData,
    required this.httpClient,
  });

  @override
  Widget build(BuildContext context) {
    final entityId = verifiedData['entityId']?.toString() ?? '';
    final patient = verifiedData['patient'] is Map<String, dynamic>
        ? verifiedData['patient'] as Map<String, dynamic>
        : <String, dynamic>{};
    final fullName = patient['fullName']?.toString() ?? '';
    final patientNumber = patient['patientNumber']?.toString() ?? '';
    final bloodGroup = patient['bloodGroup']?.toString() ?? '';
    final age = patient['age']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Verification Result')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Patient Verified'),
            const SizedBox(height: 12),
            Text(fullName, key: const Key('verified_patient_name')),
            Text('ID: $patientNumber'),
            Text('Entity: $entityId'),
            Text('Blood Group: $bloodGroup'),
            Text('Age: $age'),
            const SizedBox(height: 24),
            ElevatedButton(
              key: const Key('open_patient_actions_button'),
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Patient QR Scanned Successfully'),
                    content: Text('Verified patient: $fullName'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () async {
                          Navigator.of(dialogContext).pop();
                          await _openRecords(
                            context,
                            entityId: entityId,
                            patientName: fullName,
                          );
                        },
                        child: const Text('View Patient Records'),
                      ),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          Navigator.pushReplacementNamed(
                            context,
                            AppRoutes.patientProfile,
                            arguments: <String, dynamic>{
                              'entityId': entityId,
                            },
                          );
                        },
                        child: const Text('View Patient Profile'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Open Patient Profile'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Scan Another QR'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRecords(
    BuildContext context, {
    required String entityId,
    required String patientName,
  }) async {
    final token = await SessionService().getAccessToken();
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}${ApiConstants.doctorPatientMedicalRecords(entityId)}',
    );
    final res = await httpClient.get(
      uri,
      headers: {
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
    );
    if (!context.mounted) return;
    if (res.statusCode == 403) {
      Navigator.pushReplacementNamed(context, AppRoutes.accessDenied);
      return;
    }
    Navigator.pushReplacementNamed(
      context,
      AppRoutes.medicalRecords,
      arguments: <String, dynamic>{
        'entityId': entityId,
        'patientName': patientName,
      },
    );
  }
}

class _ContractPatientProfileScreen extends StatefulWidget {
  final String entityId;
  final http.Client httpClient;
  final String? previousPatientId;
  final Map<String, dynamic>? previousProfileData;
  final void Function(String id, Map<String, dynamic> data) onProfileLoaded;

  const _ContractPatientProfileScreen({
    required this.entityId,
    required this.httpClient,
    required this.previousPatientId,
    required this.previousProfileData,
    required this.onProfileLoaded,
  });

  @override
  State<_ContractPatientProfileScreen> createState() =>
      _ContractPatientProfileScreenState();
}

class _ContractPatientProfileScreenState
    extends State<_ContractPatientProfileScreen> {
  Map<String, dynamic>? _profile;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Strict patient isolation: clear prior patient's state immediately if ID changed.
    if (widget.previousPatientId == widget.entityId &&
        widget.previousProfileData != null) {
      _profile = widget.previousProfileData;
    } else {
      _profile = null;
    }
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final token = await SessionService().getAccessToken();
      final uri = Uri.parse(
        '${ApiConstants.baseUrl}${ApiConstants.doctorPatientById(widget.entityId)}',
      );
      final res = await widget.httpClient.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
      );
      if (!mounted) return;
      if (res.statusCode >= 400) {
        setState(() {
          _loading = false;
          _error = 'Failed to load patient profile (${res.statusCode})';
        });
        return;
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      widget.onProfileLoaded(widget.entityId, data);
      setState(() {
        _profile = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final allergies =
        (_profile?['allergies'] as List?)?.join(', ') ?? '';
    final conditions =
        (_profile?['chronicConditions'] as List?)?.join(', ') ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Patient Profile'),
        actions: [
          TextButton(
            onPressed: () => Navigator.maybePop(context),
            child: const Text('Scan Another QR'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_profile?['fullName']?.toString() ?? ''),
                      Text('Patient ID: ${widget.entityId}'),
                      Text(
                        'CareID: ${_profile?['patientNumber'] ?? ''}',
                      ),
                      Text('Blood Group: ${_profile?['bloodGroup'] ?? ''}'),
                      Text('Allergies: $allergies'),
                      Text('Conditions: $conditions'),
                    ],
                  ),
                ),
    );
  }
}

class _ContractMedicalRecordsScreen extends StatefulWidget {
  final String entityId;
  final String patientName;
  final http.Client httpClient;
  final String? previousPatientId;
  final List<Map<String, dynamic>> previousRecords;
  final void Function(String id, List<Map<String, dynamic>> records)
      onRecordsLoaded;

  const _ContractMedicalRecordsScreen({
    required this.entityId,
    required this.patientName,
    required this.httpClient,
    required this.previousPatientId,
    required this.previousRecords,
    required this.onRecordsLoaded,
  });

  @override
  State<_ContractMedicalRecordsScreen> createState() =>
      _ContractMedicalRecordsScreenState();
}

class _ContractMedicalRecordsScreenState
    extends State<_ContractMedicalRecordsScreen> {
  List<Map<String, dynamic>> _records = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Clear prior patient records if patientId changed.
    if (widget.previousPatientId == widget.entityId) {
      _records = List<Map<String, dynamic>>.from(widget.previousRecords);
    } else {
      _records = [];
    }
    _fetch();
  }

  Future<void> _fetch() async {
    final token = await SessionService().getAccessToken();
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}${ApiConstants.doctorPatientMedicalRecords(widget.entityId)}',
    );
    final res = await widget.httpClient.get(
      uri,
      headers: {
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
    );
    if (!mounted) return;
    if (res.statusCode == 403) {
      Navigator.pushReplacementNamed(context, AppRoutes.accessDenied);
      return;
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final raw = (body['data'] as List?) ?? const [];
    final mapped = raw.whereType<Map<String, dynamic>>().toList();
    widget.onRecordsLoaded(widget.entityId, mapped);
    setState(() {
      _records = mapped;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Medical Records — ${widget.patientName}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _records.length,
              itemBuilder: (_, idx) {
                final rec = _records[idx];
                return ListTile(
                  title: Text(rec['title']?.toString() ?? ''),
                  subtitle: Text(rec['chiefComplaint']?.toString() ?? ''),
                );
              },
            ),
    );
  }
}
