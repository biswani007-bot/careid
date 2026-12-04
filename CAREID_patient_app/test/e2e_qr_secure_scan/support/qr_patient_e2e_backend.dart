import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/network/api_constants.dart';
import 'package:care_id_patient_app/core/session/session_cleanup.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/qr/data/qr_pdf_and_share_service.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../e2e/helpers/e2e_app_harness.dart';
import '../../e2e/helpers/synthetic_data.dart';
import 'qr_patient_e2e_fixtures.dart';

class RecordedQrRequest {
  final String method;
  final String path;
  final String? authorization;
  final String bodyText;

  const RecordedQrRequest({
    required this.method,
    required this.path,
    required this.authorization,
    required this.bodyText,
  });
}

class PatientQrBackendRecord {
  final String patientId;
  final String userId;
  final String patientName;
  final String careIdNumber;
  final String healthCardNumber;
  String qrId;
  String status;
  String? qrPayload;
  String? qrUrl;
  bool qrSharingEnabled;
  DateTime? issuedAt;
  DateTime? expiresAt;
  DateTime? revokedAt;
  Map<String, bool> sharedFields;
  final List<String> invalidatedTokens = <String>[];
  final List<Map<String, dynamic>> accessHistory = <Map<String, dynamic>>[];
  int rotationCounter = 0;

  PatientQrBackendRecord({
    required this.patientId,
    required this.userId,
    required this.patientName,
    required this.careIdNumber,
    required this.healthCardNumber,
    required this.qrId,
    required this.status,
    required this.qrPayload,
    this.qrUrl,
    required this.qrSharingEnabled,
    this.issuedAt,
    this.expiresAt,
    this.revokedAt,
    Map<String, bool>? sharedFields,
  }) : sharedFields = sharedFields ??
            <String, bool>{
              'fullName': true,
              'careIdNumber': true,
              'dateOfBirth': false,
              'bloodGroup': false,
              'gender': false,
              'profilePhoto': false,
              'mobileNumber': false,
              'emailAddress': false,
              'residentialAddress': false,
            };

  Map<String, dynamic> toQrMeJson({bool? regenerated, bool? replaced}) {
    return QrPatientE2eFixtures.buildQrMeDataMap(
      id: qrId,
      status: status,
      qrPayload: status == 'ACTIVE' ? qrPayload : null,
      qrUrl: qrUrl,
      qrSharingEnabled: qrSharingEnabled,
      patientName: patientName,
      careIdNumber: careIdNumber,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
      revokedAt: revokedAt,
      regenerated: regenerated,
      replaced: replaced,
    );
  }
}

/// Fault injection modes for deterministic network/backend failure testing.
enum QrBackendFaultMode {
  none,
  timeoutException,
  socketRefused,
  server500,
  serviceUnavailable503,
  sharingDisabled409,
  unauthorized401,
}

/// Stateful, patient-isolated QR backend stub implementing `PROJECT.md § Interface Contracts`.
class QrPatientE2eBackend {
  final Map<String, PatientQrBackendRecord> _recordsByToken =
      <String, PatientQrBackendRecord>{};
  final List<RecordedQrRequest> recordedRequests = <RecordedQrRequest>[];
  final List<QrBackendFaultMode> _queuedNextQrFaults = <QrBackendFaultMode>[];

  QrBackendFaultMode persistentFaultMode = QrBackendFaultMode.none;
  bool wrap409InDataEnvelope = false;

  QrPatientE2eBackend() {
    reset();
  }

