import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/state/app_data_sync_manager.dart';
import '../../profile/data/demo_patient_profile_store.dart';
import '../domain/models/insurance_models.dart';
import 'insurance_service.dart';

class MockInsuranceRepository extends ChangeNotifier {
  MockInsuranceRepository._();
  static final MockInsuranceRepository instance = MockInsuranceRepository._();

  bool isTestMode = false;
  int _sessionEpoch = 0;
  bool _hasPolicyFromBackend = false;
  bool _hasOffersFromBackend = false;
  bool _isLoading = false;
  Future<void>? _syncFuture;
  String? _selectedPolicyId;
  String? _lastError;

  bool get hasPolicyFromBackend => _hasPolicyFromBackend;
  bool get isLoading => _isLoading;
  String? get selectedPolicyId => _selectedPolicyId;
  String? get lastError => _lastError;

  List<TreatmentOfferItem> _apiTreatmentOffers = [];
  List<Map<String, dynamic>> _apiFinancingOptions = [];
  List<Map<String, dynamic>> _apiConsents = [];

  List<Map<String, dynamic>> get financingOptions =>
      List.unmodifiable(_apiFinancingOptions);
  List<Map<String, dynamic>> get activeConsents =>
      List.unmodifiable(_apiConsents);

  List<InsurancePolicy> _allPolicies = [];
  List<InsurancePolicy> get allPolicies => List.unmodifiable(_allPolicies);

  final Map<String, Uint8List> _documentBytesCache = {};

  /// Returns the explicitly designated primary policy (`isPrimary == true`), or
  /// `null` if none is designated. Never assumes index 0 is primary.
  InsurancePolicy? get designatedPrimaryPolicy {
    for (final policy in _allPolicies) {
      if (policy.isPrimary == true) {
        return policy;
      }
    }
    return null;
  }

  /// Compile-compatibility alias for [designatedPrimaryPolicy].
  InsurancePolicy? get primaryPolicy => designatedPrimaryPolicy;

  InsurancePolicy? get selectedPolicy {
    if (_selectedPolicyId == null || _selectedPolicyId!.isEmpty) return null;
    for (final policy in _allPolicies) {
      if (policy.id == _selectedPolicyId) {
        return policy;
      }
    }
    return null;
  }

  void selectPolicy(String? id) {
    final normalized = (id != null && id.trim().isNotEmpty) ? id.trim() : null;
    if (_selectedPolicyId != normalized) {
      _selectedPolicyId = normalized;
      notifyListeners();
    }
  }

  /// Compatibility helper for legacy widget tests.
  void updatePrimaryPolicy(InsurancePolicy? updated) {
    if (updated == null) {
      _allPolicies = _allPolicies.where((p) => p.isPrimary != true).toList();
      if (_selectedPolicyId != null &&
          !_allPolicies.any((p) => p.id == _selectedPolicyId)) {
        _selectedPolicyId = null;
      }
      notifyListeners();
      return;
    }

    if (updated.isPrimary == true) {
      _allPolicies = _allPolicies
          .map(
            (p) => p.id != updated.id && p.isPrimary == true
                ? p.copyWith(isPrimary: false)
                : p,
          )
          .toList();
    }

    final index = _allPolicies.indexWhere((p) => p.id == updated.id);
    if (index >= 0) {
      _allPolicies[index] = updated;
    } else {
      _allPolicies.add(updated);
    }
    notifyListeners();
  }

  void addPolicy(InsurancePolicy policy) {
    if (policy.isPrimary == true) {
      _allPolicies = _allPolicies
          .map(
            (p) => p.id != policy.id && p.isPrimary == true
                ? p.copyWith(isPrimary: false)
                : p,
          )
          .toList();
    }
    final index = _allPolicies.indexWhere(
      (p) => p.id == policy.id && policy.id.isNotEmpty,
    );
    if (index >= 0) {
      _allPolicies[index] = policy;
    } else {
      _allPolicies.add(policy);
    }
    notifyListeners();
  }

  /// Clears all user-scoped insurance state and cached document bytes on
  /// logout or account switch.
  void reset() {
    _sessionEpoch++;
    isTestMode = false;
    _isLoading = false;
    _syncFuture = null;
    _hasPolicyFromBackend = false;
    _hasOffersFromBackend = false;
    _apiTreatmentOffers = [];
    _apiFinancingOptions = [];
    _apiConsents = [];
    _allPolicies = [];
    _selectedPolicyId = null;
    _lastError = null;
    _documentBytesCache.clear();
    notifyListeners();
  }

