import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/session/session_cleanup.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/core/theme/app_theme.dart';
import 'package:care_id_patient_app/core/utils/document_picker_helper.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/main.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
// Transitive platform interface packages are required on Windows where
// dart_plugin_registrant.dart overrides MethodChannel defaults with FFI plugins.
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

import 'synthetic_data.dart';

// ---------------------------------------------------------------------------
// Recorded plugin invocations & queued responses
// ---------------------------------------------------------------------------

class ImagePickerInvocation {
  final ImageSource source;
  final CameraDevice preferredCameraDevice;
  final double? maxWidth;
  final double? maxHeight;
  final int? imageQuality;

  const ImagePickerInvocation({
    required this.source,
    required this.preferredCameraDevice,
    this.maxWidth,
    this.maxHeight,
    this.imageQuality,
  });
}

class FakeImagePickerOutcome {
  final Uint8List? bytes;
  final String filename;
  final bool isCancelled;
  final PlatformException? exception;

  const FakeImagePickerOutcome.file({
    required Uint8List this.bytes,
    required this.filename,
  })  : isCancelled = false,
        exception = null;

  const FakeImagePickerOutcome.cancelled()
      : bytes = null,
        filename = '',
        isCancelled = true,
        exception = null;

  const FakeImagePickerOutcome.error(PlatformException this.exception)
      : bytes = null,
        filename = '',
        isCancelled = false;
}

class FilePickerInvocation {
  final FileType type;
  final List<String>? allowedExtensions;
  final bool allowMultiple;

  const FilePickerInvocation({
    required this.type,
    this.allowedExtensions,
    required this.allowMultiple,
  });
}

class FakeFilePickerOutcome {
  final Uint8List? bytes;
  final String filename;
  final bool isCancelled;
  final PlatformException? exception;

  const FakeFilePickerOutcome.file({
    required Uint8List this.bytes,
    required this.filename,
  })  : isCancelled = false,
        exception = null;

  const FakeFilePickerOutcome.cancelled()
      : bytes = null,
        filename = '',
        isCancelled = true,
        exception = null;

  const FakeFilePickerOutcome.error(PlatformException this.exception)
      : bytes = null,
        filename = '',
        isCancelled = false;
}

class CapturedShareInvocation {
  final String? text;
  final String? subject;
  final String? title;
  final Uri? uri;
  final List<String> paths;
  final List<String> mimeTypes;
  final List<String>? fileNameOverrides;
  final Map<String, Uint8List> fileBytesByPath;

  const CapturedShareInvocation({
    this.text,
    this.subject,
    this.title,
    this.uri,
    required this.paths,
    required this.mimeTypes,
    this.fileNameOverrides,
    required this.fileBytesByPath,
  });
}

// ---------------------------------------------------------------------------
// Concrete PlatformFile & PlatformInterface fakes
// ---------------------------------------------------------------------------

final class _E2ePlatformFile extends PlatformFile {
  final String _name;
  final Uri _uri;
  final XFile _xFile;
  final Uint8List _bytes;

  _E2ePlatformFile({
    required String name,
    required String path,
    required Uint8List bytes,
  })  : _name = name,
        _uri = Uri.file(path),
        _xFile = XFile.fromData(bytes, path: path, name: name),
        _bytes = bytes;

  @override
  String get name => _name;

  @override
  Uri get uri => _uri;

  @override
  XFile get xFile => _xFile;

  @override
  int? lengthSync() => _bytes.length;

  @override
  Future<int?> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream<Uint8List>.value(_bytes);
}

class _E2ePathProviderPlatform extends PathProviderPlatform {
  Directory Function() tempDirProvider;

  _E2ePathProviderPlatform(this.tempDirProvider);

  String get _root => tempDirProvider().path;

  @override
  Future<String?> getTemporaryPath() async => _root;

  @override
  Future<String?> getApplicationSupportPath() async => _root;

  @override
  Future<String?> getLibraryPath() async => _root;

  @override
  Future<String?> getApplicationDocumentsPath() async => _root;

  @override
  Future<String?> getApplicationCachePath() async => _root;

  @override
  Future<String?> getExternalStoragePath() async => _root;

  @override
  Future<List<String>?> getExternalCachePaths() async => <String>[_root];

  @override
  Future<List<String>?> getExternalStoragePaths({StorageDirectory? type}) async =>
      <String>[_root];

  @override
  Future<String?> getDownloadsPath() async => _root;
}

class _E2eImagePickerPlatform extends ImagePickerPlatform {
  final Future<XFile?> Function(
    ImageSource source,
    ImagePickerOptions options,
  ) onPickImage;

  _E2eImagePickerPlatform(this.onPickImage);

  @override
  bool supportsImageSource(ImageSource source) =>
      source == ImageSource.camera || source == ImageSource.gallery;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) =>
      onPickImage(source, options);

  @override
  @Deprecated('Use getImageFromSource instead.')
  Future<XFile?> getImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
  }) =>
      onPickImage(
        source,
        ImagePickerOptions(
          maxWidth: maxWidth,
          maxHeight: maxHeight,
          imageQuality: imageQuality,
          preferredCameraDevice: preferredCameraDevice,
        ),
      );
}

class _E2eFilePickerPlatform extends FilePickerPlatform {
  final Future<PlatformFile?> Function(
    FileType type,
    List<String>? allowedExtensions,
    bool allowMultiple,
  ) onPickFile;

  _E2eFilePickerPlatform(this.onPickFile);

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) =>
      onPickFile(type, allowedExtensions, false);

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    final picked = await onPickFile(type, allowedExtensions, true);
    return picked == null ? <PlatformFile>[] : <PlatformFile>[picked];
  }
}

/// Singleton delegating [SharePlatform] so even though `SharePlus.instance`
/// freezes `SharePlatform.instance` once on first access, every test's
/// `E2eAppHarness` receives all share invocations.
class _E2eSharePlatform extends SharePlatform {
  _E2eSharePlatform._();
  static final _E2eSharePlatform instance = _E2eSharePlatform._();

  Future<ShareResult> Function(ShareParams params)? activeDelegate;

  @override
  Future<ShareResult> share(ShareParams params) async {
    final delegate = activeDelegate;
    if (delegate != null) {
      return delegate(params);
    }
    return const ShareResult('shared', ShareResultStatus.success);
  }
}

// ---------------------------------------------------------------------------
// Stateful in-memory Fake CareID Backend for deterministic UI E2E tests
// ---------------------------------------------------------------------------

class FakeHttpResponse {
  final int statusCode;
  final Map<String, String> headers;
  final List<int> bodyBytes;

  FakeHttpResponse({
    required this.statusCode,
    Map<String, String>? headers,
    List<int>? bodyBytes,
  })  : headers = headers ?? <String, String>{'content-type': 'application/json'},
        bodyBytes = bodyBytes ?? const <int>[];

  factory FakeHttpResponse.json(int statusCode, Object? payload) {
    return FakeHttpResponse(
      statusCode: statusCode,
      headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
      bodyBytes: utf8.encode(jsonEncode(payload)),
    );
  }

  factory FakeHttpResponse.bytes(
    int statusCode,
    List<int> bytes, {
    String contentType = 'application/octet-stream',
  }) {
    return FakeHttpResponse(
      statusCode: statusCode,
      headers: <String, String>{
        'content-type': contentType,
        'cache-control': 'private, no-store',
      },
      bodyBytes: bytes,
    );
  }
}

class _StoredAttachment {
  final String id;
  final String ownerPatientId;
  final String fileName;
  final String originalName;
  final String mimeType;
  final String category;
  final List<int> bytes;