  void reset() {
    recordedRequests.clear();
    _queuedNextQrFaults.clear();
    persistentFaultMode = QrBackendFaultMode.none;
    wrap409InDataEnvelope = false;

    final now = DateTime.now().toUtc();
    _recordsByToken
      ..clear()
      ..[FakeCareIdBackend.patientAToken] = PatientQrBackendRecord(
        patientId: FakeCareIdBackend.patientAProfileId,
        userId: FakeCareIdBackend.patientAUserId,
        patientName: SyntheticData.patientA.fullName,
        careIdNumber: QrPatientE2eFixtures.patientACareIdNumber,
        healthCardNumber: QrPatientE2eFixtures.patientAHealthCardNumber,
        qrId: 'qr-patient-a-001',
        status: 'ACTIVE',
        qrPayload: QrPatientE2eFixtures.patientACanonicalPayload,
        qrUrl: null,
        qrSharingEnabled: true,
        issuedAt: now.subtract(const Duration(minutes: 5)),
        expiresAt: now.add(const Duration(hours: 24)),
      )
      ..[FakeCareIdBackend.patientBToken] = PatientQrBackendRecord(
        patientId: FakeCareIdBackend.patientBProfileId,
        userId: FakeCareIdBackend.patientBUserId,
        patientName: SyntheticData.patientB.fullName,
        careIdNumber: QrPatientE2eFixtures.patientBCareIdNumber,
        healthCardNumber: QrPatientE2eFixtures.patientBHealthCardNumber,
        qrId: 'qr-patient-b-001',
        status: 'ACTIVE',
        qrPayload: QrPatientE2eFixtures.patientBCanonicalPayload,
        qrUrl: null,
        qrSharingEnabled: true,
        issuedAt: now.subtract(const Duration(minutes: 5)),
        expiresAt: now.add(const Duration(hours: 24)),
      );
  }

  PatientQrBackendRecord get patientARecord =>
      _recordsByToken[FakeCareIdBackend.patientAToken]!;

  PatientQrBackendRecord get patientBRecord =>
      _recordsByToken[FakeCareIdBackend.patientBToken]!;

  void queueFaultForNextQrCall(QrBackendFaultMode mode) {
    _queuedNextQrFaults.add(mode);
  }

  int countRequests(String method, String pathSuffix) {
    return recordedRequests
        .where((r) => r.method == method && r.path.endsWith(pathSuffix))
        .length;
  }

  PatientQrBackendRecord? _resolveSession(Map<String, String> headers) {
    final auth = headers['authorization'] ?? headers['Authorization'] ?? '';
    if (!auth.startsWith('Bearer ')) return null;
    final token = auth.substring('Bearer '.length).trim();
    return _recordsByToken[token];
  }

