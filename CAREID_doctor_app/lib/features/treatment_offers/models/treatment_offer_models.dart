class TreatmentOfferProcedure {
  final String? id;
  final String procedureCode;
  final String procedureName;
  final String category;
  final int quantity;
  final double unitCost;
  final double totalCost;
  final bool isOptional;
  final String? clinicalJustification;

  const TreatmentOfferProcedure({
    this.id,
    required this.procedureCode,
    required this.procedureName,
    this.category = 'SURGICAL',
    this.quantity = 1,
    required this.unitCost,
    double? totalCost,
    this.isOptional = false,
    this.clinicalJustification,
  }) : totalCost = totalCost ?? (unitCost * quantity);

  factory TreatmentOfferProcedure.fromJson(Map<String, dynamic> json) {
    final qty = _toInt(json['quantity'], fallback: 1);
    final unit = _toDouble(json['unitCost']);
    return TreatmentOfferProcedure(
      id: json['id']?.toString(),
      procedureCode: json['procedureCode']?.toString() ?? '',
      procedureName: json['procedureName']?.toString() ?? '',
      category: json['category']?.toString() ?? 'SURGICAL',
      quantity: qty,
      unitCost: unit,
      totalCost: json['totalCost'] != null ? _toDouble(json['totalCost']) : unit * qty,
      isOptional: json['isOptional'] == true,
      clinicalJustification: json['clinicalJustification']?.toString(),
    );
  }

  Map<String, dynamic> toPayload() {
    return {
      'procedureCode': procedureCode,
      'procedureName': procedureName,
      'category': category,
      'quantity': quantity,
      'unitCost': unitCost,
      'isOptional': isOptional,
      if (clinicalJustification != null && clinicalJustification!.isNotEmpty)
        'clinicalJustification': clinicalJustification,
    };
  }
}

class TreatmentOfferHistoryItem {
  final String id;
  final String? previousStatus;
  final String newStatus;
  final String action;
  final String performedBy;
  final String? performerRole;
  final String? notes;
  final String createdAt;

  const TreatmentOfferHistoryItem({
    required this.id,
    this.previousStatus,
    required this.newStatus,
    required this.action,
    required this.performedBy,
    this.performerRole,
    this.notes,
    required this.createdAt,
  });

