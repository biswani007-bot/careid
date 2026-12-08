import '../../../core/network/api_client.dart';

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

  factory PatientChatConversation.fromJson(Map<String, dynamic> json) {
    final rawLast = json['lastMessage'];
    return PatientChatConversation(
      id: json['id']?.toString() ?? '',
      patientProfileId: json['patientProfileId']?.toString() ?? '',
      doctorId: json['doctorId']?.toString() ?? '',
      doctorName: json['doctorName']?.toString() ?? 'Attending Physician',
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
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map(PatientChatConversation.fromJson)
          .toList();
    }
    return [];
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
      final rawName = (doc is Map ? doc['fullName']?.toString() : null) ??
          item['doctorName']?.toString() ??
          'Attending Physician';
      final name =
          rawName.startsWith('Dr.') ? rawName : 'Dr. $rawName';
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
