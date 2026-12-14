import '../../../core/network/api_client.dart';

/// Returns true when [rawName] has no actual doctor name beyond a bare title.
bool isMissingDoctorName(String? rawName) {
  if (rawName == null) return true;
  final stripped = rawName
      .trim()
      .replaceFirst(RegExp(r'^(dr\.?\s*)+', caseSensitive: false), '')
      .trim();
  if (stripped.isEmpty) return true;
  final lower = stripped.toLowerCase();
  return lower == 'null' ||
      lower == 'undefined' ||
      lower == 'doctor' ||
      lower == 'attending physician';
}

/// Formats a doctor's display name with a single `Dr.` prefix, or `'Doctor'` if unavailable.
String formatDoctorDisplayName(
  String? rawName, {
  String? firstName,
  String? lastName,
}) {
  String? candidate;
  if (!isMissingDoctorName(rawName)) {
    candidate = rawName!
        .trim()
        .replaceFirst(RegExp(r'^(dr\.?\s*)+', caseSensitive: false), '')
        .trim();
  } else {
    final combined = [firstName, lastName]
        .where((part) => part != null && part.trim().isNotEmpty)
        .map((part) => part!.trim())
        .join(' ')
        .replaceFirst(RegExp(r'^(dr\.?\s*)+', caseSensitive: false), '')
        .trim();
    if (!isMissingDoctorName(combined)) {
      candidate = combined;
    }
  }

  if (candidate == null || candidate.isEmpty) {
    return 'Doctor';
  }
  return 'Dr. $candidate';
}

/// Safely extracts the avatar initial from a formatted doctor name.
String doctorAvatarInitial(String? displayName) {
  if (displayName == null || displayName.trim().isEmpty) return 'D';
  final stripped = displayName
      .trim()
      .replaceFirst(RegExp(r'^(dr\.?\s*)+', caseSensitive: false), '')
      .trim();
  if (stripped.isEmpty) return 'D';
  return stripped[0].toUpperCase();
}

class PatientChatMessage {
  final String id;
  final String conversationId;
  final String senderUserId;
  final String senderRole;
  final String content;
  final bool isRead;
  final String createdAt;

