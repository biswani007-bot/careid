import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Recorded HTTP request metadata for opaque-box `app_journey/` assertions.
class RecordedMockRequest {
  final String method;
  final Uri url;
  final Map<String, String> headers;
  final String body;

  RecordedMockRequest({
    required this.method,
    required this.url,
    required this.headers,
    required this.body,
  });
}

/// Deterministic `package:http/testing.dart` MockClient router for `app_journey/` tests.
///
/// Ready for M5 binding once M2 exposes `ApiClient.testHttpClient`:
/// ```dart
/// ApiClient.testHttpClient = mockRouter.client;
/// ```
/// Zero external packages added (`package:http` is already a direct dependency).
class E2eAppJourneyMockRouter {
  final List<Map<String, dynamic>> appointments;
  final Map<String, Map<String, dynamic>> referralsById;
  final Map<String, List<Map<String, dynamic>>> availableSlotsByDate;
  final List<RecordedMockRequest> recordedRequests = [];

  int? injectOverviewStatusCode;
  int? injectDetailsStatusCode;
  int? injectCancelStatusCode;
  int? injectRescheduleStatusCode;
  int? injectReferralStatusCode;
  int? injectPatientStatusCode;

  E2eAppJourneyMockRouter({
    required List<Map<String, dynamic>> initialAppointments,
    Map<String, Map<String, dynamic>>? referralsById,
    Map<String, List<Map<String, dynamic>>>? availableSlotsByDate,
  })  : appointments = initialAppointments.map((e) => Map<String, dynamic>.from(e)).toList(),
        referralsById = referralsById ?? {},
        availableSlotsByDate = availableSlotsByDate ?? {};

  http.Client createClient() {
    return MockClient((http.Request request) async {
      recordedRequests.add(
        RecordedMockRequest(
          method: request.method.toUpperCase(),
          url: request.url,
          headers: Map<String, String>.from(request.headers),
          body: request.body,
        ),
      );
      return _dispatch(request);
    });
  }

