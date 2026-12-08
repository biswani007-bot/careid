import 'dart:io';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/network/api_client.dart';

class ProcedureCatalogueItem {
  final String id;
  final String code;
  final String name;
  final String category;
  final String description;
  final double standardCharge;
  final String currency;
  final String status;

  const ProcedureCatalogueItem({
    required this.id,
    required this.code,
    required this.name,
    required this.category,
    required this.description,
    required this.standardCharge,
    required this.currency,
    required this.status,
  });

  factory ProcedureCatalogueItem.fromJson(Map<String, dynamic> json) {
    return ProcedureCatalogueItem(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      standardCharge: (json['standardCharge'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'USD',
      status: json['status']?.toString() ?? 'ACTIVE',
    );
  }
}

class FinancingFacilityItem {
  final String id;
  final String name;
  final String facilityCode;
  final String facilityType;
  final String city;
  final String state;
  final String billingCurrency;

  const FinancingFacilityItem({
    required this.id,
    required this.name,
    required this.facilityCode,
    required this.facilityType,
    required this.city,
    required this.state,
    required this.billingCurrency,
  });

  factory FinancingFacilityItem.fromJson(Map<String, dynamic> json) {
    return FinancingFacilityItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      facilityCode: json['facilityCode']?.toString() ?? '',
      facilityType: json['facilityType']?.toString() ?? 'HOSPITAL',
      city: json['city']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      billingCurrency: json['billingCurrency']?.toString() ?? 'USD',
    );
  }
}

class FacilityPriceOverride {
  final String id;
  final String procedureId;
  final String facilityId;
  final double price;
  final String currency;
  final bool isActive;

  const FacilityPriceOverride({
    required this.id,
    required this.procedureId,
    required this.facilityId,
    required this.price,
    required this.currency,
    required this.isActive,
  });

  factory FacilityPriceOverride.fromJson(Map<String, dynamic> json) {
    return FacilityPriceOverride(
      id: json['id']?.toString() ?? '',
      procedureId: json['procedureId']?.toString() ?? '',
      facilityId: json['facilityId']?.toString() ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'USD',
      isActive: json['isActive'] == true,
    );
  }
}

class FinancingPackageItem {
  final String id;
  final String code;
  final String name;
  final String provider;
  final String description;
  final double apr;
  final double minDownPaymentPercent;
  final List<int> tenureMonths;
  final double processingFee;
  final String? facilityId;
  final bool isActive;

  const FinancingPackageItem({
    required this.id,
    required this.code,
    required this.name,
    required this.provider,
    required this.description,
    required this.apr,
    required this.minDownPaymentPercent,
    required this.tenureMonths,
    required this.processingFee,
    this.facilityId,
    required this.isActive,
  });

  factory FinancingPackageItem.fromJson(Map<String, dynamic> json) {
    final rawTenures = json['tenureMonths'];
    final tenures = rawTenures is List
        ? rawTenures.map((e) => (e as num).toInt()).where((e) => e > 0).toList()
        : <int>[6, 12, 24];
    return FinancingPackageItem(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      provider: json['provider']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      apr: (json['apr'] as num?)?.toDouble() ?? 0.0,
      minDownPaymentPercent:
          (json['minDownPaymentPercent'] as num?)?.toDouble() ?? 10.0,
      tenureMonths: tenures.isEmpty ? [6, 12, 24] : tenures,
      processingFee: (json['processingFee'] as num?)?.toDouble() ?? 0.0,
      facilityId: json['facilityId']?.toString(),
      isActive: json['isActive'] == true,
    );
  }
}

class ApplicableOfferItem {
  final String id;
  final String offerNumber;
  final String? facilityId;
  final String clinicalIndication;
  final double discountAmount;
  final String currency;
  final String status;

  const ApplicableOfferItem({
    required this.id,
    required this.offerNumber,
    this.facilityId,
    required this.clinicalIndication,
    required this.discountAmount,
    required this.currency,
    required this.status,
  });

