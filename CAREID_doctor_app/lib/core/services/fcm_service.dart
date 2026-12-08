import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

import '../network/api_client.dart';
import '../services/session_service.dart';

/// Top-level background message handler required by `firebase_messaging`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('FCM background init skipped: $e');
  }
  debugPrint('FCM background message received: ${message.messageId}');
}

/// Manages Firebase Cloud Messaging (FCM) permissions, device token registration,
/// and foreground/background message streams without replacing CareID JWT auth.
class FcmService {
  static final FcmService _instance = FcmService._internal();
  factory FcmService() => _instance;
  static FcmService get instance => _instance;
  FcmService._internal();

  static const String _deviceTokenEndpoint = '/notifications/device-token';

  final ApiClient _apiClient = ApiClient();
  final SessionService _session = SessionService();

  final StreamController<RemoteMessage> _foregroundMessageController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> _messageOpenedController =
      StreamController<RemoteMessage>.broadcast();

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;

  String? _currentToken;
  bool _initialized = false;
  RemoteMessage? _initialMessage;

  RemoteMessage? consumeInitialMessage() {
    final msg = _initialMessage;
    _initialMessage = null;
    return msg;
  }

  Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundMessageController.stream;
  Stream<RemoteMessage> get onMessageOpenedApp =>
      _messageOpenedController.stream;
  String? get currentToken => _currentToken;

  /// Initializes Firebase (if not already initialized), registers the background
  /// handler, requests notification permission, and binds message/token listeners.
  Future<void> initialize() async {
    if (_initialized) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
    } catch (e) {
      debugPrint('FcmService.initialize: Firebase init failed: $e');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    unawaited(requestPermission());

    final messaging = FirebaseMessaging.instance;

    _onMessageSub = FirebaseMessaging.onMessage.listen((message) {
      _foregroundMessageController.add(message);
    });

    _onMessageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((
      message,
    ) {
      _messageOpenedController.add(message);
    });

    _initialMessage = await messaging.getInitialMessage();
    if (_initialMessage != null) {
      _messageOpenedController.add(_initialMessage!);
    }

    _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) async {
      _currentToken = newToken;
      await registerDeviceToken(token: newToken);
    });

    _initialized = true;
    unawaited(registerDeviceToken());
  }

  /// Requests OS notification permissions.
  Future<NotificationSettings> requestPermission() async {
    final messaging = FirebaseMessaging.instance;
    return messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
  }

  /// Registers or refreshes the FCM device token with the CareID backend using
  /// the active CareID JWT. No-ops if the user is not authenticated.
  Future<bool> registerDeviceToken({String? token}) async {
    final accessToken = await _session.getAccessToken();
    if (accessToken == null || accessToken.isEmpty) {
      return false;
    }

    try {
      final fcmToken = token ?? await FirebaseMessaging.instance.getToken();
      if (fcmToken == null || fcmToken.isEmpty) {
        return false;
      }
      _currentToken = fcmToken;

      await _apiClient.post<dynamic>(
        _deviceTokenEndpoint,
        body: {
          'token': fcmToken,
          'platform': _resolvePlatform(),
        },
        requiresAuth: true,
      );
      return true;
    } catch (e) {
      debugPrint('FcmService.registerDeviceToken failed: $e');
      return false;
    }
  }

  /// Revokes the current FCM device token from the CareID backend (e.g. on logout).
  Future<bool> revokeDeviceToken({String? token}) async {
    final accessToken = await _session.getAccessToken();
    if (accessToken == null || accessToken.isEmpty) {
      return false;
    }

    try {
      final fcmToken =
          token ?? _currentToken ?? await FirebaseMessaging.instance.getToken();
      if (fcmToken == null || fcmToken.isEmpty) {
        return false;
      }

      await _apiClient.delete<dynamic>(
        _deviceTokenEndpoint,
        body: {'token': fcmToken},
        requiresAuth: true,
      );
      _currentToken = null;
      return true;
    } catch (e) {
      debugPrint('FcmService.revokeDeviceToken failed: $e');
      return false;
    }
  }

  String _resolvePlatform() {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return 'unknown';
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _onMessageSub?.cancel();
    await _onMessageOpenedSub?.cancel();
    await _foregroundMessageController.close();
    await _messageOpenedController.close();
    _initialized = false;
  }
}
