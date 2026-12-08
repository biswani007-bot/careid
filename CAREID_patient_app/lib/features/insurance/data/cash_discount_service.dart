import 'dart:typed_data';

import '../../../core/network/api_client.dart';

class CashDiscountService {
  CashDiscountService._();
  static final CashDiscountService instance = CashDiscountService._();

  final ApiClient _api = ApiClient.instance;

  List<Map<String, dynamic>> _unwrapList(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (raw is Map && raw['data'] is List) {
      return (raw['data'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Map<String, dynamic>? _unwrapMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      if (raw['data'] is Map) {
        return Map<String, dynamic>.from(raw['data'] as Map);
      }
      return raw;
    }
    if (raw is Map) {
      final m = Map<String, dynamic>.from(raw);
      if (m['data'] is Map) {
        return Map<String, dynamic>.from(m['data'] as Map);
      }
      return m;
    }
    return null;
  }

  Future<ApiResponse<List<Map<String, dynamic>>>> getEligibleFacilities({
    String? q,
    String? facilityType,
  }) async {
    final params = <String, String>{};
    if (q != null && q.trim().isNotEmpty) params['q'] = q.trim();
    if (facilityType != null && facilityType.trim().isNotEmpty) {
      params['facilityType'] = facilityType.trim();
    }
    final uri = Uri(
      path: '/cash-discounts/facilities',
      queryParameters: params.isEmpty ? null : params,
    ).toString();
    final res = await _api.get(uri);
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to load verified facilities',
      );
    }
    return ApiResponse.success(res.statusCode, _unwrapList(res.data));
  }

  Future<ApiResponse<List<Map<String, dynamic>>>> getFacilityProcedures(
    String facilityId,
  ) async {
    final res =
        await _api.get('/cash-discounts/facilities/$facilityId/procedures');
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to load facility procedures',
      );
    }
    return ApiResponse.success(res.statusCode, _unwrapList(res.data));
  }

  Future<ApiResponse<List<Map<String, dynamic>>>> getFacilityDoctors(
    String facilityId,
  ) async {
    final res =
        await _api.get('/cash-discounts/facilities/$facilityId/doctors');
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to load facility doctors',
      );
    }
    return ApiResponse.success(res.statusCode, _unwrapList(res.data));
  }

  Future<ApiResponse<List<Map<String, dynamic>>>> getFacilityFinancingPlans(
    String facilityId, {
    double? referencePrice,
  }) async {
    final params = <String, String>{};
    if (referencePrice != null && referencePrice > 0) {
      params['referencePrice'] = referencePrice.toStringAsFixed(2);
    }
    final uri = Uri(
      path: '/cash-discounts/facilities/$facilityId/financing-plans',
      queryParameters: params.isEmpty ? null : params,
    ).toString();
    final res = await _api.get(uri);
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to load financing plans',
      );
    }
    return ApiResponse.success(res.statusCode, _unwrapList(res.data));
  }

  Future<ApiResponse<Map<String, dynamic>>> submitRequest({
    required String facilityId,
    required String procedureId,
    required String doctorProfileId,
    required String paymentPreference,
    String? financingPackageId,
    String? patientNotes,
    required String idempotencyKey,
  }) async {
    final body = <String, dynamic>{
      'facilityId': facilityId,
      'procedureId': procedureId,
      'doctorProfileId': doctorProfileId,
      'paymentPreference': paymentPreference,
      'idempotencyKey': idempotencyKey,
      if (financingPackageId != null && financingPackageId.isNotEmpty)
        'financingPackageId': financingPackageId,
      if (patientNotes != null && patientNotes.trim().isNotEmpty)
        'patientNotes': patientNotes.trim(),
    };
    final res = await _api.post('/cash-discounts/requests', body: body);
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to submit cash discount request',
      );
    }
    return ApiResponse.success(
      res.statusCode,
      _unwrapMap(res.data) ?? <String, dynamic>{},
    );
  }

  Future<ApiResponse<List<Map<String, dynamic>>>> getMyRequests() async {
    final res = await _api.get('/cash-discounts/requests');
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to load cash discount requests',
      );
    }
    return ApiResponse.success(res.statusCode, _unwrapList(res.data));
  }

  Future<ApiResponse<Map<String, dynamic>>> getRequestById(String id) async {
    final res = await _api.get('/cash-discounts/requests/$id');
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to load request details',
      );
    }
    return ApiResponse.success(
      res.statusCode,
      _unwrapMap(res.data) ?? <String, dynamic>{},
    );
  }

  Future<ApiResponse<Map<String, dynamic>>> acceptFinalTerms(String id) async {
    final res = await _api.post('/cash-discounts/requests/$id/accept-terms');
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to accept final terms',
      );
    }
    return ApiResponse.success(
      res.statusCode,
      _unwrapMap(res.data) ?? <String, dynamic>{},
    );
  }

  Future<ApiResponse<Map<String, dynamic>>> cancelRequest(String id) async {
    final res = await _api.post('/cash-discounts/requests/$id/cancel');
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to cancel request',
      );
    }
    return ApiResponse.success(
      res.statusCode,
      _unwrapMap(res.data) ?? <String, dynamic>{},
    );
  }

  Future<ApiResponse<Uint8List>> downloadApprovalPdf(String id) async {
    final res = await _api.downloadBytes('/cash-discounts/requests/$id/pdf');
    if (!res.isSuccess || res.data == null || res.data!.isEmpty) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to download approval PDF',
      );
    }
    return ApiResponse.success(
      res.statusCode,
      Uint8List.fromList(res.data!),
    );
  }
}