  Future<FakeHttpResponse?> handleCustomRequest(
    String method,
    Uri uri,
    Map<String, String> headers,
    List<int> bodyBytes,
  ) async {
    var path = uri.path;
    if (path.startsWith('/api/v1')) {
      path = path.substring('/api/v1'.length);
    }
    if (path.isEmpty) path = '/';

    final isQrOrCardRoute = path.startsWith('/qr/') || path == '/health-cards';
    if (!isQrOrCardRoute) {
      return null; // Let FakeCareIdBackend handle /patients/me/full, /auth/*, etc.
    }

    final bodyText = bodyBytes.isEmpty ? '' : utf8.decode(bodyBytes);
    recordedRequests.add(
      RecordedQrRequest(
        method: method,
        path: path,
        authorization: headers['authorization'] ?? headers['Authorization'],
        bodyText: bodyText,
      ),
    );

    final fault = _queuedNextQrFaults.isNotEmpty
        ? _queuedNextQrFaults.removeAt(0)
        : persistentFaultMode;

    switch (fault) {
      case QrBackendFaultMode.none:
        break;
      case QrBackendFaultMode.timeoutException:
        throw TimeoutException('Simulated backend timeout for $method $path');
      case QrBackendFaultMode.socketRefused:
        throw const SocketException('Connection refused (simulated)');
      case QrBackendFaultMode.server500:
        return FakeHttpResponse.json(500, <String, dynamic>{
          'success': false,
          'statusCode': 500,
          'code': 'INTERNAL_SERVER_ERROR',
          'message': 'Internal QR verification service error. Please retry.',
        });
      case QrBackendFaultMode.serviceUnavailable503:
        return FakeHttpResponse.json(503, <String, dynamic>{
          'success': false,
          'statusCode': 503,
          'code': 'SERVICE_UNAVAILABLE',
          'message': 'QR service temporarily unavailable.',
        });
      case QrBackendFaultMode.unauthorized401:
        return FakeHttpResponse.json(401, <String, dynamic>{
          'success': false,
          'statusCode': 401,
          'code': 'UNAUTHORIZED',
          'message': 'Session expired. Please sign in again.',
        });
      case QrBackendFaultMode.sharingDisabled409:
        return FakeHttpResponse.json(
          409,
          QrPatientE2eFixtures.sharingDisabledErrorBody(
            wrappedInData: wrap409InDataEnvelope,
          ),
        );
    }

    final record = _resolveSession(headers);
    if (record == null) {
      return FakeHttpResponse.json(401, <String, dynamic>{
        'success': false,
        'statusCode': 401,
        'code': 'UNAUTHORIZED',
        'message': 'Unauthorized',
      });
    }

    if (method == 'GET' && path == '/qr/me') {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': record.toQrMeJson(),
      });
    }

    if (method == 'POST' && path == '/qr/me/ensure') {
      if (!record.qrSharingEnabled) {
        return FakeHttpResponse.json(
          409,
          QrPatientE2eFixtures.sharingDisabledErrorBody(
            wrappedInData: wrap409InDataEnvelope,
          ),
        );
      }
      final needsRegen = record.status != 'ACTIVE' ||
          record.qrPayload == null ||
          (record.expiresAt != null && !record.expiresAt!.isAfter(DateTime.now().toUtc()));
      if (needsRegen) {
        record.rotationCounter += 1;
        final isB = record.patientId == FakeCareIdBackend.patientBProfileId;
        final newToken = isB
            ? 'pB_ens${record.rotationCounter}_Q8wE2rT6yU1iO9pA5sD3fG7hJ'
            : 'pA_ens${record.rotationCounter}_7kM9xR2vQ8nL4wZ6tB1yH5cJ';
        record.qrPayload = '${QrPatientE2eFixtures.canonicalPrefix}$newToken';
        record.qrUrl = null;
        record.status = 'ACTIVE';
        record.revokedAt = null;
        record.issuedAt = DateTime.now().toUtc();
        record.expiresAt = record.issuedAt!.add(const Duration(hours: 24));
      }
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': record.toQrMeJson(regenerated: needsRegen),
      });
    }

    if (method == 'POST' && path == '/qr/me/replace') {
      if (!record.qrSharingEnabled) {
        return FakeHttpResponse.json(
          409,
          QrPatientE2eFixtures.sharingDisabledErrorBody(
            wrappedInData: wrap409InDataEnvelope,
          ),
        );
      }
      final prev = record.qrPayload;
      if (prev != null) {
        record.invalidatedTokens.add(prev);
      }
      record.rotationCounter += 1;
      final isB = record.patientId == FakeCareIdBackend.patientBProfileId;
      final nextPayload = record.rotationCounter == 1
          ? (isB
              ? QrPatientE2eFixtures.patientBRotatedPayload
              : QrPatientE2eFixtures.patientARotatedPayload)
          : '${QrPatientE2eFixtures.canonicalPrefix}${isB ? "pB" : "pA"}_rot${record.rotationCounter}_9Z4mW2xV7cN1qL8kP5jH3gF6';
      record.qrPayload = nextPayload;
      record.qrUrl = null;
      record.status = 'ACTIVE';
      record.revokedAt = null;
      record.issuedAt = DateTime.now().toUtc();
      record.expiresAt = record.issuedAt!.add(const Duration(hours: 24));
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': record.toQrMeJson(replaced: true),
      });
    }

    if (method == 'POST' && path == '/qr/me/revoke') {
      final prev = record.qrPayload;
      if (prev != null) {
        record.invalidatedTokens.add(prev);
      }
      record.status = 'REVOKED';
      record.qrPayload = null;
      record.qrUrl = null;
      record.revokedAt = DateTime.now().toUtc();
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': record.toQrMeJson(),
      });
    }

    if (method == 'GET' && path == '/qr/preferences') {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': <String, dynamic>{
          'qrSharingEnabled': record.qrSharingEnabled,
          'fields': record.sharedFields,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        },
      });
    }

    if (method == 'PATCH' && path == '/qr/preferences') {
      final body = bodyText.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(bodyText) as Map);
      if (body['qrSharingEnabled'] is bool) {
        record.qrSharingEnabled = body['qrSharingEnabled'] as bool;
        if (!record.qrSharingEnabled && record.status == 'ACTIVE') {
          record.status = 'DISABLED';
        } else if (record.qrSharingEnabled && record.status == 'DISABLED') {
          record.status = record.qrPayload != null ? 'ACTIVE' : 'NONE';
        }
      }
      if (body['fields'] is Map) {
        final rawFields = Map<String, dynamic>.from(body['fields'] as Map);
        rawFields.forEach((k, v) {
          if (v is bool) {
            record.sharedFields[k] = v;
          }
        });
      }
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': <String, dynamic>{
          'qrSharingEnabled': record.qrSharingEnabled,
          'fields': record.sharedFields,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        },
      });
    }

    if (method == 'GET' && path == '/qr/access-history') {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': <String, dynamic>{
          'items': record.accessHistory,
          'total': record.accessHistory.length,
        },
      });
    }

    if (method == 'GET' && path == '/health-cards') {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'statusCode': 200,
        'data': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'hc-${record.patientId}',
            'cardNumber': record.healthCardNumber,
            'status': record.status,
            'qrPayload': record.qrPayload,
          },
        ],
      });
    }

    return null;
  }
}