  _StoredAttachment({
    required this.id,
    required this.ownerPatientId,
    required this.fileName,
    required this.originalName,
    required this.mimeType,
    required this.category,
    required this.bytes,
  });

  Map<String, dynamic> toDto() => <String, dynamic>{
        'id': id,
        'fileName': fileName,
        'originalName': originalName,
        'fileSize': bytes.length,
        'mimeType': mimeType,
        'category': category,
        'storageKey': 'insurance/$ownerPatientId/$fileName',
        'storageUrl': '/api/v1/attachments/file/$fileName',
      };
}

class _FakeUserSession {
  final String userId;
  final String patientId;
  final String phone;
  final String accessToken;
  final String refreshToken;
  final SyntheticPatient? patientSpec;

  const _FakeUserSession({
    required this.userId,
    required this.patientId,
    required this.phone,
    required this.accessToken,
    required this.refreshToken,
    this.patientSpec,
  });
}

/// Stateful in-memory CareID backend stub enforcing auth, JWT ownership,
/// 403 IDOR boundaries, 503 OCR-off default, attachment uploads, and policy CRUD.
class FakeCareIdBackend {
  static const String patientAToken = 'e2e-jwt-patient-a-token';
  static const String patientARefreshToken = 'e2e-jwt-patient-a-refresh';
  static const String patientAUserId = '11111111-1111-4111-8111-111111111111';
  static const String patientAProfileId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

  static const String patientBToken = 'e2e-jwt-patient-b-token';
  static const String patientBRefreshToken = 'e2e-jwt-patient-b-refresh';
  static const String patientBUserId = '22222222-2222-4222-8222-222222222222';
  static const String patientBProfileId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

  bool ocrServiceAvailable = false;
  Map<String, dynamic>? ocrCustomExtraction;
  Future<FakeHttpResponse?> Function(
    String method,
    Uri uri,
    Map<String, String> headers,
    List<int> bodyBytes,
  )? onCustomRequest;

  int _seq = 1;
  final Map<String, _FakeUserSession> _sessionsByToken = <String, _FakeUserSession>{};
  final Map<String, String> _challengesByPhone = <String, String>{};
  final List<Map<String, dynamic>> _policies = <Map<String, dynamic>>[];
  final Map<String, _StoredAttachment> _attachmentsByFileName = <String, _StoredAttachment>{};

  FakeCareIdBackend() {
    reset();
  }

  void reset() {
    _seq = 1;
    ocrServiceAvailable = false;
    ocrCustomExtraction = null;
    onCustomRequest = null;
    _policies.clear();
    _attachmentsByFileName.clear();
    _challengesByPhone.clear();
    _sessionsByToken
      ..clear()
      ..[patientAToken] = const _FakeUserSession(
        userId: patientAUserId,
        patientId: patientAProfileId,
        phone: '+16505559101',
        accessToken: patientAToken,
        refreshToken: patientARefreshToken,
        patientSpec: SyntheticData.patientA,
      )
      ..[patientBToken] = const _FakeUserSession(
        userId: patientBUserId,
        patientId: patientBProfileId,
        phone: '+16505559102',
        accessToken: patientBToken,
        refreshToken: patientBRefreshToken,
        patientSpec: SyntheticData.patientB,
      );
  }

  List<Map<String, dynamic>> get storedPolicies =>
      List<Map<String, dynamic>>.unmodifiable(_policies);

