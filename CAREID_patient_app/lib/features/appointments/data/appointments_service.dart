import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../domain/models/appointment_models.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final dynamic data;

  const ApiException({
    required this.statusCode,
    required this.message,
    this.data,
  });

  @override
  String toString() => 'ApiException($statusCode): $message';
}

typedef ApiRequestExecutor = Future<ApiResponse<dynamic>> Function(
  String method,
  String path, {
  dynamic body,
  Map<String, dynamic>? queryParams,
  bool retryOn401,
});

class AppointmentsService {
  static final AppointmentsService _instance = AppointmentsService._internal();
  factory AppointmentsService() => _instance;
  static AppointmentsService get instance => _instance;

  AppointmentsService._internal();

  final ApiClient _client = ApiClient.instance;
  ApiRequestExecutor? _requestExecutorOverride;

  @visibleForTesting
  void setRequestExecutorForTesting(ApiRequestExecutor? executor) {
    _requestExecutorOverride = executor;
  }

  Future<ApiResponse<dynamic>> _send(
    String method,
    String path, {
    dynamic body,
    Map<String, dynamic>? queryParams,
    bool retryOn401 = true,
  }) async {
    final override = _requestExecutorOverride;
    if (override != null) {
      return override(
        method,
        path,
        body: body,
        queryParams: queryParams,
        retryOn401: retryOn401,
      );
    }

    switch (method.toUpperCase()) {
      case 'GET':
        return _client.get(path, queryParams: queryParams, retryOn401: retryOn401);
      case 'POST':
        return _client.post(path, body: body, queryParams: queryParams, retryOn401: retryOn401);
      case 'PUT':
        return _client.put(path, body: body, queryParams: queryParams, retryOn401: retryOn401);
      case 'PATCH':
        return _client.patch(path, body: body, queryParams: queryParams, retryOn401: retryOn401);
      case 'DELETE':
        return _client.delete(path, body: body, queryParams: queryParams, retryOn401: retryOn401);
      default:
        return ApiResponse.error(500, 'Unsupported HTTP method: $method');
    }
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

  /// Fetches verified provider category counts from GET /doctors/categories
  Future<ApiResponse<Map<String, dynamic>>> getDoctorCategories() async {
    final response = await _send('GET', '/doctors/categories');
    if (response.isSuccess) {
      final payload = _unwrapMap(response.data);
      if (payload != null) {
        return ApiResponse.success(response.statusCode, payload);
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load categories',
    );
  }

  /// Fetches doctors from GET /doctors
  Future<ApiResponse<List<Doctor>>> getDoctors() async {
    final response =
        await _send('GET', '/doctors?limit=100&status=VERIFIED&practiceType=ALL');
    if (response.isSuccess) {
      final List<Doctor> doctors = [];
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }

      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            final map = Map<String, dynamic>.from(item);
            final verificationStatus =
                map['verificationStatus']?.toString().toUpperCase() ?? '';
            if (verificationStatus != 'VERIFIED') continue;

            doctors.add(Doctor.fromJson(map));
          }
        }
      }