  factory ApplicableOfferItem.fromJson(Map<String, dynamic> json) {
    return ApplicableOfferItem(
      id: json['id']?.toString() ?? '',
      offerNumber: json['offerNumber']?.toString() ?? '',
      facilityId: json['facilityId']?.toString(),
      clinicalIndication: json['clinicalIndication']?.toString() ?? '',
      discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'USD',
      status: json['status']?.toString() ?? '',
    );
  }
}

class FinancingCatalogueData {
  final List<ProcedureCatalogueItem> procedures;
  final List<FinancingFacilityItem> facilities;
  final List<FacilityPriceOverride> facilityPrices;
  final List<FinancingPackageItem> packages;
  final List<ApplicableOfferItem> applicableOffers;

  const FinancingCatalogueData({
    required this.procedures,
    required this.facilities,
    required this.facilityPrices,
    required this.packages,
    required this.applicableOffers,
  });

  FacilityPriceOverride? findOverride(String procedureId, String facilityId) {
    for (final fp in facilityPrices) {
      if (fp.isActive && fp.procedureId == procedureId && fp.facilityId == facilityId) {
        return fp;
      }
    }
    return null;
  }

  double effectiveChargeFor(
    ProcedureCatalogueItem proc,
    FinancingFacilityItem? facility,
  ) {
    if (facility == null) return proc.standardCharge;
    return findOverride(proc.id, facility.id)?.price ?? proc.standardCharge;
  }

  String effectiveCurrencyFor(
    ProcedureCatalogueItem proc,
    FinancingFacilityItem? facility,
  ) {
    if (facility == null) return proc.currency;
    return findOverride(proc.id, facility.id)?.currency ?? proc.currency;
  }

  List<FinancingPackageItem> eligiblePackagesFor(FinancingFacilityItem? facility) {
    return packages
        .where(
          (p) =>
              p.isActive &&
              (p.facilityId == null ||
                  p.facilityId!.isEmpty ||
                  (facility != null && p.facilityId == facility.id)),
        )
        .toList();
  }

  List<ApplicableOfferItem> eligibleOffersFor(
    FinancingFacilityItem? facility,
    String currency,
  ) {
    return applicableOffers
        .where(
          (o) =>
              o.currency.toUpperCase() == currency.toUpperCase() &&
              (o.facilityId == null ||
                  o.facilityId!.isEmpty ||
                  (facility != null && o.facilityId == facility.id)),
        )
        .toList();
  }
}

class FinancingBreakdown {
  final String currency;
  final double standardCharge;
  final double facilityAdjustedCharge;
  final double offerDiscountAmount;
  final double discountedTreatmentCost;
  final double downPaymentPercent;
  final double downPaymentAmount;
  final double financedPrincipal;
  final double processingFee;
  final double apr;
  final int tenureMonths;
  final double estimatedMonthlyInstallment;
  final double totalFinancingInterest;
  final double totalRepayment;
  final double totalPatientPayable;

  const FinancingBreakdown({
    required this.currency,
    required this.standardCharge,
    required this.facilityAdjustedCharge,
    required this.offerDiscountAmount,
    required this.discountedTreatmentCost,
    required this.downPaymentPercent,
    required this.downPaymentAmount,
    required this.financedPrincipal,
    required this.processingFee,
    required this.apr,
    required this.tenureMonths,
    required this.estimatedMonthlyInstallment,
    required this.totalFinancingInterest,
    required this.totalRepayment,
    required this.totalPatientPayable,
  });

