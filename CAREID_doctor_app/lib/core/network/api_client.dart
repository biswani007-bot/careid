import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart'
    show Uint8List, debugPrint, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import '../constants/api_constants.dart';
import '../routes/app_routes.dart';
import '../services/session_service.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String? error;
  final String? errorCode;
  final String? path;

  ApiException({
    required this.statusCode,
    required this.message,
    this.error,
    this.errorCode,
    this.path,
  });

  @override
  String toString() => message;
}

class ApiResponse<T> {
  final bool success;
  final int statusCode;
  final String message;
  final T? data;
  final Map<String, dynamic>? meta;

  ApiResponse({
    required this.success,
    required this.statusCode,
    required this.message,
    this.data,
    this.meta,
  });

  factory ApiResponse.fromJson(
    Map<String, dynamic> json,
    T Function(dynamic)? fromJsonT,
  ) {
    return ApiResponse<T>(
      success: json['success'] ?? false,
      statusCode: json['statusCode'] ?? 200,
      message: json['message'] ?? '',
      data: json['data'] != null && fromJsonT != null
          ? fromJsonT(json['data'])
          : json['data'] as T?,
      meta: json['meta'] as Map<String, dynamic>?,
    );
  }
}

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;
  ApiClient._internal();

  final SessionService _session = SessionService();
  final http.Client _httpClient = _createHttpClient();
  static final Random _jitterRandom = Random();
  Completer<bool>? _refreshCompleter;

  static http.Client _createHttpClient() {
    final ioClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..idleTimeout = const Duration(seconds: 30);
    return IOClient(ioClient);
  }

  @visibleForTesting
  static http.Client? testHttpClient;

  bool get hasTestHttpClient => testHttpClient != null;

  http.Client get _activeClient => testHttpClient ?? _httpClient;

  static const Duration _timeout = Duration(seconds: 12);

  Uri _buildUri(String path, [Map<String, dynamic>? queryParameters]) {
    final String cleanPath = path.startsWith('/') ? path : '/$path';
    final fullUrl = '${ApiConstants.baseUrl}$cleanPath';
    if (queryParameters == null || queryParameters.isEmpty) {
      return Uri.parse(fullUrl);
    }
    final cleanParams = <String, String>{};
    queryParameters.forEach((key, value) {
      if (value != null) {
        cleanParams[key] = value.toString();
      }
    });
    return Uri.parse(fullUrl).replace(queryParameters: cleanParams);
  }

  Future<Map<String, String>> _headers({bool requiresAuth = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (requiresAuth) {
      final token = await _session.getAccessToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  static bool get isTestEnvironment {
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  Future<void> _backoffWithJitter(int attempt) async {
    final baseMs = attempt == 0 ? 250 : 650;
    final jitterMs = _jitterRandom.nextInt(150);
    await Future<void>.delayed(Duration(milliseconds: baseMs + jitterMs));
  }

  Future<http.Response> _executeWithRefresh(
    Future<http.Response> Function() requestFn, {
    bool allowRetry = false,
  }) async {
    if (isTestEnvironment && testHttpClient == null) {
      throw ApiException(
        statusCode: 0,
        message: 'Network execution disabled in test environment.',
      );
    }

    const int maxTransientRetries = 3;
    for (int attempt = 0; attempt <= maxTransientRetries; attempt++) {
      final String attemptBaseUrl = ApiConstants.baseUrl;
      try {
        final response = await requestFn().timeout(_timeout);
        if (response.statusCode == 401) {
          final refreshed = await _refreshToken();
          if (refreshed) {
            return await requestFn().timeout(_timeout);
          }
        }
        if (allowRetry &&
            attempt < maxTransientRetries &&
            (response.statusCode == 502 ||
                response.statusCode == 503 ||
                response.statusCode == 504)) {
          await _backoffWithJitter(attempt);
          continue;
        }
        return response;
      } on SocketException catch (e) {
        debugPrint(
          '[DoctorApiClient] SocketException (attempt $attempt): ${e.message}',
        );
        if (attempt < maxTransientRetries) {
          final switched = ApiConstants.switchToNextLocalFallback(
            attemptBaseUrl,
          );
          if (switched || allowRetry) {
            if (!switched) {
              await _backoffWithJitter(attempt);
            }
            continue;
          }
        }
        throw ApiException(
          statusCode: 0,
          message:
              'Unable to reach CareID server. Please check your connection and try again.',
        );
      } on HttpException catch (e) {
        debugPrint(
          '[DoctorApiClient] HttpException (attempt $attempt): ${e.message}',
        );
        if (attempt < maxTransientRetries) {
          final switched = ApiConstants.switchToNextLocalFallback(
            attemptBaseUrl,
          );
          if (switched || allowRetry) {
            if (!switched) {
              await _backoffWithJitter(attempt);
            }
            continue;
          }
        }
        throw ApiException(
          statusCode: 0,
          message: 'Connection to CareID was interrupted. Please tap Retry.',
        );
      } on http.ClientException catch (e) {
        debugPrint(
          '[DoctorApiClient] ClientException (attempt $attempt): ${e.message}',
        );
        if (attempt < maxTransientRetries) {
          final switched = ApiConstants.switchToNextLocalFallback(
            attemptBaseUrl,
          );
          if (switched || allowRetry) {
            if (!switched) {
              await _backoffWithJitter(attempt);
            }
            continue;
          }
        }
        throw ApiException(
          statusCode: 0,
          message: 'Connection to CareID was interrupted. Please tap Retry.',
        );
      } on TimeoutException catch (e) {
        debugPrint(
          '[DoctorApiClient] TimeoutException (attempt $attempt): ${e.message}',
        );
        if (attempt < maxTransientRetries) {
          final switched = ApiConstants.switchToNextLocalFallback(
            attemptBaseUrl,
          );
          if (switched || allowRetry) {
            if (!switched) {
              await _backoffWithJitter(attempt);
            }
            continue;
          }
        }
        throw ApiException(
          statusCode: 408,
          message:
              'The CareID server is taking longer than expected. Please try again.',
        );
      }
    }

    throw ApiException(
      statusCode: 0,
      message:
          'Unable to reach CareID server. Please check your connection and try again.',
    );
  }

  Future<bool> _refreshToken() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    _refreshCompleter = Completer<bool>();
    try {
      final result = await _attemptRefreshToken();
      _refreshCompleter!.complete(result);
      return result;
    } catch (_) {
      _refreshCompleter!.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  Future<bool> _attemptRefreshToken() async {
    final refreshToken = await _session.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return false;
    }
    try {
      final uri = _buildUri(ApiConstants.tokenRefresh);
      final response = await _activeClient
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body['success'] == true && body['data'] != null) {
          final newAccessToken = body['data']['accessToken'] as String?;
          final newRefreshToken =
              body['data']['refreshToken'] as String? ?? refreshToken;
          if (newAccessToken != null) {
            await _session.saveAuthTokens(
              accessToken: newAccessToken,
              refreshToken: newRefreshToken,
            );
            return true;
          }
        }
      }
      await _session.clearSession();
      AppRoutes.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.login,
        (route) => false,
      );
      return false;
    } catch (_) {
      return false;
    }
  }

  ApiResponse<T> _processResponse<T>(
    http.Response response,
    T Function(dynamic)? fromJsonT,
  ) {
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (e) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Invalid response format from server: ${response.body}',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Server returned unexpected response structure.',
      );
    }

    final success = decoded['success'] == true;
    final statusCode = decoded['statusCode'] ?? response.statusCode;
    final message = decoded['message']?.toString() ?? 'Operation completed';
    final error = decoded['error']?.toString();
    final errorCode = decoded['errorCode']?.toString();
    final path = decoded['meta']?['path']?.toString();

    if (!success || statusCode >= 400) {
      throw ApiException(
        statusCode: statusCode,
        message: message.isNotEmpty
            ? message
            : (error ?? 'Request failed with status $statusCode'),
        error: error,
        errorCode: errorCode,
        path: path,
      );
    }

    return ApiResponse.fromJson(decoded, fromJsonT);
  }

  // HTTP GET
  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
    T Function(dynamic)? fromJsonT,
  }) async {
    final response = await _executeWithRefresh(() async {
      final uri = _buildUri(path, queryParameters);
      final headers = await _headers(requiresAuth: requiresAuth);
      return _activeClient.get(uri, headers: headers);
    }, allowRetry: true);
    return _processResponse<T>(response, fromJsonT);
  }

  // HTTP GET BYTES (Binary Stream)
  Future<Uint8List?> getBytes(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
  }) async {
    final response = await _executeWithRefresh(() async {
      final uri = _buildUri(path, queryParameters);
      final headers = await _headers(requiresAuth: requiresAuth);
      return _activeClient.get(uri, headers: headers);
    }, allowRetry: true);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    return null;
  }

  /// Fetches an arbitrary full or relative backend URL with automatic 401 token
  /// refresh and transient retry handling.
  Future<http.Response> getRawUrl(
    String url, {
    bool requiresAuth = true,
  }) async {
    return _executeWithRefresh(() async {
      final resolvedUrl = _resolveRawUrl(url);
      final headers = await _headers(requiresAuth: requiresAuth);
      return _activeClient.get(Uri.parse(resolvedUrl), headers: headers);
    }, allowRetry: true);
  }

  String _resolveRawUrl(String raw) {
    final s = raw.trim();
    if (s.startsWith('http://') || s.startsWith('https://')) {
      final parsed = Uri.tryParse(s);
      if (parsed != null &&
          (parsed.host == '127.0.0.1' ||
              parsed.host == 'localhost' ||
              parsed.host == '10.0.2.2' ||
              parsed.host.startsWith('10.') ||
              parsed.host.startsWith('192.168.'))) {
        final activeUri = Uri.parse(ApiConstants.baseUrl);
        return parsed
            .replace(
              scheme: activeUri.scheme,
              host: activeUri.host,
              port: activeUri.port,
            )
            .toString();
      }
      return s;
    }
    var base = ApiConstants.baseUrl;
    if (base.endsWith('/api/v1') && s.startsWith('/api/v1/')) {
      base = base.substring(0, base.length - '/api/v1'.length);
    } else if (base.endsWith('/') && s.startsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    return s.startsWith('/') ? '$base$s' : '$base/$s';
  }

  // HTTP POST
  Future<ApiResponse<T>> post<T>(
    String path, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
    T Function(dynamic)? fromJsonT,
  }) async {
    final bool isIdempotent = body is Map && body['clientMessageId'] != null;
    final response = await _executeWithRefresh(() async {
      final uri = _buildUri(path, queryParameters);
      final headers = await _headers(requiresAuth: requiresAuth);
      return _activeClient.post(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );
    }, allowRetry: isIdempotent);
    return _processResponse<T>(response, fromJsonT);
  }

  // HTTP PUT
  Future<ApiResponse<T>> put<T>(
    String path, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
    T Function(dynamic)? fromJsonT,
  }) async {
    final response = await _executeWithRefresh(() async {
      final uri = _buildUri(path, queryParameters);
      final headers = await _headers(requiresAuth: requiresAuth);
      return _activeClient.put(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );
    });
    return _processResponse<T>(response, fromJsonT);
  }

  // HTTP PATCH
  Future<ApiResponse<T>> patch<T>(
    String path, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
    T Function(dynamic)? fromJsonT,
  }) async {
    final response = await _executeWithRefresh(() async {
      final uri = _buildUri(path, queryParameters);
      final headers = await _headers(requiresAuth: requiresAuth);
      return _activeClient.patch(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );
    });
    return _processResponse<T>(response, fromJsonT);
  }

  // HTTP DELETE
  Future<ApiResponse<T>> delete<T>(
    String path, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
    T Function(dynamic)? fromJsonT,
  }) async {
    final response = await _executeWithRefresh(() async {
      final uri = _buildUri(path, queryParameters);
      final headers = await _headers(requiresAuth: requiresAuth);
      return _activeClient.delete(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );
    });
    return _processResponse<T>(response, fromJsonT);
  }

  // HTTP Multipart Upload
  Future<ApiResponse<T>> uploadMultipart<T>(
    String path, {
    required String filePath,
    required String fileFieldName,
    Map<String, String>? fields,
    bool requiresAuth = true,
    T Function(dynamic)? fromJsonT,
  }) async {
    final uri = _buildUri(path);
    final request = http.MultipartRequest('POST', uri);

    if (requiresAuth) {
      final token = await _session.getAccessToken();
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
    }
    request.headers['Accept'] = 'application/json';

    if (fields != null) {
      request.fields.addAll(fields);
    }

    final multipartFile = await http.MultipartFile.fromPath(
      fileFieldName,
      filePath,
    );
    request.files.add(multipartFile);

    if (isTestEnvironment && testHttpClient == null) {
      throw ApiException(
        statusCode: 0,
        message: 'Network execution disabled in test environment.',
      );
    }

    try {
      final streamedResponse = await _activeClient
          .send(request)
          .timeout(_timeout);
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse<T>(response, fromJsonT);
    } on SocketException {
      throw ApiException(
        statusCode: 0,
        message: 'No internet connection or cannot reach CareID backend.',
      );
    } on TimeoutException {
      throw ApiException(
        statusCode: 408,
        message: 'Connection timed out. Please try again.',
      );
    }
  }
}
