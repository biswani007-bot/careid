import '../../../core/network/api_client.dart';
import '../../../core/session/session_manager.dart';

class NotificationsService {
  static final NotificationsService _instance =
      NotificationsService._internal();
  factory NotificationsService() => _instance;
  static NotificationsService get instance => _instance;

  NotificationsService._internal();

  final ApiClient _client = ApiClient.instance;

  String? _cachedUserId;
  int? _cachedUnreadCount;
  DateTime? _unreadFetchedAt;
  List<Map<String, dynamic>>? _cachedNotifications;

  static const Duration _unreadTtl = Duration(seconds: 10);

  void clearCache() {
    _cachedUserId = null;
    _cachedUnreadCount = null;
    _unreadFetchedAt = null;
    _cachedNotifications = null;
  }

  List<Map<String, dynamic>>? getCachedNotifications() {
    final uid = SessionManager.instance.userId;
    if (uid.isEmpty || _cachedUserId != uid) return null;
    return _cachedNotifications == null
        ? null
        : List<Map<String, dynamic>>.unmodifiable(_cachedNotifications!);
  }

  /// Fetches unread & recent notifications from GET /notifications
  Future<ApiResponse<List<Map<String, dynamic>>>> getNotifications() async {
    final uidAtStart = SessionManager.instance.userId;
    final response = await _client.get('/notifications');
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map && list['data'] is List) {
        list = list['data'];
      }
      if (list is List) {
        final parsed = list
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        if (uidAtStart.isNotEmpty &&
            SessionManager.instance.userId == uidAtStart) {
          _cachedUserId = uidAtStart;
          _cachedNotifications = List<Map<String, dynamic>>.from(parsed);
        }
        return ApiResponse.success(response.statusCode, parsed);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load notifications',
      [],
    );
  }

  /// Fetches notification preferences from GET /notifications/preferences
  Future<ApiResponse<Map<String, dynamic>>> getPreferences() async {
    final response = await _client.get('/notifications/preferences');
    if (response.isSuccess && response.data is Map) {
      return ApiResponse.success(
        response.statusCode,
        Map<String, dynamic>.from(response.data as Map),
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load preferences',
    );
  }

  /// Fetches unread count via GET /notifications/unread-count (10s subject-scoped TTL)
  Future<ApiResponse<int>> getUnreadCount({bool forceRefresh = false}) async {
    final uid = SessionManager.instance.userId;
    if (!forceRefresh &&
        uid.isNotEmpty &&
        _cachedUserId == uid &&
        _cachedUnreadCount != null &&
        _unreadFetchedAt != null &&
        DateTime.now().difference(_unreadFetchedAt!) < _unreadTtl) {
      return ApiResponse.success(200, _cachedUnreadCount!);
    }
    final response = await _client.get('/notifications/unread-count');
    if (response.isSuccess && response.data is Map) {
      final map = response.data as Map;
      final inner = map['data'] is Map ? map['data'] as Map : map;
      final count = (inner['unreadCount'] as num?)?.toInt() ?? 0;
      if (uid.isNotEmpty && SessionManager.instance.userId == uid) {
        _cachedUserId = uid;
        _cachedUnreadCount = count;
        _unreadFetchedAt = DateTime.now();
      }
      return ApiResponse.success(response.statusCode, count);
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load unread count',
      0,
    );
  }

  /// Marks a notification as read via PUT /notifications/:id/read
  Future<ApiResponse<dynamic>> markAsRead(String notificationId) async {
    _unreadFetchedAt = null;
    return await _client.put('/notifications/$notificationId/read');
  }

  /// Marks all notifications as read via PUT /notifications/read-all
  Future<ApiResponse<dynamic>> markAllAsRead() async {
    _unreadFetchedAt = null;
    _cachedUnreadCount = 0;
    return await _client.put('/notifications/read-all');
  }

  /// Updates notification channel preferences via PUT /notifications/preferences
  Future<ApiResponse<dynamic>> updatePreferences(
    Map<String, dynamic> preferences,
  ) async {
    return await _client.put('/notifications/preferences', body: preferences);
  }
}