  factory FinancingBreakdown.fromJson(Map<String, dynamic> json) {
    return FinancingBreakdown(
      currency: json['currency']?.toString() ?? 'USD',
      standardCharge: (json['standardCharge'] as num?)?.toDouble() ?? 0.0,
      facilityAdjustedCharge:
          (json['facilityAdjustedCharge'] as num?)?.toDouble() ?? 0.0,
      offerDiscountAmount:
          (json['offerDiscountAmount'] as num?)?.toDouble() ?? 0.0,
      discountedTreatmentCost:
          (json['discountedTreatmentCost'] as num?)?.toDouble() ?? 0.0,
      downPaymentPercent:
          (json['downPaymentPercent'] as num?)?.toDouble() ?? 0.0,
      downPaymentAmount: (json['downPaymentAmount'] as num?)?.toDouble() ?? 0.0,
      financedPrincipal: (json['financedPrincipal'] as num?)?.toDouble() ?? 0.0,
      processingFee: (json['processingFee'] as num?)?.toDouble() ?? 0.0,
      apr: (json['apr'] as num?)?.toDouble() ?? 0.0,
      tenureMonths: (json['tenureMonths'] as num?)?.toInt() ?? 0,
      estimatedMonthlyInstallment:
          (json['estimatedMonthlyInstallment'] as num?)?.toDouble() ?? 0.0,
      totalFinancingInterest:
          (json['totalFinancingInterest'] as num?)?.toDouble() ?? 0.0,
      totalRepayment: (json['totalRepayment'] as num?)?.toDouble() ?? 0.0,
      totalPatientPayable:
          (json['totalPatientPayable'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class FinancingCalculationResult {
  final String termsType;
  final String disclaimer;
  final String procedureCode;
  final String procedureName;
  final String procedureCategory;
  final String facilityId;
  final String facilityName;
  final bool isOverrideApplied;
  final String packageId;
  final String packageCode;
  final String packageName;
  final String financingProvider;
  final String? offerId;
  final String? offerNumber;
  final FinancingBreakdown breakdown;

  const FinancingCalculationResult({
    required this.termsType,
    required this.disclaimer,
    required this.procedureCode,
    required this.procedureName,
    required this.procedureCategory,
    required this.facilityId,
    required this.facilityName,
    required this.isOverrideApplied,
    required this.packageId,
    required this.packageCode,
    required this.packageName,
    required this.financingProvider,
    this.offerId,
    this.offerNumber,
    required this.breakdown,
  });

  factory FinancingCalculationResult.fromJson(Map<String, dynamic> json) {
    final proc = (json['procedure'] as Map?)?.cast<String, dynamic>() ?? {};
    final fac = (json['facility'] as Map?)?.cast<String, dynamic>() ?? {};
    final pkg = (json['package'] as Map?)?.cast<String, dynamic>() ?? {};
    final offer = (json['offer'] as Map?)?.cast<String, dynamic>();
    final bd = (json['breakdown'] as Map?)?.cast<String, dynamic>() ?? {};

    return FinancingCalculationResult(
      termsType: json['termsType']?.toString() ?? 'ESTIMATED',
      disclaimer: json['disclaimer']?.toString() ?? '',
      procedureCode: proc['code']?.toString() ?? '',
      procedureName: proc['name']?.toString() ?? '',
      procedureCategory: proc['category']?.toString() ?? '',
      facilityId: fac['id']?.toString() ?? '',
      facilityName: fac['name']?.toString() ?? '',
      isOverrideApplied: fac['isOverrideApplied'] == true,
      packageId: pkg['id']?.toString() ?? '',
      packageCode: pkg['code']?.toString() ?? '',
      packageName: pkg['name']?.toString() ?? '',
      financingProvider: pkg['provider']?.toString() ?? '',
      offerId: offer?['id']?.toString(),
      offerNumber: offer?['offerNumber']?.toString(),
      breakdown: FinancingBreakdown.fromJson(bd),
    );
  }
}

class FinancingAgreementSnapshot {
  final String id;
  final String confirmationReference;
  final String patientName;
  final String procedureCode;
  final String procedureName;
  final String procedureCategory;
  final String facilityId;
  final String facilityName;
  final String packageId;
  final String packageCode;
  final String packageName;
  final String financingProvider;
  final String? offerNumber;
  final double offerDiscountAmount;
  final String currency;
  final double standardCharge;
  final double facilityAdjustedCharge;
  final double discountedTreatmentCost;
  final double apr;
  final double processingFee;
  final double downPaymentPercent;
  final double downPaymentAmount;
  final double financedPrincipal;
  final int tenureMonths;
  final double estimatedMonthlyInstallment;
  final double totalFinancingInterest;
  final double totalRepayment;
  final double totalPatientPayable;
  final String status;
  final String termsSummary;
  final String acceptedAt;

  const FinancingAgreementSnapshot({
    required this.id,
    required this.confirmationReference,
    required this.patientName,
    required this.procedureCode,
    required this.procedureName,
    required this.procedureCategory,
    required this.facilityId,
    required this.facilityName,
    required this.packageId,
    required this.packageCode,
    required this.packageName,
    required this.financingProvider,
    this.offerNumber,
    required this.offerDiscountAmount,
    required this.currency,
    required this.standardCharge,
    required this.facilityAdjustedCharge,
    required this.discountedTreatmentCost,
    required this.apr,
    required this.processingFee,
    required this.downPaymentPercent,
    required this.downPaymentAmount,
    required this.financedPrincipal,
    required this.tenureMonths,
    required this.estimatedMonthlyInstallment,
    required this.totalFinancingInterest,
    required this.totalRepayment,
    required this.totalPatientPayable,
    required this.status,
    required this.termsSummary,
    required this.acceptedAt,
  });

  factory FinancingAgreementSnapshot.fromJson(Map<String, dynamic> json) {
    return FinancingAgreementSnapshot(
      id: json['id']?.toString() ?? '',
      confirmationReference: json['confirmationReference']?.toString() ?? '',
      patientName: json['patientName']?.toString() ?? 'CareID Patient',
      procedureCode: json['procedureCode']?.toString() ?? '',
      procedureName: json['procedureName']?.toString() ?? '',
      procedureCategory: json['procedureCategory']?.toString() ?? '',
      facilityId: json['facilityId']?.toString() ?? '',
      facilityName: json['facilityName']?.toString() ?? '',
      packageId: json['packageId']?.toString() ?? '',
      packageCode: json['packageCode']?.toString() ?? '',
      packageName: json['packageName']?.toString() ?? '',
      financingProvider: json['financingProvider']?.toString() ?? '',
      offerNumber: json['offerNumber']?.toString(),
      offerDiscountAmount:
          (json['offerDiscountAmount'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'USD',
      standardCharge: (json['standardCharge'] as num?)?.toDouble() ?? 0.0,
      facilityAdjustedCharge:
          (json['facilityAdjustedCharge'] as num?)?.toDouble() ?? 0.0,
      discountedTreatmentCost:
          (json['discountedTreatmentCost'] as num?)?.toDouble() ?? 0.0,
      apr: (json['apr'] as num?)?.toDouble() ?? 0.0,
      processingFee: (json['processingFee'] as num?)?.toDouble() ?? 0.0,
      downPaymentPercent:
          (json['downPaymentPercent'] as num?)?.toDouble() ?? 0.0,
      downPaymentAmount: (json['downPaymentAmount'] as num?)?.toDouble() ?? 0.0,
      financedPrincipal: (json['financedPrincipal'] as num?)?.toDouble() ?? 0.0,
      tenureMonths: (json['tenureMonths'] as num?)?.toInt() ?? 0,
      estimatedMonthlyInstallment:
          (json['estimatedMonthlyInstallment'] as num?)?.toDouble() ?? 0.0,
      totalFinancingInterest:
          (json['totalFinancingInterest'] as num?)?.toDouble() ?? 0.0,
      totalRepayment: (json['totalRepayment'] as num?)?.toDouble() ?? 0.0,
      totalPatientPayable:
          (json['totalPatientPayable'] as num?)?.toDouble() ?? 0.0,
      status: json['status']?.toString() ?? 'ACCEPTED_PENDING_REVIEW',
      termsSummary: json['termsSummary']?.toString() ?? '',
      acceptedAt: json['acceptedAt']?.toString() ?? '',
    );
  }
}

class FinancingApiException implements Exception {
  final int statusCode;
  final String message;

  const FinancingApiException({
    required this.statusCode,
    required this.message,
  });

  bool get isConflict => statusCode == 409;

  @override
  String toString() => message;
}

class FinancingOptionItem {
  final String id;
  final String partnerName;
  final String name;
  final String description;
  final double minAmount;
  final double maxAmount;
  final List<int> tenureMonths;
  final double interestRate;
  final double processingFee;
  final List<String> features;

  const FinancingOptionItem({
    required this.id,
    required this.partnerName,
    required this.name,
    required this.description,
    required this.minAmount,
    required this.maxAmount,
    required this.tenureMonths,
    required this.interestRate,
    required this.processingFee,
    required this.features,
  });

  factory FinancingOptionItem.fromJson(Map<String, dynamic> json) {
    final rawTenures = json['tenureMonths'];
    final tenures = rawTenures is List
        ? rawTenures
            .map((e) => e is num ? e.toInt() : int.tryParse(e.toString()) ?? 0)
            .where((e) => e > 0)
            .toList()
        : <int>[6, 12, 24];
    final rawFeatures = json['features'];
    final features = rawFeatures is List
        ? rawFeatures.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    return FinancingOptionItem(
      id: json['id']?.toString() ?? '',
      partnerName: json['partnerName']?.toString() ?? '',
      name: (json['name'] ?? json['planName'])?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      minAmount: (json['minAmount'] as num?)?.toDouble() ?? 0.0,
      maxAmount: (json['maxAmount'] as num?)?.toDouble() ?? 0.0,
      tenureMonths: tenures.isEmpty ? [6, 12, 24] : tenures,
      interestRate: (json['interestRate'] as num?)?.toDouble() ?? 0.0,
      processingFee: (json['processingFee'] as num?)?.toDouble() ?? 0.0,
      features: features,
    );
  }

  bool supportsAmount(double amount) {
    if (amount <= 0) return true;
    if (minAmount > 0 && amount < minAmount) return false;
    if (maxAmount > 0 && amount > maxAmount) return false;
    return true;
  }
}

class FinancingApplicationItem {
  final String id;
  final String applicationNumber;
  final String? treatmentOfferId;
  final String? offerNumber;
  final String optionId;
  final String partnerName;
  final String? treatmentName;
  final double requestedAmount;
  final int tenureMonths;
  final double monthlyEstimatedEmi;
  final String status;
  final String? adminNotes;
  final String? rejectionReason;
  final String? submittedAt;
  final String? reviewedAt;

  const FinancingApplicationItem({
    required this.id,
    required this.applicationNumber,
    this.treatmentOfferId,
    this.offerNumber,
    required this.optionId,
    required this.partnerName,
    this.treatmentName,
    required this.requestedAmount,
    required this.tenureMonths,
    required this.monthlyEstimatedEmi,
    required this.status,
    this.adminNotes,
    this.rejectionReason,
    this.submittedAt,
    this.reviewedAt,
  });

  static String statusLabelFor(String? rawStatus) {
    final normalized = (rawStatus ?? '').trim().toUpperCase();
    if (normalized.isEmpty) return 'Not Applied';
    switch (normalized) {
      case 'PENDING':
        return 'Submitted';
      case 'UNDER_REVIEW':
        return 'Under Review';
      case 'APPROVED':
      case 'DISBURSED':
        return 'Approved';
      case 'REJECTED':
        return 'Rejected';
      default:
        return 'Submitted';
    }
  }

  String get displayStatusLabel => statusLabelFor(status);

  bool get isRejected => status.trim().toUpperCase() == 'REJECTED';

  bool get isActiveOrApproved {
    final s = status.trim().toUpperCase();
    return s == 'PENDING' ||
        s == 'UNDER_REVIEW' ||
        s == 'APPROVED' ||
        s == 'DISBURSED';
  }

  factory FinancingApplicationItem.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse(v?.toString() ?? '') ?? 0.0;
    }

    int toInt(dynamic v) {
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '') ?? 0;
    }

    return FinancingApplicationItem(
      id: json['id']?.toString() ?? '',
      applicationNumber: json['applicationNumber']?.toString() ?? '',
      treatmentOfferId: json['treatmentOfferId']?.toString(),
      offerNumber: json['offerNumber']?.toString(),
      optionId: json['optionId']?.toString() ?? '',
      partnerName: json['partnerName']?.toString() ?? '',
      treatmentName: json['treatmentName']?.toString(),
      requestedAmount: toDouble(json['requestedAmount']),
      tenureMonths: toInt(json['tenureMonths']),
      monthlyEstimatedEmi:
          toDouble(json['monthlyEstimatedEmi'] ?? json['monthlyEmi']),
      status: (json['status']?.toString() ?? 'PENDING').toUpperCase(),
      adminNotes: (json['adminNotes'] ?? json['reviewNotes'])?.toString(),
      rejectionReason: json['rejectionReason']?.toString(),
      submittedAt:
          (json['submittedAt'] ?? json['createdAt'])?.toString(),
      reviewedAt:
          (json['reviewedAt'] ?? json['updatedAt'])?.toString(),
    );
  }
}

class FinancingApiService {
  static final FinancingApiService _instance = FinancingApiService._internal();
  factory FinancingApiService() => _instance;
  static FinancingApiService get instance => _instance;

  FinancingApiService._internal();

  final ApiClient _client = ApiClient.instance;

  dynamic _unwrap(dynamic raw) {
    if (raw is Map<String, dynamic> && raw.containsKey('data')) {
      return raw['data'];
    }
    return raw;
  }

  Future<FinancingCatalogueData> getCatalogue() async {
    final res = await _client.get('/financing/catalogue');
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! Map<String, dynamic>) {
      throw Exception(
        res.errorMessage ?? 'Unable to load procedures and financing packages.',
      );
    }

    final procs = (unwrapped['procedures'] as List? ?? [])
        .whereType<Map>()
        .map((m) => ProcedureCatalogueItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final facs = (unwrapped['facilities'] as List? ?? [])
        .whereType<Map>()
        .map((m) => FinancingFacilityItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final prices = (unwrapped['facilityPrices'] as List? ?? [])
        .whereType<Map>()
        .map((m) => FacilityPriceOverride.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final pkgs = (unwrapped['packages'] as List? ?? [])
        .whereType<Map>()
        .map((m) => FinancingPackageItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final offers = (unwrapped['applicableOffers'] as List? ?? [])
        .whereType<Map>()
        .map((m) => ApplicableOfferItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();

    return FinancingCatalogueData(
      procedures: procs,
      facilities: facs,
      facilityPrices: prices,
      packages: pkgs,
      applicableOffers: offers,
    );
  }

  Future<FinancingCalculationResult> calculatePlan({
    required String procedureCode,
    required String facilityId,
    required String packageId,
    required int tenureMonths,
    String? offerId,
  }) async {
    final res = await _client.post(
      '/financing/calculate',
      body: {
        'procedureCode': procedureCode,
        'facilityId': facilityId,
        'packageId': packageId,
        'tenureMonths': tenureMonths,
        if (offerId != null && offerId.isNotEmpty) 'offerId': offerId,
      },
    );
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! Map<String, dynamic>) {
      throw Exception(res.errorMessage ?? 'Unable to calculate financing plan.');
    }
    return FinancingCalculationResult.fromJson(unwrapped);
  }

  Future<FinancingAgreementSnapshot> acceptAgreement({
    required String procedureCode,
    required String facilityId,
    required String packageId,
    required int tenureMonths,
    String? offerId,
    required String idempotencyKey,
  }) async {
    final res = await _client.post(
      '/financing/agreements',
      body: {
        'procedureCode': procedureCode,
        'facilityId': facilityId,
        'packageId': packageId,
        'tenureMonths': tenureMonths,
        if (offerId != null && offerId.isNotEmpty) 'offerId': offerId,
        'idempotencyKey': idempotencyKey,
        'patientConfirmed': true,
      },
    );
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! Map<String, dynamic>) {
      throw Exception(res.errorMessage ?? 'Unable to accept financing offer.');
    }
    return FinancingAgreementSnapshot.fromJson(unwrapped);
  }

  Future<List<FinancingAgreementSnapshot>> getAgreements() async {
    final res = await _client.get('/financing/agreements');
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! List) {
      throw Exception(
        res.errorMessage ?? 'Unable to load offer and treatment history.',
      );
    }
    return unwrapped
        .whereType<Map>()
        .map(
          (m) => FinancingAgreementSnapshot.fromJson(Map<String, dynamic>.from(m)),
        )
        .toList();
  }

  Future<File> downloadConfirmationPdf({
    required String agreementId,
    required String confirmationReference,
  }) async {
    final res = await _client.downloadBytes(
      '/financing/agreements/$agreementId/confirmation-pdf',
    );
    final bytes = res.data;
    if (!res.isSuccess || bytes == null || bytes.isEmpty) {
      throw Exception(
        res.errorMessage ?? 'Unable to download confirmation pass PDF.',
      );
    }
    final dir = await getApplicationDocumentsDirectory();
    final safeRef = confirmationReference.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final file = File('${dir.path}/careid-financing-$safeRef.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> openPdf(File file) async {
    await OpenFilex.open(file.path);
  }

  Future<void> sharePdf(File file, String confirmationReference) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        text: 'CareID Treatment Financing Confirmation Pass ($confirmationReference)',
      ),
    );
  }

  Future<List<FinancingOptionItem>> getFinancingOptions() async {
    final res = await _client.get('/financing/options');
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! List) {
      throw FinancingApiException(
        statusCode: res.statusCode,
        message: res.errorMessage ?? 'Unable to load financing options.',
      );
    }
    return unwrapped
        .whereType<Map>()
        .map((m) => FinancingOptionItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<FinancingApplicationItem>> getMyFinancingApplications() async {
    final res = await _client.get('/financing/applications');
    dynamic cur = res.data;
    while (cur is Map && cur['data'] != null && cur['data'] != cur) {
      cur = cur['data'];
    }
    if (!res.isSuccess || cur is! List) {
      throw FinancingApiException(
        statusCode: res.statusCode,
        message: res.errorMessage ?? 'Unable to load financing applications.',
      );
    }
    return cur
        .whereType<Map>()
        .map(
          (m) => FinancingApplicationItem.fromJson(Map<String, dynamic>.from(m)),
        )
        .toList();
  }

  Future<FinancingApplicationItem> applyForFinancing({
    required String optionId,
    required double requestedAmount,
    required int tenureMonths,
    String? treatmentOfferId,
    String? facilityId,
    String? treatmentName,
    double? monthlyIncome,
    String? employmentType,
    String? panOrNationalId,
    String? notes,
  }) async {
    final body = <String, dynamic>{
      'optionId': optionId,
      'requestedAmount': requestedAmount,
      'tenureMonths': tenureMonths,
      if (treatmentOfferId != null && treatmentOfferId.trim().isNotEmpty)
        'treatmentOfferId': treatmentOfferId.trim(),
      if (facilityId != null && facilityId.trim().isNotEmpty)
        'facilityId': facilityId.trim(),
      if (treatmentName != null && treatmentName.trim().isNotEmpty)
        'treatmentName': treatmentName.trim(),
      if (monthlyIncome != null) 'monthlyIncome': monthlyIncome,
      if (employmentType != null && employmentType.trim().isNotEmpty)
        'employmentType': employmentType.trim(),
      if (panOrNationalId != null && panOrNationalId.trim().isNotEmpty)
        'panOrNationalId': panOrNationalId.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    };

    final res = await _client.post('/financing/apply', body: body);
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! Map<String, dynamic>) {
      throw FinancingApiException(
        statusCode: res.statusCode,
        message: res.errorMessage ??
            (res.statusCode == 409
                ? 'A financing application has already been submitted for this treatment offer.'
                : 'Unable to submit financing application.'),
      );
    }
    return FinancingApplicationItem.fromJson(unwrapped);
  }
}
