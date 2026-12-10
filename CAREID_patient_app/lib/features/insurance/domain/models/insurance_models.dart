// Domain models for CareID Insurance, Financing & Treatment Offers.

class InsurancePolicy {
  final String id;
  final String? patientProfileId;
  final String? providerId;
  final String? planId;
  final String providerName;
  final String memberName;
  final String policyNumber;
  final String groupNumber;
  final String payerId;
  final String rxBin;
  final String rxPcn;
  final String rxGroup;
  final String planType;
  final String insuranceType;
  final bool? isPrimary;
  final String status;
  final String verificationStatus;
  final String? verifiedBy;
  final String? verifiedAt;
  final String? ocrJobId;
  final String? ocrStatus;
  final String? ocrReviewStatus;
  final String startDate;
  final String effectiveDate;
  final String expiryDate;
  final String? coverageDetails;
  final double? copayAmount;
  final double? deductibleAmount;
  final double? maxLimit;
  final bool preAuthRequired;
  final String? secondaryProvider;
  final String? secondaryPolicyNumber;
  final String? secondaryCoverage;
  final String? attachmentId;
  final String? documentUrl;
  final String? documentName;
  final String? documentMimeType;
  final String? backAttachmentId;
  final String? backDocumentUrl;
  final String? backDocumentName;
  final String? backDocumentMimeType;
  final bool isDeleted;
  final String? qrToken;
  final String? createdAt;
  final String? updatedAt;
  final String deductibleAnnual;
  final double totalBenefitsUsed;
  final double totalBenefitsMax;
  final int inpatientCoveragePercent;
  final int prescriptionCoveragePercent;
  final String emergencyPhone;

  const InsurancePolicy({
    required this.id,
    this.patientProfileId,
    this.providerId,
    this.planId,
    required this.providerName,
    this.memberName = '',
    required this.policyNumber,
    this.groupNumber = '',
    this.payerId = '',
    this.rxBin = '',
    this.rxPcn = '',
    this.rxGroup = '',
    this.planType = '',
    this.insuranceType = '',
    this.isPrimary,
    this.status = '',
    String? verificationStatus,
    bool? isVerified,
    this.verifiedBy,
    this.verifiedAt,
    this.ocrJobId,
    this.ocrStatus,
    this.ocrReviewStatus,
    this.startDate = '',
    this.effectiveDate = '',
    this.expiryDate = '',
    this.coverageDetails,
    this.copayAmount,
    this.deductibleAmount,
    this.maxLimit,
    this.preAuthRequired = false,
    this.secondaryProvider,
    this.secondaryPolicyNumber,
    this.secondaryCoverage,
    this.attachmentId,
    this.documentUrl,
    this.documentName,
    this.documentMimeType,
    this.backAttachmentId,
    this.backDocumentUrl,
    this.backDocumentName,
    this.backDocumentMimeType,
    this.isDeleted = false,
    this.qrToken,
    this.createdAt,
    this.updatedAt,
    this.deductibleAnnual = '',
    this.totalBenefitsUsed = 0.0,
    this.totalBenefitsMax = 0.0,
    this.inpatientCoveragePercent = 0,
    this.prescriptionCoveragePercent = 0,
    this.emergencyPhone = '',
  }) : verificationStatus =
           verificationStatus ??
           ((isVerified == true) ? 'VERIFIED' : 'PENDING');

  /// Strictly derived from backend `verificationStatus`.
  bool get isVerified => verificationStatus.toUpperCase() == 'VERIFIED';

  /// Human-readable Document OCR status derived from backend `ocrStatus`.
  String get ocrStatusLabel {
    switch ((ocrStatus ?? '').trim().toUpperCase()) {
      case 'APPROVED':
      case 'COMPLETED':
      case 'CORRECTED':
        return 'Approved';
      case 'AWAITING_REVIEW':
      case 'REVIEW_REQUIRED':
        return 'Awaiting Review';
      case 'NEEDS_CORRECTION':
        return 'Needs Correction';
      case 'REJECTED':
      case 'FAILED':
        return 'Rejected';
      case 'PROCESSING':
      case 'UPLOADED':
      case 'QUEUED':
        return 'Processing';
      default:
        return hasFrontDocument || hasBackDocument
            ? 'Uploaded'
            : 'Not Uploaded';
    }
  }

  /// Human-readable Insurance Policy Verification status from backend.
  String get policyVerificationLabel {
    switch (verificationStatus.trim().toUpperCase()) {
      case 'VERIFIED':
        return 'Verified';
      case 'REJECTED':
        return 'Rejected';
      default:
        return 'Pending';
    }
  }