  Map<String, dynamic> seedPolicyForPatient({
    required String patientId,
    required SyntheticPolicySpec spec,
    String verificationStatus = 'PENDING',
    String? attachmentId,
    String? documentUrl,
    String? documentName,
    String? documentMimeType,
  }) {
    final id = 'pol-${(_seq++).toString().padLeft(4, '0')}';
    final record = <String, dynamic>{
      'id': id,
      'patientProfileId': patientId,
      'providerName': spec.providerName,
      'policyNumber': spec.policyNumber,
      'insuranceType': spec.insuranceType,
      'expiryDate': spec.expiryDate,
      'startDate': spec.startDate,
      'isPrimary': spec.isPrimary ?? false,
      'status': spec.status,
      'verificationStatus': verificationStatus,
      'isVerified': verificationStatus == 'VERIFIED',
      'groupNumber': ?spec.groupNumber,
      'coverageDetails': ?spec.coverageDetails,
      'attachmentId': ?attachmentId,
      'documentUrl': ?documentUrl,
      'documentName': ?documentName,
      'documentMimeType': ?documentMimeType,
      'isDeleted': false,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    _policies.add(record);
    return Map<String, dynamic>.from(record);
  }

  _FakeUserSession? _resolveAuth(Map<String, String> headers) {
    final auth = headers['authorization'] ?? headers['Authorization'] ?? '';
    if (!auth.startsWith('Bearer ')) return null;
    final token = auth.substring('Bearer '.length).trim();
    return _sessionsByToken[token];
  }

  Future<FakeHttpResponse> handle(
    String method,
    Uri uri,
    Map<String, String> headers,
    List<int> bodyBytes,
  ) async {
    if (onCustomRequest != null) {
      final custom = await onCustomRequest!(method, uri, headers, bodyBytes);
      if (custom != null) return custom;
    }

    var path = uri.path;
    if (path.startsWith('/api/v1')) {
      path = path.substring('/api/v1'.length);
    }
    if (path.isEmpty) path = '/';

    // Public health/readiness
    if (method == 'GET' && path == '/health') {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{'status': 'ok', 'service': 'CareID-E2E-Stub'},
      });
    }
    if (method == 'GET' && path == '/ready') {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{'status': 'ready', 'database': 'connected'},
      });
    }

    // Auth endpoints
    if (method == 'POST' && path == '/auth/otp/request') {
      final body = _decodeJsonMap(bodyBytes);
      final phone = body['phone']?.toString() ?? '';
      final challengeId = 'chl-${_seq++}';
      _challengesByPhone[challengeId] = phone;
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'challengeId': challengeId,
          'message': 'OTP dispatched to synthetic inbox',
        },
      });
    }
    if (method == 'POST' && path == '/auth/otp/verify') {
      final body = _decodeJsonMap(bodyBytes);
      final challengeId = body['challengeId']?.toString() ?? '';
      final phone = body['phone']?.toString() ?? _challengesByPhone[challengeId] ?? SyntheticData.patientA.phone;
      final isB = phone == SyntheticData.patientB.phone;
      final session = isB
          ? _sessionsByToken[patientBToken]!
          : _sessionsByToken[patientAToken]!;
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'accessToken': session.accessToken,
          'refreshToken': session.refreshToken,
          'expiresIn': 3600,
          'user': <String, dynamic>{'id': session.userId, 'phone': session.phone},
          'roles': <String>['PATIENT'],
          'patientProfile': <String, dynamic>{'id': session.patientId},
        },
      });
    }
    if (method == 'POST' && path == '/auth/token/refresh') {
      final body = _decodeJsonMap(bodyBytes);
      final refresh = body['refreshToken']?.toString() ?? '';
      final matched = _sessionsByToken.values.cast<_FakeUserSession?>().firstWhere(
            (s) => s?.refreshToken == refresh,
            orElse: () => null,
          );
      if (matched == null) {
        return FakeHttpResponse.json(401, <String, dynamic>{
          'success': false,
          'message': 'Invalid refresh token',
        });
      }
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'accessToken': matched.accessToken,
          'refreshToken': matched.refreshToken,
        },
      });
    }
    if (method == 'POST' && path == '/auth/logout') {
      return FakeHttpResponse.json(200, <String, dynamic>{'success': true});
    }

    // Authenticated endpoints
    final session = _resolveAuth(headers);
    if (session == null) {
      return FakeHttpResponse.json(401, <String, dynamic>{
        'success': false,
        'message': 'Unauthorized',
      });
    }

    if (method == 'GET' && path == '/patients/me/full') {
      final spec = session.patientSpec ?? SyntheticData.patientA;
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'id': session.patientId,
          'userId': session.userId,
          'firstName': spec.firstName,
          'lastName': spec.lastName,
          'dateOfBirth': spec.dateOfBirth,
          'gender': spec.gender,
          'bloodGroup': spec.bloodGroup,
          'phone': session.phone,
          'email': spec.email,
          'address': spec.address,
          'status': 'ACTIVE',
          'knownAllergies': <String>[],
          'chronicConditions': <String>[],
        },
      });
    }

    if (method == 'GET' && path == '/patients/me/dashboard') {
      final myPolicies = _activePoliciesFor(session.patientId);
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'activeInsurance': myPolicies.isNotEmpty ? myPolicies.first : null,
          'recordCounts': <String, dynamic>{
            'total': 0,
            'medical': 0,
            'dental': 0,
            'vision': 0,
          },
          'unreadNotificationsCount': 0,
        },
      });
    }

    if (method == 'GET' && path == '/notifications/unread-count') {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{'count': 0},
      });
    }

    if (method == 'GET' &&
        (path == '/patients/treatment-offers' ||
            path == '/financing/options' ||
            path == '/financing/offers' ||
            path == '/financing/applications' ||
            path == '/security/consents/active' ||
            path == '/security/consents')) {
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <dynamic>[],
      });
    }

    if (method == 'GET' && path == '/qr/me') {
      final spec = session.patientSpec ?? SyntheticData.patientA;
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'id': 'qr-${session.patientId}',
          'status': 'ACTIVE',
          'qrUrl': 'careid://health-id/${session.patientId}',
          'qrSharingEnabled': true,
          'patientName': spec.fullName,
          'careIdNumber': 'CID-${session.patientId.substring(0, 8).toUpperCase()}',
        },
      });
    }

    // Attachments upload & download
    if (method == 'POST' && path == '/attachments') {
      final contentType = headers['content-type'] ?? headers['Content-Type'] ?? '';
      final parsed = _parseMultipart(contentType, bodyBytes);
      if (parsed == null || parsed.fileBytes.isEmpty) {
        return FakeHttpResponse.json(400, <String, dynamic>{
          'success': false,
          'message': 'Missing multipart file',
        });
      }
      if (parsed.fileBytes.length > 15 * 1024 * 1024) {
        return FakeHttpResponse.json(400, <String, dynamic>{
          'success': false,
          'message': 'File size exceeds 15MB limit',
        });
      }
      final id = 'att-${(_seq++).toString().padLeft(4, '0')}';
      final storedName = '${id}_${parsed.filename}';
      final record = _StoredAttachment(
        id: id,
        ownerPatientId: session.patientId,
        fileName: storedName,
        originalName: parsed.filename,
        mimeType: parsed.fileMimeType,
        category: parsed.fields['category'] ?? 'INSURANCE_DOCUMENT',
        bytes: parsed.fileBytes,
      );
      _attachmentsByFileName[storedName] = record;
      return FakeHttpResponse.json(201, <String, dynamic>{
        'success': true,
        'data': record.toDto(),
      });
    }

    if (method == 'GET' && path.startsWith('/attachments/file/')) {
      final filename = path.substring('/attachments/file/'.length);
      final att = _attachmentsByFileName[filename];
      if (att == null) {
        return FakeHttpResponse.json(404, <String, dynamic>{
          'success': false,
          'message': 'Attachment not found',
        });
      }
      if (att.ownerPatientId != session.patientId) {
        return FakeHttpResponse.json(403, <String, dynamic>{
          'success': false,
          'message': 'Forbidden: cross-patient attachment access denied',
        });
      }
      return FakeHttpResponse.bytes(200, att.bytes, contentType: att.mimeType);
    }

    // OCR endpoint (503 when worker is off by default)
    if (method == 'POST' && path == '/insurance/ocr') {
      if (!ocrServiceAvailable) {
        return FakeHttpResponse.json(503, <String, dynamic>{
          'success': false,
          'message': 'OCR extraction service unavailable; enter policy details manually.',
        });
      }
      return FakeHttpResponse.json(200, <String, dynamic>{
        'success': true,
        'data': ocrCustomExtraction ?? <String, dynamic>{},
      });
    }

    // Policies collection: GET / POST /insurance/policies
    if (path == '/insurance/policies') {
      if (method == 'GET') {
        return FakeHttpResponse.json(200, <String, dynamic>{
          'success': true,
          'data': _activePoliciesFor(session.patientId),
        });
      }
      if (method == 'POST') {
        return _createPolicyForPatient(session.patientId, _decodeJsonMap(bodyBytes));
      }
    }

    // Patient insurance cards: GET / POST /patients/:patientId/insurance-cards
    final patientCardsMatch =
        RegExp(r'^/patients/([^/]+)/insurance-cards$').firstMatch(path);
    if (patientCardsMatch != null) {
      final requestedPid = patientCardsMatch.group(1)!;
      final resolvedPid = requestedPid == 'me' ? session.patientId : requestedPid;
      if (resolvedPid != session.patientId) {
        return FakeHttpResponse.json(403, <String, dynamic>{
          'success': false,
          'message': 'Forbidden: cannot access another patient insurance cards',
        });
      }
      if (method == 'GET') {
        return FakeHttpResponse.json(200, <String, dynamic>{
          'success': true,
          'data': _activePoliciesFor(session.patientId),
        });
      }
      if (method == 'POST') {
        return _createPolicyForPatient(session.patientId, _decodeJsonMap(bodyBytes));
      }
    }

    // Single policy / card endpoints: /insurance/policies/:id & /insurance-cards/:id & /insurance/cards/:id
    final singlePolicyMatch =
        RegExp(r'^/(?:insurance/policies|insurance-cards|insurance/cards)/([^/]+)$')
            .firstMatch(path);
    if (singlePolicyMatch != null) {
      final id = singlePolicyMatch.group(1)!;
      final idx = _policies.indexWhere(
        (p) => p['id'] == id && p['isDeleted'] != true,
      );
      if (idx == -1) {
        return FakeHttpResponse.json(404, <String, dynamic>{
          'success': false,
          'message': 'Insurance policy not found',
        });
      }
      final policy = _policies[idx];
      if (policy['patientProfileId'] != session.patientId) {
        return FakeHttpResponse.json(403, <String, dynamic>{
          'success': false,
          'message': 'Forbidden: policy belongs to another patient',
        });
      }
      if (method == 'GET') {
        return FakeHttpResponse.json(200, <String, dynamic>{
          'success': true,
          'data': Map<String, dynamic>.from(policy),
        });
      }
      if (method == 'PUT' || method == 'PATCH') {
        final updates = _decodeJsonMap(bodyBytes);
        final updated = <String, dynamic>{...policy, ...updates};
        updated['id'] = policy['id'];
        updated['patientProfileId'] = policy['patientProfileId'];
        _policies[idx] = updated;
        return FakeHttpResponse.json(200, <String, dynamic>{
          'success': true,
          'data': Map<String, dynamic>.from(updated),
        });
      }
      if (method == 'DELETE') {
        policy['isDeleted'] = true;
        policy['status'] = 'ARCHIVED';
        return FakeHttpResponse.json(200, <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{'message': 'Insurance policy deleted'},
        });
      }
    }

    return FakeHttpResponse.json(404, <String, dynamic>{
      'success': false,
      'message': 'Stub route not found: $method $path',
    });
  }

  List<Map<String, dynamic>> _activePoliciesFor(String patientId) {
    return _policies
        .where((p) => p['patientProfileId'] == patientId && p['isDeleted'] != true)
        .map((p) => Map<String, dynamic>.from(p))
        .toList();
  }

  FakeHttpResponse _createPolicyForPatient(
    String patientId,
    Map<String, dynamic> body,
  ) {
    final providerName = body['providerName']?.toString().trim() ?? '';
    final policyNumber = body['policyNumber']?.toString().trim() ?? '';
    final expiryDate = body['expiryDate']?.toString().trim() ?? '';
    if (providerName.isEmpty || policyNumber.isEmpty || expiryDate.isEmpty) {
      return FakeHttpResponse.json(400, <String, dynamic>{
        'success': false,
        'message': 'providerName, policyNumber, and expiryDate are required',
      });
    }
    final id = 'pol-${(_seq++).toString().padLeft(4, '0')}';
    final record = <String, dynamic>{
      'id': id,
      'patientProfileId': patientId,
      'providerName': providerName,
      'policyNumber': policyNumber,
      'insuranceType': body['insuranceType']?.toString() ?? 'Health',
      'expiryDate': expiryDate,
      if (body['startDate'] != null) 'startDate': body['startDate'],
      if (body.containsKey('isPrimary')) 'isPrimary': body['isPrimary'],
      'status': body['status']?.toString() ?? 'ACTIVE',
      // Never mark user-created or uploaded policy as insurer-verified automatically
      'verificationStatus': 'PENDING',
      'isVerified': false,
      if (body['coverageDetails'] != null)
        'coverageDetails': body['coverageDetails'],
      if (body['groupNumber'] != null) 'groupNumber': body['groupNumber'],
      if (body['attachmentId'] != null) 'attachmentId': body['attachmentId'],
      if (body['documentUrl'] != null) 'documentUrl': body['documentUrl'],
      if (body['documentName'] != null) 'documentName': body['documentName'],
      if (body['documentMimeType'] != null)
        'documentMimeType': body['documentMimeType'],
      if (body['backAttachmentId'] != null)
        'backAttachmentId': body['backAttachmentId'],
      if (body['backDocumentUrl'] != null)
        'backDocumentUrl': body['backDocumentUrl'],
      if (body['backDocumentName'] != null)
        'backDocumentName': body['backDocumentName'],
      if (body['backDocumentMimeType'] != null)
        'backDocumentMimeType': body['backDocumentMimeType'],
      'isDeleted': false,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    _policies.add(record);
    return FakeHttpResponse.json(201, <String, dynamic>{
      'success': true,
      'data': Map<String, dynamic>.from(record),
    });
  }

  static Map<String, dynamic> _decodeJsonMap(List<int> bodyBytes) {
    if (bodyBytes.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(utf8.decode(bodyBytes));
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static _ParsedMultipart? _parseMultipart(String contentType, List<int> body) {
    final match = RegExp(r'boundary=([^;\s]+)').firstMatch(contentType);
    if (match == null) return null;
    final boundary = match.group(1)!.replaceAll('"', '');
    final latin = latin1.decode(body);
    final marker = '--$boundary';
    final sections = latin.split(marker);
    final fields = <String, String>{};
    List<int> fileBytes = const <int>[];
    String filename = 'upload.bin';
    String fileMimeType = 'application/octet-stream';

    for (final rawSection in sections) {
      if (rawSection.isEmpty || rawSection.startsWith('--')) continue;
      var section = rawSection;
      if (section.startsWith('\r\n')) section = section.substring(2);
      if (section.endsWith('\r\n')) {
        section = section.substring(0, section.length - 2);
      }
      final sepIdx = section.indexOf('\r\n\r\n');
      if (sepIdx == -1) continue;
      final headerBlock = section.substring(0, sepIdx);
      final bodyStr = section.substring(sepIdx + 4);
      final nameMatch = RegExp(r'name="([^"]+)"').firstMatch(headerBlock);
      if (nameMatch == null) continue;
      final fieldName = nameMatch.group(1)!;
      final fileMatch = RegExp(r'filename="([^"]*)"').firstMatch(headerBlock);
      if (fileMatch != null) {
        filename = fileMatch.group(1)!;
        final ctMatch =
            RegExp(r'Content-Type:\s*([^\r\n]+)', caseSensitive: false)
                .firstMatch(headerBlock);
        if (ctMatch != null) {
          fileMimeType = ctMatch.group(1)!.trim();
        }
        fileBytes = latin1.encode(bodyStr);
      } else {
        fields[fieldName] = bodyStr;
      }
    }
    return _ParsedMultipart(
      fields: fields,
      filename: filename,
      fileMimeType: fileMimeType,
      fileBytes: fileBytes,
    );
  }
}

class _ParsedMultipart {
  final Map<String, String> fields;
  final String filename;
  final String fileMimeType;
  final List<int> fileBytes;

  const _ParsedMultipart({
    required this.fields,
    required this.filename,
    required this.fileMimeType,
    required this.fileBytes,
  });
}

// ---------------------------------------------------------------------------
// Scoped HttpOverrides routing localhost:3001 (stub or live) & 404 external
// ---------------------------------------------------------------------------

class _E2eHttpOverrides extends HttpOverrides {
  _E2eHttpOverrides._();
  static final _E2eHttpOverrides instance = _E2eHttpOverrides._();

  E2eAppHarness? activeHarness;

  HttpClient createRealHttpClient(SecurityContext? context) =>
      super.createHttpClient(context);

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _RoutingHttpClient(context);
  }
}

class _RoutingHttpClient implements HttpClient {
  final SecurityContext? _context;
  HttpClient? _realClient;

  _RoutingHttpClient(this._context);

  HttpClient _ensureRealClient() =>
      _realClient ??= _E2eHttpOverrides.instance.createRealHttpClient(_context);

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
  set authenticate(Future<bool> Function(Uri url, String scheme, String? realm)? f) {}

  @override
  set authenticateProxy(
    Future<bool> Function(String host, int port, String scheme, String? realm)? f,
  ) {}

  @override
  set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  ) {}

  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f,
  ) {}

  @override
  set findProxy(String Function(Uri url)? f) {}

  @override
  set keyLog(void Function(String line)? callback) {}

  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) {}

  @override
  void addProxyCredentials(
    String host,
    int port,
    String realm,
    HttpClientCredentials credentials,
  ) {}

  @override
  void close({bool force = false}) {
    _realClient?.close(force: force);
    _realClient = null;
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    final harness = _E2eHttpOverrides.instance.activeHarness;
    final isLocalCareId =
        (url.host == '127.0.0.1' || url.host == 'localhost') && url.port == 3001;

    if (!isLocalCareId) {
      return _StubHttpClientRequest(
        method: method,
        uri: url,
        responder: (_, _, _, _) async => FakeHttpResponse.json(
          404,
          <String, dynamic>{'message': 'External host blocked in E2E harness'},
        ),
      );
    }

    if (harness != null && harness.useLiveBackend) {
      return _ensureRealClient().openUrl(method, url);
    }

    return _StubHttpClientRequest(
      method: method,
      uri: url,
      responder: (m, u, headers, body) async {
        final backend = harness?.fakeBackend ?? FakeCareIdBackend();
        return backend.handle(m, u, headers, body);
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
    String method,
    String host,
    int port,
    String path,
  ) =>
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

class _StubHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _values = <String, List<String>>{};

  _StubHttpHeaders([Map<String, String>? initial]) {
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
    final key = name.toLowerCase();
    _values.putIfAbsent(key, () => <String>[]).add(value.toString());
  }

  @override
  void clear() => _values.clear();

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _values.forEach(action);
  }

  @override
  void noFolding(String name) {}

  @override
  void remove(String name, Object value) {
    _values[name.toLowerCase()]?.remove(value.toString());
  }

  @override
  void removeAll(String name) {
    _values.remove(name.toLowerCase());
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = <String>[value.toString()];
  }

  @override
  String? value(String name) {
    final list = _values[name.toLowerCase()];
    if (list == null || list.isEmpty) return null;
    return list.first;
  }
}