  Map<String, dynamic>? _unwrapMap(dynamic raw) {
    if (raw is Map) {
      if (raw['data'] is Map) {
        return Map<String, dynamic>.from(raw['data'] as Map);
      }
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  Future<void> syncWithBackend() {
    if (isTestMode || DemoPatientProfileStore.instance.isTestMode) {
      return Future.value();
    }
    if (_syncFuture != null) return _syncFuture!;
    final future = _performSyncWithBackend();
    _syncFuture = future;
    future.whenComplete(() {
      if (identical(_syncFuture, future)) {
        _syncFuture = null;
      }
    });
    return future;
  }

  Future<void> _performSyncWithBackend() async {
    final int epoch = _sessionEpoch;
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      // Fire secondary endpoints in parallel without blocking policy rendering.
      final offersFuture = InsuranceService.instance.getTreatmentOffers();
      final finFuture = InsuranceService.instance.getFinancingOptions();
      final consentFuture = InsuranceService.instance.getSecurityConsents();

      final polRes = await InsuranceService.instance.getPolicies();
      if (epoch != _sessionEpoch) return;

      ApiResponse<List<Map<String, dynamic>>> effectiveRes = polRes;
      final bool policiesEmpty =
          polRes.isSuccess && (polRes.data == null || polRes.data!.isEmpty);
      if ((!polRes.isSuccess && polRes.statusCode != 401) || policiesEmpty) {
        final cardsRes = await InsuranceService.instance.getInsuranceCards();
        if (epoch != _sessionEpoch) return;
        if (cardsRes.isSuccess || !polRes.isSuccess) {
          effectiveRes = cardsRes;
        }
      }

      if (effectiveRes.isSuccess) {
        final rawList = effectiveRes.data ?? const <Map<String, dynamic>>[];
        final seenIds = <String>{};
        final deduped = <InsurancePolicy>[];
        for (final item in rawList) {
          final parsed = InsurancePolicy.fromJson(item);
          if (parsed.isDeleted) continue;
          if (parsed.id.isNotEmpty) {
            if (!seenIds.add(parsed.id)) continue;
          }
          deduped.add(parsed);
        }
        _allPolicies = deduped;
        _hasPolicyFromBackend = _allPolicies.isNotEmpty;
        if (_selectedPolicyId != null &&
            !_allPolicies.any((p) => p.id == _selectedPolicyId)) {
          _selectedPolicyId = null;
        }
      } else {
        _lastError =
            effectiveRes.errorMessage ?? 'Failed to load insurance policies';
      }

      // Unblock Insurance Dashboard immediately once policies are resolved.
      _isLoading = false;
      notifyListeners();
      AppDataSyncManager.instance.notifyInsuranceUpdated();

      final secondary =
          await Future.wait<ApiResponse<List<Map<String, dynamic>>>>([
            offersFuture,
            finFuture,
            consentFuture,
          ]);
      if (epoch != _sessionEpoch) return;

      final offersRes = secondary[0];
      final finRes = secondary[1];
      final consentRes = secondary[2];

      // PA-09 READ-ONLY: Treatment Offers
      if (offersRes.isSuccess && offersRes.data != null) {
        _apiTreatmentOffers = offersRes.data!.map((o) {
          final rawStatus = (o['status']?.toString() ?? 'DISPATCHED')
              .toUpperCase();
          final mappedStatus = rawStatus == 'DISPATCHED'
              ? 'Pending'
              : (rawStatus.contains('ACCEPT')
                    ? 'Accepted'
                    : (rawStatus.contains('REJECT') ||
                              rawStatus.contains('DECLIN')
                          ? 'Declined'
                          : rawStatus));
          final net = (o['netPayable'] as num?)?.toDouble() ?? 0.0;
          final gross = (o['grossEstimate'] as num?)?.toDouble() ?? net;
          final discPct = (o['discountPercent'] as num?)?.toInt() ?? 0;
          final tenure = (o['recommendedTenureMonths'] as num?)?.toInt() ?? 12;
          final monthly =
              (o['financingEligible'] == true && tenure > 0 && net > 0)
              ? '\$${(net / tenure).toStringAsFixed(2)} / mo'
              : null;
          final docName = o['doctorName']?.toString() ?? 'Attending Specialist';
          final facName =
              o['facilityName']?.toString() ?? 'CareID Partner Facility';
          final validRaw = o['validUntil']?.toString() ?? '';
          final validDate = validRaw.isNotEmpty
              ? validRaw.split('T').first
              : 'Active';

          return TreatmentOfferItem(
            id: o['id']?.toString() ?? '',
            category: 'Treatment Plan',
            providerName: facName,
            title:
                o['clinicalIndication']?.toString() ??
                'Recommended Clinical Treatment',
            subtitle: '$facName • $docName',
            doctorAttribution: 'Recommended by $docName',
            doctorAvatar: 'assets/images/doctor_sarah_jenkins.png',
            amount: net,
            originalAmount: gross,
            discountBadge: discPct > 0
                ? '$discPct% Clinic Discount'
                : (o['financingEligible'] == true
                      ? 'Financing Eligible'
                      : 'Standard Estimate'),
            status: mappedStatus,
            validUntil: validDate,
            monthlyInstallment: monthly,
            referenceCode: o['offerNumber']?.toString() ?? '#TO',
          );
        }).toList();
        _hasOffersFromBackend = true;
      }

      // PA-10 READ-ONLY: Financing options catalog
      if (finRes.isSuccess && finRes.data != null) {
        _apiFinancingOptions = List.from(finRes.data!);
      }

      // PA-11 READ-ONLY: Active Consents
      if (consentRes.isSuccess && consentRes.data != null) {
        _apiConsents = List.from(consentRes.data!);
      }

      final secondaryErrors = <String>[
        if (!offersRes.isSuccess)
          offersRes.errorMessage ?? 'Failed to load treatment offers',
        if (!finRes.isSuccess)
          finRes.errorMessage ?? 'Failed to load financing options',
        if (!consentRes.isSuccess)
          consentRes.errorMessage ?? 'Failed to load security consents',
      ];
      if (!effectiveRes.isSuccess) {
        _lastError =
            effectiveRes.errorMessage ?? 'Failed to load insurance policies';
      } else if (!offersRes.isSuccess &&
          !finRes.isSuccess &&
          !consentRes.isSuccess) {
        _lastError = secondaryErrors.join(' • ');
      }
    } catch (e) {
      if (epoch != _sessionEpoch) return;
      _lastError = e.toString();
    } finally {
      if (epoch == _sessionEpoch) {
        _isLoading = false;
        notifyListeners();
        AppDataSyncManager.instance.notifyInsuranceUpdated();
      }
    }
  }

  /// Creates a backend policy (optionally uploading front/back attachments first
  /// with `category: 'INSURANCE_DOCUMENT'`), refreshes from backend, and retains
  /// the created policy with its backend-assigned `id`.
  Future<ApiResponse<InsurancePolicy>> createPolicy(
    Map<String, dynamic> payload, {
    List<int>? frontFileBytes,
    String? frontFilename,
    String? frontMimeType,
    List<int>? backFileBytes,
    String? backFilename,
    String? backMimeType,
    bool usePatientCardsEndpoint = false,
    String? patientId,
  }) async {
    final int epoch = _sessionEpoch;
    _lastError = null;
    final body = Map<String, dynamic>.from(payload);

    if (frontFileBytes != null &&
        frontFilename != null &&
        frontFilename.trim().isNotEmpty) {
      final uploadRes = await InsuranceService.instance.uploadAttachment(
        fileBytes: frontFileBytes,
        filename: frontFilename.trim(),
        mimeType: frontMimeType ?? 'image/jpeg',
        category: 'INSURANCE_DOCUMENT',
      );
      if (epoch != _sessionEpoch) {
        return ApiResponse.error(499, 'Session changed');
      }
      if (!uploadRes.isSuccess) {
        _lastError =
            uploadRes.errorMessage ?? 'Failed to upload front document';
        notifyListeners();
        return ApiResponse.error(uploadRes.statusCode, _lastError!);
      }
      final att = _unwrapMap(uploadRes.data);
      if (att != null) {
        if (att['id'] != null) body['attachmentId'] = att['id'].toString();
        if (att['storageUrl'] != null) {
          body['documentUrl'] = att['storageUrl'].toString();
        }
        body['documentName'] =
            att['originalName']?.toString() ?? frontFilename.trim();
        body['documentMimeType'] =
            att['mimeType']?.toString() ?? (frontMimeType ?? 'image/jpeg');
      }
    }

    if (backFileBytes != null &&
        backFilename != null &&
        backFilename.trim().isNotEmpty) {
      final backUploadRes = await InsuranceService.instance.uploadAttachment(
        fileBytes: backFileBytes,
        filename: backFilename.trim(),
        mimeType: backMimeType ?? 'image/jpeg',
        category: 'INSURANCE_DOCUMENT',
      );
      if (epoch != _sessionEpoch) {
        return ApiResponse.error(499, 'Session changed');
      }
      if (!backUploadRes.isSuccess) {
        _lastError =
            backUploadRes.errorMessage ?? 'Failed to upload back document';
        notifyListeners();
        return ApiResponse.error(backUploadRes.statusCode, _lastError!);
      }
      final att = _unwrapMap(backUploadRes.data);
      if (att != null) {
        if (att['id'] != null) body['backAttachmentId'] = att['id'].toString();
        if (att['storageUrl'] != null) {
          body['backDocumentUrl'] = att['storageUrl'].toString();
        }
        body['backDocumentName'] =
            att['originalName']?.toString() ?? backFilename.trim();
        body['backDocumentMimeType'] =
            att['mimeType']?.toString() ?? (backMimeType ?? 'image/jpeg');
      }
    }

    final createRes = usePatientCardsEndpoint
        ? await InsuranceService.instance.createInsuranceCard(
            body,
            patientId: patientId,
          )
        : await InsuranceService.instance.createPolicy(body);
    if (epoch != _sessionEpoch) {
      return ApiResponse.error(499, 'Session changed');
    }

    if (!createRes.isSuccess) {
      _lastError = createRes.errorMessage ?? 'Failed to save insurance policy';
      notifyListeners();
      return ApiResponse.error(createRes.statusCode, _lastError!);
    }

    final createdMap = _unwrapMap(createRes.data);
    final created = createdMap != null
        ? InsurancePolicy.fromJson(createdMap)
        : InsurancePolicy.fromJson(body);

    await syncWithBackend();
    if (epoch != _sessionEpoch) {
      return ApiResponse.error(499, 'Session changed');
    }

    if (created.id.isNotEmpty) {
      final existsAfterSync = _allPolicies.any((p) => p.id == created.id);
      if (!existsAfterSync) {
        var nextPolicies = _allPolicies;
        if (created.isPrimary == true) {
          nextPolicies = nextPolicies
              .map(
                (p) => p.isPrimary == true ? p.copyWith(isPrimary: false) : p,
              )
              .toList();
        }
        _allPolicies = [created, ...nextPolicies];
        _hasPolicyFromBackend = true;
      }
      _selectedPolicyId = created.id;
      notifyListeners();
    }

    final resolved = created.id.isNotEmpty
        ? _allPolicies.firstWhere(
            (p) => p.id == created.id,
            orElse: () => created,
          )
        : created;
    return ApiResponse.success(createRes.statusCode, resolved);
  }

  /// Updates an existing backend policy (optionally uploading new front/back
  /// attachments first) and refreshes the repository from backend.
  Future<ApiResponse<InsurancePolicy>> updatePolicy(
    String id,
    Map<String, dynamic> payload, {
    List<int>? frontFileBytes,
    String? frontFilename,
    String? frontMimeType,
    List<int>? backFileBytes,
    String? backFilename,
    String? backMimeType,
  }) async {
    final int epoch = _sessionEpoch;
    _lastError = null;
    final body = Map<String, dynamic>.from(payload);

    if (frontFileBytes != null &&
        frontFilename != null &&
        frontFilename.trim().isNotEmpty) {
      final uploadRes = await InsuranceService.instance.uploadAttachment(
        fileBytes: frontFileBytes,
        filename: frontFilename.trim(),
        mimeType: frontMimeType ?? 'image/jpeg',
        category: 'INSURANCE_DOCUMENT',
      );
      if (epoch != _sessionEpoch) {
        return ApiResponse.error(499, 'Session changed');
      }
      if (!uploadRes.isSuccess) {
        _lastError =
            uploadRes.errorMessage ?? 'Failed to upload front document';
        notifyListeners();
        return ApiResponse.error(uploadRes.statusCode, _lastError!);
      }
      final att = _unwrapMap(uploadRes.data);
      if (att != null) {
        if (att['id'] != null) body['attachmentId'] = att['id'].toString();
        if (att['storageUrl'] != null) {
          body['documentUrl'] = att['storageUrl'].toString();
        }
        body['documentName'] =
            att['originalName']?.toString() ?? frontFilename.trim();
        body['documentMimeType'] =
            att['mimeType']?.toString() ?? (frontMimeType ?? 'image/jpeg');
      }
    }

    if (backFileBytes != null &&
        backFilename != null &&
        backFilename.trim().isNotEmpty) {
      final backUploadRes = await InsuranceService.instance.uploadAttachment(
        fileBytes: backFileBytes,
        filename: backFilename.trim(),
        mimeType: backMimeType ?? 'image/jpeg',
        category: 'INSURANCE_DOCUMENT',
      );
      if (epoch != _sessionEpoch) {
        return ApiResponse.error(499, 'Session changed');
      }
      if (!backUploadRes.isSuccess) {
        _lastError =
            backUploadRes.errorMessage ?? 'Failed to upload back document';
        notifyListeners();
        return ApiResponse.error(backUploadRes.statusCode, _lastError!);
      }
      final att = _unwrapMap(backUploadRes.data);
      if (att != null) {
        if (att['id'] != null) body['backAttachmentId'] = att['id'].toString();
        if (att['storageUrl'] != null) {
          body['backDocumentUrl'] = att['storageUrl'].toString();
        }
        body['backDocumentName'] =
            att['originalName']?.toString() ?? backFilename.trim();
        body['backDocumentMimeType'] =
            att['mimeType']?.toString() ?? (backMimeType ?? 'image/jpeg');
      }
    }

    final updateRes = await InsuranceService.instance.updatePolicy(id, body);
    if (epoch != _sessionEpoch) {
      return ApiResponse.error(499, 'Session changed');
    }
    if (!updateRes.isSuccess) {
      _lastError =
          updateRes.errorMessage ?? 'Failed to update insurance policy';
      notifyListeners();
      return ApiResponse.error(updateRes.statusCode, _lastError!);
    }

    final updatedMap = _unwrapMap(updateRes.data);
    final updated = updatedMap != null
        ? InsurancePolicy.fromJson(updatedMap)
        : InsurancePolicy.fromJson({...body, 'id': id});

    // Apply local update before sync so a transient refresh failure preserves
    // the updated policy rather than wiping or showing stale fields.
    var nextPolicies = _allPolicies.map((p) {
      if (p.id == id) return updated;
      if (updated.isPrimary == true && p.isPrimary == true) {
        return p.copyWith(isPrimary: false);
      }
      return p;
    }).toList();
    if (!nextPolicies.any((p) => p.id == id)) {
      nextPolicies = [updated, ...nextPolicies];
    }
    _allPolicies = nextPolicies;
    _hasPolicyFromBackend = _allPolicies.isNotEmpty;
    notifyListeners();

    await syncWithBackend();
    if (epoch != _sessionEpoch) {
      return ApiResponse.error(499, 'Session changed');
    }

    final resolved = _allPolicies.firstWhere(
      (p) => p.id == id,
      orElse: () => updated,
    );
    return ApiResponse.success(updateRes.statusCode, resolved);
  }

  final Set<String> _deletingPolicyIds = <String>{};

  /// Soft-deletes a backend policy and refreshes the repository.
  Future<ApiResponse<bool>> deletePolicy(String id) async {
    if (_deletingPolicyIds.contains(id)) {
      return ApiResponse.error(409, 'Delete already in progress', false);
    }
    _deletingPolicyIds.add(id);
    final int epoch = _sessionEpoch;
    _lastError = null;
    try {
      final res = await InsuranceService.instance.deletePolicy(id);
      if (epoch != _sessionEpoch) {
        return ApiResponse.error(499, 'Session changed', false);
      }
      if (!res.isSuccess) {
        _lastError = res.errorMessage ?? 'Failed to delete insurance policy';
        notifyListeners();
        return ApiResponse.error(res.statusCode, _lastError!, false);
      }

      _allPolicies = _allPolicies.where((p) => p.id != id).toList();
      if (_selectedPolicyId == id) {
        _selectedPolicyId = null;
      }
      _hasPolicyFromBackend = _allPolicies.isNotEmpty;
      notifyListeners();
      await syncWithBackend();
      if (epoch != _sessionEpoch) {
        return ApiResponse.error(499, 'Session changed', false);
      }
      return ApiResponse.success(res.statusCode, true);
    } finally {
      _deletingPolicyIds.remove(id);
    }
  }

  /// Looks up a policy by exact backend [id], fetching from backend if absent
  /// locally or when [forceRefresh] is true.
  Future<InsurancePolicy?> getPolicyById(
    String id, {
    bool forceRefresh = false,
  }) async {
    final trimmedId = id.trim();
    if (trimmedId.isEmpty) return null;
    final int epoch = _sessionEpoch;

    if (!forceRefresh) {
      for (final p in _allPolicies) {
        if (p.id == trimmedId) return p;
      }
    }

    final res = await InsuranceService.instance.getPolicyById(trimmedId);
    if (epoch != _sessionEpoch) return null;
    if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
      final fetched = InsurancePolicy.fromJson(res.data!);
      if (fetched.id.isNotEmpty) {
        final idx = _allPolicies.indexWhere((p) => p.id == fetched.id);
        if (idx >= 0) {
          _allPolicies[idx] = fetched;
        } else {
          _allPolicies = [..._allPolicies, fetched];
        }
        _hasPolicyFromBackend = true;
        notifyListeners();
      }
      return fetched;
    }

    _lastError = res.errorMessage;
    return null;
  }