  /// True only when explicitly designated primary (`isPrimary == true`).
  bool get isDesignatedPrimary => isPrimary == true;

  bool get hasFrontDocument =>
      (attachmentId != null && attachmentId!.trim().isNotEmpty) ||
      (documentUrl != null && documentUrl!.trim().isNotEmpty);

  bool get hasBackDocument =>
      (backAttachmentId != null && backAttachmentId!.trim().isNotEmpty) ||
      (backDocumentUrl != null && backDocumentUrl!.trim().isNotEmpty);

  /// Returns a rune-safe privacy-masked representation of [policyNumber].
  static String maskPolicyNumberValue(String policyNumber) {
    final trimmed = policyNumber.trim();
    if (trimmed.isEmpty) return '';
    final runes = trimmed.runes.toList();
    if (runes.length <= 4) return '••••';
    return '•••• ${String.fromCharCodes(runes.sublist(runes.length - 4))}';
  }

  /// Returns a privacy-masked representation without mutating [policyNumber].
  String get maskedPolicyNumber => maskPolicyNumberValue(policyNumber);

  static double? _toDoubleOrNull(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim());
  }

  static int _toIntOrZero(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim()) ?? 0;
  }

  static bool? _toBoolOrNull(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    final norm = value.toString().trim().toLowerCase();
    if (norm == 'true') return true;
    if (norm == 'false') return false;
    return null;
  }

  static String? _nonEmptyStringOrNull(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  static String _formatCurrency(double value) {
    return value == value.roundToDouble()
        ? '\$${value.toStringAsFixed(2)}'
        : '\$${value.toStringAsFixed(2)}';
  }

  factory InsurancePolicy.fromJson(Map<String, dynamic> json) {
    final deductibleAmt = _toDoubleOrNull(json['deductibleAmount']);
    final maxLim = _toDoubleOrNull(json['maxLimit']);
    final copayAmt = _toDoubleOrNull(json['copayAmount']);
    final totalMax = _toDoubleOrNull(json['totalBenefitsMax']) ?? maxLim ?? 0.0;
    final totalUsed =
        _toDoubleOrNull(json['totalBenefitsUsed'] ?? json['benefitsUsed']) ??
        0.0;
    final start = json['startDate']?.toString() ?? '';
    final effective = json['effectiveDate']?.toString() ?? start;
    final coverage = _nonEmptyStringOrNull(json['coverageDetails']);
    final groupNo =
        json['groupNumber']?.toString() ?? json['groupNo']?.toString() ?? '';
    final rawVerificationStatus =
        _nonEmptyStringOrNull(json['verificationStatus']) ?? 'PENDING';
    final explicitDeductibleAnnual =
        _nonEmptyStringOrNull(json['deductibleAnnual']) ??
        _nonEmptyStringOrNull(json['deductible']);

    return InsurancePolicy(
      id: json['id']?.toString() ?? '',
      patientProfileId: _nonEmptyStringOrNull(json['patientProfileId']),
      providerId: _nonEmptyStringOrNull(json['providerId']),
      planId: _nonEmptyStringOrNull(json['planId']),
      providerName:
          json['providerName']?.toString() ??
          json['provider']?.toString() ??
          '',
      memberName: json['memberName']?.toString() ?? '',
      policyNumber:
          json['policyNumber']?.toString() ??
          json['policyNo']?.toString() ??
          json['cardNumber']?.toString() ??
          '',
      groupNumber: groupNo,
      payerId: json['payerId']?.toString() ?? '',
      rxBin: json['rxBin']?.toString() ?? '',
      rxPcn: json['rxPcn']?.toString() ?? '',
      rxGroup: json['rxGroup']?.toString() ?? groupNo,
      planType: json['planType']?.toString() ?? coverage ?? '',
      insuranceType: json['insuranceType']?.toString() ?? '',
      isPrimary: _toBoolOrNull(json['isPrimary']),
      status: json['status']?.toString() ?? '',
      verificationStatus: rawVerificationStatus,
      verifiedBy: _nonEmptyStringOrNull(json['verifiedBy']),
      verifiedAt: _nonEmptyStringOrNull(json['verifiedAt']),
      ocrJobId: _nonEmptyStringOrNull(json['ocrJobId']),
      ocrStatus: _nonEmptyStringOrNull(json['ocrStatus']),
      ocrReviewStatus: _nonEmptyStringOrNull(json['ocrReviewStatus']),
      startDate: start,
      effectiveDate: effective,
      expiryDate: json['expiryDate']?.toString() ?? '',
      coverageDetails: coverage,
      copayAmount: copayAmt,
      deductibleAmount: deductibleAmt,
      maxLimit: maxLim,
      preAuthRequired: json['preAuthRequired'] == true,
      secondaryProvider: _nonEmptyStringOrNull(json['secondaryProvider']),
      secondaryPolicyNumber: _nonEmptyStringOrNull(
        json['secondaryPolicyNumber'],
      ),
      secondaryCoverage: _nonEmptyStringOrNull(json['secondaryCoverage']),
      attachmentId: _nonEmptyStringOrNull(json['attachmentId']),
      documentUrl: _nonEmptyStringOrNull(json['documentUrl']),
      documentName: _nonEmptyStringOrNull(json['documentName']),
      documentMimeType: _nonEmptyStringOrNull(json['documentMimeType']),
      backAttachmentId: _nonEmptyStringOrNull(json['backAttachmentId']),
      backDocumentUrl: _nonEmptyStringOrNull(json['backDocumentUrl']),
      backDocumentName: _nonEmptyStringOrNull(json['backDocumentName']),
      backDocumentMimeType: _nonEmptyStringOrNull(json['backDocumentMimeType']),
      isDeleted: json['isDeleted'] == true,
      qrToken: _nonEmptyStringOrNull(json['qrToken']),
      createdAt: _nonEmptyStringOrNull(json['createdAt']),
      updatedAt: _nonEmptyStringOrNull(json['updatedAt']),
      deductibleAnnual:
          explicitDeductibleAnnual ??
          (deductibleAmt != null
              ? '${_formatCurrency(deductibleAmt)} / Year'
              : ''),
      totalBenefitsUsed: totalUsed,
      totalBenefitsMax: totalMax,
      inpatientCoveragePercent: _toIntOrZero(json['inpatientCoveragePercent']),
      prescriptionCoveragePercent: _toIntOrZero(
        json['prescriptionCoveragePercent'],
      ),
      emergencyPhone: json['emergencyPhone']?.toString() ?? '',
    );
  }

  /// Builds a whitelisted M0 `CreateFullPolicyDto` request body.
  Map<String, dynamic> toCreatePayload() {
    final payload = <String, dynamic>{
      'providerName': providerName.trim(),
      'policyNumber': policyNumber.trim(),
    };

    void putIfNonEmpty(String key, String? value) {
      if (value != null && value.trim().isNotEmpty) {
        payload[key] = value.trim();
      }
    }

    putIfNonEmpty('providerId', providerId);
    putIfNonEmpty('planId', planId);
    putIfNonEmpty('memberName', memberName);
    putIfNonEmpty('groupNumber', groupNumber);
    putIfNonEmpty('insuranceType', insuranceType);
    if (isPrimary != null) {
      payload['isPrimary'] = isPrimary;
    }
    putIfNonEmpty('status', status);
    final effectiveStart = startDate.trim().isNotEmpty
        ? startDate
        : effectiveDate;
    putIfNonEmpty('startDate', effectiveStart);
    putIfNonEmpty('expiryDate', expiryDate);
    putIfNonEmpty('coverageDetails', coverageDetails);
    if (copayAmount != null) payload['copayAmount'] = copayAmount;
    if (deductibleAmount != null) {
      payload['deductibleAmount'] = deductibleAmount;
    }
    if (maxLimit != null) payload['maxLimit'] = maxLimit;
    if (preAuthRequired) payload['preAuthRequired'] = true;
    putIfNonEmpty('secondaryProvider', secondaryProvider);
    putIfNonEmpty('secondaryPolicyNumber', secondaryPolicyNumber);
    putIfNonEmpty('secondaryCoverage', secondaryCoverage);
    putIfNonEmpty('attachmentId', attachmentId);
    putIfNonEmpty('documentUrl', documentUrl);
    putIfNonEmpty('documentName', documentName);
    putIfNonEmpty('documentMimeType', documentMimeType);
    putIfNonEmpty('backAttachmentId', backAttachmentId);
    putIfNonEmpty('backDocumentUrl', backDocumentUrl);
    putIfNonEmpty('backDocumentName', backDocumentName);
    putIfNonEmpty('backDocumentMimeType', backDocumentMimeType);

    return payload;
  }

  /// Whitelist of nullable/clearable M0 `UpdateInsurancePolicyDto` keys.
  /// Non-nullable required/enum/boolean fields (`providerName`, `policyNumber`,
  /// `status`, `preAuthRequired`, `beneficiaries`) and unwhitelisted keys are
  /// never emitted as `null`.
  static const Set<String> clearableUpdateFields = {
    'providerId',
    'planId',
    'memberName',
    'groupNumber',
    'insuranceType',
    'isPrimary',
    'attachmentId',
    'documentUrl',
    'documentName',
    'documentMimeType',
    'backAttachmentId',
    'backDocumentUrl',
    'backDocumentName',
    'backDocumentMimeType',
    'coverageDetails',
    'startDate',
    'expiryDate',
    'copayAmount',
    'deductibleAmount',
    'maxLimit',
    'secondaryProvider',
    'secondaryPolicyNumber',
    'secondaryCoverage',
  };

  /// Builds a whitelisted M0 `UpdateInsurancePolicyDto` request body.
  /// Any whitelisted nullable field key listed in [clearFields] is explicitly
  /// sent as `null`.
  Map<String, dynamic> toUpdatePayload({
    Set<String> clearFields = const {},
    bool includePreAuthRequired = true,
  }) {
    final payload = toCreatePayload();
    if (includePreAuthRequired) {
      payload['preAuthRequired'] = preAuthRequired;
    }
    for (final rawField in clearFields) {
      final field = rawField.trim();
      if (clearableUpdateFields.contains(field)) {
        payload[field] = null;
      }
    }
    return payload;
  }

  InsurancePolicy copyWith({
    String? id,
    String? patientProfileId,
    String? providerId,
    String? planId,
    String? providerName,
    String? memberName,
    String? policyNumber,
    String? groupNumber,
    String? payerId,
    String? rxBin,
    String? rxPcn,
    String? rxGroup,
    String? planType,
    String? insuranceType,
    bool? isPrimary,
    bool clearIsPrimary = false,
    String? status,
    String? verificationStatus,
    bool? isVerified,
    String? verifiedBy,
    String? verifiedAt,
    String? startDate,
    String? effectiveDate,
    String? expiryDate,
    String? coverageDetails,
    double? copayAmount,
    double? deductibleAmount,
    double? maxLimit,
    bool? preAuthRequired,
    String? secondaryProvider,
    String? secondaryPolicyNumber,
    String? secondaryCoverage,
    String? attachmentId,
    String? documentUrl,
    String? documentName,
    String? documentMimeType,
    String? backAttachmentId,
    String? backDocumentUrl,
    String? backDocumentName,
    String? backDocumentMimeType,
    bool? isDeleted,
    String? qrToken,
    String? createdAt,
    String? updatedAt,
    String? deductibleAnnual,
    double? totalBenefitsUsed,
    double? totalBenefitsMax,
    int? inpatientCoveragePercent,
    int? prescriptionCoveragePercent,
    String? emergencyPhone,
  }) {
    final resolvedVerificationStatus =
        verificationStatus ??
        (isVerified != null
            ? (isVerified ? 'VERIFIED' : 'PENDING')
            : this.verificationStatus);
    return InsurancePolicy(
      id: id ?? this.id,
      patientProfileId: patientProfileId ?? this.patientProfileId,
      providerId: providerId ?? this.providerId,
      planId: planId ?? this.planId,
      providerName: providerName ?? this.providerName,
      memberName: memberName ?? this.memberName,
      policyNumber: policyNumber ?? this.policyNumber,
      groupNumber: groupNumber ?? this.groupNumber,
      payerId: payerId ?? this.payerId,
      rxBin: rxBin ?? this.rxBin,
      rxPcn: rxPcn ?? this.rxPcn,
      rxGroup: rxGroup ?? this.rxGroup,
      planType: planType ?? this.planType,
      insuranceType: insuranceType ?? this.insuranceType,
      isPrimary: clearIsPrimary ? null : (isPrimary ?? this.isPrimary),
      status: status ?? this.status,
      verificationStatus: resolvedVerificationStatus,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      startDate: startDate ?? this.startDate,
      effectiveDate: effectiveDate ?? this.effectiveDate,
      expiryDate: expiryDate ?? this.expiryDate,
      coverageDetails: coverageDetails ?? this.coverageDetails,
      copayAmount: copayAmount ?? this.copayAmount,
      deductibleAmount: deductibleAmount ?? this.deductibleAmount,
      maxLimit: maxLimit ?? this.maxLimit,
      preAuthRequired: preAuthRequired ?? this.preAuthRequired,
      secondaryProvider: secondaryProvider ?? this.secondaryProvider,
      secondaryPolicyNumber:
          secondaryPolicyNumber ?? this.secondaryPolicyNumber,
      secondaryCoverage: secondaryCoverage ?? this.secondaryCoverage,
      attachmentId: attachmentId ?? this.attachmentId,
      documentUrl: documentUrl ?? this.documentUrl,
      documentName: documentName ?? this.documentName,
      documentMimeType: documentMimeType ?? this.documentMimeType,
      backAttachmentId: backAttachmentId ?? this.backAttachmentId,
      backDocumentUrl: backDocumentUrl ?? this.backDocumentUrl,
      backDocumentName: backDocumentName ?? this.backDocumentName,
      backDocumentMimeType: backDocumentMimeType ?? this.backDocumentMimeType,
      isDeleted: isDeleted ?? this.isDeleted,
      qrToken: qrToken ?? this.qrToken,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deductibleAnnual: deductibleAnnual ?? this.deductibleAnnual,
      totalBenefitsUsed: totalBenefitsUsed ?? this.totalBenefitsUsed,
      totalBenefitsMax: totalBenefitsMax ?? this.totalBenefitsMax,
      inpatientCoveragePercent:
          inpatientCoveragePercent ?? this.inpatientCoveragePercent,
      prescriptionCoveragePercent:
          prescriptionCoveragePercent ?? this.prescriptionCoveragePercent,
      emergencyPhone: emergencyPhone ?? this.emergencyPhone,
    );
  }
}

