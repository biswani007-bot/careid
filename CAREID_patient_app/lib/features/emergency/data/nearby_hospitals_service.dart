import 'dart:math' as math;

import 'package:care_id_patient_app/core/network/api_client.dart';

class DeviceCoordinates {
  final double latitude;
  final double longitude;

  const DeviceCoordinates({
    required this.latitude,
    required this.longitude,
  });
}

class NearbyHospital {
  final String placeId;
  final String name;
  final double latitude;
  final double longitude;
  final String? address;
  final bool? openNow;
  final double distanceKm;

  const NearbyHospital({
    required this.placeId,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.address,
    this.openNow,
    required this.distanceKm,
  });

  factory NearbyHospital.fromJson(
    Map<String, dynamic> json, {
    double? originLat,
    double? originLng,
  }) {
    final lat = (json['latitude'] as num).toDouble();
    final lng = (json['longitude'] as num).toDouble();
    final rawDistance = json['distanceKm'];
    final distanceKm = rawDistance is num
        ? rawDistance.toDouble()
        : (originLat != null && originLng != null
            ? haversineDistanceKm(originLat, originLng, lat, lng)
            : 0.0);

    return NearbyHospital(
      placeId: (json['placeId'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      latitude: lat,
      longitude: lng,
      address: json['address']?.toString(),
      openNow: json['openNow'] is bool ? json['openNow'] as bool : null,
      distanceKm: distanceKm,
    );
  }
}

enum NearbyHospitalsFailureKind {
  permissionDenied,
  permissionDeniedForever,
  gpsDisabled,
  offline,
  notConfigured,
  apiError,
}

class NearbyHospitalsException implements Exception {
  final String message;
  final NearbyHospitalsFailureKind kind;
  final int? statusCode;

  const NearbyHospitalsException(
    this.message, {
    this.kind = NearbyHospitalsFailureKind.apiError,
    this.statusCode,
  });

  @override
  String toString() => message;
}

double haversineDistanceKm(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const earthRadiusKm = 6371.0;
  final dLat = _toRadians(lat2 - lat1);
  final dLng = _toRadians(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_toRadians(lat1)) *
          math.cos(_toRadians(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return (earthRadiusKm * c * 100).roundToDouble() / 100;
}

double _toRadians(double degrees) => degrees * (math.pi / 180.0);

Uri buildGoogleMapsDirectionsUri({
  required NearbyHospital hospital,
  DeviceCoordinates? origin,
}) {
  final params = <String, String>{
    'api': '1',
    'destination': '${hospital.latitude},${hospital.longitude}',
    'travelmode': 'driving',
    if (hospital.placeId.isNotEmpty) 'destination_place_id': hospital.placeId,
    if (origin != null) 'origin': '${origin.latitude},${origin.longitude}',
  };
  return Uri.https('www.google.com', '/maps/dir/', params);
}

class NearbyHospitalsService {
  NearbyHospitalsService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient.instance;

  static NearbyHospitalsService instance = NearbyHospitalsService();

  final ApiClient _apiClient;

  static const String _endpoint = '/patients/me/nearby-hospitals';

  String _extractErrorMessage(ApiResponse<dynamic> response, String fallback) {
    final err = response.errorData;
    if (err is Map<String, dynamic>) {
      final msg = err['message'];
      if (msg is String && msg.trim().isNotEmpty) return msg.trim();
      if (msg is List && msg.isNotEmpty) {
        return msg.map((e) => e.toString()).join(', ');
      }
    }
    if (response.errorMessage != null &&
        response.errorMessage!.trim().isNotEmpty) {
      return response.errorMessage!.trim();
    }
    return fallback;
  }

  Future<List<NearbyHospital>> fetchNearbyHospitals({
    required double latitude,
    required double longitude,
    int radiusMeters = 5000,
  }) async {
    final response = await _apiClient.get(
      _endpoint,
      queryParams: {
        'lat': latitude.toString(),
        'lng': longitude.toString(),
        'radius': radiusMeters.toString(),
      },
    );

    if (!response.isSuccess) {
      final msg = _extractErrorMessage(
        response,
        'Unable to load nearby hospitals right now.',
      );
      if (response.statusCode == 0) {
        throw const NearbyHospitalsException(
          'Internet connection is required to load nearby hospitals.',
          kind: NearbyHospitalsFailureKind.offline,
          statusCode: 0,
        );
      }
      if (response.statusCode == 503) {
        throw NearbyHospitalsException(
          msg,
          kind: NearbyHospitalsFailureKind.notConfigured,
          statusCode: 503,
        );
      }
      throw NearbyHospitalsException(
        msg,
        kind: NearbyHospitalsFailureKind.apiError,
        statusCode: response.statusCode,
      );
    }

    dynamic data = response.data;
    if (data is Map<String, dynamic> && data['data'] is Map<String, dynamic>) {
      data = data['data'];
    }
    final rawList = (data is Map<String, dynamic> && data['hospitals'] is List)
        ? data['hospitals'] as List
        : const [];

    final hospitals = rawList
        .whereType<Map>()
        .map(
          (item) => NearbyHospital.fromJson(
            Map<String, dynamic>.from(item),
            originLat: latitude,
            originLng: longitude,
          ),
        )
        .toList();

    hospitals.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return hospitals;
  }
}