  const PatientChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderUserId,
    required this.senderRole,
    required this.content,
    required this.isRead,
    required this.createdAt,
  });

  bool get isFromPatient => senderRole.toUpperCase() == 'PATIENT';

  factory PatientChatMessage.fromJson(Map<String, dynamic> json) {
    return PatientChatMessage(
      id: json['id']?.toString() ?? '',
      conversationId: json['conversationId']?.toString() ?? '',
      senderUserId: json['senderUserId']?.toString() ?? '',
      senderRole: json['senderRole']?.toString() ?? 'PATIENT',
      content: json['content']?.toString() ?? json['text']?.toString() ?? '',
      isRead: json['isRead'] == true,
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}

class PatientChatConversation {
  final String id;
  final String patientProfileId;
  final String doctorId;
  final String doctorName;
  final String? subject;
  final String lastMessageAt;
  final PatientChatMessage? lastMessage;
  final int unreadCount;

  const PatientChatConversation({
    required this.id,
    required this.patientProfileId,
    required this.doctorId,
    required this.doctorName,
    this.subject,
    required this.lastMessageAt,
    this.lastMessage,
    required this.unreadCount,
  });

  PatientChatConversation copyWith({String? doctorName}) {
    return PatientChatConversation(
      id: id,
      patientProfileId: patientProfileId,
      doctorId: doctorId,
      doctorName: doctorName ?? this.doctorName,
      subject: subject,
      lastMessageAt: lastMessageAt,
      lastMessage: lastMessage,
      unreadCount: unreadCount,
    );
  }

  factory PatientChatConversation.fromJson(Map<String, dynamic> json) {
    final rawLast = json['lastMessage'];
    final docProfile = json['doctorProfile'] is Map
        ? json['doctorProfile'] as Map
        : (json['doctor'] is Map ? json['doctor'] as Map : null);
    final docUser = docProfile?['user'] is Map
        ? docProfile!['user'] as Map
        : null;

    final topDoctorName = json['doctorName']?.toString();
    final profileDoctorName =
        docProfile?['fullName']?.toString() ??
        docUser?['fullName']?.toString();
    final rawDoctorName = !isMissingDoctorName(topDoctorName)
        ? topDoctorName
        : profileDoctorName;
    final firstName =
        docProfile?['firstName']?.toString() ??
        docUser?['firstName']?.toString();
    final lastName =
        docProfile?['lastName']?.toString() ??
        docUser?['lastName']?.toString();

    return PatientChatConversation(
      id: json['id']?.toString() ?? '',
      patientProfileId: json['patientProfileId']?.toString() ?? '',
      doctorId: json['doctorId']?.toString() ?? '',
      doctorName: formatDoctorDisplayName(
        rawDoctorName,
        firstName: firstName,
        lastName: lastName,
      ),
      subject: json['subject']?.toString(),
      lastMessageAt: json['lastMessageAt']?.toString() ?? '',
      lastMessage: rawLast is Map<String, dynamic>
          ? PatientChatMessage.fromJson(rawLast)
          : null,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class AuthorizedChatDoctor {
  final String doctorId;
  final String doctorName;
  final String specialty;

  const AuthorizedChatDoctor({
    required this.doctorId,
    required this.doctorName,
    required this.specialty,
  });
}

class PatientMessagingService {
  final ApiClient _client;

  PatientMessagingService({ApiClient? client})
      : _client = client ?? ApiClient.instance;

  dynamic _unwrap(dynamic raw) {
    if (raw is Map && raw.containsKey('data')) {
      return raw['data'];
    }
    return raw;
  }

  Future<List<PatientChatConversation>> getConversations() async {
    final res = await _client.get('/conversations');
    if (!res.isSuccess) {
      throw Exception(res.errorMessage ?? 'Failed to load conversations');
    }
    final data = _unwrap(res.data);
    if (data is! List) return [];

    final conversations = data
        .whereType<Map<String, dynamic>>()
        .map(PatientChatConversation.fromJson)
        .toList();

    final missingDoctorIds = conversations
        .where((c) => isMissingDoctorName(c.doctorName) && c.doctorId.isNotEmpty)
        .map((c) => c.doctorId)
        .toSet();

    if (missingDoctorIds.isEmpty) {
      return conversations;
    }

    final resolvedNames = await _resolveMissingDoctorNames(missingDoctorIds);
    if (resolvedNames.isEmpty) {
      return conversations;
    }

    return conversations.map((conv) {
      final resolved = resolvedNames[conv.doctorId];
      if (resolved != null && isMissingDoctorName(conv.doctorName)) {
        return conv.copyWith(doctorName: resolved);
      }
      return conv;
    }).toList();
  }

  Future<Map<String, String>> _resolveMissingDoctorNames(
    Set<String> doctorIds,
  ) async {
    final Map<String, String> resolved = {};

    // 1. Check authorized doctors from patient appointments
    try {
      final authDocs = await getAuthorizedDoctors();
      for (final d in authDocs) {
        if (doctorIds.contains(d.doctorId) && !isMissingDoctorName(d.doctorName)) {
          resolved[d.doctorId] = formatDoctorDisplayName(d.doctorName);
        }
      }
    } catch (_) {}

    final remaining = doctorIds.difference(resolved.keys.toSet());
    if (remaining.isEmpty) return resolved;

    // 2. Check verified doctors directory endpoint
    try {
      final res = await _client.get('/doctors?limit=100&status=VERIFIED&practiceType=ALL');
      if (res.isSuccess) {
        final raw = _unwrap(res.data);
        final list = raw is List
            ? raw
            : (raw is Map && raw['doctors'] is List
                ? raw['doctors'] as List
                : (raw is Map && raw['items'] is List
                    ? raw['items'] as List
                    : <dynamic>[]));
        for (final item in list) {
          if (item is! Map) continue;
          final id = item['id']?.toString() ?? '';
          final userId = item['userId']?.toString() ?? '';
          final matchedId = remaining.contains(id)
              ? id
              : (remaining.contains(userId) ? userId : null);
          if (matchedId == null) continue;
          final userMap = item['user'] is Map ? item['user'] as Map : null;
          final formatted = formatDoctorDisplayName(
            item['fullName']?.toString() ?? userMap?['fullName']?.toString(),
            firstName:
                item['firstName']?.toString() ?? userMap?['firstName']?.toString(),
            lastName:
                item['lastName']?.toString() ?? userMap?['lastName']?.toString(),
          );
          if (!isMissingDoctorName(formatted)) {
            resolved[matchedId] = formatted;
          }
        }
      }
    } catch (_) {}

    return resolved;
  }

  Future<PatientChatConversation> createConversation({
    required String doctorId,
    String? subject,
    String? initialMessage,
    String? clientMessageId,
  }) async {
    final res = await _client.post('/conversations', body: {
      'participantId': doctorId,
      if (subject != null && subject.isNotEmpty) 'subject': subject,
      if (initialMessage != null && initialMessage.isNotEmpty)
        'initialMessage': initialMessage,
      if (clientMessageId != null && clientMessageId.isNotEmpty)
        'clientMessageId': clientMessageId,
    });
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! Map<String, dynamic>) {
      throw Exception(res.errorMessage ?? 'Failed to start conversation');
    }
    return PatientChatConversation.fromJson(unwrapped);
  }

  Future<List<PatientChatMessage>> getMessages(String conversationId) async {
    final res = await _client.get('/conversations/$conversationId/messages');
    if (!res.isSuccess) {
      throw Exception(res.errorMessage ?? 'Failed to load messages');
    }
    final data = _unwrap(res.data);
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map(PatientChatMessage.fromJson)
          .toList();
    }
    return [];
  }

  Future<PatientChatMessage> sendMessage(
    String conversationId,
    String content, {
    String? clientMessageId,
  }) async {
    final res = await _client.post(
      '/conversations/$conversationId/messages',
      body: {
        'content': content,
        if (clientMessageId != null && clientMessageId.isNotEmpty)
          'clientMessageId': clientMessageId,
      },
    );
    final unwrapped = _unwrap(res.data);
    if (!res.isSuccess || unwrapped is! Map<String, dynamic>) {
      throw Exception(res.errorMessage ?? 'Failed to send message');
    }
    return PatientChatMessage.fromJson(unwrapped);
  }

  Future<bool> markAsRead(String conversationId) async {
    try {
      final res = await _client.put(
        '/conversations/$conversationId/read',
        body: const {},
      );
      return res.isSuccess;
    } catch (_) {
      return false;
    }
  }

  Future<List<AuthorizedChatDoctor>> getAuthorizedDoctors() async {
    final res = await _client.get('/appointments');
    if (!res.isSuccess) return [];
    final raw = _unwrap(res.data);
    final list = raw is List
        ? raw
        : (raw is Map && raw['appointments'] is List
            ? raw['appointments'] as List
            : <dynamic>[]);

    final Map<String, AuthorizedChatDoctor> unique = {};
    for (final item in list) {
      if (item is! Map) continue;
      final status = item['status']?.toString().toUpperCase() ?? '';
      if (status == 'CANCELLED' || status == 'REJECTED') continue;
      final doc = item['doctorProfile'] ?? item['doctor'];
      final doctorId = item['doctorProfileId']?.toString() ??
          (doc is Map ? doc['id']?.toString() : null) ??
          '';
      if (doctorId.isEmpty || unique.containsKey(doctorId)) continue;
      final docUser = doc is Map && doc['user'] is Map ? doc['user'] as Map : null;
      final rawName = (doc is Map ? doc['fullName']?.toString() : null) ??
          item['doctorName']?.toString();
      final name = formatDoctorDisplayName(
        rawName,
        firstName: (doc is Map ? doc['firstName']?.toString() : null) ??
            docUser?['firstName']?.toString(),
        lastName: (doc is Map ? doc['lastName']?.toString() : null) ??
            docUser?['lastName']?.toString(),
      );
      final specialty = (doc is Map
              ? (doc['primarySpecialization']?.toString() ??
                  doc['specialization']?.toString())
              : null) ??
          'Clinical Care';
      unique[doctorId] = AuthorizedChatDoctor(
        doctorId: doctorId,
        doctorName: name,
        specialty: specialty,
      );
    }
    return unique.values.toList();
  }
}