class InsuranceActivityItem {
  final String id;
  final String title;
  final String description;
  final String timestamp;
  final String type; // 'verified', 'claim', 'updated'

  const InsuranceActivityItem({
    this.id = '',
    this.title = '',
    this.description = '',
    this.timestamp = '',
    this.type = '',
  });
}

class TreatmentOfferItem {
  final String id;
  final String category;
  final String providerName;
  final String title;
  final String subtitle;
  final String doctorAttribution;
  final String doctorAvatar;
  final double amount;
  final double originalAmount;
  final String discountBadge;
  final String status; // 'Pending', 'Accepted', 'Declined'
  final String validUntil;
  final String? monthlyInstallment;
  final String referenceCode;

  const TreatmentOfferItem({
    required this.id,
    this.category = 'Dental Plan',
    required this.providerName,
    required this.title,
    required this.subtitle,
    this.doctorAttribution = 'City Dental Care • Dr. Julian Vance, DDS',
    this.doctorAvatar = '',
    required this.amount,
    this.originalAmount = 1850.0,
    required this.discountBadge,
    this.status = 'Pending',
    this.validUntil = 'Nov 30, 2023',
    this.monthlyInstallment,
    this.referenceCode = '#TX-88410',
  });
}

class CashDiscountOption {
  final String id;
  final String title;
  final String description;
  final double standardRate;
  final double finalPrice;
  final double savingsAmount;
  final int discountPercent;
  final List<String> acceptedChannels;
  final bool isFeatured;