/// Combined harness wiring `E2eAppHarness`, `ApiClient.instance.configureHttpClientForTesting`,
/// `QrPatientE2eBackend`, and isolated `docsDir` / `tempDir` disk tracking for `QrPdfAndShareService`.
class QrPatientE2eHarness {
  final E2eAppHarness appHarness = E2eAppHarness();
  final QrPatientE2eBackend qrBackend = QrPatientE2eBackend();

  Directory? _docsDir;
  Directory? _cacheTempDir;
  final List<String> openedPdfPaths = <String>[];

  Directory get docsDir {
    return _docsDir ??= Directory(
      '${appHarness.tempDirectory.path}${Platform.pathSeparator}qr_docs',
    )..createSync(recursive: true);
  }

  Directory get cacheTempDir {
    return _cacheTempDir ??= Directory(
      '${appHarness.tempDirectory.path}${Platform.pathSeparator}qr_temp',
    )..createSync(recursive: true);
  }

  Future<void> install({
    WidgetTester? tester,
    bool configureRedmi8A = true,
    bool trapOverflows = true,
    bool suppressOverflowForwarding = false,
  }) async {
    QrPatientEnvGuard.assertSafeBaseUrl(ApiConstants.baseUrl);
    QrPatientEnvGuard.assertIsolatedSyntheticPhone(SyntheticData.patientA.phone);
    QrPatientEnvGuard.assertIsolatedSyntheticPhone(SyntheticData.patientB.phone);
    qrBackend.reset();
    openedPdfPaths.clear();

    await appHarness.install(
      tester: tester,
      configureRedmi8A: configureRedmi8A,
      trapOverflows: trapOverflows,
      suppressOverflowForwarding: suppressOverflowForwarding,
    );

    appHarness.fakeBackend.onCustomRequest = qrBackend.handleCustomRequest;

    // Force ApiClient.instance to always route via a fresh HttpClient routed
    // through QrPatientE2eBackend + FakeCareIdBackend regardless of singleton init order.
    ApiClient.instance.configureHttpClientForTesting(
      clientFactory: () => _QrRoutedHttpClient(
        qrBackend: qrBackend,
        fallbackBackend: appHarness.fakeBackend,
      ),
    );

    // Wire QrPdfAndShareService hooks into isolated dirs and SharePlus capture.
    QrPdfAndShareService.instance.documentsDirectoryProvider = () async => docsDir;
    QrPdfAndShareService.instance.temporaryDirectoryProvider =
        () async => cacheTempDir;
    QrPdfAndShareService.instance.shareHandler =
        (params) => SharePlus.instance.share(params);
    QrPdfAndShareService.instance.openFileHandler =
        (filePath, {String? type}) async {
      openedPdfPaths.add(filePath);
      return OpenResult(type: ResultType.done, message: 'done');
    };

    addTearDown(dispose);
  }

