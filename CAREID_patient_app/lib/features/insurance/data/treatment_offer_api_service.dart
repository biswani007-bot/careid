import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import '../../../core/network/api_client.dart';

/// Typed model for a Doctor-issued Treatment Offer from
/// `/patients/treatment-offers`. Strictly distinct from
/// `FinancingAgreementSnapshot` in `financing_api_service.dart`.
class PatientTreatmentOffer {
  final String id;
  final String offerNumber;
  final String procedureName;
  final String procedureCode;
  final String facilityName;
  final String doctorName;
  final String currency;
  final double grossEstimate;
  final double discountAmount;
  final double discountPercent;
  final double netPayable;
  final bool financingEligible;
  final int? recommendedTenureMonths;
  final String validUntil;
  final String clinicalIndication;
  final String clinicalNotes;
  final String status;
  final int version;
  final String? dispatchedAt;
  final String? openedAt;
  final String? acceptedAt;
  final String? declinedAt;
  final String? declineReason;
  final String? patientResponseNotes;

  const PatientTreatmentOffer({
    required this.id,
    required this.offerNumber,
    required this.procedureName,
    required this.procedureCode,
    required this.facilityName,
    required this.doctorName,
    required this.currency,
    required this.grossEstimate,
    required this.discountAmount,
    required this.discountPercent,
    required this.netPayable,
    required this.financingEligible,
    this.recommendedTenureMonths,
    required this.validUntil,
    required this.clinicalIndication,
    required this.clinicalNotes,
    required this.status,
    required this.version,
    this.dispatchedAt,
    this.openedAt,
    this.acceptedAt,
    this.declinedAt,
    this.declineReason,
    this.patientResponseNotes,
  });