  /// Fetches and caches attachment bytes in memory for the current session only.
  /// Cache is wiped on [reset()] / logout / account switch.
  void cacheDocumentBytes(String key, Uint8List bytes) {
    if (key.trim().isNotEmpty && bytes.isNotEmpty) {
      _documentBytesCache[key.trim()] = bytes;
    }
  }

  Future<Uint8List?> fetchAttachmentBytes(
    String urlOrFilename, {
    bool forceRefresh = false,
  }) async {
    final key = urlOrFilename.trim();
    if (key.isEmpty) return null;
    final int epoch = _sessionEpoch;

    if (!forceRefresh && _documentBytesCache.containsKey(key)) {
      return _documentBytesCache[key];
    }

    final res = await InsuranceService.instance.downloadAttachmentBytes(key);
    if (epoch != _sessionEpoch) return null;
    if (res.isSuccess && res.data != null) {
      final bytes = Uint8List.fromList(res.data!);
      _documentBytesCache[key] = bytes;
      return bytes;
    }
    return null;
  }

  /// Fake activity fixtures removed: returns empty list until real backend
  /// activity feed exists.
  List<InsuranceActivityItem> get activities => const [];

  final List<TreatmentOfferItem> _treatmentOffers = [
    const TreatmentOfferItem(
      id: 'offer-01',
      category: 'Dental Plan',
      providerName: 'City Dental Care',
      title: 'Comprehensive Dental Restoration & Scaling',
      subtitle: 'City Dental Care • Dr. Vance',
      doctorAttribution: 'Recommended by Dr. Julian Vance, DDS',
      doctorAvatar:
          'assets/images/06a82332265255b7f77a603775af37fac540e185.png',
      amount: 1572.50,
      originalAmount: 1850.0,
      discountBadge: '15% Direct Clinic Discount',
      status: 'Pending',
      validUntil: 'Nov 30, 2023',
      referenceCode: '#TX-88410',
    ),
    const TreatmentOfferItem(
      id: 'offer-02',
      category: 'Ophthalmology Care',
      providerName: 'VisionCare Specialists',
      title: 'Retinal Fundus High-Res Diagnostic & Treatment',
      subtitle: 'VisionCare Specialists',
      doctorAttribution: 'Care ID Partner • Dr. Laura Zhao, MD',
      doctorAvatar:
          'assets/images/d2aa38af25a18eba089afd205f91ed218bf60c72.png',
      amount: 920.0,
      originalAmount: 920.0,
      discountBadge: '0% Interest 6-Month Financing',
      status: 'Pending',
      validUntil: 'Dec 10, 2023',
      monthlyInstallment: r'$153.33 / mo',
      referenceCode: '#TX-91024',
    ),
    const TreatmentOfferItem(
      id: 'offer-03',
      category: 'Pathology & Labs',
      providerName: "St. Mary's General Hospital",
      title: 'Annual Comprehensive Bloodwork Panel',
      subtitle: "St. Mary's General Hospital",
      doctorAttribution: 'Validated by Hospital Clinical Pathology Dept.',
      doctorAvatar:
          'assets/images/c1c4a88cb83c006f5a654a6c44c94e6597802765.png',
      amount: 382.50,
      originalAmount: 450.0,
      discountBadge: '15% Prompt Cash Discount Applied',
      status: 'Accepted',
      validUntil: 'Oct 18, 2023',
      referenceCode: '#TX-77412',
    ),
    const TreatmentOfferItem(
      id: 'offer-04',
      category: 'Cardio Health',
      providerName: 'Metro Heart Institute',
      title: 'Preventative Holter Monitoring 48h',
      subtitle: 'Metro Heart Institute',
      doctorAttribution: 'Alternative therapy chosen by patient',
      doctorAvatar:
          'assets/images/4ea3999e6f20b841c2216c2af09a17eb921e311a.png',
      amount: 620.0,
      originalAmount: 620.0,
      discountBadge: r'Original Estimate: $620.00',
      status: 'Declined',
      validUntil: 'Sep 04, 2023',
      referenceCode: '#TX-65109',
    ),
  ];

