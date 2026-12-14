import 'package:care_id_patient_app/core/network/api_client.dart';

class EmergencyContactItem {
  final String id;
  final String name;
  final String phone;
  final String relationship;
  final bool isPrimary;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const EmergencyContactItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.relationship,
    required this.isPrimary,
    this.createdAt,
    this.updatedAt,
  });

  factory EmergencyContactItem.fromJson(Map<String, dynamic> json) {
    return EmergencyContactItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      relationship: (json['relationship'] ?? '').toString(),
      isPrimary: json['isPrimary'] == true,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'relationship': relationship,
        'isPrimary': isPrimary,
      };
}

class EmergencyContactsException implements Exception {
  final String message;
  final int? statusCode;

  const EmergencyContactsException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class EmergencyContactsService {
  EmergencyContactsService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient.instance;

  static EmergencyContactsService instance = EmergencyContactsService();

  final ApiClient _apiClient;

  static const String _basePath = '/patients/me/emergency-contacts';

  List<dynamic> _unwrapList(dynamic data) {
    if (data is List) return data;
    if (data is Map<String, dynamic>) {
      final inner = data['data'];
      if (inner is List) return inner;
      if (data['contacts'] is List) return data['contacts'] as List;
    }
    return const [];
  }

  Map<String, dynamic> _unwrapMap(dynamic data) {
    if (data is Map<String, dynamic>) {
      final inner = data['data'];
      if (inner is Map<String, dynamic>) return inner;
      return data;
    }
    return const {};
  }

  String _extractErrorMessage(ApiResponse<dynamic> response, String fallback) {
    final err = response.errorData;
    if (err is Map<String, dynamic>) {
      final msg = err['message'];
      if (msg is String && msg.trim().isNotEmpty) return msg.trim();
      if (msg is List && msg.isNotEmpty) {
        return msg.map((e) => e.toString()).join(', ');
      }
    }
    if (response.errorMessage != null && response.errorMessage!.trim().isNotEmpty) {
      return response.errorMessage!.trim();
    }
    return fallback;
  }

  Future<List<EmergencyContactItem>> listContacts() async {
    final response = await _apiClient.get(_basePath);
    if (!response.isSuccess) {
      throw EmergencyContactsException(
        _extractErrorMessage(response, 'Unable to load emergency contacts.'),
        statusCode: response.statusCode,
      );
    }
    final list = _unwrapList(response.data);
    final contacts = list
        .whereType<Map>()
        .map((raw) => EmergencyContactItem.fromJson(Map<String, dynamic>.from(raw)))
        .toList();
    contacts.sort((a, b) {
      if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
      final ad = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bd = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return ad.compareTo(bd);
    });
    return contacts;
  }

  Future<EmergencyContactItem> createContact({
    required String name,
    required String phone,
    required String relationship,
    bool isPrimary = false,
  }) async {
    final response = await _apiClient.post(
      _basePath,
      body: {
        'name': name.trim(),
        'phone': phone.trim(),
        'relationship': relationship.trim(),
        'isPrimary': isPrimary,
      },
    );
    if (!response.isSuccess) {
      throw EmergencyContactsException(
        _extractErrorMessage(response, 'Unable to add emergency contact.'),
        statusCode: response.statusCode,
      );
    }
    return EmergencyContactItem.fromJson(_unwrapMap(response.data));
  }

  Future<EmergencyContactItem> updateContact({
    required String id,
    String? name,
    String? phone,
    String? relationship,
    bool? isPrimary,
  }) async {
    final body = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (phone != null) 'phone': phone.trim(),
      if (relationship != null) 'relationship': relationship.trim(),
      'isPrimary': ?isPrimary,
    };
    final response = await _apiClient.patch('$_basePath/$id', body: body);
    if (!response.isSuccess) {
      throw EmergencyContactsException(
        _extractErrorMessage(response, 'Unable to update emergency contact.'),
        statusCode: response.statusCode,
      );
    }
    return EmergencyContactItem.fromJson(_unwrapMap(response.data));
  }

  Future<void> deleteContact(String id) async {
    final response = await _apiClient.delete('$_basePath/$id');
    if (!response.isSuccess) {
      throw EmergencyContactsException(
        _extractErrorMessage(response, 'Unable to delete emergency contact.'),
        statusCode: response.statusCode,
      );
    }
  }
}
