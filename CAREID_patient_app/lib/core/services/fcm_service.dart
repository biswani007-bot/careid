import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../network/api_client.dart';
import '../session/session_manager.dart';

/// Top-level background message handler required by `firebase_messaging`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('FcmService background init error: $e');
  }
  debugPrint('FcmService background message: ${message.messageId}');
}

/// Manages Firebase Cloud Messaging (FCM) permissions, device token lifecycle,
/// and foreground/background message streams without replacing CareID auth.
class FcmService {
  static final FcmService _instance = FcmService._internal();
  factory FcmService() => _instance;
  static FcmService get instance => _instance;

  FcmService._internal();

  final ApiClient _apiClient = ApiClient.instance;
  final SessionManager _sessionManager = SessionManager.instance;

  final StreamController<RemoteMessage> _foregroundMessageController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> _messageOpenedAppController =
      StreamController<RemoteMessage>.broadcast();

  Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundMessageController.stream;
  Stream<RemoteMessage> get onMessageOpenedApp =>
      _messageOpenedAppController.stream;

  bool _initialized = false;
  String? _currentToken;
  RemoteMessage? _pendingMessage;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;

  String? get currentToken => _currentToken;
  bool get isInitialized => _initialized;
  bool get hasPendingMessage => _pendingMessage != null;

  void setPendingMessage(RemoteMessage message) {
    _pendingMessage = message;
  }

  RemoteMessage? consumePendingMessage() {
    final msg = _pendingMessage;
    _pendingMessage = null;
    return msg;
  }

  /// Initializes Firebase, requests notification permission, registers
  /// background/foreground handlers, and syncs the FCM token if authenticated.
  Future<void> initialize() async {
    if (_initialized) return;

    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('FcmService: Firebase.initializeApp failed: $e');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    final messaging = FirebaseMessaging.instance;

    await requestPermission();

    _onMessageSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      _foregroundMessageController.add(message);
    });

    _onMessageOpenedSub =
        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _messageOpenedAppController.add(message);
    });

    _tokenRefreshSub = messaging.onTokenRefresh.listen((String newToken) async {
      _currentToken = newToken;
      if (_sessionManager.isAuthenticated) {
        await registerDeviceToken(newToken);
      }
    });

    try {
      _currentToken = await messaging.getToken();
      debugPrint(
        'FcmService: getToken len=${_currentToken?.length ?? 0}, auth=${_sessionManager.isAuthenticated}',
      );
      if (_currentToken != null &&
          _currentToken!.isNotEmpty &&
          _sessionManager.isAuthenticated) {
        await registerDeviceToken(_currentToken);
      }
    } catch (e) {
      debugPrint('FcmService: Failed to get FCM token: $e');
    }

    try {
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _pendingMessage = initialMessage;
      }
    } catch (e) {
      debugPrint('FcmService: Failed to read getInitialMessage: $e');
    }

    _initialized = true;
  }

  /// Requests notification permissions from the OS.
  Future<NotificationSettings> requestPermission() async {
    return FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
  }

  /// Registers the FCM device token with the CareID backend using CareID JWT.
  Future<bool> registerDeviceToken([String? token]) async {
    if (!_sessionManager.isAuthenticated) {
      debugPrint('FcmService: registerDeviceToken skipped (not authenticated)');
      return false;
    }
    var targetToken = token ?? _currentToken;
    if (targetToken == null || targetToken.isEmpty) {
      try {
        targetToken = await FirebaseMessaging.instance.getToken();
        _currentToken = targetToken;
      } catch (e) {
        debugPrint('FcmService: registerDeviceToken getToken fallback failed: $e');
      }
    }
    if (targetToken == null || targetToken.isEmpty) {
      debugPrint('FcmService: registerDeviceToken skipped (empty token)');
      return false;
    }

    final response = await _apiClient.post(
      '/notifications/device-token',
      body: {
        'token': targetToken,
        'platform': kIsWeb ? 'web' : Platform.operatingSystem,
      },
    );
    debugPrint(
      'FcmService: POST /notifications/device-token status=${response.statusCode} ok=${response.isSuccess}',
    );
    return response.isSuccess;
  }

  /// Revokes the FCM device token on the CareID backend (e.g. on logout).
  Future<bool> revokeDeviceToken([String? token]) async {
    if (!_sessionManager.isAuthenticated) return false;
    final targetToken = token ?? _currentToken;
    if (targetToken == null || targetToken.isEmpty) return false;
    final accessToken = _sessionManager.accessToken;
    if (accessToken == null || accessToken.isEmpty) return false;

    final response = await _apiClient.delete(
      '/notifications/device-token',
      body: {'token': targetToken},
      headers: {HttpHeaders.authorizationHeader: 'Bearer $accessToken'},
      retryOn401: false,
    );
    return response.isSuccess;
  }

  /// Releases stream subscriptions.
  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _onMessageSub?.cancel();
    await _onMessageOpenedSub?.cancel();
    await _foregroundMessageController.close();
    await _messageOpenedAppController.close();
    _initialized = false;
  }
}
