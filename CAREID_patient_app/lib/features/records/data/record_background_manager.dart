import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/session/session_manager.dart';

/// Centralized manager for patient-scoped custom card background images.
///
/// Ensures strict account isolation across login, logout, and account-switching:
/// - Patient A's custom backgrounds are stored under Patient A's verified ID.
/// - Patient B never sees Patient A's custom backgrounds.
/// - Logging out clears active memory state and cancels pending async callbacks.
/// - Storage keys: `records_background:{authenticatedPatientId}:{cardKey}`
/// - Private files: `${appDocumentsDir}/patient_backgrounds/${authenticatedPatientId}/${cardKey}.jpg`
class RecordBackgroundManager extends ChangeNotifier {
  static final RecordBackgroundManager _instance = RecordBackgroundManager._internal();
  factory RecordBackgroundManager() => _instance;
  static RecordBackgroundManager get instance => _instance;

  RecordBackgroundManager._internal();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );

  /// Canonical card keys
  static const String keyMyHealth = 'my_health';
  static const String keyFamilyHealth = 'family_health';
  static const String keyPetRecords = 'pet_records';

  static const List<String> canonicalKeys = [
    keyMyHealth,
    keyFamilyHealth,
    keyPetRecords,
  ];

  /// Maps incoming card keys or aliases to canonical keys
  static String canonicalizeKey(String rawKey) {
    switch (rawKey) {
      case 'my_health':
        return keyMyHealth;
      case 'family':
      case 'family_health':
        return keyFamilyHealth;
      case 'pets':
      case 'pet_records':
        return keyPetRecords;
      default:
        return rawKey;
    }
  }

  /// In-memory cache for the actively authenticated patient
  String? _activePatientId;
  String? _testPatientIdOverride;
  final Map<String, String> _customBgPaths = {};
  final Map<String, int> _bgVersions = {};
  int _loadGeneration = 0;
  bool _isLoading = false;

  bool get isLoading => _isLoading;
  String? get activePatientId => _activePatientId;
  Map<String, String> get customBgPaths => Map.unmodifiable(_customBgPaths);

  /// Monotonic version counter per card key used to bust widget/image caches
  /// when a custom background is replaced repeatedly.
  int getBackgroundVersion(String cardKey) {
    return _bgVersions[canonicalizeKey(cardKey)] ?? 0;
  }

  Future<void> _evictImageCache(String path) async {
    try {
      await FileImage(File(path)).evict();
    } catch (_) {}
  }

  bool get _isSessionAuthenticated =>
      _testPatientIdOverride != null || SessionManager.instance.isAuthenticated;

  /// Resolves the authenticated patient identifier from the active session.
  /// Never relies on user-typed names or unverified values.
  String? get _authenticatedPatientId {
    if (_testPatientIdOverride != null && _testPatientIdOverride!.isNotEmpty) {
      return _testPatientIdOverride;
    }
    final patientId = SessionManager.instance.patientId.trim();
    if (patientId.isNotEmpty) return patientId;
    final userId = SessionManager.instance.userId.trim();
    if (userId.isNotEmpty) return userId;
    return null;
  }

  /// Constructs the storage key for a specific patient and card
  static String storageKeyFor(String patientId, String canonicalKey) {
    return 'records_background:$patientId:$canonicalKey';
  }

  /// Returns the custom background file path for [cardKey] if one exists and
  /// is accessible for the currently authenticated patient. Returns null otherwise.
  String? getBackgroundPath(String cardKey) {
    final canonical = canonicalizeKey(cardKey);
    final path = _customBgPaths[canonical];
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!file.existsSync()) {
      _customBgPaths.remove(canonical);
      return null;
    }
    return path;
  }

  /// Whether a verified custom background is active for [cardKey]
  bool hasCustomBackground(String cardKey) {
    return getBackgroundPath(cardKey) != null;
  }

  /// Cleans up legacy unscoped background files from previous buggy versions
  Future<void> _cleanupLegacyFiles(Directory appDir) async {
    try {
      const legacyNames = [
        'custom_bg_my_health.jpg',
        'custom_bg_family.jpg',
        'custom_bg_pets.jpg',
        'custom_bg_family_health.jpg',
        'custom_bg_pet_records.jpg',
      ];
      for (final name in legacyNames) {
        final legacyFile = File('${appDir.path}/$name');
        if (await legacyFile.exists()) {
          await legacyFile.delete().catchError((_) => legacyFile);
        }
      }
    } catch (_) {}
  }

  /// Loads background images for the currently authenticated patient.
  /// Discards results if the session changes while loading is in-flight.
  Future<Map<String, String>> loadBackgroundsForCurrentPatient() async {
    final patientId = _authenticatedPatientId;
    final currentGen = ++_loadGeneration;

    // If unauthenticated, clear state immediately and show defaults
    if (patientId == null || !_isSessionAuthenticated) {
      _activePatientId = null;
      _customBgPaths.clear();
      _isLoading = false;
      notifyListeners();
      return {};
    }

    // If switching to a new account, immediately clear previous patient's state
    if (_activePatientId != patientId) {
      _activePatientId = patientId;
      _customBgPaths.clear();
      notifyListeners();
    }

    _isLoading = true;

    try {
      final appDir = await getApplicationDocumentsDirectory();
      await _cleanupLegacyFiles(appDir);

      final patientDir = Directory('${appDir.path}/patient_backgrounds/$patientId');
      final Map<String, String> loaded = {};

      for (final key in canonicalKeys) {
        // 1. Check secure storage preference
        final prefKey = storageKeyFor(patientId, key);
        String? storedPath;
        try {
          storedPath = await _storage.read(key: prefKey);
        } catch (_) {}

        // 2. Validate file existence or check patient-scoped directory
        if (storedPath != null && storedPath.isNotEmpty) {
          final file = File(storedPath);
          if (await file.exists()) {
            loaded[key] = file.path;
            continue;
          }
        }

        // 3. Fallback to direct patient-scoped file convention (legacy or versioned)
        final directFile = File('${patientDir.path}/$key.jpg');
        if (await directFile.exists()) {
          loaded[key] = directFile.path;
          try {
            await _storage.write(key: prefKey, value: directFile.path);
          } catch (_) {}
          continue;
        }
        if (await patientDir.exists()) {
          final matches = await patientDir
              .list()
              .where((e) => e is File)
              .cast<File>()
              .where((f) {
                final name = f.uri.pathSegments.last;
                return name.startsWith('${key}_v') && name.endsWith('.jpg');
              })
              .toList();
          if (matches.isNotEmpty) {
            matches.sort((a, b) => b.path.compareTo(a.path));
            loaded[key] = matches.first.path;
            try {
              await _storage.write(key: prefKey, value: matches.first.path);
            } catch (_) {}
          }
        }
      }

      // Check if session changed or was invalidated while async loading was executing
      if (currentGen != _loadGeneration || _activePatientId != patientId) {
        return {};
      }

      _customBgPaths.clear();
      _customBgPaths.addAll(loaded);
      _isLoading = false;
      notifyListeners();
      return Map.unmodifiable(_customBgPaths);
    } catch (e) {
      if (currentGen == _loadGeneration) {
        _isLoading = false;
        notifyListeners();
      }
      return {};
    }
  }

  /// Saves a custom background image for the authenticated patient and card key.
  Future<String?> setCustomBackground({
    required String cardKey,
    required List<int> imageBytes,
  }) async {
    final patientId = _authenticatedPatientId;
    if (patientId == null || !_isSessionAuthenticated) {
      throw StateError('Cannot set background without an authenticated patient session');
    }

    final canonical = canonicalizeKey(cardKey);
    final previousPath = _customBgPaths[canonical];

    // If the user selected the exact same image bytes already active, keep it
    // without creating a duplicate file.
    if (previousPath != null && previousPath.isNotEmpty) {
      final prevFile = File(previousPath);
      if (await prevFile.exists()) {
        try {
          final prevBytes = await prevFile.readAsBytes();
          if (listEquals(prevBytes, imageBytes)) {
            return previousPath;
          }
        } catch (_) {}
      }
    }

    final appDir = await getApplicationDocumentsDirectory();
    final patientDir = Directory('${appDir.path}/patient_backgrounds/$patientId');
    if (!await patientDir.exists()) {
      await patientDir.create(recursive: true);
    }

    // Write to a new versioned path so Flutter's FileImage cache never serves
    // a stale bitmap from an overwritten path. Previous image stays intact if
    // writing fails.
    final versionStamp = DateTime.now().microsecondsSinceEpoch;
    final targetPath = '${patientDir.path}/${canonical}_v$versionStamp.jpg';
    final targetFile = File(targetPath);
    await targetFile.writeAsBytes(imageBytes, flush: true);

    // Save preference to FlutterSecureStorage with account-scoped key
    final prefKey = storageKeyFor(patientId, canonical);
    try {
      await _storage.write(key: prefKey, value: targetPath);
    } catch (_) {}

    _customBgPaths[canonical] = targetPath;
    _bgVersions[canonical] = (_bgVersions[canonical] ?? 0) + 1;

    // Clean up and evict previous image only AFTER the replacement succeeds.
    if (previousPath != null && previousPath.isNotEmpty && previousPath != targetPath) {
      await _evictImageCache(previousPath);
      final oldFile = File(previousPath);
      if (await oldFile.exists()) {
        await oldFile.delete().catchError((_) => oldFile);
      }
    }
    final legacySamePath = '${patientDir.path}/$canonical.jpg';
    if (legacySamePath != targetPath) {
      await _evictImageCache(legacySamePath);
      final legacyFile = File(legacySamePath);
      if (await legacyFile.exists()) {
        await legacyFile.delete().catchError((_) => legacyFile);
      }
    }

    notifyListeners();
    return targetPath;
  }

  /// Copies an existing image file into patient-scoped storage.
  Future<String?> setCustomBackgroundFromFile({
    required String cardKey,
    required File sourceFile,
  }) async {
    final bytes = await sourceFile.readAsBytes();
    return await setCustomBackground(cardKey: cardKey, imageBytes: bytes);
  }

  /// Restores the CareID default background for the specified card,
  /// deleting only the authenticated patient's image for that card.
  Future<bool> restoreDefaultBackground(String cardKey) async {
    final patientId = _authenticatedPatientId;
    if (patientId == null) {
      _customBgPaths.remove(canonicalizeKey(cardKey));
      notifyListeners();
      return true;
    }

    final canonical = canonicalizeKey(cardKey);
    final path = _customBgPaths[canonical];

    if (path != null) {
      await _evictImageCache(path);
      final file = File(path);
      if (await file.exists()) {
        await file.delete().catchError((_) => file);
      }
    }
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final patientDir = Directory('${appDir.path}/patient_backgrounds/$patientId');
      if (await patientDir.exists()) {
        final orphans = await patientDir
            .list()
            .where((e) => e is File)
            .cast<File>()
            .where((f) {
              final name = f.uri.pathSegments.last;
              return name == '$canonical.jpg' ||
                  (name.startsWith('${canonical}_v') && name.endsWith('.jpg'));
            })
            .toList();
        for (final orphan in orphans) {
          await _evictImageCache(orphan.path);
          await orphan.delete().catchError((_) => orphan);
        }
      }
    } catch (_) {}

    final prefKey = storageKeyFor(patientId, canonical);
    try {
      await _storage.delete(key: prefKey);
    } catch (_) {}

    _customBgPaths.remove(canonical);
    _bgVersions[canonical] = (_bgVersions[canonical] ?? 0) + 1;
    notifyListeners();
    return true;
  }

  /// Clears active in-memory cache and cancels pending async callbacks.
  /// Called upon user logout and account switching. Does NOT delete saved files on disk.
  void clearActiveSession() {
    _loadGeneration++;
    _activePatientId = null;
    _customBgPaths.clear();
    _isLoading = false;
    notifyListeners();
  }

  /// Handles account switch notification
  void onAccountSwitched(String? newPatientId) {
    _loadGeneration++;
    _testPatientIdOverride = newPatientId;
    _activePatientId = newPatientId;
    _customBgPaths.clear();
    _isLoading = false;
    notifyListeners();
    if (newPatientId != null && newPatientId.isNotEmpty) {
      loadBackgroundsForCurrentPatient();
    }
  }

  /// Testing helper to reset in-memory state
  @visibleForTesting
  void resetForTest() {
    _loadGeneration++;
    _testPatientIdOverride = null;
    _activePatientId = null;
    _customBgPaths.clear();
    _bgVersions.clear();
    _isLoading = false;
  }

  /// Testing helper to inject in-memory paths without storage
  @visibleForTesting
  void injectCustomBackgroundForTest({
    required String patientId,
    required String cardKey,
    required String path,
  }) {
    _testPatientIdOverride = patientId;
    _activePatientId = patientId;
    _customBgPaths[canonicalizeKey(cardKey)] = path;
    notifyListeners();
  }

  /// Testing helper to set test patient ID
  @visibleForTesting
  void setTestPatientId(String? patientId) {
    _testPatientIdOverride = patientId;
    _activePatientId = patientId;
    notifyListeners();
  }
}
