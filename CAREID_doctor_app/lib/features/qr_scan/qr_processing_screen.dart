import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/network/api_client.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

enum _ParsedQrKind {
  identityQr,
  appointmentQr,
  invalidLocal,
}

class _ParsedQrInput {
  final _ParsedQrKind kind;
  final String rawPayload;
  final String token;

  const _ParsedQrInput({
    required this.kind,
    required this.rawPayload,
    this.token = '',
  });
}

class _QrMappedError {
  final String title;
  final String message;
  final bool retryable;
  final String? primaryActionLabel;
  final String? actionRoute;
  final bool routeToAccessDenied;

  const _QrMappedError({
    required this.title,
    required this.message,
    required this.retryable,
    this.primaryActionLabel,
    this.actionRoute,
    this.routeToAccessDenied = false,
  });
}

/// Exact implementation of Figma Node 10:633
/// "Care ID Doctor - QR Processing"
class QrProcessingScreen extends StatefulWidget {
  final Duration processingDuration;
  final bool autoNavigate;
  final Future<dynamic> Function()? onProcess;
  final String? qrData;
  final bool? shouldFail;
  final String? failureTitle;
  final String? failureMessage;

  const QrProcessingScreen({
    super.key,
    this.processingDuration = const Duration(milliseconds: 1600),
    this.autoNavigate = true,
    this.onProcess,
    this.qrData,
    this.shouldFail,
    this.failureTitle,
    this.failureMessage,
  });

  @override
  State<QrProcessingScreen> createState() => _QrProcessingScreenState();
}

