import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/session/session_manager.dart';

/// Shared, account- and clinical-subject-isolated synchronization tracker
/// for CareID health record datasets.
class RecordsSyncTracker extends ChangeNotifier {
  RecordsSyncTracker._internal();
  static final RecordsSyncTracker instance = RecordsSyncTracker._internal();

  static const String datasetMedical = 'medical';
  static const String datasetDental = 'dental';
  static const String datasetVision = 'vision';
  static const String datasetShared = 'shared';
  static const String datasetAggregate = 'aggregate';

  static const String _prefPrefix = 'careid_sync_v1';

  final Map<String, DateTime> _syncTimes = {};

  String _resolveAccountId(String? accountId) {
    final raw = (accountId ?? SessionManager.instance.userId ?? '').trim();
    return raw.isEmpty ? 'anon' : raw;
  }

  String _composeKey(String accountId, String subjectKey, String datasetKey) {
    final acc = _resolveAccountId(accountId);
    final sub = subjectKey.trim().isEmpty ? 'SELF' : subjectKey.trim();
    return '$acc::$sub::$datasetKey';
  }

  String _prefKey(String composedKey) => '$_prefPrefix::$composedKey';

  DateTime? getLastSync(
    String datasetKey, {
    String subjectKey = 'SELF',
    String? accountId,
  }) {
    final key = _composeKey(_resolveAccountId(accountId), subjectKey, datasetKey);
    return _syncTimes[key];
  }

  /// Hydrates persisted sync timestamps for the given account/subject/dataset.
  Future<DateTime?> loadPersistedSync(
    String datasetKey, {
    String subjectKey = 'SELF',
    String? accountId,
  }) async {
    final key = _composeKey(_resolveAccountId(accountId), subjectKey, datasetKey);
    if (_syncTimes.containsKey(key)) return _syncTimes[key];
    try {
      final prefs = await SharedPreferences.getInstance();
      final millis = prefs.getInt(_prefKey(key));
      if (millis != null && millis > 0) {
        final dt = DateTime.fromMillisecondsSinceEpoch(millis);
        _syncTimes[key] = dt;
        notifyListeners();
        return dt;
      }
    } catch (_) {
      // Ignore storage errors in tests/restricted environments
    }
    return null;
  }

  /// Records a successful backend fetch timestamp. Never call on failed or cache-only reads.
  Future<void> recordSyncSuccess(
    String datasetKey, {
    String subjectKey = 'SELF',
    String? accountId,
    DateTime? timestamp,
  }) async {
    final key = _composeKey(_resolveAccountId(accountId), subjectKey, datasetKey);
    final dt = timestamp ?? DateTime.now();
    _syncTimes[key] = dt;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefKey(key), dt.millisecondsSinceEpoch);
    } catch (_) {
      // Ignore storage errors in tests/restricted environments
    }
  }

  /// Clears in-memory and persisted sync timestamps for the current/specified account on logout.
  Future<void> clearAccountSyncs({String? accountId}) async {
    final acc = _resolveAccountId(accountId);
    final prefix = '$acc::';
    _syncTimes.removeWhere((k, _) => k.startsWith(prefix));
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keysToRemove = prefs
          .getKeys()
          .where((k) => k.startsWith('$_prefPrefix::$prefix'))
          .toList();
      for (final k in keysToRemove) {
        await prefs.remove(k);
      }
    } catch (_) {
      // Ignore storage errors
    }
  }

  /// Clears all in-memory sync timestamps (useful for test isolation).
  void resetForTesting() {
    _syncTimes.clear();
    notifyListeners();
  }

  /// Formats a relative sync label in English or Spanish.
  String formatLastSync(
    DateTime? syncTime, {
    bool isSpanish = false,
    DateTime? now,
  }) {
    if (syncTime == null) {
      return isSpanish ? 'Aún no sincronizado' : 'Not synced yet';
    }
    final current = now ?? DateTime.now();
    final diff = current.difference(syncTime);
    if (diff.isNegative || diff.inMinutes < 1) {
      return isSpanish ? 'Ahora mismo' : 'Just now';
    }
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes;
      return isSpanish ? 'Hace $m min' : '${m}m ago';
    }
    if (diff.inHours < 24) {
      final h = diff.inHours;
      return isSpanish ? 'Hace $h h' : '${h}h ago';
    }
    final d = diff.inDays;
    return isSpanish ? 'Hace $d d' : '${d}d ago';
  }
}
