import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'session_service.dart';

class ViewedRecordEntry {
  final String recordId;
  final String title;
  final String category;
  final String date;
  final String? attachmentId;
  final int viewedAtMs;

  ViewedRecordEntry({
    required this.recordId,
    required this.title,
    required this.category,
    required this.date,
    this.attachmentId,
    required this.viewedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'recordId': recordId,
        'title': title,
        'category': category,
        'date': date,
        'attachmentId': attachmentId,
        'viewedAtMs': viewedAtMs,
      };

  factory ViewedRecordEntry.fromJson(Map<String, dynamic> json) {
    return ViewedRecordEntry(
      recordId: json['recordId']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Medical Record',
      category: json['category']?.toString() ?? 'CLINICAL',
      date: json['date']?.toString() ?? '',
      attachmentId: json['attachmentId']?.toString(),
      viewedAtMs: (json['viewedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class RecordViewHistoryService {
  static const String _prefix = 'careid_doctor_viewed_records';

  static Future<String> _storageKey(String patientId) async {
    final prefs = await SharedPreferences.getInstance();
    final doctorId = prefs.getString('careid_doctor_profile_id') ?? 'unknown_doc';
    return '${_prefix}_${doctorId}_$patientId';
  }

  static Future<void> recordView({
    required String patientId,
    required String recordId,
    required String title,
    required String category,
    required String date,
    String? attachmentId,
  }) async {
    if (patientId.isEmpty || recordId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = await _storageKey(patientId);
    final rawList = prefs.getStringList(key) ?? [];

    final entries = rawList
        .map((s) {
          try {
            return ViewedRecordEntry.fromJson(jsonDecode(s) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<ViewedRecordEntry>()
        .where((e) => e.recordId != recordId)
        .toList();

    entries.insert(
      0,
      ViewedRecordEntry(
        recordId: recordId,
        title: title,
        category: category,
        date: date,
        attachmentId: attachmentId,
        viewedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    if (entries.length > 15) {
      entries.removeRange(15, entries.length);
    }

    await prefs.setStringList(
      key,
      entries.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }

  static Future<List<ViewedRecordEntry>> getPreviousReports({
    required String patientId,
    String? excludeRecordId,
  }) async {
    if (patientId.isEmpty) return [];
    final prefs = await SharedPreferences.getInstance();
    final key = await _storageKey(patientId);
    final rawList = prefs.getStringList(key) ?? [];

    return rawList
        .map((s) {
          try {
            return ViewedRecordEntry.fromJson(jsonDecode(s) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<ViewedRecordEntry>()
        .where((e) => excludeRecordId == null || e.recordId != excludeRecordId)
        .toList();
  }
}