      return ApiResponse.success(response.statusCode, doctors);
    }

    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load doctors',
    );
  }

  /// Fetches patient appointments from GET /appointments (optionally filtered by petId).
  Future<ApiResponse<List<PatientAppointment>>> getMyAppointments({
    String? petId,
  }) async {
    final trimmedPetId = petId?.trim();
    final query = (trimmedPetId != null && trimmedPetId.isNotEmpty)
        ? '?petId=${Uri.encodeQueryComponent(trimmedPetId)}'
        : '';

    ApiResponse<dynamic> response = await _send('GET', '/appointments$query');
    if (!response.isSuccess &&
        (response.statusCode == 403 ||
            response.statusCode == 404 ||
            response.statusCode == 405)) {
      response =
          await _send('GET', '/appointments/patient/my-appointments$query');
    }

    if (response.isSuccess) {
      final List<PatientAppointment> appointments = [];
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }

      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            final apt = PatientAppointment.fromBackendJson(
              Map<String, dynamic>.from(item),
            );
            if (trimmedPetId != null &&
                trimmedPetId.isNotEmpty &&
                apt.petId != trimmedPetId) {
              continue;
            }
            appointments.add(apt);
          }
        }
      }

      return ApiResponse.success(response.statusCode, appointments);
    }

    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load appointments',
    );
  }

  Future<ApiResponse<List<PatientAppointment>>> getPetAppointments(
    String petId,
  ) {
    return getMyAppointments(petId: petId);
  }

  /// Fetches a single authoritative appointment from GET /appointments/:id.
  /// Throws [ApiException] on any backend failure or malformed response;
  /// never returns mock or fallback data.
  Future<PatientAppointment> getAppointmentById(String id) async {
    final trimmedId = id.trim();
    if (trimmedId.isEmpty) {
      throw const ApiException(
        statusCode: 400,
        message: 'Appointment ID cannot be empty',
      );
    }

    final response =
        await _send('GET', '/appointments/${Uri.encodeComponent(trimmedId)}');
    if (!response.isSuccess) {
      throw ApiException(
        statusCode: response.statusCode,
        message:
            response.errorMessage ?? 'Failed to fetch appointment ($trimmedId)',
        data: response.data,
      );
    }

    final payload = _unwrapMap(response.data);
    if (payload == null || (payload['id']?.toString().trim().isEmpty ?? true)) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Invalid appointment payload received from server',
        data: response.data,
      );
    }

    return PatientAppointment.fromBackendJson(payload);
  }

  /// Fetches or ensures an active opaque QR pass for an appointment.
  Future<ApiResponse<AppointmentQrPass>> getAppointmentQrPass(String id) async {
    final response = await _send(
      'GET',
      '/appointments/${Uri.encodeComponent(id)}/qr-pass',
    );
    if (response.isSuccess) {
      final payload = _unwrapMap(response.data);
      if (payload != null) {
        return ApiResponse.success(
          response.statusCode,
          AppointmentQrPass.fromJson(payload),
        );
      }
      return ApiResponse.error(
        response.statusCode,
        'Malformed QR pass response from server',
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load appointment QR pass',
      response.data,
    );
  }

  /// Authenticated verification of an appointment QR pass token.
  Future<ApiResponse<AppointmentVerificationResult>> verifyAppointmentQr(
    String token,
  ) async {
    final response = await _send(
      'POST',
      '/appointments/qr/verify',
      body: {'token': token},
    );
    if (response.isSuccess) {
      final payload = _unwrapMap(response.data);
      if (payload != null) {
        return ApiResponse.success(
          response.statusCode,
          AppointmentVerificationResult.fromJson(payload),
        );
      }
      return ApiResponse.error(
        response.statusCode,
        'Malformed QR verification response from server',
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to verify appointment QR pass',
      response.data,
    );
  }

  /// Public minimal-disclosure QR pass status check (no PII).
  Future<ApiResponse<AppointmentVerificationResult>> getPublicAppointmentQrStatus(
    String token,
  ) async {
    final response = await _send(
      'GET',
      '/qr/appointment/public/${Uri.encodeComponent(token)}',
      retryOn401: false,
    );
    if (response.isSuccess) {
      final payload = _unwrapMap(response.data);
      if (payload != null) {
        return ApiResponse.success(
          response.statusCode,
          AppointmentVerificationResult.fromJson(payload),
        );
      }
      return ApiResponse.error(
        response.statusCode,
        'Malformed public QR status response from server',
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to verify public QR status',
      response.data,
    );
  }

  /// Clinic staff/doctor check-in via scanned appointment QR token.
  Future<ApiResponse<AppointmentVerificationResult>> checkInByQr(
    String token,
  ) async {
    final response = await _send(
      'POST',
      '/appointments/qr/check-in',
      body: {'token': token},
    );
    if (response.isSuccess) {
      final payload = _unwrapMap(response.data);
      if (payload != null) {
        return ApiResponse.success(
          response.statusCode,
          AppointmentVerificationResult.fromJson(payload),
        );
      }
      return ApiResponse.error(
        response.statusCode,
        'Malformed QR check-in response from server',
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to check in via QR',
      response.data,
    );
  }

  /// Parses a 12-hour or 24-hour time string into strict 24-hour `HH:mm`.
  /// Returns `null` if [timeStr] is null, empty, or cannot be parsed as a valid time.
  static String? tryFormatTo24Hour(String? timeStr) {
    if (timeStr == null) return null;
    final trimmed = timeStr.trim();
    if (trimmed.isEmpty) return null;

    final match12 =
        RegExp(r'^(\d{1,2}):(\d{2})\s*([AP]M)$', caseSensitive: false)
            .firstMatch(trimmed);
    if (match12 != null) {
      var h = int.parse(match12.group(1)!);
      final m = int.parse(match12.group(2)!);
      if (h < 1 || h > 12 || m < 0 || m > 59) return null;
      final period = match12.group(3)!.toUpperCase();
      if (period == 'PM' && h < 12) h += 12;
      if (period == 'AM' && h == 12) h = 0;
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }

    final match24 = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(trimmed);
    if (match24 != null) {
      final h = int.parse(match24.group(1)!);
      final m = int.parse(match24.group(2)!);
      if (h < 0 || h > 23 || m < 0 || m > 59) return null;
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }

    return null;
  }

  /// Formats any 12-hour or informal time string to strict 24-hour HH:mm required by backend DTO.
  /// Prefer [tryFormatTo24Hour] for booking/rescheduling validation so invalid input is rejected.
  static String formatTo24Hour(String timeStr) {
    return tryFormatTo24Hour(timeStr) ?? '09:00';
  }

  static String formatMoney(double amount, String currency) {
    final c = currency.trim().toUpperCase();
    final formatted = amount.toStringAsFixed(2);
    if (c == 'USD' || c.isEmpty) return '\$$formatted';
    return '$c $formatted';
  }

  /// Fetches active consultation services configured for a doctor via GET /doctors/:id/consultation-services
  Future<ApiResponse<List<ConsultationOption>>> getDoctorConsultationServices(
    String doctorId,
  ) async {
    final response = await _send(
      'GET',
      '/doctors/${Uri.encodeComponent(doctorId)}/consultation-services',
    );
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }
      final List<ConsultationOption> options = [];
      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            if (item['isActive'] == false) continue;
            final type =
                item['consultationType']?.toString().toUpperCase() ?? 'IN_PERSON';
            final durationMins = (item['durationMinutes'] as num?)?.toInt() ?? 30;
            final priceAmt = (item['price'] as num?)?.toDouble() ?? 0.0;
            final currency = item['currency']?.toString().toUpperCase() ?? 'USD';
            String iconSvg = 'assets/icons/book_type_in_person.svg';
            if (type == 'VIDEO') {
              iconSvg = 'assets/icons/video_camera.svg';
            } else if (type == 'FOLLOW_UP') {
              iconSvg = 'assets/icons/clock_timer.svg';
            }
            options.add(ConsultationOption(
              id: item['id']?.toString() ?? '',
              title: item['name']?.toString() ?? 'Consultation',
              description: item['description']?.toString() ?? '',
              duration: '$durationMins min',
              price: formatMoney(priceAmt, currency),
              iconSvg: iconSvg,
              durationMinutes: durationMins,
              priceAmount: priceAmt,
              currency: currency,
              consultationType: type,
              facilityId: item['facilityId']?.toString(),
              facilityName: item['facilityName']?.toString(),
            ));
          }
        }
      }
      return ApiResponse.success(response.statusCode, options);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load consultation services',
    );
  }

  /// Fetches real doctor availability via GET /schedules/doctor/:doctorProfileId/availability
  Future<ApiResponse<DoctorAvailabilityResult>> getDoctorAvailability({
    required String doctorProfileId,
    required String fromDate,
    required String toDate,
    String? serviceId,
  }) async {
    final params = <String>[
      'fromDate=${Uri.encodeQueryComponent(fromDate)}',
      'toDate=${Uri.encodeQueryComponent(toDate)}',
      if (serviceId != null && serviceId.isNotEmpty)
        'serviceId=${Uri.encodeQueryComponent(serviceId)}',
    ];
    final response = await _send(
      'GET',
      '/schedules/doctor/${Uri.encodeComponent(doctorProfileId)}/availability?${params.join('&')}',
    );
    if (response.isSuccess) {
      final payload = _unwrapMap(response.data);
      if (payload != null) {
        final tz = payload['timezone']?.toString() ?? 'UTC';
        final dates = (payload['availableDates'] is List)
            ? (payload['availableDates'] as List)
                .map((e) => e.toString())
                .toList()
            : <String>[];
        final rawSlots =
            (payload['slots'] is List) ? payload['slots'] as List : <dynamic>[];
        final slots = <AvailableSlot>[];
        for (final s in rawSlots) {
          if (s is Map) {
            slots.add(AvailableSlot(
              id: s['id']?.toString() ?? '',
              scheduleId: s['scheduleId']?.toString() ?? '',
              slotDate: s['slotDate']?.toString() ?? '',
              startTime: s['startTime']?.toString() ?? '',
              endTime: s['endTime']?.toString() ?? '',
              durationMinutes: (s['durationMinutes'] as num?)?.toInt() ?? 30,
              timezone: s['timezone']?.toString() ?? tz,
              facilityId: s['facilityId']?.toString(),
              startAtUtc: s['startAtUtc']?.toString(),
              endAtUtc: s['endAtUtc']?.toString(),
              slotMode: s['slotMode']?.toString().toUpperCase() ?? 'FIXED_SLOT',
              maxCapacity: (s['maxCapacity'] as num?)?.toInt() ?? 1,
              bookedCount: (s['bookedCount'] as num?)?.toInt() ?? 0,
              remainingCapacity: (s['remainingCapacity'] as num?)?.toInt() ?? 1,
              delayMinutes: (s['delayMinutes'] as num?)?.toInt() ?? 0,
              queueStatus: s['queueStatus']?.toString().toUpperCase() ?? 'NOT_STARTED',
            ));
          }
        }
        return ApiResponse.success(
          response.statusCode,
          DoctorAvailabilityResult(
            doctorProfileId: doctorProfileId,
            timezone: tz,
            availableDates: dates,
            slots: slots,
          ),
        );
      }
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load doctor availability',
    );
  }

  /// Books a new appointment via POST /appointments
  Future<ApiResponse<dynamic>> bookAppointment({
    required String doctorProfileId,
    required String appointmentDate,
    required String startTime,
    int durationMinutes = 15,
    String? type,
    String? consultationServiceId,
    String? slotId,
    String? scheduleId,
    String? facilityId,
    String? reason,
    String? petId,
    String? recipientType,
    String? familyMemberId,
  }) async {
    final formattedTime = tryFormatTo24Hour(startTime);
    if (formattedTime == null) {
      return ApiResponse.error(
        400,
        'Please select a valid appointment time slot.',
      );
    }
    final body = <String, dynamic>{
      'doctorProfileId': doctorProfileId,
      'appointmentDate': appointmentDate,
      'startTime': formattedTime,
      'durationMinutes': durationMinutes,
      'type': ?type,
      if (consultationServiceId != null && consultationServiceId.isNotEmpty)
        'consultationServiceId': consultationServiceId,
      if (slotId != null && slotId.isNotEmpty) 'slotId': slotId,
      if (scheduleId != null && scheduleId.isNotEmpty) 'scheduleId': scheduleId,
      if (facilityId != null && facilityId.isNotEmpty) 'facilityId': facilityId,
      if (recipientType != null && recipientType.isNotEmpty) 'recipientType': recipientType,
      if (familyMemberId != null && familyMemberId.isNotEmpty) 'familyMemberId': familyMemberId,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
      if (petId != null && petId.isNotEmpty) 'petId': petId,
    };
    return _send('POST', '/appointments', body: body);
  }

  /// Books via POST /appointments and then fetches the authoritative record
  /// from GET /appointments/:id.
  Future<ApiResponse<PatientAppointment>> bookAppointmentAndFetch({
    required String doctorProfileId,
    required String appointmentDate,
    required String startTime,
    int durationMinutes = 15,
    String? type,
    String? consultationServiceId,
    String? slotId,
    String? scheduleId,
    String? facilityId,
    String? reason,
    String? petId,
    String? recipientType,
    String? familyMemberId,
  }) async {
    final postRes = await bookAppointment(
      doctorProfileId: doctorProfileId,
      appointmentDate: appointmentDate,
      startTime: startTime,
      durationMinutes: durationMinutes,
      type: type,
      consultationServiceId: consultationServiceId,
      slotId: slotId,
      scheduleId: scheduleId,
      facilityId: facilityId,
      reason: reason,
      petId: petId,
      recipientType: recipientType,
      familyMemberId: familyMemberId,
    );

    if (!postRes.isSuccess) {
      return ApiResponse.error(
        postRes.statusCode,
        postRes.errorMessage ?? 'Failed to book appointment on server',
      );
    }

    final payload = _unwrapMap(postRes.data);
    final createdId = payload?['id']?.toString().trim() ?? '';
    if (createdId.isEmpty) {
      return ApiResponse.error(
        postRes.statusCode,
        'Server did not return an appointment ID after booking',
      );
    }

    try {
      final hydrated = await getAppointmentById(createdId);
      return ApiResponse.success(200, hydrated);
    } on ApiException catch (e) {
      return ApiResponse.error(e.statusCode, e.message);
    } catch (e) {
      return ApiResponse.error(500, e.toString());
    }
  }

  /// Fetches schedules from GET /schedules (optionally filtered by doctorProfileId)
  Future<ApiResponse<List<Map<String, dynamic>>>> getSchedules({
    String? doctorProfileId,
  }) async {
    final query = (doctorProfileId != null && doctorProfileId.isNotEmpty)
        ? '?doctorProfileId=${Uri.encodeQueryComponent(doctorProfileId)}'
        : '';
    final response = await _send('GET', '/schedules$query');
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }
      if (list is List) {
        var parsed =
            list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (doctorProfileId != null && doctorProfileId.isNotEmpty) {
          final filtered = parsed
              .where((s) => s['doctorProfileId']?.toString() == doctorProfileId)
              .toList();
          if (filtered.isNotEmpty) {
            parsed = filtered;
          }
        }
        return ApiResponse.success(response.statusCode, parsed);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load schedules',
    );
  }

  /// Fetches slots for a schedule from GET /schedules/:id/slots
  Future<ApiResponse<List<Map<String, dynamic>>>> getScheduleSlots(
    String scheduleId, {
    required String fromDate,
    required String toDate,
  }) async {
    final path =
        '/schedules/${Uri.encodeComponent(scheduleId)}/slots?fromDate=${Uri.encodeQueryComponent(fromDate)}&toDate=${Uri.encodeQueryComponent(toDate)}';
    final response = await _send('GET', path);
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }
      if (list is List) {
        final parsed =
            list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        return ApiResponse.success(response.statusCode, parsed);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load schedule slots',
    );
  }

  /// Reschedules an existing appointment via PUT /appointments/:id/reschedule
  Future<ApiResponse<dynamic>> rescheduleAppointment(
    String appointmentId, {
    required String newDate,
    required String newStartTime,
    String? slotId,
    String? reason,
  }) async {
    final formattedTime = tryFormatTo24Hour(newStartTime);
    if (formattedTime == null) {
      return ApiResponse.error(
        400,
        'Please select a valid appointment time slot.',
      );
    }
    final body = <String, dynamic>{
      'appointmentDate': newDate,
      'startTime': formattedTime,
      if (slotId != null && slotId.isNotEmpty) 'slotId': slotId,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    };
    return _send(
      'PUT',
      '/appointments/${Uri.encodeComponent(appointmentId)}/reschedule',
      body: body,
    );
  }

  /// Reschedules and re-fetches the authoritative record from GET /appointments/:id.
  Future<ApiResponse<PatientAppointment>> rescheduleAppointmentAndFetch(
    String appointmentId, {
    required String newDate,
    required String newStartTime,
    String? slotId,
    String? reason,
  }) async {
    final res = await rescheduleAppointment(
      appointmentId,
      newDate: newDate,
      newStartTime: newStartTime,
      slotId: slotId,
      reason: reason,
    );
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to reschedule appointment',
      );
    }

    final payload = _unwrapMap(res.data);
    final updatedId = payload?['id']?.toString().trim();
    final targetId =
        (updatedId != null && updatedId.isNotEmpty) ? updatedId : appointmentId;
    try {
      final hydrated = await getAppointmentById(targetId);
      return ApiResponse.success(200, hydrated);
    } on ApiException catch (e) {
      return ApiResponse.error(e.statusCode, e.message);
    } catch (e) {
      return ApiResponse.error(500, e.toString());
    }
  }

  /// Cancels an appointment via PUT /appointments/:id/cancel
  Future<ApiResponse<dynamic>> cancelAppointment(
    String appointmentId, {
    String? reason,
  }) async {
    final body = {
      'cancellationReason': reason ?? 'Patient request',
    };
    return _send(
      'PUT',
      '/appointments/${Uri.encodeComponent(appointmentId)}/cancel',
      body: body,
    );
  }

  /// Cancels and re-fetches the authoritative record from GET /appointments/:id.
  Future<ApiResponse<PatientAppointment>> cancelAppointmentAndFetch(
    String appointmentId, {
    String? reason,
  }) async {
    final res = await cancelAppointment(appointmentId, reason: reason);
    if (!res.isSuccess) {
      return ApiResponse.error(
        res.statusCode,
        res.errorMessage ?? 'Failed to cancel appointment',
      );
    }
    try {
      final hydrated = await getAppointmentById(appointmentId);
      return ApiResponse.success(200, hydrated);
    } on ApiException catch (e) {
      return ApiResponse.error(e.statusCode, e.message);
    } catch (e) {
      return ApiResponse.error(500, e.toString());
    }
  }
}