  Future<void> seedIsolatedSession({
    required String accessToken,
    required String refreshToken,
    required String phone,
    required String patientId,
    required String userId,
  }) async {
    QrPatientEnvGuard.assertIsolatedSyntheticPhone(phone);
    await appHarness.seedAuthenticatedSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      phone: phone,
      patientId: patientId,
      userId: userId,
    );
  }

  Future<void> loginAsPatientA() async {
    await seedIsolatedSession(
      accessToken: FakeCareIdBackend.patientAToken,
      refreshToken: FakeCareIdBackend.patientARefreshToken,
      phone: SyntheticData.patientA.phone,
      patientId: FakeCareIdBackend.patientAProfileId,
      userId: FakeCareIdBackend.patientAUserId,
    );
  }

  Future<void> loginAsPatientB() async {
    await seedIsolatedSession(
      accessToken: FakeCareIdBackend.patientBToken,
      refreshToken: FakeCareIdBackend.patientBRefreshToken,
      phone: SyntheticData.patientB.phone,
      patientId: FakeCareIdBackend.patientBProfileId,
      userId: FakeCareIdBackend.patientBUserId,
    );
  }

  Future<void> logout() async {
    await SessionManager.instance.clearSession();
  }

  /// Lists any cached QR PDF/PNG files still on disk across docsDir, cacheTempDir,
  /// and root tempDirectory.
  List<File> listCachedQrFilesOnDisk() {
    final dirs = <Directory>[
      docsDir,
      cacheTempDir,
      appHarness.tempDirectory,
    ];
    final seenPaths = <String>{};
    final matched = <File>[];
    for (final dir in dirs) {
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isEmpty
            ? ''
            : entity.uri.pathSegments.last;
        final isQrPdf = name.startsWith('CareID_QR_') && name.endsWith('.pdf');
        final isQrPng = name.startsWith('careid_qr_') && name.endsWith('.png');
        if ((isQrPdf || isQrPng) && seenPaths.add(entity.path)) {
          matched.add(entity);
        }
      }
    }
    return matched;
  }

  Future<void> dispose() async {
    QrPdfAndShareService.instance.resetTestHooks();
    ApiClient.instance.resetHttpClientForTesting();
    QrService.instance.reset();
    SessionCleanup.clearAllUserCaches();
    await appHarness.dispose();
  }
}

class _QrRoutedHttpClient implements HttpClient {
  final QrPatientE2eBackend qrBackend;
  final FakeCareIdBackend fallbackBackend;

  _QrRoutedHttpClient({
    required this.qrBackend,
    required this.fallbackBackend,
  });

  @override
  bool autoUncompress = true;

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  int? maxConnectionsPerHost;

  @override
  String? userAgent;

  @override
  set authenticate(
      Future<bool> Function(Uri url, String scheme, String? realm)? f) {}

  @override
  set authenticateProxy(
      Future<bool> Function(String host, int port, String scheme, String? realm)?
          f) {}

  @override
  set badCertificateCallback(
      bool Function(X509Certificate cert, String host, int port)? callback) {}

  @override
  set connectionFactory(
      Future<ConnectionTask<Socket>> Function(
              Uri url, String? proxyHost, int? proxyPort)?
          f) {}

  @override
  set findProxy(String Function(Uri url)? f) {}

  @override
  set keyLog(void Function(String line)? callback) {}

  @override
  void addCredentials(
      Uri url, String realm, HttpClientCredentials credentials) {}

  @override
  void addProxyCredentials(String host, int port, String realm,
      HttpClientCredentials credentials) {}

  @override
  void close({bool force = false}) {}

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    QrPatientEnvGuard.assertSafeUri(url);
    return _QrStubHttpRequest(
      method: method,
      uri: url,
      responder: (m, u, headers, body) async {
        final custom = await qrBackend.handleCustomRequest(m, u, headers, body);
        if (custom != null) return custom;
        return fallbackBackend.handle(m, u, headers, body);
      },
    );
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);

  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);

  @override
  Future<HttpClientRequest> open(
          String method, String host, int port, String path) =>
      openUrl(method, Uri(scheme: 'http', host: host, port: port, path: path));

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('GET', host, port, path);

  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('POST', host, port, path);

  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      open('PUT', host, port, path);

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      open('PATCH', host, port, path);

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      open('DELETE', host, port, path);

  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      open('HEAD', host, port, path);
}

class _QrStubHeaders implements HttpHeaders {
  final Map<String, List<String>> _values = <String, List<String>>{};

  _QrStubHeaders([Map<String, String>? initial]) {
    initial?.forEach((k, v) {
      _values[k.toLowerCase()] = <String>[v];
    });
  }

  Map<String, String> toSingleValueMap() => <String, String>{
        for (final e in _values.entries)
          if (e.value.isNotEmpty) e.key: e.value.first,
      };

