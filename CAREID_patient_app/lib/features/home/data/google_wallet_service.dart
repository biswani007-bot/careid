import '../../../core/network/api_client.dart';

class GoogleWalletSaveLinkResult {
  final bool success;
  final String saveUrl;
  final String? passObjectId;
  final String? classId;
  final String? objectId;
  final String? issuerId;
  final String? subjectType;
  final bool? walletApiVerified;
  final String? blocker;

  const GoogleWalletSaveLinkResult({
    required this.success,
    required this.saveUrl,
    this.passObjectId,
    this.classId,
    this.objectId,
    this.issuerId,
    this.subjectType,
    this.walletApiVerified,
    this.blocker,
  });

  bool get hasValidSaveUrl =>
      saveUrl.startsWith('https://pay.google.com/gp/v/save/');

  factory GoogleWalletSaveLinkResult.fromJson(Map<String, dynamic> json) {
    final payload = (json['data'] is Map)
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;

    return GoogleWalletSaveLinkResult(
      success: payload['success'] == true,
      saveUrl: payload['saveUrl']?.toString().trim() ?? '',
      passObjectId: payload['passObjectId']?.toString().trim(),
      classId: payload['classId']?.toString().trim(),
      objectId: payload['objectId']?.toString().trim(),
      issuerId: payload['issuerId']?.toString().trim(),
      subjectType: payload['subjectType']?.toString().trim(),
      walletApiVerified: payload['walletApiVerified'] is bool
          ? payload['walletApiVerified'] as bool
          : null,
      blocker: payload['blocker']?.toString().trim(),
    );
  }
}

class GoogleWalletService {
  static final GoogleWalletService _instance = GoogleWalletService._internal();
  factory GoogleWalletService() => _instance;
  static GoogleWalletService get instance => _instance;

  GoogleWalletService._internal();

  final ApiClient _client = ApiClient.instance;

  /// Requests a Google Wallet save-link from `POST /api/v1/wallet/google/save-link`.
  /// Supports both `SELF` and `FAMILY_MEMBER` passes per Interface Contract 2.
  /// Never logs JWTs, `saveUrl`, or sensitive medical data.
  Future<ApiResponse<GoogleWalletSaveLinkResult>> createSaveLink({
    String? familyMemberId,
    String? recipientType,
  }) async {
    final trimmedMemberId = familyMemberId?.trim() ?? '';
    final effectiveRecipientType = trimmedMemberId.isNotEmpty
        ? 'FAMILY_MEMBER'
        : ((recipientType?.trim().toUpperCase() == 'FAMILY_MEMBER')
            ? 'FAMILY_MEMBER'
            : 'SELF');

    final body = <String, dynamic>{
      'recipientType': effectiveRecipientType,
      if (trimmedMemberId.isNotEmpty) 'familyMemberId': trimmedMemberId,
    };

    final response = await _client.post('/wallet/google/save-link', body: body);
    final raw = response.data;
    if (response.isSuccess && raw is Map) {
      final parsed = GoogleWalletSaveLinkResult.fromJson(
        Map<String, dynamic>.from(raw),
      );
      return ApiResponse.success(response.statusCode, parsed);
    }

    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Google Wallet pass generation failed.',
      null,
      response.errorData ?? response.data,
    );
  }

  /// Requests a signed Save-to-Google-Wallet link for an appointment kiosk pass.
  /// Endpoint: `POST /api/v1/wallet/google/appointment-pass/save-link`
  Future<ApiResponse<GoogleWalletSaveLinkResult>> createAppointmentPassSaveLink({
    required String appointmentId,
  }) async {
    final trimmedId = appointmentId.trim();
    if (trimmedId.isEmpty) {
      return ApiResponse.error(400, 'Appointment ID is required.');
    }

    final response = await _client.post(
      '/wallet/google/appointment-pass/save-link',
      body: {'appointmentId': trimmedId},
    );
    final raw = response.data;
    if (response.isSuccess && raw is Map) {
      final parsed = GoogleWalletSaveLinkResult.fromJson(
        Map<String, dynamic>.from(raw),
      );
      return ApiResponse.success(response.statusCode, parsed);
    }

    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Appointment Google Wallet pass generation failed.',
      null,
      response.errorData ?? response.data,
    );
  }
}