  static double _toDouble(dynamic value, [double fallback = 0.0]) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim()) ?? fallback;
  }

  static int? _toIntOrNull(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  factory PatientTreatmentOffer.fromJson(Map<String, dynamic> json) {
    final procedureMap = json['procedure'] is Map
        ? Map<String, dynamic>.from(json['procedure'] as Map)
        : null;
    final facilityMap = json['facility'] is Map
        ? Map<String, dynamic>.from(json['facility'] as Map)
        : null;
    final doctorMap = json['doctor'] is Map
        ? Map<String, dynamic>.from(json['doctor'] as Map)
        : null;

    final id = json['id']?.toString() ?? '';
    final offerNumber = json['offerNumber']?.toString().trim().isNotEmpty == true
        ? json['offerNumber'].toString().trim()
        : (json['referenceCode']?.toString().trim().isNotEmpty == true
            ? json['referenceCode'].toString().trim()
            : id);

    final clinicalIndication =
        json['clinicalIndication']?.toString().trim() ?? '';
    final procedureName =
        json['procedureName']?.toString().trim().isNotEmpty == true
            ? json['procedureName'].toString().trim()
            : (procedureMap?['name']?.toString().trim().isNotEmpty == true
                ? procedureMap!['name'].toString().trim()
                : (json['title']?.toString().trim().isNotEmpty == true
                    ? json['title'].toString().trim()
                    : (clinicalIndication.isNotEmpty
                        ? clinicalIndication
                        : 'Recommended Clinical Treatment')));

    final procedureCode =
        json['procedureCode']?.toString().trim().isNotEmpty == true
            ? json['procedureCode'].toString().trim()
            : (json['cptCode']?.toString().trim().isNotEmpty == true
                ? json['cptCode'].toString().trim()
                : (procedureMap?['code']?.toString().trim() ?? ''));

    final facilityName =
        json['facilityName']?.toString().trim().isNotEmpty == true
            ? json['facilityName'].toString().trim()
            : (facilityMap?['name']?.toString().trim().isNotEmpty == true
                ? facilityMap!['name'].toString().trim()
                : 'CareID Partner Facility');

    final doctorName =
        json['doctorName']?.toString().trim().isNotEmpty == true
            ? json['doctorName'].toString().trim()
            : (doctorMap?['name']?.toString().trim().isNotEmpty == true
                ? doctorMap!['name'].toString().trim()
                : 'Attending Specialist');

    final netPayable = _toDouble(json['netPayable']);
    final grossEstimate = _toDouble(
      json['grossEstimate'] ?? json['standardCharge'],
      netPayable,
    );
    final discountPercent = _toDouble(json['discountPercent']);
    final computedDiscount =
        grossEstimate > netPayable ? (grossEstimate - netPayable) : 0.0;
    final discountAmount = _toDouble(json['discountAmount'], computedDiscount);

    return PatientTreatmentOffer(
      id: id,
      offerNumber: offerNumber,
      procedureName: procedureName,
      procedureCode: procedureCode,
      facilityName: facilityName,
      doctorName: doctorName,
      currency: json['currency']?.toString().trim().isNotEmpty == true
          ? json['currency'].toString().trim()
          : 'USD',
      grossEstimate: grossEstimate,
      discountAmount: discountAmount,
      discountPercent: discountPercent,
      netPayable: netPayable,
      financingEligible: json['financingEligible'] == true,
      recommendedTenureMonths: _toIntOrNull(json['recommendedTenureMonths']),
      validUntil: json['validUntil']?.toString() ?? '',
      clinicalIndication: clinicalIndication,
      clinicalNotes: json['clinicalNotes']?.toString() ??
          json['remarks']?.toString() ??
          '',
      status: (json['status']?.toString() ?? 'DISPATCHED').toUpperCase(),
      version: _toIntOrNull(json['version']) ?? 1,
      dispatchedAt: json['dispatchedAt']?.toString(),
      openedAt: json['openedAt']?.toString(),
      acceptedAt: json['acceptedAt']?.toString(),
      declinedAt: json['declinedAt']?.toString(),
      declineReason: json['declineReason']?.toString(),
      patientResponseNotes: json['patientResponseNotes']?.toString(),
    );
  }

  DateTime? get validUntilDate =>
      validUntil.isNotEmpty ? DateTime.tryParse(validUntil) : null;

  bool get isExpired {
    if (status.toUpperCase() == 'EXPIRED') return true;
    final dt = validUntilDate;
    if (dt == null) return false;
    return dt.isBefore(DateTime.now());
  }

  bool get isAccepted => status.toUpperCase().contains('ACCEPT');

  bool get isDeclined {
    final s = status.toUpperCase();
    return s.contains('DECLIN') || s.contains('REJECT');
  }

  bool get canRespond {
    if (isExpired) return false;
    final s = status.toUpperCase();
    return s == 'DISPATCHED' || s == 'PATIENT_REVIEWING';
  }

  String get normalizedFilterStatus {
    if (isAccepted) return 'Accepted';
    if (isDeclined) return 'Declined';
    if (isExpired) return 'Expired';
    return 'Pending';
  }

  String get formattedValidUntil {
    if (validUntil.isEmpty) return 'No expiry specified';
    final dt = validUntilDate;
    if (dt == null) return validUntil.split('T').first;
    final local = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[local.month - 1]} ${local.day.toString().padLeft(2, '0')}, ${local.year}';
  }

  String get selectedPaymentOptionLabel {
    if (financingEligible && (recommendedTenureMonths ?? 0) > 0) {
      return 'CareID Financing ($recommendedTenureMonths months)';
    }
    return 'Full Payment';
  }

  PatientTreatmentOffer copyWith({
    String? status,
    int? version,
    String? acceptedAt,
    String? declinedAt,
    String? declineReason,
    String? patientResponseNotes,
  }) {
    return PatientTreatmentOffer(
      id: id,
      offerNumber: offerNumber,
      procedureName: procedureName,
      procedureCode: procedureCode,
      facilityName: facilityName,
      doctorName: doctorName,
      currency: currency,
      grossEstimate: grossEstimate,
      discountAmount: discountAmount,
      discountPercent: discountPercent,
      netPayable: netPayable,
      financingEligible: financingEligible,
      recommendedTenureMonths: recommendedTenureMonths,
      validUntil: validUntil,
      clinicalIndication: clinicalIndication,
      clinicalNotes: clinicalNotes,
      status: status ?? this.status,
      version: version ?? this.version,
      dispatchedAt: dispatchedAt,
      openedAt: openedAt,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      declinedAt: declinedAt ?? this.declinedAt,
      declineReason: declineReason ?? this.declineReason,
      patientResponseNotes: patientResponseNotes ?? this.patientResponseNotes,
    );
  }
}