class _StubHttpClientRequest implements HttpClientRequest {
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
  final HttpHeaders headers = _StubHttpHeaders();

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

  _StubHttpClientRequest({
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
      _body.add(encoding.encode(object.toString()));
    }
  }

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) {
    write(objects.join(separator));
  }

  @override
  void writeCharCode(int charCode) {
    write(String.fromCharCode(charCode));
  }

  @override
  void writeln([Object? object = '']) {
    write('${object ?? ''}\n');
  }

  @override
  Future<HttpClientResponse> close() async {
    final stubHeaders = headers as _StubHttpHeaders;
    final fakeResp = await responder(
      method,
      uri,
      stubHeaders.toSingleValueMap(),
      _body.takeBytes(),
    );
    final resp = _StubHttpClientResponse(fakeResp);
    if (!_done.isCompleted) {
      _done.complete(resp);
    }
    return resp;
  }
}

class _StubHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  final FakeHttpResponse _response;
  final _StubHttpHeaders _headers;

  _StubHttpClientResponse(this._response)
      : _headers = _StubHttpHeaders(_response.headers);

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
    throw UnsupportedError('detachSocket is not supported in E2E stub');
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
    throw UnsupportedError('redirect is not supported in E2E stub');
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

// ---------------------------------------------------------------------------
// Unified Opaque-Box Flutter E2E App Harness
// ---------------------------------------------------------------------------