  @override
  bool chunkedTransferEncoding = false;

  @override
  int contentLength = -1;

  @override
  ContentType? get contentType {
    final raw = value(HttpHeaders.contentTypeHeader);
    return raw == null ? null : ContentType.parse(raw);
  }

  @override
  set contentType(ContentType? type) {
    if (type == null) {
      removeAll(HttpHeaders.contentTypeHeader);
    } else {
      set(HttpHeaders.contentTypeHeader, type.toString());
    }
  }

  @override
  DateTime? date;

  @override
  DateTime? expires;

  @override
  String? host;

  @override
  DateTime? ifModifiedSince;

  @override
  bool persistentConnection = true;

  @override
  int? port;

  @override
  List<String>? operator [](String name) => _values[name.toLowerCase()];

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _values.putIfAbsent(name.toLowerCase(), () => <String>[]).add('$value');
  }

  @override
  void clear() => _values.clear();

  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _values.forEach(action);

  @override
  void noFolding(String name) {}

  @override
  void remove(String name, Object value) {
    _values[name.toLowerCase()]?.remove('$value');
  }

  @override
  void removeAll(String name) => _values.remove(name.toLowerCase());

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = <String>['$value'];
  }

  @override
  String? value(String name) {
    final list = _values[name.toLowerCase()];
    return (list == null || list.isEmpty) ? null : list.first;
  }
}

class _QrStubHttpRequest implements HttpClientRequest {
  @override
  final String method;

  @override
  final Uri uri;

  final Future<FakeHttpResponse> Function(
    String method,
    Uri uri,
    Map<String, String> headers,
    List<int> bodyBytes,
  ) responder;

  @override
  final HttpHeaders headers = _QrStubHeaders();

  final BytesBuilder _body = BytesBuilder();
  final Completer<HttpClientResponse> _done = Completer<HttpClientResponse>();

  @override
  Encoding encoding = utf8;

  @override
  bool bufferOutput = true;

  @override
  int contentLength = -1;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  _QrStubHttpRequest({
    required this.method,
    required this.uri,
    required this.responder,
  });

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  List<Cookie> get cookies => <Cookie>[];

  @override
  Future<HttpClientResponse> get done => _done.future;

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    if (!_done.isCompleted) {
      _done.completeError(
        exception ?? const HttpException('Aborted'),
        stackTrace,
      );
    }
  }

  @override
  void add(List<int> data) => _body.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    if (!_done.isCompleted) _done.completeError(error, stackTrace);
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      _body.add(chunk);
    }
  }

  @override
  Future<void> flush() async {}

  @override
  void write(Object? object) {
    if (object != null) {
      _body.add(encoding.encode('$object'));
    }
  }

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void writeln([Object? object = '']) => write('${object ?? ''}\n');

  @override
  Future<HttpClientResponse> close() async {
    final stubHeaders = headers as _QrStubHeaders;
    final fakeResp = await responder(
      method,
      uri,
      stubHeaders.toSingleValueMap(),
      _body.takeBytes(),
    );
    final resp = _QrStubHttpResponse(fakeResp);
    if (!_done.isCompleted) {
      _done.complete(resp);
    }
    return resp;
  }
}

class _QrStubHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  final FakeHttpResponse _response;
  final _QrStubHeaders _headers;

  _QrStubHttpResponse(this._response)
      : _headers = _QrStubHeaders(_response.headers);

  @override
  X509Certificate? get certificate => null;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  int get contentLength => _response.bodyBytes.length;

  @override
  List<Cookie> get cookies => <Cookie>[];

  @override
  Future<Socket> detachSocket() {
    throw UnsupportedError('detachSocket is not supported in QR E2E stub');
  }

  @override
  HttpHeaders get headers => _headers;

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => '';

  @override
  Future<HttpClientResponse> redirect([
    String? method,
    Uri? url,
    bool? followLoops,
  ]) {
    throw UnsupportedError('redirect is not supported in QR E2E stub');
  }

  @override
  List<RedirectInfo> get redirects => const <RedirectInfo>[];

  @override
  int get statusCode => _response.statusCode;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final stream = _response.bodyBytes.isEmpty
        ? const Stream<List<int>>.empty()
        : Stream<List<int>>.value(_response.bodyBytes);
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