  const CashDiscountOption({
    required this.id,
    required this.title,
    required this.description,
    required this.standardRate,
    required this.finalPrice,
    required this.savingsAmount,
    required this.discountPercent,
    required this.acceptedChannels,
    this.isFeatured = false,
  });
}

class FinancingPlan {
  final String id;
  final String planName;
  final double monthlyAmount;
  final int termMonths;
  final double apr;
  final double totalFinanced;
  final double downPayment;
  final String treatmentTitle;
  final String clinicName;

  const FinancingPlan({
    required this.id,
    this.planName = '0% APR Interest-Free',
    required this.monthlyAmount,
    this.termMonths = 12,
    this.apr = 0.0,
    required this.totalFinanced,
    this.downPayment = 0.0,
    this.treatmentTitle = 'Dental Implant & Crown',
    this.clinicName = 'City Dental Care • Dr. A. Morgan',
  });
}

class PartnerHospital {
  final String id;
  final String name;
  final String subtitle;
  final String distance;
  final String imageAsset;

  const PartnerHospital({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.distance,
    required this.imageAsset,
  });
}

class HistoricalOfferItem {
  final String id;
  final String title;
  final String clinic;
  final String category; // 'dental', 'vision', 'therapy'
  final String status; // 'Accepted', 'Declined', 'Completed', 'Expired'
  final String date;
  final String referenceCode;
  final double amount;
  final double? savedAmount;
  final double? originalAmount;
  final String? badgeText;
  final String amountLabel;

  const HistoricalOfferItem({
    required this.id,
    required this.title,
    required this.clinic,
    required this.category,
    required this.status,
    required this.date,
    required this.referenceCode,
    required this.amount,
    this.savedAmount,
    this.originalAmount,
    this.badgeText,
    this.amountLabel = 'Total Amount',
  });
}