/// API client for Doctor-issued Patient Treatment Offers.
class TreatmentOfferApiService {
  static final TreatmentOfferApiService instance =
      TreatmentOfferApiService._internal();
  TreatmentOfferApiService._internal() : _client = ApiClient.instance;

  TreatmentOfferApiService.withClient(this._client);

  final ApiClient _client;

  dynamic _unwrap(dynamic raw) {
    if (raw is Map<String, dynamic> && raw.containsKey('data')) {
      return raw['data'];
    }
    return raw;
  }

  Future<List<PatientTreatmentOffer>> getOffers() async {
    final res = await _client.get('/patients/treatment-offers');
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess) {
      throw Exception(
        res.errorMessage ?? 'Unable to load treatment offers.',
      );
    }
    List<dynamic>? rawList;
    if (unwrapped is List) {
      rawList = unwrapped;
    } else if (unwrapped is Map) {
      final inner = unwrapped['data'] ?? unwrapped['items'] ?? unwrapped['offers'];
      if (inner is List) {
        rawList = inner;
      }
    }
    if (rawList != null) {
      return rawList
          .whereType<Map>()
          .map((m) => PatientTreatmentOffer.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    return [];
  }

  Future<PatientTreatmentOffer> getOfferDetails(String offerId) async {
    final res = await _client.get('/patients/treatment-offers/$offerId');
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! Map) {
      throw Exception(
        res.errorMessage ?? 'Unable to load treatment offer details.',
      );
    }
    return PatientTreatmentOffer.fromJson(Map<String, dynamic>.from(unwrapped));
  }

  Future<PatientTreatmentOffer> acceptOffer({
    required String offerId,
    required int version,
    String? notes,
  }) async {
    final res = await _client.post(
      '/patients/treatment-offers/$offerId/accept',
      body: {
        'signatureConsent': true,
        'expectedVersion': version,
        if (notes != null && notes.trim().isNotEmpty)
          'patientResponseNotes': notes.trim(),
      },
    );
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess) {
      throw Exception(
        res.errorMessage ?? 'Unable to accept treatment offer.',
      );
    }
    if (unwrapped is Map) {
      return PatientTreatmentOffer.fromJson(Map<String, dynamic>.from(unwrapped));
    }
    throw Exception('Unexpected response when accepting treatment offer.');
  }

  Future<PatientTreatmentOffer> rejectOffer({
    required String offerId,
    required String reason,
    required int version,
  }) async {
    final res = await _client.post(
      '/patients/treatment-offers/$offerId/reject',
      body: {
        'declineReason': reason,
        'expectedVersion': version,
      },
    );
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess) {
      throw Exception(
        res.errorMessage ?? 'Unable to decline treatment offer.',
      );
    }
    if (unwrapped is Map) {
      return PatientTreatmentOffer.fromJson(Map<String, dynamic>.from(unwrapped));
    }
    throw Exception('Unexpected response when declining treatment offer.');
  }

  Future<Uint8List> downloadOfferPdfBytes(String offerId) async {
    final res = await _client.downloadBytes(
      '/patients/treatment-offers/$offerId/pdf',
    );
    final bytes = res.data;
    if (!res.isSuccess || bytes == null || bytes.isEmpty) {
      throw Exception(
        res.errorMessage ?? 'Unable to download accepted treatment offer PDF.',
      );
    }
    return Uint8List.fromList(bytes);
  }

  Future<File> downloadOfferPdfFile({
    required String offerId,
    required String offerNumber,
  }) async {
    final bytes = await downloadOfferPdfBytes(offerId);
    final dir = await getApplicationDocumentsDirectory();
    final safeRef = offerNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final file = File('${dir.path}/careid-treatment-offer-$safeRef-patient.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