  factory TreatmentOfferHistoryItem.fromJson(Map<String, dynamic> json) {
    return TreatmentOfferHistoryItem(
      id: json['id']?.toString() ?? '',
      previousStatus: json['previousStatus']?.toString(),
      newStatus: json['newStatus']?.toString() ?? '',
      action: json['action']?.toString() ?? '',
      performedBy: json['performedBy']?.toString() ?? '',
      performerRole: json['performerRole']?.toString(),
      notes: json['notes']?.toString(),
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}

class TreatmentOfferModel {
  final String id;
  final String offerNumber;
  final String doctorProfileId;
  final String? doctorName;
  final String patientProfileId;
  final String? patientName;
  final String facilityId;
  final String? facilityName;
  final String? encounterId;
  final String? procedureCode;
  final String? procedureName;
  final String? procedureCategory;
  final String clinicalIndication;
  final String? clinicalNotes;
  final String? termsAndConditions;
  final double grossEstimate;
  final double discountAmount;
  final double? discountPercent;
  final double netPayable;
  final String currency;
  final bool financingEligible;
  final int? recommendedTenureMonths;
  final String status;
  final String validUntil;
  final String? dispatchedAt;
  final String? patientViewedAt;
  final String? patientRespondedAt;
  final String? cancellationReason;
  final String? patientResponseNotes;
  final int version;
  final String createdAt;
  final String updatedAt;
  final List<TreatmentOfferProcedure> procedures;
  final List<TreatmentOfferHistoryItem> history;

  const TreatmentOfferModel({
    required this.id,
    required this.offerNumber,
    required this.doctorProfileId,
    this.doctorName,
    required this.patientProfileId,
    this.patientName,
    required this.facilityId,
    this.facilityName,
    this.encounterId,
    this.procedureCode,
    this.procedureName,
    this.procedureCategory,
    required this.clinicalIndication,
    this.clinicalNotes,
    this.termsAndConditions,
    required this.grossEstimate,
    required this.discountAmount,
    this.discountPercent,
    required this.netPayable,
    this.currency = 'USD',
    this.financingEligible = false,
    this.recommendedTenureMonths,
    required this.status,
    required this.validUntil,
    this.dispatchedAt,
    this.patientViewedAt,
    this.patientRespondedAt,
    this.cancellationReason,
    this.patientResponseNotes,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.procedures = const [],
    this.history = const [],
  });

  bool get isDraft => status.toUpperCase() == 'DRAFT';
  bool get isAccepted =>
      status.toUpperCase() == 'RATIFIED_ACCEPTED' || status.toUpperCase() == 'ACCEPTED';
  bool get isCancelled => status.toUpperCase() == 'CANCELLED';
  bool get isDeclined => status.toUpperCase() == 'DECLINED';
  bool get isExpired => status.toUpperCase() == 'EXPIRED';
  bool get isAcceptedAndValid => isAccepted && !isExpired;

  String get displayProcedureName {
    if (procedureName != null && procedureName!.isNotEmpty) return procedureName!;
    if (procedures.isNotEmpty) return procedures.first.procedureName;
    return 'Treatment Proposal';
  }

  String get displayProcedureCode {
    if (procedureCode != null && procedureCode!.isNotEmpty) return procedureCode!;
    if (procedures.isNotEmpty) return procedures.first.procedureCode;
    return '';
  }

  factory TreatmentOfferModel.fromJson(Map<String, dynamic> json) {
    final rawProcs = json['procedures'];
    final procs = rawProcs is List
        ? rawProcs
            .whereType<Map<String, dynamic>>()
            .map(TreatmentOfferProcedure.fromJson)
            .toList()
        : <TreatmentOfferProcedure>[];

    final rawHist = json['history'];
    final hist = rawHist is List
        ? rawHist
            .whereType<Map<String, dynamic>>()
            .map(TreatmentOfferHistoryItem.fromJson)
            .toList()
        : <TreatmentOfferHistoryItem>[];

    final gross = _toDouble(json['grossEstimate']);
    final disc = _toDouble(json['discountAmount']);
    final net = json['netPayable'] != null
        ? _toDouble(json['netPayable'])
        : (gross - disc).clamp(0.0, double.infinity);

    return TreatmentOfferModel(
      id: json['id']?.toString() ?? '',
      offerNumber: json['offerNumber']?.toString() ?? '',
      doctorProfileId: json['doctorProfileId']?.toString() ?? '',
      doctorName: json['doctorName']?.toString(),
      patientProfileId: json['patientProfileId']?.toString() ?? '',
      patientName: json['patientName']?.toString(),
      facilityId: json['facilityId']?.toString() ?? '',
      facilityName: json['facilityName']?.toString(),
      encounterId: json['encounterId']?.toString(),
      procedureCode: json['procedureCode']?.toString() ??
          (procs.isNotEmpty ? procs.first.procedureCode : null),
      procedureName: json['procedureName']?.toString() ??
          (procs.isNotEmpty ? procs.first.procedureName : null),
      procedureCategory: json['procedureCategory']?.toString() ??
          (procs.isNotEmpty ? procs.first.category : null),
      clinicalIndication: json['clinicalIndication']?.toString() ?? '',
      clinicalNotes: json['clinicalNotes']?.toString(),
      termsAndConditions: json['termsAndConditions']?.toString(),
      grossEstimate: gross,
      discountAmount: disc,
      discountPercent:
          json['discountPercent'] != null ? _toDouble(json['discountPercent']) : null,
      netPayable: net,
      currency: json['currency']?.toString() ?? 'USD',
      financingEligible: json['financingEligible'] == true,
      recommendedTenureMonths: json['recommendedTenureMonths'] != null
          ? _toInt(json['recommendedTenureMonths'])
          : null,
      status: json['status']?.toString() ?? 'DRAFT',
      validUntil: json['validUntil']?.toString() ?? '',
      dispatchedAt: json['dispatchedAt']?.toString(),
      patientViewedAt: json['patientViewedAt']?.toString(),
      patientRespondedAt: json['patientRespondedAt']?.toString(),
      cancellationReason: json['cancellationReason']?.toString(),
      patientResponseNotes: json['patientResponseNotes']?.toString(),
      version: _toInt(json['version'], fallback: 1),
      createdAt: json['createdAt']?.toString() ?? '',
      updatedAt: json['updatedAt']?.toString() ?? '',
      procedures: procs,
      history: hist,
    );
  }
}

class FacilityPricingRules {
  final String facilityId;
  final String facilityName;
  final String currency;
  final double standardDoctorDiscountThresholdPercent;
  final double supervisorApprovalRequiredThresholdPercent;
  final double maxDiscountCeilingPercent;
  final bool allowDoctorDiscretion;

  const FacilityPricingRules({
    required this.facilityId,
    this.facilityName = '',
    this.currency = 'USD',
    this.standardDoctorDiscountThresholdPercent = 15,
    this.supervisorApprovalRequiredThresholdPercent = 15,
    this.maxDiscountCeilingPercent = 30,
    this.allowDoctorDiscretion = true,
  });

  factory FacilityPricingRules.fromJson(Map<String, dynamic> json) {
    final rules = json['rules'] is Map<String, dynamic>
        ? json['rules'] as Map<String, dynamic>
        : json;
    return FacilityPricingRules(
      facilityId: json['facilityId']?.toString() ?? '',
      facilityName: json['facilityName']?.toString() ?? '',
      currency: json['currency']?.toString() ?? 'USD',
      standardDoctorDiscountThresholdPercent: _toDouble(
        rules['standardDoctorDiscountThresholdPercent'] ??
            rules['maxDiscountWithoutApproval'],
        fallback: 15,
      ),
      supervisorApprovalRequiredThresholdPercent: _toDouble(
        rules['supervisorApprovalRequiredThresholdPercent'],
        fallback: 15,
      ),
      maxDiscountCeilingPercent: _toDouble(
        rules['maxDiscountCeilingPercent'],
        fallback: 30,
      ),
      allowDoctorDiscretion: rules['allowDoctorDiscretion'] != false,
    );
  }
}

class ChargemasterPrice {
  final String procedureCode;
  final double price;
  final String currency;
  final bool isOverride;

  const ChargemasterPrice({
    required this.procedureCode,
    required this.price,
    this.currency = 'USD',
    this.isOverride = false,
  });

  factory ChargemasterPrice.fromJson(Map<String, dynamic> json) {
    return ChargemasterPrice(
      procedureCode: json['procedureCode']?.toString() ?? json['code']?.toString() ?? '',
      price: _toDouble(json['price'] ?? json['unitCost'] ?? json['standardCharge']),
      currency: json['currency']?.toString() ?? 'USD',
      isOverride: json['isOverride'] == true || json['hasFacilityOverride'] == true,
    );
  }
}

class FinancingOptionModel {
  final String id;
  final String partnerName;
  final String name;
  final List<int> tenureMonths;
  final double interestRate;
  final double minDownPaymentPercent;
  final double processingFee;
  final String creditTier;
  final double? maxApprovedAmount;
  final bool isActive;

  const FinancingOptionModel({
    required this.id,
    required this.partnerName,
    required this.name,
    this.tenureMonths = const [6, 12, 18, 24],
    this.interestRate = 0,
    this.minDownPaymentPercent = 0,
    this.processingFee = 0,
    this.creditTier = 'STANDARD',
    this.maxApprovedAmount,
    this.isActive = true,
  });

  factory FinancingOptionModel.fromJson(Map<String, dynamic> json) {
    final rawTenures = json['tenureMonths'] ?? json['supportedTenures'] ?? json['tenures'];
    final tenures = rawTenures is List
        ? rawTenures.map((e) => _toInt(e)).where((e) => e > 0).toList()
        : <int>[if (json['termMonths'] != null) _toInt(json['termMonths'], fallback: 12)];
    if (tenures.isEmpty) {
      tenures.addAll([6, 12, 18, 24]);
    }
    final partner = json['partnerName']?.toString() ??
        json['providerName']?.toString() ??
        json['name']?.toString() ??
        'Healthcare Financing';
    final label = json['name']?.toString() ??
        json['packageName']?.toString() ??
        partner;

    return FinancingOptionModel(
      id: json['id']?.toString() ?? partner.toLowerCase().replaceAll(' ', '-'),
      partnerName: partner,
      name: label,
      tenureMonths: tenures,
      interestRate: _toDouble(json['interestRate'] ?? json['apr']),
      minDownPaymentPercent: _toDouble(json['minDownPaymentPercent'] ?? json['downPaymentPercent']),
      processingFee: _toDouble(json['processingFee']),
      creditTier: json['creditTier']?.toString() ?? 'TIER_1',
      maxApprovedAmount: json['maxApprovedAmount'] != null
          ? _toDouble(json['maxApprovedAmount'])
          : null,
      isActive: json['isActive'] != false,
    );
  }

  double calculateMonthlyEmi(double netAmount, int months) {
    if (netAmount <= 0 || months <= 0) return 0;
    final down = netAmount * (minDownPaymentPercent / 100);
    final principal = (netAmount - down).clamp(0.0, double.infinity);
    if (interestRate <= 0) return principal / months;
    final monthlyRate = (interestRate / 100) / 12;
    final factor = _pow(1 + monthlyRate, months);
    if (factor <= 1) return principal / months;
    return (principal * monthlyRate * factor) / (factor - 1);
  }
}

class BoundFinancingModel {
  final String id;
  final String? offerNumber;
  final String treatmentOfferId;
  final String partnerName;
  final double maxApprovedAmount;
  final double minDownPayment;
  final List<int> tenureMonths;
  final double interestRate;
  final double processingFee;
  final String? creditTier;
  final String status;
  final double? monthlyEstimatedEmi;

  bool get isApproved {
    final s = status.toUpperCase();
    return s == 'APPROVED' || s == 'DISBURSED' || s == 'ACTIVE';
  }

  bool get isPendingVerification {
    final s = status.toUpperCase();
    return s == 'PENDING' ||
        s == 'ACCEPTED_PENDING_REVIEW' ||
        s == 'UNDER_REVIEW';
  }

  String get displayVerificationStatus {
    final s = status.toUpperCase();
    if (s == 'ACCEPTED_PENDING_REVIEW') return 'Pending Verification';
    if (s == 'PENDING') return 'Submitted';
    if (s == 'UNDER_REVIEW') return 'Under Review';
    if (s == 'APPROVED' || s == 'DISBURSED' || s == 'ACTIVE') return 'Approved';
    if (s == 'REJECTED') return 'Rejected';
    if (s == 'DECLINED') return 'Declined';
    return status;
  }

  const BoundFinancingModel({
    required this.id,
    this.offerNumber,
    required this.treatmentOfferId,
    required this.partnerName,
    required this.maxApprovedAmount,
    required this.minDownPayment,
    this.tenureMonths = const [],
    required this.interestRate,
    required this.processingFee,
    this.creditTier,
    required this.status,
    this.monthlyEstimatedEmi,
  });

  factory BoundFinancingModel.fromJson(Map<String, dynamic> json) {
    final rawTenures = json['tenureMonths'];
    final tenures = rawTenures is List
        ? rawTenures.map((e) => _toInt(e)).where((e) => e > 0).toList()
        : <int>[];
    return BoundFinancingModel(
      id: json['id']?.toString() ?? '',
      offerNumber: json['offerNumber']?.toString(),
      treatmentOfferId: json['treatmentOfferId']?.toString() ?? '',
      partnerName: json['partnerName']?.toString() ?? '',
      maxApprovedAmount: _toDouble(json['maxApprovedAmount']),
      minDownPayment: _toDouble(json['minDownPayment']),
      tenureMonths: tenures,
      interestRate: _toDouble(json['interestRate']),
      processingFee: _toDouble(json['processingFee']),
      creditTier: json['creditTier']?.toString(),
      status: json['status']?.toString() ?? 'AVAILABLE',
      monthlyEstimatedEmi: json['monthlyEstimatedEmi'] != null
          ? _toDouble(json['monthlyEstimatedEmi'])
          : null,
    );
  }
}

class ClinicalReviewModel {
  final String treatmentOfferId;
  final String status;
  final String comments;
  final String? reviewedBy;
  final String? reviewerName;
  final String? reviewedAt;
  final bool eligibleForDispatch;
  final String? eligibilityReason;
  final int? offerVersion;
  final bool isOutdatedVersion;

  const ClinicalReviewModel({
    required this.treatmentOfferId,
    required this.status,
    this.comments = '',
    this.reviewedBy,
    this.reviewerName,
    this.reviewedAt,
    this.eligibleForDispatch = false,
    this.eligibilityReason,
    this.offerVersion,
    this.isOutdatedVersion = false,
  });

  factory ClinicalReviewModel.fromJson(Map<String, dynamic> json) {
    return ClinicalReviewModel(
      treatmentOfferId: json['treatmentOfferId']?.toString() ?? '',
      status: json['status']?.toString() ?? 'PENDING',
      comments: json['comments']?.toString() ?? '',
      reviewedBy: json['reviewedBy']?.toString(),
      reviewerName: json['reviewerName']?.toString(),
      reviewedAt: json['reviewedAt']?.toString(),
      eligibleForDispatch: json['eligibleForDispatch'] == true,
      eligibilityReason: json['eligibilityReason']?.toString(),
      offerVersion:
          json['offerVersion'] != null ? _toInt(json['offerVersion']) : null,
      isOutdatedVersion: json['isOutdatedVersion'] == true,
    );
  }
}

class ClinicianAttestationModel {
  final String id;
  final String treatmentOfferId;
  final String statement;
  final String? licenseNumber;
  final int? offerVersion;
  final String? digitalSignatureHash;
  final String attestedBy;
  final String attestedAt;

  const ClinicianAttestationModel({
    required this.id,
    required this.treatmentOfferId,
    required this.statement,
    this.licenseNumber,
    this.offerVersion,
    this.digitalSignatureHash,
    required this.attestedBy,
    required this.attestedAt,
  });

  factory ClinicianAttestationModel.fromJson(Map<String, dynamic> json) {
    return ClinicianAttestationModel(
      id: json['id']?.toString() ?? '',
      treatmentOfferId: json['treatmentOfferId']?.toString() ?? '',
      statement: json['statement']?.toString() ?? '',
      licenseNumber: json['licenseNumber']?.toString(),
      offerVersion:
          json['offerVersion'] != null ? _toInt(json['offerVersion']) : null,
      digitalSignatureHash: json['cryptographicAttestationHash']?.toString() ??
          json['digitalSignatureHash']?.toString(),
      attestedBy: json['attestedBy']?.toString() ?? '',
      attestedAt: json['attestedAt']?.toString() ?? '',
    );
  }
}

class CptProcedureItem {
  final String code;
  final String name;
  final String? description;
  final String category;
  final double standardCharge;
  final String currency;

  const CptProcedureItem({
    required this.code,
    required this.name,
    this.description,
    this.category = 'SURGICAL',
    required this.standardCharge,
    this.currency = 'USD',
  });

  factory CptProcedureItem.fromJson(Map<String, dynamic> json) {
    return CptProcedureItem(
      code: json['code']?.toString() ?? json['procedureCode']?.toString() ?? '',
      name: json['name']?.toString() ??
          json['shortDescription']?.toString() ??
          json['procedureName']?.toString() ??
          '',
      description: json['description']?.toString(),
      category: json['category']?.toString() ?? 'SURGICAL',
      standardCharge: _toDouble(
        json['standardCharge'] ?? json['basePrice'] ?? json['unitCost'] ?? json['price'],
      ),
      currency: json['currency']?.toString() ?? 'USD',
    );
  }
}

class ClinicalHandoffModel {
  final String offerId;
  final String offerNumber;
  final String offerStatus;
  final bool isAccepted;
  final String handoffStatus;
  final bool handoffRecorded;
  final String? recordedAt;
  final String? recordedBy;
  final String? clinicalSummary;
  final String? handoffNotes;
  final List<String> careTeam;
  final String procedurePriority;
  final String? preOpInstructions;
  final String? allergyAlerts;

  const ClinicalHandoffModel({
    required this.offerId,
    this.offerNumber = '',
    this.offerStatus = '',
    this.isAccepted = false,
    this.handoffStatus = 'PENDING',
    this.handoffRecorded = false,
    this.recordedAt,
    this.recordedBy,
    this.clinicalSummary,
    this.handoffNotes,
    this.careTeam = const [],
    this.procedurePriority = 'ELECTIVE',
    this.preOpInstructions,
    this.allergyAlerts,
  });

  factory ClinicalHandoffModel.fromJson(Map<String, dynamic> json) {
    final rawTeam = json['careTeam'];
    final team = rawTeam is List
        ? rawTeam.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    final status = json['handoffStatus']?.toString() ?? 'PENDING';
    final recorded =
        json['handoffRecorded'] == true || status.toUpperCase() == 'RECORDED';

    return ClinicalHandoffModel(
      offerId: json['offerId']?.toString() ?? '',
      offerNumber: json['offerNumber']?.toString() ?? '',
      offerStatus: json['offerStatus']?.toString() ?? '',
      isAccepted: json['isAccepted'] == true,
      handoffStatus: status,
      handoffRecorded: recorded,
      recordedAt: json['recordedAt']?.toString(),
      recordedBy: json['recordedBy']?.toString(),
      clinicalSummary: json['clinicalSummary']?.toString(),
      handoffNotes: json['handoffNotes']?.toString(),
      careTeam: team,
      procedurePriority:
          json['procedurePriority']?.toString().toUpperCase() == 'URGENT'
              ? 'URGENT'
              : 'ELECTIVE',
      preOpInstructions: json['preOpInstructions']?.toString(),
      allergyAlerts: json['allergyAlerts']?.toString(),
    );
  }
}

class ClearanceRequirementItem {
  final String id;
  final String code;
  final String name;
  final String? description;
  final String category;
  final bool isMandatory;
  final int sortOrder;
  final String status;
  final String? requiredEvidenceType;
  final String? reviewerRole;
  final String? clearedAt;
  final String? clearedBy;
  final String? notes;
  final String? unmetReason;

  const ClearanceRequirementItem({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    this.category = 'CLINICAL',
    this.isMandatory = true,
    this.sortOrder = 0,
    this.status = 'PENDING',
    this.requiredEvidenceType,
    this.reviewerRole,
    this.clearedAt,
    this.clearedBy,
    this.notes,
    this.unmetReason,
  });

  bool get isCleared {
    final s = status.toUpperCase();
    return s == 'CLEARED' || s == 'APPROVED' || s == 'WAIVED';
  }

  bool get isRejected => status.toUpperCase() == 'REJECTED';

  bool get isPending => !isCleared && !isRejected;

  factory ClearanceRequirementItem.fromJson(Map<String, dynamic> json) {
    return ClearanceRequirementItem(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      category: json['category']?.toString() ?? 'CLINICAL',
      isMandatory: json['isMandatory'] != false,
      sortOrder: _toInt(json['sortOrder']),
      status: json['status']?.toString() ?? 'PENDING',
      requiredEvidenceType: json['requiredEvidenceType']?.toString(),
      reviewerRole: json['reviewerRole']?.toString(),
      clearedAt: json['clearedAt']?.toString(),
      clearedBy: json['clearedBy']?.toString(),
      notes: json['notes']?.toString(),
      unmetReason: json['unmetReason']?.toString(),
    );
  }
}

class OfferClearanceModel {
  final String treatmentOfferId;
  final String offerNumber;
  final String overallStatus;
  final int completedGatesCount;
  final int totalGatesCount;
  final int readinessPercentage;
  final String? cleanClinicalIndication;
  final List<ClearanceRequirementItem> requirements;
  final String? lastUpdatedBy;
  final String? lastUpdatedAt;

  const OfferClearanceModel({
    required this.treatmentOfferId,
    this.offerNumber = '',
    this.overallStatus = 'PENDING',
    this.completedGatesCount = 0,
    this.totalGatesCount = 0,
    this.readinessPercentage = 0,
    this.cleanClinicalIndication,
    this.requirements = const [],
    this.lastUpdatedBy,
    this.lastUpdatedAt,
  });

  /// Strictly true only when overallStatus is CLEARED and no mandatory
  /// requirement is pending or rejected.
  bool get isCleared {
    if (overallStatus.toUpperCase() != 'CLEARED') return false;
    final mandatory = requirements.where((r) => r.isMandatory);
    if (mandatory.any((r) => !r.isCleared)) return false;
    return true;
  }

  bool get hasRejected =>
      overallStatus.toUpperCase() == 'REJECTED' ||
      requirements.any((r) => r.isRejected);

  int get pendingMandatoryCount =>
      requirements.where((r) => r.isMandatory && !r.isCleared).length;

  String get effectiveOverallStatus {
    if (hasRejected) return 'REJECTED';
    if (isCleared) return 'CLEARED';
    if (completedGatesCount > 0 ||
        requirements.any((r) => r.isCleared)) {
      return 'PARTIALLY_CLEARED';
    }
    return 'PENDING';
  }

  factory OfferClearanceModel.fromJson(Map<String, dynamic> json) {
    final rawReqs = json['requirements'];
    final reqs = rawReqs is List
        ? rawReqs
            .whereType<Map<String, dynamic>>()
            .map(ClearanceRequirementItem.fromJson)
            .toList()
        : <ClearanceRequirementItem>[];

    return OfferClearanceModel(
      treatmentOfferId: json['treatmentOfferId']?.toString() ?? '',
      offerNumber: json['offerNumber']?.toString() ?? '',
      overallStatus: json['overallStatus']?.toString() ?? 'PENDING',
      completedGatesCount: _toInt(json['completedGatesCount']),
      totalGatesCount: _toInt(json['totalGatesCount'], fallback: reqs.length),
      readinessPercentage: _toInt(json['readinessPercentage']),
      cleanClinicalIndication: json['cleanClinicalIndication']?.toString(),
      requirements: reqs,
      lastUpdatedBy: json['lastUpdatedBy']?.toString(),
      lastUpdatedAt: json['lastUpdatedAt']?.toString(),
    );
  }
}

class DoctorAvailabilitySlot {
  final String id;
  final String scheduleId;
  final String slotDate;
  final String startTime;
  final String endTime;
  final int durationMinutes;
  final String status;
  final String timezone;
  final String? facilityId;

  const DoctorAvailabilitySlot({
    required this.id,
    required this.scheduleId,
    required this.slotDate,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    this.status = 'AVAILABLE',
    this.timezone = 'UTC',
    this.facilityId,
  });

  factory DoctorAvailabilitySlot.fromJson(Map<String, dynamic> json) {
    final rawDate = json['slotDate']?.toString() ?? '';
    final normalizedDate =
        rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
    return DoctorAvailabilitySlot(
      id: json['id']?.toString() ?? '',
      scheduleId: json['scheduleId']?.toString() ?? '',
      slotDate: normalizedDate,
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      durationMinutes: _toInt(json['durationMinutes'], fallback: 30),
      status: json['status']?.toString() ?? 'AVAILABLE',
      timezone: json['timezone']?.toString() ?? 'UTC',
      facilityId: json['facilityId']?.toString(),
    );
  }
}

class DoctorAvailabilityResponse {
  final String doctorProfileId;
  final String timezone;
  final String? serviceId;
  final int? requiredDurationMinutes;
  final List<String> availableDates;
  final List<DoctorAvailabilitySlot> slots;

  const DoctorAvailabilityResponse({
    required this.doctorProfileId,
    this.timezone = 'UTC',
    this.serviceId,
    this.requiredDurationMinutes,
    this.availableDates = const [],
    this.slots = const [],
  });

  factory DoctorAvailabilityResponse.fromJson(Map<String, dynamic> json) {
    final rawDates = json['availableDates'];
    final dates = rawDates is List
        ? rawDates.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    final rawSlots = json['slots'];
    final parsedSlots = rawSlots is List
        ? rawSlots
            .whereType<Map<String, dynamic>>()
            .map(DoctorAvailabilitySlot.fromJson)
            .toList()
        : <DoctorAvailabilitySlot>[];

    return DoctorAvailabilityResponse(
      doctorProfileId: json['doctorProfileId']?.toString() ?? '',
      timezone: json['timezone']?.toString() ?? 'UTC',
      serviceId: json['serviceId']?.toString(),
      requiredDurationMinutes: json['requiredDurationMinutes'] != null
          ? _toInt(json['requiredDurationMinutes'])
          : null,
      availableDates: dates,
      slots: parsedSlots,
    );
  }
}

class SlotHoldModel {
  final String holdId;
  final String slotId;
  final String facilityId;
  final String? procedureCategory;
  final String status;
  final String heldAt;
  final String expiresAt;
  final int? remainingSeconds;
  final bool isExpired;

  const SlotHoldModel({
    required this.holdId,
    required this.slotId,
    required this.facilityId,
    this.procedureCategory,
    this.status = 'ACTIVE',
    required this.heldAt,
    required this.expiresAt,
    this.remainingSeconds,
    this.isExpired = false,
  });

  factory SlotHoldModel.fromJson(Map<String, dynamic> json) {
    return SlotHoldModel(
      holdId: json['holdId']?.toString() ?? json['id']?.toString() ?? '',
      slotId: json['slotId']?.toString() ?? '',
      facilityId: json['facilityId']?.toString() ?? '',
      procedureCategory: json['procedureCategory']?.toString(),
      status: json['status']?.toString() ?? 'ACTIVE',
      heldAt: json['heldAt']?.toString() ?? '',
      expiresAt: json['expiresAt']?.toString() ?? '',
      remainingSeconds: json['remainingSeconds'] != null
          ? _toInt(json['remainingSeconds'])
          : null,
      isExpired: json['isExpired'] == true,
    );
  }
}

class OfferAppointmentItem {
  final String id;
  final String? appointmentNumber;
  final String status;
  final String appointmentDate;
  final String startTime;
  final String? endTime;
  final int durationMinutes;
  final String? timezone;
  final String? type;
  final String? facilityId;
  final String? facilityName;
  final String? doctorProfileId;
  final String? doctorName;
  final String? patientProfileId;
  final String? patientName;
  final String? createdAt;

  const OfferAppointmentItem({
    required this.id,
    this.appointmentNumber,
    required this.status,
    required this.appointmentDate,
    required this.startTime,
    this.endTime,
    this.durationMinutes = 30,
    this.timezone,
    this.type,
    this.facilityId,
    this.facilityName,
    this.doctorProfileId,
    this.doctorName,
    this.patientProfileId,
    this.patientName,
    this.createdAt,
  });

  factory OfferAppointmentItem.fromJson(Map<String, dynamic> json) {
    final rawDate = json['appointmentDate']?.toString() ?? '';
    final normalizedDate =
        rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
    return OfferAppointmentItem(
      id: json['id']?.toString() ?? '',
      appointmentNumber: json['appointmentNumber']?.toString(),
      status: json['status']?.toString() ?? 'SCHEDULED',
      appointmentDate: normalizedDate,
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString(),
      durationMinutes: _toInt(json['durationMinutes'], fallback: 30),
      timezone: json['timezone']?.toString(),
      type: json['type']?.toString(),
      facilityId: json['facilityId']?.toString(),
      facilityName: json['facilityName']?.toString(),
      doctorProfileId: json['doctorProfileId']?.toString(),
      doctorName: json['doctorName']?.toString(),
      patientProfileId: json['patientProfileId']?.toString(),
      patientName: json['patientName']?.toString(),
      createdAt: json['createdAt']?.toString(),
    );
  }
}

double _toDouble(dynamic value, {double fallback = 0.0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

int _toInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? fallback;
}

double _pow(double base, int exp) {
  double result = 1.0;
  for (int i = 0; i < exp; i++) {
    result *= base;
  }
  return result;
}