class E2eAppHarness {
  static const MethodChannel _secureStorageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  static const MethodChannel _pathProviderChannel =
      MethodChannel('plugins.flutter.io/path_provider');
  static const MethodChannel _imagePickerChannel =
      MethodChannel('plugins.flutter.io/image_picker');
  static const MethodChannel _filePickerChannel =
      MethodChannel('miguelruivo.flutter.plugins.filepicker');
  static const MethodChannel _shareChannel =
      MethodChannel('dev.fluttercommunity.plus/share');

  static const Size redmi8APhysicalSize = Size(720, 1520);
  static const double redmi8ADevicePixelRatio = 2.0;
  static const Size redmi8ALogicalSize = Size(360, 760);

  bool useLiveBackend;
  final FakeCareIdBackend fakeBackend = FakeCareIdBackend();

  final Map<String, String> secureStorage = <String, String>{};
  final List<FakeImagePickerOutcome> _imageQueue = <FakeImagePickerOutcome>[];
  final List<FakeFilePickerOutcome> _fileQueue = <FakeFilePickerOutcome>[];
  final List<ImagePickerInvocation> imagePickerCalls = <ImagePickerInvocation>[];
  final List<FilePickerInvocation> filePickerCalls = <FilePickerInvocation>[];
  final List<CapturedShareInvocation> capturedShares = <CapturedShareInvocation>[];
  final List<FlutterErrorDetails> capturedFlutterErrors = <FlutterErrorDetails>[];
  final List<FlutterErrorDetails> capturedOverflows = <FlutterErrorDetails>[];

  ShareResultStatus nextShareStatus = ShareResultStatus.success;
  Directory? _tempDir;
  int _tempFileCounter = 0;
  HttpOverrides? _previousHttpOverrides;

  E2eAppHarness({this.useLiveBackend = false});

  Directory get tempDirectory {
    return _tempDir ??= Directory.systemTemp.createTempSync('careid_e2e_');
  }

  /// Installs HTTP overrides, plugin fakes, MethodChannel handlers, and resets singletons.
  /// Must be called BEFORE `ApiClient.instance` or `SharePlus.instance` is accessed.
  Future<void> install({
    WidgetTester? tester,
    bool configureRedmi8A = true,
    bool trapOverflows = true,
    bool suppressOverflowForwarding = false,
  }) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;

    final currentHttpOverrides = HttpOverrides.current;
    if (!identical(currentHttpOverrides, _E2eHttpOverrides.instance)) {
      _previousHttpOverrides = currentHttpOverrides;
    }
    _E2eHttpOverrides.instance.activeHarness = this;
    HttpOverrides.global = _E2eHttpOverrides.instance;

    _tempDir ??= Directory.systemTemp.createTempSync('careid_e2e_');
    _seedOfflineGoogleFontsCache(_tempDir!);
    secureStorage.clear();
    _imageQueue.clear();
    _fileQueue.clear();
    imagePickerCalls.clear();
    filePickerCalls.clear();
    capturedShares.clear();
    capturedFlutterErrors.clear();
    capturedOverflows.clear();
    nextShareStatus = ShareResultStatus.success;
    fakeBackend.reset();

    // Install dual-layer plugin overrides (PlatformInterface + MethodChannel)
    FlutterSecureStorage.setMockInitialValues(secureStorage);
    PathProviderPlatform.instance = _E2ePathProviderPlatform(() => tempDirectory);
    ImagePickerPlatform.instance = _E2eImagePickerPlatform(_handleImagePick);
    FilePickerPlatform.instance = _E2eFilePickerPlatform(_handleFilePick);
    _E2eSharePlatform.instance.activeDelegate = _handleSharePlatform;
    SharePlatform.instance = _E2eSharePlatform.instance;

    _registerChannelHandlers();

    // Ensure real service/HTTP flows run (never short-circuiting via test flags)
    DocumentPickerHelper.testDocumentFixture = null;
    await SessionManager.instance.clearSession();
    SessionCleanup.clearAllUserCaches();
    MockInsuranceRepository.instance.isTestMode = false;
    DemoPatientProfileStore.instance.isTestMode = false;

    if (tester != null) {
      if (configureRedmi8A) {
        configureRedmi8AViewport(tester);
      }
      if (trapOverflows) {
        installOverflowTrap(
          suppressForwarding: suppressOverflowForwarding,
        );
      }
    }