  http.Response _envelope(int statusCode, dynamic data, {String message = 'OK'}) {
    return http.Response(
      jsonEncode({
        'success': statusCode >= 200 && statusCode < 300,
        'statusCode': statusCode,
        'message': message,
        'data': data,
        'meta': {'timestamp': DateTime.now().toUtc().toIso8601String()},
      }),
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  http.Response _error(int statusCode, String message, String path) {
    return http.Response(
      jsonEncode({
        'success': false,
        'statusCode': statusCode,
        'error': statusCode == 403
            ? 'Forbidden'
            : statusCode == 404
                ? 'Not Found'
                : statusCode == 409
                    ? 'Conflict'
                    : 'Error',
        'message': message,
        'meta': {'timestamp': DateTime.now().toUtc().toIso8601String(), 'path': path},
      }),
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  Future<http.Response> _dispatch(http.Request req) async {
    final path = req.url.path;
    final method = req.method.toUpperCase();

    if (method == 'GET' &&
        (path.endsWith('/appointments/my/doctor') ||
            path.endsWith('/appointments/doctor/my-appointments') ||
            path.endsWith('/appointments/doctor/me'))) {
      if (injectOverviewStatusCode != null) {
        return _error(injectOverviewStatusCode!, 'Injected overview error', path);
      }
      return _envelope(200, {
        'items': appointments,
        'total': appointments.length,
        'page': 1,
        'limit': 50,
      });
    }

    final apptCancelMatch = RegExp(r'/appointments/([^/]+)/cancel$').firstMatch(path);
    if (apptCancelMatch != null && (method == 'PUT' || method == 'PATCH')) {
      if (injectCancelStatusCode != null) {
        return _error(injectCancelStatusCode!, 'Injected cancel error', path);
      }
      final id = apptCancelMatch.group(1)!;
      final idx = appointments.indexWhere((a) => a['id'] == id);
      if (idx == -1) return _error(404, 'Appointment not found', path);

      final body = req.body.isNotEmpty
          ? (jsonDecode(req.body) as Map<String, dynamic>)
          : <String, dynamic>{};
      final reason = body['cancellationReason']?.toString().trim() ?? '';
      if (reason.isEmpty) {
        return _error(400, 'cancellationReason is required', path);
      }
      final appt = Map<String, dynamic>.from(appointments[idx]);
      if (appt['status'] == 'CANCELLED') {
        return _error(409, 'Appointment is already cancelled', path);
      }
      appt['status'] = 'CANCELLED';
      appt['cancellationReason'] = reason;
      appt['cancelledAt'] = DateTime.now().toUtc().toIso8601String();
      appointments[idx] = appt;

      final ref = appt['referral'] as Map<String, dynamic>?;
      final canReturn = body['returnReferral'] == true &&
          appt['bookingSource'] == 'REFERRAL' &&
          ref != null &&
          ref['referringDoctor'] != null;

      return _envelope(200, {
        'appointment': appt,
        'dispatchStatus': {
          'appointmentCancelled': true,
          'slotReleased': true,
          'patientNotified': true,
          'referralReturned': canReturn,
          'notificationsSent': ['patient-in-app'],
        },
      });
    }

    final apptReschedMatch = RegExp(r'/appointments/([^/]+)/reschedule$').firstMatch(path);
    if (apptReschedMatch != null && (method == 'PUT' || method == 'PATCH')) {
      if (injectRescheduleStatusCode != null) {
        return _error(injectRescheduleStatusCode!, 'Injected reschedule error', path);
      }
      final id = apptReschedMatch.group(1)!;
      final idx = appointments.indexWhere((a) => a['id'] == id);
      if (idx == -1) return _error(404, 'Appointment not found', path);
      final body = req.body.isNotEmpty
          ? (jsonDecode(req.body) as Map<String, dynamic>)
          : <String, dynamic>{};
      final appt = Map<String, dynamic>.from(appointments[idx]);
      appt['appointmentDate'] = body['appointmentDate'] ?? body['newDate'] ?? appt['appointmentDate'];
      appt['startTime'] = body['startTime'] ?? body['newStartTime'] ?? appt['startTime'];
      appt['endTime'] = body['endTime'] ?? body['newEndTime'] ?? appt['endTime'];
      appt['status'] = 'RESCHEDULED';
      appointments[idx] = appt;
      return _envelope(200, appt);
    }

    final apptDetailMatch = RegExp(r'/appointments/([^/]+)$').firstMatch(path);
    if (apptDetailMatch != null && method == 'GET') {
      if (injectDetailsStatusCode != null) {
        return _error(injectDetailsStatusCode!, 'Injected detail error', path);
      }
      final id = apptDetailMatch.group(1)!;
      final found = appointments.where((a) => a['id'] == id).toList();
      if (found.isEmpty) return _error(404, 'Appointment not found', path);
      return _envelope(200, found.first);
    }

    final refDetailMatch = RegExp(r'/referrals/([^/]+)$').firstMatch(path);
    if (refDetailMatch != null && method == 'GET') {
      if (injectReferralStatusCode != null) {
        return _error(injectReferralStatusCode!, 'Injected referral error', path);
      }
      final id = refDetailMatch.group(1)!;
      final ref = referralsById[id];
      if (ref == null) return _error(404, 'Referral not found', path);
      return _envelope(200, ref);
    }

    final docPatMatch = RegExp(r'/doctors/patients/([^/]+)$').firstMatch(path);
    if (docPatMatch != null && method == 'GET') {
      if (injectPatientStatusCode != null) {
        return _error(injectPatientStatusCode!, 'Injected patient error', path);
      }
      final pid = docPatMatch.group(1)!;
      for (final a in appointments) {
        final pat = a['patient'] as Map<String, dynamic>?;
        if (pat != null && pat['id'] == pid) {
          return _envelope(200, {
            ...pat,
            'clinicalAlerts': a['clinicalAlerts'] ?? [],
          });
        }
      }
      return _error(404, 'Patient not found', path);
    }

    if (method == 'GET' && path.endsWith('/doctors/me')) {
      return _envelope(200, {
        'id': 'doc-e2e-001',
        'fullName': 'Dr. E2E Attending',
        'primarySpecialization': 'Cardiology',
      });
    }

    if (method == 'GET' && (path.contains('/schedules/me/slots') || path.contains('/availability'))) {
      final date = req.url.queryParameters['fromDate'] ?? '';
      return _envelope(200, {
        'timezone': 'America/New_York',
        'slots': availableSlotsByDate[date] ?? [],
      });
    }

    return _error(404, 'Mock route not found: $method $path', path);
  }
}