  List<TreatmentOfferItem> get treatmentOffers {
    if (!isTestMode && !DemoPatientProfileStore.instance.isTestMode) {
      return _hasOffersFromBackend
          ? List.unmodifiable(_apiTreatmentOffers)
          : const [];
    }
    return List.unmodifiable(_treatmentOffers);
  }

  final List<PartnerHospital> _partnerHospitals = [
    const PartnerHospital(
      id: 'hosp-01',
      name: 'Metro Health Academic Center',
      subtitle: 'Accepts 0% Financing & Direct Discounts',
      distance: '2.4 miles away • In-Network',
      imageAsset: 'assets/images/e99affd91b9cf73e272a31f7fb4c07a40f4cb10e.png',
    ),
  ];

  List<PartnerHospital> get partnerHospitals =>
      List.unmodifiable(_partnerHospitals);

  final List<HistoricalOfferItem> _historicalOffers = [
    const HistoricalOfferItem(
      id: 'hist-1',
      title: 'Comprehensive Dental Restoration',
      clinic: 'City Dental Care',
      category: 'dental',
      status: 'Accepted',
      date: 'Oct 20, 2023',
      referenceCode: '#TRT-OFFER-8841',
      amount: 1522.50,
      savedAmount: 327.50,
      amountLabel: 'Total Amount',
    ),
    const HistoricalOfferItem(
      id: 'hist-2',
      title: 'Retinal Fundus High-Res Diagnostic',
      clinic: 'VisionCare Optometry',
      category: 'vision',
      status: 'Declined',
      date: 'Oct 14, 2023',
      referenceCode: '#OPT-8012',
      amount: 920.00,
      badgeText: 'Declined by Patient',
      amountLabel: 'Quoted Estimate',
    ),
    const HistoricalOfferItem(
      id: 'hist-3',
      title: 'Panoramic Radiography & Scaling',
      clinic: 'City Dental Care',
      category: 'dental',
      status: 'Completed',
      date: 'Sep 12, 2023',
      referenceCode: '#DEN-7390',
      amount: 382.50,
      badgeText: 'Cash Discount',
      amountLabel: 'Paid Total',
    ),
    const HistoricalOfferItem(
      id: 'hist-4',
      title: 'Physical Therapy Package',
      clinic: 'Metro Health Center',
      category: 'therapy',
      status: 'Expired',
      date: 'Aug 01, 2023',
      referenceCode: '#PT-6521',
      amount: 600.00,
      badgeText: 'Validity expired 30 days',
      amountLabel: 'Original Offer',
    ),
  ];

  List<HistoricalOfferItem> get historicalOffers =>
      List.unmodifiable(_historicalOffers);
}