    addTearDown(dispose);
  }

  void configureRedmi8AViewport(WidgetTester tester) {
    tester.view.physicalSize = redmi8APhysicalSize;
    tester.view.devicePixelRatio = redmi8ADevicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  void installOverflowTrap({bool suppressForwarding = false}) {
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      capturedFlutterErrors.add(details);
      final msg = details.exceptionAsString();
      final isOverflow = msg.contains('RenderFlex overflowed') ||
          msg.contains('OVERFLOWING') ||
          msg.contains('overflowed by');
      if (isOverflow) {
        capturedOverflows.add(details);
        if (suppressForwarding) {
          return;
        }
      }
      previousOnError?.call(details);
    };
    addTearDown(() {
      FlutterError.onError = previousOnError;
    });
  }

  void expectNoOverflows({String? reason}) {
    expect(
      capturedOverflows,
      isEmpty,
      reason: reason ??
          'Unexpected RenderFlex overflow(s) on 360x760 Redmi 8A viewport: '
              '${capturedOverflows.map((e) => e.exceptionAsString()).join(' | ')}',
    );
  }

  // --- Queue helpers for ImagePicker & FilePicker ---

  void queueCameraImage({
    Uint8List? bytes,
    String filename = 'captured_card_front.png',
  }) {
    _imageQueue.add(
      FakeImagePickerOutcome.file(
        bytes: bytes ?? SyntheticData.validPngBytes(),
        filename: filename,
      ),
    );
  }

  void queueGalleryImage({
    Uint8List? bytes,
    String filename = 'gallery_card.png',
  }) {
    _imageQueue.add(
      FakeImagePickerOutcome.file(
        bytes: bytes ?? SyntheticData.validPngBytes(),
        filename: filename,
      ),
    );
  }

  void queueImagePickerCancel() {
    _imageQueue.add(const FakeImagePickerOutcome.cancelled());
  }

  void queueImagePickerPermissionDenied({
    String code = 'camera_access_denied',
    String message = 'Camera permission denied',
  }) {
    _imageQueue.add(
      FakeImagePickerOutcome.error(PlatformException(code: code, message: message)),
    );
  }

  void queueFilePickerDocument({
    required Uint8List bytes,
    required String filename,
  }) {
    _fileQueue.add(
      FakeFilePickerOutcome.file(bytes: bytes, filename: filename),
    );
  }

  void queueFilePickerCancel() {
    _fileQueue.add(const FakeFilePickerOutcome.cancelled());
  }

  void queueFilePickerPermissionDenied({
    String code = 'read_external_storage_denied',
    String message = 'Storage permission denied',
  }) {
    _fileQueue.add(
      FakeFilePickerOutcome.error(PlatformException(code: code, message: message)),
    );
  }

  // --- Session & Restart Helpers ---

  Future<void> seedAuthenticatedSession({
    String accessToken = FakeCareIdBackend.patientAToken,
    String refreshToken = FakeCareIdBackend.patientARefreshToken,
    String phone = '+16505559101',
    String patientId = FakeCareIdBackend.patientAProfileId,
    String userId = FakeCareIdBackend.patientAUserId,
  }) async {
    await SessionManager.instance.setSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      phone: phone,
      patientId: patientId,
      userId: userId,
    );
    MockInsuranceRepository.instance.isTestMode = false;
    DemoPatientProfileStore.instance.isTestMode = false;
  }

  /// Simulates a cold app restart: wipes all in-memory caches while preserving
  /// secureStorage keystore values and backend records, then calls `SessionManager.instance.init()`.
  Future<void> simulateAppRestart() async {
    final persistedSnapshot = Map<String, String>.from(secureStorage);
    await SessionManager.instance.clearSession();
    secureStorage
      ..clear()
      ..addAll(persistedSnapshot);
    await SessionManager.instance.init();
    MockInsuranceRepository.instance.isTestMode = false;
    DemoPatientProfileStore.instance.isTestMode = false;
  }

  // --- Widget Pumping Helpers ---

  Future<void> pumpRoute(
    WidgetTester tester, {
    required String initialRoute,
    Object? arguments,
    Map<String, WidgetBuilder>? routeOverrides,
    List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
    int settleFrames = 5,
    Duration frameStep = const Duration(milliseconds: 50),
  }) async {
    final mergedRoutes = <String, WidgetBuilder>{
      ...AppRoutes.routes,
      ...?routeOverrides,
    };
    await tester.pumpWidget(
      MaterialApp(
        title: 'CareID Patient E2E',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        navigatorObservers: navigatorObservers,
        onGenerateInitialRoutes: (String routeName) {
          final builder = mergedRoutes[initialRoute] ??
              mergedRoutes[AppRoutes.insuranceDashboard]!;
          return <Route<dynamic>>[
            MaterialPageRoute<dynamic>(
              settings: RouteSettings(name: initialRoute, arguments: arguments),
              builder: builder,
            ),
          ];
        },
        routes: mergedRoutes,
      ),
    );
    await pumpFrames(tester, count: settleFrames, step: frameStep);
  }

  Future<void> pumpFullCareIdApp(
    WidgetTester tester, {
    bool advancePastSplash = true,
  }) async {
    await tester.pumpWidget(const CareIDPatientApp());
    if (advancePastSplash) {
      await pumpPastSplash(tester);
    } else {
      await tester.pump();
    }
  }

  Future<void> pumpPastSplash(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 420));
    }
    await pumpFrames(tester, count: 4, step: const Duration(milliseconds: 50));
  }

  Future<void> pumpFrames(
    WidgetTester tester, {
    int count = 5,
    Duration step = const Duration(milliseconds: 50),
  }) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(step);
    }
  }

  /// Collects all visible Text/RichText/EditableText strings in the widget tree for assertions.
  List<String> collectVisibleStrings(WidgetTester tester) {
    final result = <String>[];
    for (final element in find.byType(Text).evaluate()) {
      final widget = element.widget as Text;
      if (widget.data != null && widget.data!.isNotEmpty) {
        result.add(widget.data!);
      } else if (widget.textSpan != null) {
        final plain = widget.textSpan!.toPlainText();
        if (plain.isNotEmpty) result.add(plain);
      }
    }
    for (final element in find.byType(RichText).evaluate()) {
      final widget = element.widget as RichText;
      final plain = widget.text.toPlainText();
      if (plain.isNotEmpty) result.add(plain);
    }
    for (final element in find.byType(EditableText).evaluate()) {
      final widget = element.widget as EditableText;
      final text = widget.controller.text;
      if (text.isNotEmpty) result.add(text);
    }
    return result;
  }

  void expectNoForbiddenDemoStrings(WidgetTester tester) {
    final allText = collectVisibleStrings(tester).join('\n');
    final hits = SyntheticData.findForbiddenDemoStrings(allText);
    expect(
      hits,
      isEmpty,
      reason: 'Forbidden demo strings rendered in UI: $hits',
    );
  }

  // --- Internal plugin handlers ---

  Future<XFile?> _handleImagePick(
    ImageSource source,
    ImagePickerOptions options,
  ) async {
    imagePickerCalls.add(
      ImagePickerInvocation(
        source: source,
        preferredCameraDevice: options.preferredCameraDevice,
        maxWidth: options.maxWidth,
        maxHeight: options.maxHeight,
        imageQuality: options.imageQuality,
      ),
    );
    if (_imageQueue.isEmpty) {
      return null;
    }
    final next = _imageQueue.removeAt(0);
    if (next.exception != null) {
      throw next.exception!;
    }
    if (next.isCancelled || next.bytes == null) {
      return null;
    }
    final file = _writeTempFile(next.filename, next.bytes!);
    return XFile.fromData(next.bytes!, path: file.path, name: next.filename);
  }

  Future<PlatformFile?> _handleFilePick(
    FileType type,
    List<String>? allowedExtensions,
    bool allowMultiple,
  ) async {
    filePickerCalls.add(
      FilePickerInvocation(
        type: type,
        allowedExtensions: allowedExtensions,
        allowMultiple: allowMultiple,
      ),
    );
    if (_fileQueue.isEmpty) {
      return null;
    }
    final next = _fileQueue.removeAt(0);
    if (next.exception != null) {
      throw next.exception!;
    }
    if (next.isCancelled || next.bytes == null) {
      return null;
    }
    final file = _writeTempFile(next.filename, next.bytes!);
    return _E2ePlatformFile(
      name: next.filename,
      path: file.path,
      bytes: next.bytes!,
    );
  }

  Future<ShareResult> _handleSharePlatform(ShareParams params) async {
    final paths = <String>[];
    final mimeTypes = <String>[];
    final bytesByPath = <String, Uint8List>{};

    final files = params.files;
    if (files != null) {
      for (var i = 0; i < files.length; i++) {
        final f = files[i];
        var resolvedPath = f.path;
        final Uint8List data;
        if (resolvedPath.isNotEmpty) {
          data = File(resolvedPath).readAsBytesSync();
        } else {
          data = await f.readAsBytes();
        }
        if (resolvedPath.isEmpty) {
          final fallbackName = (params.fileNameOverrides != null &&
                  i < params.fileNameOverrides!.length)
              ? params.fileNameOverrides![i]
              : (f.name.isNotEmpty ? f.name : 'shared_${_tempFileCounter++}.bin');
          resolvedPath = _writeTempFile(fallbackName, data).path;
        }
        paths.add(resolvedPath);
        mimeTypes.add(f.mimeType ?? 'application/octet-stream');
        bytesByPath[resolvedPath] = data;
      }
    }

    capturedShares.add(
      CapturedShareInvocation(
        text: params.text,
        subject: params.subject,
        title: params.title,
        uri: params.uri,
        paths: paths,
        mimeTypes: mimeTypes,
        fileNameOverrides: params.fileNameOverrides,
        fileBytesByPath: bytesByPath,
      ),
    );

    return _shareResultForStatus(nextShareStatus);
  }

  ShareResult _shareResultForStatus(ShareResultStatus status) {
    switch (status) {
      case ShareResultStatus.success:
        return const ShareResult('shared', ShareResultStatus.success);
      case ShareResultStatus.dismissed:
        return const ShareResult('', ShareResultStatus.dismissed);
      case ShareResultStatus.unavailable:
        return ShareResult.unavailable;
    }
  }

  File _writeTempFile(String filename, Uint8List bytes) {
    final baseName = filename.split(RegExp(r'[/\\]')).last.trim();
    final safeName = baseName.isEmpty || baseName == '.' || baseName == '..'
        ? 'file_$_tempFileCounter.bin'
        : baseName;
    final subDir = Directory(
      '${tempDirectory.path}${Platform.pathSeparator}f_${_tempFileCounter++}',
    )..createSync(recursive: true);
    final file = File('${subDir.path}${Platform.pathSeparator}$safeName');
    file.writeAsBytesSync(bytes, flush: true);
    return file;
  }

  void _registerChannelHandlers() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(_secureStorageChannel, (call) async {
      final args = call.arguments is Map
          ? Map<String, dynamic>.from(call.arguments as Map)
          : <String, dynamic>{};
      final key = args['key']?.toString();
      switch (call.method) {
        case 'read':
          return key == null ? null : secureStorage[key];
        case 'write':
          if (key != null) {
            final value = args['value']?.toString();
            if (value == null) {
              secureStorage.remove(key);
            } else {
              secureStorage[key] = value;
            }
          }
          return null;
        case 'delete':
          if (key != null) secureStorage.remove(key);
          return null;
        case 'deleteAll':
          secureStorage.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(secureStorage);
        case 'containsKey':
          return key != null && secureStorage.containsKey(key);
        case 'checkUpgradeStatus':
          return null;
        default:
          return null;
      }
    });

    messenger.setMockMethodCallHandler(_pathProviderChannel, (call) async {
      switch (call.method) {
        case 'getTemporaryDirectory':
        case 'getApplicationDocumentsDirectory':
        case 'getApplicationSupportDirectory':
        case 'getApplicationCacheDirectory':
        case 'getExternalStorageDirectory':
          return tempDirectory.path;
        case 'getExternalCacheDirectories':
        case 'getExternalStorageDirectories':
          return <String>[tempDirectory.path];
        default:
          return tempDirectory.path;
      }
    });

    messenger.setMockMethodCallHandler(_imagePickerChannel, (call) async {
      if (call.method == 'pickImage') {
        final args = call.arguments is Map
            ? Map<String, dynamic>.from(call.arguments as Map)
            : <String, dynamic>{};
        final sourceIndex = (args['source'] as int?) ?? 0;
        final cameraIndex = (args['cameraDevice'] as int?) ?? 0;
        final source = ImageSource.values[sourceIndex.clamp(0, ImageSource.values.length - 1)];
        final cameraDevice =
            CameraDevice.values[cameraIndex.clamp(0, CameraDevice.values.length - 1)];
        final picked = await _handleImagePick(
          source,
          ImagePickerOptions(
            maxWidth: (args['maxWidth'] as num?)?.toDouble(),
            maxHeight: (args['maxHeight'] as num?)?.toDouble(),
            imageQuality: args['imageQuality'] as int?,
            preferredCameraDevice: cameraDevice,
          ),
        );
        return picked?.path;
      }
      return null;
    });

    messenger.setMockMethodCallHandler(_filePickerChannel, (call) async {
      final args = call.arguments is Map
          ? Map<String, dynamic>.from(call.arguments as Map)
          : <String, dynamic>{};
      final allowMultiple = args['allowMultiple'] == true;
      final allowed = (args['allowedExtensions'] as List?)
          ?.map((e) => e.toString())
          .toList();
      final type = FileType.values.firstWhere(
        (t) => t.name == call.method,
        orElse: () => FileType.custom,
      );
      final picked = await _handleFilePick(type, allowed, allowMultiple);
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      return <Map<String, dynamic>>[
        <String, dynamic>{
          'path': picked.path ?? '',
          'name': picked.name,
          'bytes': bytes,
          'size': bytes.length,
        },
      ];
    });

    messenger.setMockMethodCallHandler(_shareChannel, (call) async {
      if (call.method == 'share') {
        final args = call.arguments is Map
            ? Map<String, dynamic>.from(call.arguments as Map)
            : <String, dynamic>{};
        final paths =
            (args['paths'] as List?)?.map((e) => e.toString()).toList() ??
                const <String>[];
        final mimeTypes =
            (args['mimeTypes'] as List?)?.map((e) => e.toString()).toList() ??
                const <String>[];
        final bytesByPath = <String, Uint8List>{};
        for (final p in paths) {
          bytesByPath[p] = File(p).readAsBytesSync();
        }
        capturedShares.add(
          CapturedShareInvocation(
            text: args['text']?.toString(),
            subject: args['subject']?.toString(),
            title: args['title']?.toString(),
            uri: args['uri'] != null ? Uri.tryParse(args['uri'].toString()) : null,
            paths: paths,
            mimeTypes: mimeTypes,
            fileBytesByPath: bytesByPath,
          ),
        );
        return _shareResultForStatus(nextShareStatus).raw;
      }
      return '';
    });
  }

  Future<void> dispose() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_secureStorageChannel, null);
    messenger.setMockMethodCallHandler(_pathProviderChannel, null);
    messenger.setMockMethodCallHandler(_imagePickerChannel, null);
    messenger.setMockMethodCallHandler(_filePickerChannel, null);
    messenger.setMockMethodCallHandler(_shareChannel, null);

    DocumentPickerHelper.testDocumentFixture = null;
    await SessionManager.instance.clearSession();
    SessionCleanup.clearAllUserCaches();
    MockInsuranceRepository.instance.isTestMode = false;
    DemoPatientProfileStore.instance.isTestMode = false;

    if (identical(_E2eSharePlatform.instance.activeDelegate, _handleSharePlatform)) {
      _E2eSharePlatform.instance.activeDelegate = null;
    }
    if (identical(_E2eHttpOverrides.instance.activeHarness, this)) {
      _E2eHttpOverrides.instance.activeHarness = null;
      if (identical(HttpOverrides.current, _E2eHttpOverrides.instance)) {
        HttpOverrides.global = _previousHttpOverrides;
      }
    }
    _previousHttpOverrides = null;

    final dir = _tempDir;
    _tempDir = null;
    if (dir != null && dir.existsSync()) {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  static Uint8List? _cachedTestFontBytes;

  static const List<String> _offlineGoogleFontFilenames = <String>[
    // PlusJakartaSans
    'PlusJakartaSans_200_18957f66e783faa14c9aa99f338d8184a801b007b9a42e4483200d34a8aa89d1.ttf',
    'PlusJakartaSans_300_b174b658c98eea68d1c3ce9711ee58b229eafcffa43d3e9d18f39bc8b9ca0526.ttf',
    'PlusJakartaSans_regular_80501e2c94323d8b8d48b29bc73aa042539f0a6e62c3afe318980de7b7b19267.ttf',
    'PlusJakartaSans_500_d69a8aa421db9df3e7d624119c9ee103d342e1dacff8bb29e36eebd379fdb7de.ttf',
    'PlusJakartaSans_600_ba0432c50b99a58d041dc19291e1ff0a3c0e17fa254fe58510a96248426718d6.ttf',
    'PlusJakartaSans_700_dbf8d18a2d1c11f9b68005f52aaefe3974273175b1048047d662a13858c1e9e6.ttf',
    'PlusJakartaSans_800_16b18d8f75d223acf2959d157e76addcbf64e153a7262b05aefc2f4c6f47ebca.ttf',
    'PlusJakartaSans_200italic_1ea6f3114fbf4aae7d3cc3de3cc56878cf07a0088350efac4536700edd42d01f.ttf',
    'PlusJakartaSans_300italic_f0dff7904682a62a34e0c9aa004319305486e553283027d1b51fc2c2e3029a81.ttf',
    'PlusJakartaSans_italic_181a6e4792af7d3878854d6dedee37754d6fdd09aee75cc4c8496f0805ec1f7b.ttf',
    'PlusJakartaSans_500italic_54733416ee101f6ab6718e846bb122f00c81f408ba74e8c4a6e1245de17461a5.ttf',
    'PlusJakartaSans_600italic_73e900263d446d8d6d65e00e39c4be642591c398ea04d5c8e677ae3f3b049865.ttf',
    'PlusJakartaSans_700italic_a3b0c71066c8d932908ce35542b61906d070f2ab8a73fa8e62dae8a794743be7.ttf',
    'PlusJakartaSans_800italic_f7710499cf2ee44fc47c02c39faa68050749c9fb886b8d6c6d82c99910fd8187.ttf',
    // RobotoMono
    'RobotoMono_100_c143970b9f2e250fcf4caf9cf62f6b3b47c62efe1e162ac256338db8d0f798c3.ttf',
    'RobotoMono_200_93efc2bd39f8d8ee242082e7257b52e5d3a1186a8048a8d5501eba74b365a77c.ttf',
    'RobotoMono_300_fe25b3d13b147927ceabb850b05d171758aa325f6941ca11448fd9b3fdd00774.ttf',
    'RobotoMono_regular_98e94e15e13718555a10299bb96017f6e50a69f47ff61899b1d9e1a86b5fac7f.ttf',
    'RobotoMono_500_acdfbf353c42d04ec7e1e2cf8d5eb7709dee60939030102d07f8623e0ad72973.ttf',
    'RobotoMono_600_77a88f0807b9af22ca1caa4c3ab778f5c2513c60fde26c1701f80cb473262294.ttf',
    'RobotoMono_700_10e89cd69daf71a7c64dbcc00f694dbbff3c234f4d4aaf12709e67f4d1b0e8d7.ttf',
    'RobotoMono_100italic_938b70df0e223daf3b21075cdf2863eef241074f020dbbad099f49cde2e6dd19.ttf',
    'RobotoMono_200italic_8c19993c14f6cc7604b31efdcd983aa495c199c1e628aa3ca5561734c4b1697c.ttf',
    'RobotoMono_300italic_f56f980d8bd43f21e09ba36ad248cc05f092484d5c2b02f23c3129fe5ba474b1.ttf',
    'RobotoMono_italic_07884a6dc8021a2eef997774bf83e0c67f13985e3f61797ce0eaa38d672c9038.ttf',
    'RobotoMono_500italic_088f51f1cfd499a79da475a3d01f3b4f2f2649fa3f187556bde578bc88dddb32.ttf',
    'RobotoMono_600italic_2427ed57d03c2d128127429ef4de10ba21826a6992de2bb7b096ed45387876f7.ttf',
    'RobotoMono_700italic_4110df6eb9855f4b1b509dee1597dce8a7beb522ab4fc46cc317e88d76dc45d2.ttf',
    // Inter
    'Inter_100_19eb90a3227963d8c124046ae8af15e44fecb8736a27b4ab7092e81251addb6a.ttf',
    'Inter_200_590cd28bff41a00881b08db47d628291d96c50084f2710c9400c57c39cd2e4eb.ttf',
    'Inter_300_2e9b3d490cbe065fcdc783c1c6220b6f2ce5f1b1c5b81b0c8a9f8b4f27519257.ttf',
    'Inter_regular_ecdb53099b1a68cd24c6900ea5beeafec81bd3c8cb9d0f3c51b9986583ba3982.ttf',
    'Inter_500_492dec3bc33255f9d81bd5fb18704ad72f96f9b9318e4171bc9f9be9dd4bf44b.ttf',
    'Inter_600_d7ba633bab7f40576e539a7e934a1301d7618dceea59c743de477c2c493462fc.ttf',
    'Inter_700_b7e339223d56e8c4210c86f1ba87b3d43d6c47e03956ea56f0a7a938ae61b2a3.ttf',
    'Inter_800_06fb8b97ad04af6b7fa9f2fb17d3763d28f6694f777f33dcf147e84c55a4e81a.ttf',
    'Inter_900_7485a755eabadd6c1b38664e848793fd919674ab8d09c25e9347e93bea9a7177.ttf',
    // SpaceMono
    'SpaceMono_regular_aa54b134023455bae209a7394be5d936eac1bca46d8e605d136c0639440b7acd.ttf',
    'SpaceMono_italic_2cd1e0cf4f0bf5cc7cefa3e04419ab7b7871606eb89fd4546e78d419a7eaac8d.ttf',
    'SpaceMono_700_b4df88257fca899eb832e0c60a09e8ba54295efe311316176cc067e7b742a334.ttf',
    'SpaceMono_700italic_82f8ac6ce5362a03d7462a633ff760ee17af98ed4d23952114ef62875269237d.ttf',
  ];

  static Uint8List _resolveTestFontBytes() {
    if (_cachedTestFontBytes != null) return _cachedTestFontBytes!;
    final candidates = <String>[];
    final envRoot = Platform.environment['FLUTTER_ROOT'];
    if (envRoot != null && envRoot.isNotEmpty) {
      candidates.add(
        '$envRoot${Platform.pathSeparator}bin${Platform.pathSeparator}cache${Platform.pathSeparator}artifacts${Platform.pathSeparator}material_fonts${Platform.pathSeparator}roboto-regular.ttf',
      );
    }
    var cur = File(Platform.resolvedExecutable).parent;
    for (var i = 0; i < 6; i++) {
      candidates.add(
        '${cur.path}${Platform.pathSeparator}bin${Platform.pathSeparator}cache${Platform.pathSeparator}artifacts${Platform.pathSeparator}material_fonts${Platform.pathSeparator}roboto-regular.ttf',
      );
      candidates.add(
        '${cur.path}${Platform.pathSeparator}artifacts${Platform.pathSeparator}material_fonts${Platform.pathSeparator}roboto-regular.ttf',
      );
      if (cur.parent.path == cur.path) break;
      cur = cur.parent;
    }
    for (final path in candidates) {
      final f = File(path);
      if (f.existsSync()) {
        _cachedTestFontBytes = f.readAsBytesSync();
        return _cachedTestFontBytes!;
      }
    }
    // Minimal OpenType/TTF header fallback
    _cachedTestFontBytes = Uint8List.fromList(const <int>[
      0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    ]);
    return _cachedTestFontBytes!;
  }

  static void _seedOfflineGoogleFontsCache(Directory supportDir) {
    final fontBytes = _resolveTestFontBytes();
    for (final name in _offlineGoogleFontFilenames) {
      final file = File('${supportDir.path}${Platform.pathSeparator}$name');
      if (!file.existsSync()) {
        file.writeAsBytesSync(fontBytes);
      }
    }
  }
}