class _QrProcessingScreenState extends State<QrProcessingScreen> {
  bool _hasStarted = false;
  bool _hasNavigated = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _waitDuration(Duration duration) {
    final completer = Completer<void>();
    _timer = Timer(duration, () {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    return completer.future;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasStarted && widget.autoNavigate) {
      _hasStarted = true;
      _startProcessing();
    }
  }

  static final RegExp _opaqueTokenRegex = RegExp(r'^[A-Za-z0-9_-]{16,128}$');
  static final RegExp _apptTokenRegex = RegExp(r'^[A-Za-z0-9._:-]{8,512}$');

  static const Set<String> _allowlistedOrigins = {
    'https://qr.vnvision.in',
    'https://360api.vnvision.in',
    'http://localhost:3001',
    'http://127.0.0.1:3001',
    'http://10.0.2.2:3001',
    'http://192.168.10.110:3001',
  };

  static bool _isAllowlistedOrigin(Uri uri) {
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    final origin = '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}$portPart';
    return _allowlistedOrigins.contains(origin);
  }

  static _ParsedQrInput _parseQrInput(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return const _ParsedQrInput(
        kind: _ParsedQrKind.invalidLocal,
        rawPayload: '',
      );
    }

    // Reject legacy prototype or card-number prefixes immediately
    final upper = trimmed.toUpperCase();
    if (upper.startsWith('HVQR-') ||
        upper.startsWith('HC-') ||
        upper.startsWith('HV360-') ||
        upper.startsWith('CID-') ||
        upper.startsWith('PT-CAREID-')) {
      return _ParsedQrInput(
        kind: _ParsedQrKind.invalidLocal,
        rawPayload: trimmed,
      );
    }

    // JSON payloads: must explicitly contain a valid CareID typed payload/token
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          final qrType = decoded['qrType']?.toString().trim().toUpperCase();
          final payloadStr = (decoded['qrPayload'] ?? decoded['token'])?.toString().trim() ?? '';
          if (payloadStr.isEmpty) {
            return _ParsedQrInput(
              kind: _ParsedQrKind.invalidLocal,
              rawPayload: trimmed,
            );
          }
          final nested = _parseQrInput(payloadStr);
          if (nested.kind != _ParsedQrKind.invalidLocal) {
            return nested;
          }
          if (qrType == 'APPOINTMENT_QR' && _apptTokenRegex.hasMatch(payloadStr)) {
            return _ParsedQrInput(
              kind: _ParsedQrKind.appointmentQr,
              rawPayload: payloadStr,
              token: payloadStr,
            );
          }
        }
      } catch (_) {}
      return _ParsedQrInput(
        kind: _ParsedQrKind.invalidLocal,
        rawPayload: trimmed,
      );
    }

    // Appointment QR formats
    if (trimmed.startsWith('CAREID-APPT-QR-V1:')) {
      final tokenPart = trimmed.substring('CAREID-APPT-QR-V1:'.length).trim();
      if (_apptTokenRegex.hasMatch(tokenPart)) {
        return _ParsedQrInput(
          kind: _ParsedQrKind.appointmentQr,
          rawPayload: trimmed,
          token: tokenPart,
        );
      }
      return _ParsedQrInput(kind: _ParsedQrKind.invalidLocal, rawPayload: trimmed);
    }

    if (trimmed.startsWith('appt_v1_')) {
      final tokenPart = trimmed.substring('appt_v1_'.length).trim();
      if (_apptTokenRegex.hasMatch(tokenPart)) {
        return _ParsedQrInput(
          kind: _ParsedQrKind.appointmentQr,
          rawPayload: trimmed,
          token: trimmed,
        );
      }
      return _ParsedQrInput(kind: _ParsedQrKind.invalidLocal, rawPayload: trimmed);
    }

    // Dependent Identity QR format
    if (trimmed.startsWith('CAREID-DEP-QR-V1:')) {
      final tokenPart = trimmed.substring('CAREID-DEP-QR-V1:'.length).trim();
      if (_opaqueTokenRegex.hasMatch(tokenPart)) {
        return _ParsedQrInput(
          kind: _ParsedQrKind.identityQr,
          rawPayload: trimmed,
          token: tokenPart,
        );
      }
      return _ParsedQrInput(kind: _ParsedQrKind.invalidLocal, rawPayload: trimmed);
    }

    // Pet Identity QR format
    if (trimmed.startsWith('CAREID-PET-QR-V1:')) {
      final tokenPart = trimmed.substring('CAREID-PET-QR-V1:'.length).trim();
      if (_opaqueTokenRegex.hasMatch(tokenPart)) {
        return _ParsedQrInput(
          kind: _ParsedQrKind.identityQr,
          rawPayload: trimmed,
          token: tokenPart,
        );
      }
      return _ParsedQrInput(kind: _ParsedQrKind.invalidLocal, rawPayload: trimmed);
    }

    // Patient Identity QR format
    if (trimmed.startsWith('CAREID-QR-V1:')) {
      final tokenPart = trimmed.substring('CAREID-QR-V1:'.length).trim();
      if (_opaqueTokenRegex.hasMatch(tokenPart)) {
        return _ParsedQrInput(
          kind: _ParsedQrKind.identityQr,
          rawPayload: trimmed,
          token: tokenPart,
        );
      }
      return _ParsedQrInput(kind: _ParsedQrKind.invalidLocal, rawPayload: trimmed);
    }

    // Allowlisted URL migration paths (0 outbound fetches!)
    if (trimmed.contains('://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || !_isAllowlistedOrigin(uri)) {
        return _ParsedQrInput(
          kind: _ParsedQrKind.invalidLocal,
          rawPayload: trimmed,
        );
      }
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      // /qr/public/appointment/<token> or /qr/public/appointment?token=<token>
      if (segments.length >= 3 &&
          segments[0] == 'qr' &&
          segments[1] == 'public' &&
          segments[2] == 'appointment') {
        final tokenPart = (segments.length == 4 ? segments[3] : uri.queryParameters['token'] ?? '').trim();
        if (_apptTokenRegex.hasMatch(tokenPart)) {
          return _ParsedQrInput(
            kind: _ParsedQrKind.appointmentQr,
            rawPayload: trimmed,
            token: tokenPart,
          );
        }
        return _ParsedQrInput(kind: _ParsedQrKind.invalidLocal, rawPayload: trimmed);
      }
      // /q/<token> or /q?token=<token>
      if (segments.isNotEmpty && segments[0] == 'q') {
        final tokenPart = (segments.length == 2
                ? segments[1]
                : (segments.length == 1 ? (uri.queryParameters['token'] ?? '') : ''))
            .trim();
        if (_opaqueTokenRegex.hasMatch(tokenPart)) {
          return _ParsedQrInput(
            kind: _ParsedQrKind.identityQr,
            rawPayload: trimmed,
            token: tokenPart,
          );
        }
      }
      return _ParsedQrInput(
        kind: _ParsedQrKind.invalidLocal,
        rawPayload: trimmed,
      );
    }

    // Reject raw UUIDs, arbitrary strings, or unsupported versions locally
    return _ParsedQrInput(
      kind: _ParsedQrKind.invalidLocal,
      rawPayload: trimmed,
    );
  }

  static _QrMappedError _mapErrorCode(
    String? errorCode, {
    String? fallbackMessage,
  }) {
    final code = errorCode?.trim().toUpperCase() ?? '';
    switch (code) {
      case 'QR_EXPIRED':
        return _QrMappedError(
          title: 'QR Code Expired',
          message: fallbackMessage ?? 'This QR code has expired.',
          retryable: false,
        );
      case 'QR_REVOKED':
      case 'QR_ROTATED':
        return _QrMappedError(
          title: 'QR Code Revoked',
          message: fallbackMessage ?? 'This QR code was revoked or replaced.',
          retryable: false,
        );
      case 'QR_SHARING_DISABLED':
        return _QrMappedError(
          title: 'QR Sharing Disabled',
          message: fallbackMessage ?? 'QR sharing has been disabled for this profile.',
          retryable: false,
        );
      case 'CLINICAL_ACCESS_DENIED':
        return _QrMappedError(
          title: 'Access Denied',
          message: fallbackMessage ?? 'Clinical consent is required to access records.',
          retryable: false,
          routeToAccessDenied: true,
        );
      case 'VET_CLINICAL_ACCESS_DENIED':
        return _QrMappedError(
          title: 'Veterinary Access Denied',
          message: fallbackMessage ?? 'You are not authorized to access this pet\'s clinical records.',
          retryable: false,
          routeToAccessDenied: true,
        );
      case 'VET_PATIENT_QR_FORBIDDEN':
        return _QrMappedError(
          title: 'Veterinary Patient QR',
          message: fallbackMessage ?? 'This QR code belongs to a veterinary patient.',
          retryable: false,
        );
      case 'HUMAN_PATIENT_QR_FORBIDDEN':
        return _QrMappedError(
          title: 'Human Patient QR',
          message: fallbackMessage ?? 'This QR code belongs to a human patient.',
          retryable: false,
        );
      case 'DOCTOR_SESSION_EXPIRED':
        return _QrMappedError(
          title: 'Doctor Session Expired',
          message: fallbackMessage ?? 'Your session has expired. Please sign in again.',
          retryable: false,
          primaryActionLabel: 'Sign In Again',
          actionRoute: AppRoutes.login,
        );
      case 'DOCTOR_UNAUTHORIZED':
        return _QrMappedError(
          title: 'Doctor Account Not Authorized',
          message: fallbackMessage ?? 'Doctor account is not authorized for clinical QR verification.',
          retryable: false,
        );
      case 'BACKEND_UNAVAILABLE':
        return _QrMappedError(
          title: 'Service Unavailable',
          message: fallbackMessage ?? 'CareID verification service is temporarily unavailable.',
          retryable: true,
        );
      case 'NETWORK_TIMEOUT':
        return _QrMappedError(
          title: 'Verification Timed Out',
          message: fallbackMessage ?? 'Verification request timed out. Please try again.',
          retryable: true,
        );
      case 'INTERNAL_SERVER_ERROR':
        return _QrMappedError(
          title: 'Server Verification Error',
          message: fallbackMessage ?? 'An unexpected server error occurred during verification.',
          retryable: true,
        );
      case 'QR_TYPE_MISMATCH_APPOINTMENT':
      case 'APPOINTMENT_QR_REQUIRED':
      case 'QR_INVALID':
      case 'QR_MALFORMED':
      case 'QR_UNSUPPORTED_FORMAT':
      default:
        return _QrMappedError(
          title: 'Invalid or Unsupported QR Code',
          message: fallbackMessage ?? 'The scanned QR code is invalid or unsupported.',
          retryable: false,
        );
    }
  }

  static _QrMappedError _mapExceptionToError(Object error) {
    if (error is ApiException) {
      if (error.errorCode != null && error.errorCode!.isNotEmpty) {
        return _mapErrorCode(error.errorCode, fallbackMessage: error.message);
      }
      switch (error.statusCode) {
        case 401:
          return _QrMappedError(
            title: 'Doctor Session Expired',
            message: error.message,
            retryable: false,
            primaryActionLabel: 'Sign In Again',
            actionRoute: AppRoutes.login,
          );
        case 403:
          return _QrMappedError(
            title: 'Doctor Account Not Authorized',
            message: error.message,
            retryable: false,
          );
        case 408:
          return _QrMappedError(
            title: 'Verification Timed Out',
            message: error.message,
            retryable: true,
          );
        case 503:
          return _QrMappedError(
            title: 'Service Unavailable',
            message: error.message,
            retryable: true,
          );
        case 0:
          return _QrMappedError(
            title: 'Service Unavailable',
            message: error.message,
            retryable: true,
          );
        default:
          if (error.statusCode >= 500) {
            return _QrMappedError(
              title: 'Server Verification Error',
              message: error.message,
              retryable: true,
            );
          }
          return _QrMappedError(
            title: 'Invalid or Unsupported QR Code',
            message: error.message,
            retryable: false,
          );
      }
    }
    if (error is TimeoutException) {
      return const _QrMappedError(
        title: 'Verification Timed Out',
        message: 'Verification request timed out. Please try again.',
        retryable: true,
      );
    }
    if (error is SocketException) {
      return const _QrMappedError(
        title: 'Service Unavailable',
        message: 'Unable to reach CareID backend. Check your connection and try again.',
        retryable: true,
      );
    }
    return _QrMappedError(
      title: 'Verification Failed',
      message: error.toString().replaceFirst('Exception: ', ''),
      retryable: true,
    );
  }

  static Patient _buildSubjectPatient({
    required QrVerificationResult verifyResult,
    required Map<String, dynamic> profileMap,
    required bool isFamilyMember,
    required String subjectId,
    required String bookingAccountId,
  }) {
    final fallbackMap = isFamilyMember
        ? (verifyResult.familyMember ?? <String, dynamic>{})
        : (verifyResult.patient ?? <String, dynamic>{});
    final source = isFamilyMember
        ? (profileMap['id']?.toString() == subjectId ? profileMap : fallbackMap)
        : fallbackMap;

    final rawFullName = (fallbackMap['fullName'] ??
            fallbackMap['name'] ??
            '')
        .toString()
        .trim();
    final combinedFallback = ('${fallbackMap['firstName'] ?? ''} ${fallbackMap['lastName'] ?? ''}').trim();
    final resolvedName = rawFullName.isNotEmpty
        ? rawFullName
        : (combinedFallback.isNotEmpty
            ? combinedFallback
            : (isFamilyMember ? '' : 'CareID Patient'));
    if (resolvedName.isEmpty || subjectId.isEmpty || bookingAccountId.isEmpty ||
        (isFamilyMember ? verifyResult.familyMemberId != subjectId || subjectId == bookingAccountId : verifyResult.familyMemberId != null || subjectId != bookingAccountId)) {
      throw StateError('Verified clinical subject unavailable');
    }

    final computedAge = PatientAvatarHelper.calculateAge(
      source['age'] ?? fallbackMap['age'],
      source['dateOfBirth'] ?? fallbackMap['dateOfBirth'],
    );
    final rawGender = (source['gender'] ?? fallbackMap['gender'] ?? 'Not Specified').toString();
    final rawBlood = (source['bloodGroup'] ?? fallbackMap['bloodGroup'] ?? '').toString();
    final careId = (source['careIdNumber'] ??
            source['patientNumber'] ??
            source['careId'] ??
            fallbackMap['careIdNumber'] ??
            fallbackMap['patientNumber'] ??
            '')
        .toString()
        .trim();

    List<String> parseStringList(dynamic value) {
      if (value is List) {
        return value.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      }
      return const [];
    }

    final allergies = parseStringList(
      source['allergies'] ?? source['knownAllergies'] ?? fallbackMap['allergies'],
    );
    final conditions = parseStringList(
      source['chronicConditions'] ?? fallbackMap['chronicConditions'],
    );
    final guardianName = (source['guardianName'] ??
            (source['guardian'] is Map ? source['guardian']['fullName'] : null) ??
            verifyResult.guardian?['fullName'] ??
            verifyResult.patient?['fullName'])
        ?.toString()
        .trim();
    final relationship =
        (source['relationship'] ?? fallbackMap['relationship'])?.toString().trim();

    return Patient(
      id: subjectId,
      name: resolvedName,
      age: computedAge,
      gender: PatientAvatarHelper.formatGender(rawGender),
      bloodGroup: rawBlood.isNotEmpty ? PatientAvatarHelper.formatBloodGroup(rawBlood) : 'Not Specified',
      careId: careId.isNotEmpty
          ? careId
          : (subjectId.length > 12 ? subjectId.substring(0, 12) : subjectId),
      allergies: allergies,
      chronicConditions: conditions,
      avatarUrl: (source['photoUrl'] ?? source['avatarUrl'])?.toString(),
      clinicalSubjectType: isFamilyMember ? 'FAMILY_MEMBER' : 'SELF',
      clinicalSubjectId: subjectId,
      familyMemberId: isFamilyMember ? subjectId : null,
      bookingAccountId: bookingAccountId.isNotEmpty ? bookingAccountId : null,
      guardianName: (guardianName != null && guardianName.isNotEmpty) ? guardianName : null,
      relationship: (relationship != null && relationship.isNotEmpty) ? relationship : null,
    );
  }

  Future<void> _startProcessing() async {
    final args = ModalRoute.of(context)?.settings.arguments;

    bool shouldFail = widget.shouldFail ?? false;
    bool? explicitRetryable = shouldFail ? true : null;
    String? failureTitle = widget.failureTitle;
    String? failureMessage = widget.failureMessage;
    String? primaryActionLabel;
    String? actionRoute;
    bool routeToAccessDenied = false;
    String? qrData = widget.qrData;
    Future<dynamic> Function()? processFn = widget.onProcess;

    if (args is Map) {
      if (args['isSuccess'] == true || args['shouldFail'] == false) {
        shouldFail = false;
      } else if (args['shouldFail'] == true || args['isError'] == true) {
        shouldFail = true;
        explicitRetryable ??= true;
      }
      if (args['title'] is String) {
        failureTitle = args['title'] as String;
      }
      if (args['message'] is String) {
        failureMessage = args['message'] as String;
      }
      if (args['retryable'] is bool) {
        explicitRetryable = args['retryable'] as bool;
      }
      if (args['qrToken'] is String) {
        qrData = args['qrToken'] as String;
      } else if (args['qrData'] is String) {
        qrData = args['qrData'] as String;
      }
      if (args['onProcess'] is Future<dynamic> Function()) {
        processFn = args['onProcess'] as Future<dynamic> Function();
      }
    } else if (args is String) {
      qrData = args;
    } else if (args is bool) {
      shouldFail = args;
    }

    dynamic processResult;
    String targetSuccessRoute = AppRoutes.qrVerificationSuccess;
    bool executionFailed = false;
    dynamic executionError;

    if (processFn != null) {
      try {
        final processFuture = processFn();
        final delayFuture = _waitDuration(widget.processingDuration);
        processResult = await processFuture;
        await delayFuture;
        if (processResult == false) {
          executionFailed = true;
        } else {
          shouldFail = false;
          if (processResult is AppointmentModel) {
            targetSuccessRoute = AppRoutes.appointmentDetails;
          }
        }
      } catch (e) {
        executionFailed = true;
        executionError = e;
      }
    } else if (widget.shouldFail == false ||
        (args is Map && args['shouldFail'] == false)) {
      await _waitDuration(widget.processingDuration);
      shouldFail = false;
      processResult = true;
    } else {
      final delayFuture = _waitDuration(widget.processingDuration);
      final parsed = _parseQrInput(qrData);

      if (parsed.kind == _ParsedQrKind.invalidLocal) {
        await delayFuture;
        shouldFail = true;
        failureTitle ??= 'Invalid or Unsupported QR Code';
        failureMessage ??= parsed.rawPayload.isEmpty
            ? 'No QR code payload was provided.'
            : 'This QR code format is not recognized by CareID.';
        explicitRetryable ??= false;
      } else {
        try {
          if (parsed.kind == _ParsedQrKind.appointmentQr) {
            final appt = await AppointmentService().verifyAppointmentQr(
              parsed.rawPayload,
              token: parsed.token,
            );
            await delayFuture;
            shouldFail = false;
            processResult = appt;
            targetSuccessRoute = AppRoutes.appointmentDetails;
          } else {
            final verifyResult = await QrService().verifyQrToken(
              parsed.token,
              qrPayload: parsed.rawPayload,
            );

            if (!verifyResult.isValid) {
              await delayFuture;
              final mapped = _mapErrorCode(
                verifyResult.errorCode ?? verifyResult.status,
                fallbackMessage: verifyResult.failureReason,
              );
              shouldFail = true;
              routeToAccessDenied = mapped.routeToAccessDenied;
              failureTitle = mapped.title;
              failureMessage = mapped.message;
              explicitRetryable = mapped.retryable;
              primaryActionLabel = mapped.primaryActionLabel;
              actionRoute = mapped.actionRoute;
            } else {
              final access = verifyResult.clinicalAccess;
              if (access != null &&
                  (access['granted'] == false ||
                      (access['hasProfileAccess'] == false &&
                          access['hasRecordAccess'] == false))) {
                await delayFuture;
                shouldFail = true;
                routeToAccessDenied = true;
                failureMessage = access['reason']?.toString() ??
                    'Clinical consent is required to access this patient.';
              } else if (verifyResult.isPet) {
                final petMap = verifyResult.pet ?? const <String, dynamic>{};
                final petId = verifyResult.petId ??
                    verifyResult.clinicalSubjectId ??
                    petMap['id']?.toString() ??
                    verifyResult.entityId;
                final petName = (petMap['name'] ?? 'Verified Pet').toString().trim();
                final petSpecies = (petMap['species'] ?? 'Pet').toString().trim();
                final petBreed = (petMap['breed'] ?? '').toString().trim();
                final petGender = (petMap['gender'] ?? 'Not Specified').toString().trim();
                final guardianName = verifyResult.guardian?['fullName']?.toString().trim();
                final rawWeight = petMap['weight'] ?? petMap['weightKg'];
                final weightKg = rawWeight is num
                    ? rawWeight.toDouble()
                    : double.tryParse(rawWeight?.toString() ?? '');
                if (petId.isEmpty) {
                  throw StateError('Verified pet identity unavailable');
                }
                processResult = Patient(
                  id: petId,
                  name: petName.isNotEmpty ? petName : 'Verified Pet',
                  age: PatientAvatarHelper.calculateAge(
                    petMap['age'],
                    petMap['dateOfBirth'],
                  ),
                  gender: PatientAvatarHelper.formatGender(petGender),
                  bloodGroup: petSpecies,
                  careId: petSpecies,
                  avatarUrl: petMap['photoUrl']?.toString(),
                  clinicalSubjectType: 'PET',
                  clinicalSubjectId: petId,
                  bookingAccountId: verifyResult.bookingAccountId ?? verifyResult.ownerId,
                  guardianName: (guardianName != null && guardianName.isNotEmpty)
                      ? guardianName
                      : null,
                  relationship: petBreed.isNotEmpty ? '$petSpecies • $petBreed' : petSpecies,
                  weightKg: weightKg,
                );
                await delayFuture;
                shouldFail = false;
              } else {
                final isFamily = verifyResult.isFamilyMember;
                final subjectId = isFamily
                    ? (verifyResult.familyMemberId ??
                        verifyResult.clinicalSubjectId ??
                        verifyResult.entityId)
                    : (verifyResult.bookingAccountId ??
                        verifyResult.ownerId ??
                        verifyResult.entityId);
                final bookingAccountId =
                    verifyResult.bookingAccountId ?? verifyResult.ownerId ?? '';

                Map<String, dynamic> profileMap = {};
                if (isFamily && subjectId.isNotEmpty) {
                  try {
                    profileMap = await DoctorService()
                        .getFamilyClinicalSubjectProfile(subjectId);
                  } on ApiException catch (e) {
                    if (e.statusCode == 401 || e.statusCode == 403) {
                      rethrow;
                    }
                  } catch (_) {}
                } else if (!isFamily && subjectId.isNotEmpty) {
                  // Respect backend QR-shared field visibility; do not backfill
                  // stripped fields from the full patient profile endpoint.
                  profileMap = const <String, dynamic>{};
                }

                processResult = _buildSubjectPatient(
                  verifyResult: verifyResult,
                  profileMap: profileMap,
                  isFamilyMember: isFamily,
                  subjectId: subjectId,
                  bookingAccountId: bookingAccountId,
                );
                await delayFuture;
                shouldFail = false;
              }
            }
          }
        } catch (e) {
          await delayFuture;
          executionFailed = true;
          executionError = e;
        }
      }
    }

    if (executionError != null) {
      final mapped = _mapExceptionToError(executionError as Object);
      routeToAccessDenied = mapped.routeToAccessDenied;
      failureTitle = mapped.title;
      failureMessage = mapped.message;
      explicitRetryable = mapped.retryable;
      primaryActionLabel = mapped.primaryActionLabel;
      actionRoute = mapped.actionRoute;
    }

    if (!mounted || _hasNavigated) return;

    if (shouldFail || executionFailed) {
      _hasNavigated = true;
      if (routeToAccessDenied) {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.accessDenied,
          arguments: {
            'reason': failureMessage ?? 'Clinical consent required.',
          },
        );
        return;
      }

      final String errTitle = failureTitle ?? 'Invalid or Unsupported QR Code';
      final String errMessage = failureMessage ??
          'This code is no longer valid or not\nrecognized by the system.';

      Navigator.pushReplacementNamed(
        context,
        AppRoutes.qrError,
        arguments: {
          'title': errTitle,
          'message': errMessage,
          'retryable': explicitRetryable ?? false,
          'primaryActionLabel': ?primaryActionLabel,
          'actionRoute': ?actionRoute,
        },
      );
    } else {
      _hasNavigated = true;
      Navigator.pushReplacementNamed(
        context,
        targetSuccessRoute,
        arguments: processResult,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: _buildTopAppBar(context),
      bottomNavigationBar: const AppBottomNav(currentIndex: 0),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0.0, 0.5, 1.0],
            colors: [
              Color(0xFFFFF7ED), // rgb(255, 247, 237)
              Color(0xFFF5F3FF), // rgb(245, 243, 255)
              Color(0xFFF8F9FA),
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              children: [
                // 1. Central Loading Animation / Gauge (Node 10:700)
                const SizedBox(height: 12),
                const _QrProgressRing(progress: 0.74),
                const SizedBox(height: 28),

                // 2. Title: Verifying Secure QR (Node 10:668)
                const Text(
                  'Verifying Secure QR',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF191C1D),
                    letterSpacing: -0.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),

                // 3. Checklist Steps Card (Node 10:671)
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxWidth: 448),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x4DCBC4D4)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0D000000),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 22,
                  ),
                  child: Column(
                    children: [
                      // Item - Step 1: Reading QR (Node 10:673)
                      _buildStepItem(
                        icon: _buildCheckIcon(),
                        title: 'Reading QR',
                        isCompleted: true,
                      ),
                      const SizedBox(height: 16),

                      // Item - Step 2: Verifying Identity (Node 10:679)
                      _buildStepItem(
                        icon: _buildCheckIcon(),
                        title: 'Verifying Identity',
                        isCompleted: true,
                      ),
                      const SizedBox(height: 16),

                      // Item - Step 3: Checking Access Permission (Node 10:685)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                              Color(0xFF006D76),
                                            ),
                                        backgroundColor: const Color(
                                          0x1A006D76,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                const Expanded(
                                  child: Text(
                                    'Checking Access\nPermission',
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF191C1D),
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // IN PROGRESS Badge (Node 10:691)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF76F1FF),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: const Text(
                              'IN\nPROGRESS',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF006D76),
                                letterSpacing: 0.5,
                                height: 1.15,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Item - Step 4: Loading Patient Summary (Node 10:693)
                      _buildStepItem(
                        icon: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFCBC4D4),
                              width: 2,
                            ),
                          ),
                        ),
                        title: 'Loading Patient Summary',
                        isPending: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // 4. Context Hint / Encryption Note (Node 10:697)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'This verification uses end-to-end encryption to\nensure patient data remains confidential.',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFF494552),
                      height: 1.43,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCheckIcon() {
    return Container(
      width: 24,
      height: 24,
      decoration: const BoxDecoration(
        color: Color(0x1A006D76), // rgba(0, 109, 118, 0.1)
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.check_rounded,
        size: 15,
        color: Color(0xFF006D76),
      ),
    );
  }

  Widget _buildStepItem({
    required Widget icon,
    required String title,
    bool isCompleted = false,
    bool isPending = false,
  }) {
    return Row(
      children: [
        icon,
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isPending
                  ? const Color(0xFF9E9AA6)
                  : const Color(0xFF191C1D),
            ),
          ),
        ),
      ],
    );
  }

  // --- Top App Bar (Node 10:658) ---
  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF8F9FA),
          boxShadow: [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 1,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: SafeArea(
          bottom: false,
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Back Button (Node 10:660)
                GestureDetector(
                  onTap: () => Navigator.maybePop(context),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.arrow_back_rounded,
                      size: 22,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                ),

                // CareID Logo (Node 10:663)
                Image.asset(
                  'assets/images/careid_appbar_clean.png',
                  width: 98,
                  height: 22.05,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Text(
                    'CareID',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),

                // Notification Bell (Node 10:664)
                GestureDetector(
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.notificationCenter,
                  ),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.notifications_none_rounded,
                      size: 22,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Central Loading Gauge with QR Code Center (Node 10:700)
class _QrProgressRing extends StatelessWidget {
  final double progress;

  const _QrProgressRing({required this.progress});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 192,
      height: 192,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(172.8, 172.8),
            painter: _RingPainter(
              progress: progress,
              trackColor: const Color(0xFFE8DDFF),
              activeColor: const Color(0xFF28006D),
              strokeWidth: 10,
            ),
          ),
          const Icon(
            Icons.qr_code_2_rounded,
            size: 42,
            color: Color(0xFF28006D),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color activeColor;
  final double strokeWidth;

  _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Background track
    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius, trackPaint);

    // Active arc: sweeps ~265° clockwise around the circle
    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const startAngle = 1.8; // Radians (~103°)
    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
