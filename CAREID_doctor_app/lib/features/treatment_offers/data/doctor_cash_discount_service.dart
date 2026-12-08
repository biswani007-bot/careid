import '../../../core/network/api_client.dart';

class DoctorCashDiscountService {
  DoctorCashDiscountService._();
  static final DoctorCashDiscountService instance = DoctorCashDiscountService._();
  factory DoctorCashDiscountService() => instance;

  final ApiClient _client = ApiClient();
  final Map<String, Future<List<Map<String, dynamic>>>> _inflightLists = {};
  final Map<String, Future<Map<String, dynamic>>> _inflightDetails = {};
  final Map<String, List<Map<String, dynamic>>> _listCache = {};
  final Map<String, DateTime> _listCacheTime = {};
  final Map<String, Map<String, dynamic>> _detailCache = {};
  final Map<String, DateTime> _detailCacheTime = {};
  static const Duration _cacheTtl = Duration(seconds: 30);

  void clearCache() {
    _listCache.clear();
    _listCacheTime.clear();
    _detailCache.clear();
    _detailCacheTime.clear();
  }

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

  Map<String, dynamic> _unwrapMap(dynamic raw) {
    if (raw is Map && raw['data'] is Map) {
      return Map<String, dynamic>.from(raw['data'] as Map);
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return {};
  }

  Future<List<Map<String, dynamic>>> listRequests({
    String? status,
    bool forceRefresh = false,
  }) async {
    final key = status?.trim() ?? 'ALL';
    if (!forceRefresh) {
      final cached = _listCache[key];
      final cachedAt = _listCacheTime[key];
      if (cached != null &&
          cachedAt != null &&
          DateTime.now().difference(cachedAt) < _cacheTtl) {
        return cached;
      }
      final inflight = _inflightLists[key];
      if (inflight != null) return inflight;
    }

    final future = () async {
      final query = (status != null && status.isNotEmpty && status != 'ALL')
          ? '?status=${Uri.encodeQueryComponent(status)}'
          : '';
      final res = await _client.get('/doctors/cash-discount-requests$query');
      if (!res.success) {
        throw ApiException(
          statusCode: res.statusCode,
          message: res.message.isNotEmpty
              ? res.message
              : 'Failed to load cash discount requests',
        );
      }
      final parsed = _unwrapList(res.data);
      _listCache[key] = parsed;
      _listCacheTime[key] = DateTime.now();
      return parsed;
    }();

    _inflightLists[key] = future;
    try {
      return await future;
    } finally {
      _inflightLists.remove(key);
    }
  }

  Future<Map<String, dynamic>> getRequestById(
    String id, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _detailCache.containsKey(id)) {
      final cachedAt = _detailCacheTime[id];
      if (cachedAt != null &&
          DateTime.now().difference(cachedAt) < _cacheTtl) {
        return _detailCache[id]!;
      }
    }
    if (!forceRefresh && _inflightDetails.containsKey(id)) {
      return _inflightDetails[id]!;
    }

    final future = () async {
      final res = await _client.get('/doctors/cash-discount-requests/$id');
      if (!res.success) {
        throw ApiException(
          statusCode: res.statusCode,
          message: res.message.isNotEmpty
              ? res.message
              : 'Failed to load request details',
        );
      }
      final parsed = _unwrapMap(res.data);
      if (parsed.isNotEmpty) {
        _detailCache[id] = parsed;
        _detailCacheTime[id] = DateTime.now();
      }
      return parsed;
    }();

    _inflightDetails[id] = future;
    try {
      return await future;
    } finally {
      _inflightDetails.remove(id);
    }
  }

  Future<Map<String, dynamic>> approveRequest(
    String id, {
    required double discountPercent,
    String? doctorNotes,
  }) async {
    final res = await _client.post(
      '/doctors/cash-discount-requests/$id/approve',
      body: {
        'approvedDiscountPercent': discountPercent,
        if (doctorNotes != null && doctorNotes.trim().isNotEmpty)
          'doctorNotes': doctorNotes.trim(),
      },
    );
    if (!res.success) {
      throw ApiException(
        statusCode: res.statusCode,
        message: res.message.isNotEmpty
            ? res.message
            : 'Failed to approve request',
      );
    }
    clearCache();
    return _unwrapMap(res.data);
  }

  Future<Map<String, dynamic>> counterOfferRequest(
    String id, {
    required double discountPercent,
    required String counterOfferNotes,
  }) async {
    final res = await _client.post(
      '/doctors/cash-discount-requests/$id/counter-offer',
      body: {
        'counterOfferDiscountPercent': discountPercent,
        'counterOfferNotes': counterOfferNotes.trim(),
      },
    );
    if (!res.success) {
      throw ApiException(
        statusCode: res.statusCode,
        message: res.message.isNotEmpty
            ? res.message
            : 'Failed to send counter offer',
      );
    }
    clearCache();
    return _unwrapMap(res.data);
  }

  Future<Map<String, dynamic>> rejectRequest(
    String id, {
    required String rejectionReason,
    String? doctorNotes,
  }) async {
    final res = await _client.post(
      '/doctors/cash-discount-requests/$id/reject',
      body: {
        'rejectionReason': rejectionReason.trim(),
        if (doctorNotes != null && doctorNotes.trim().isNotEmpty)
          'doctorNotes': doctorNotes.trim(),
      },
    );
    if (!res.success) {
      throw ApiException(
        statusCode: res.statusCode,
        message: res.message.isNotEmpty
            ? res.message
            : 'Failed to reject request',
      );
    }
    clearCache();
    return _unwrapMap(res.data);
  }
}
