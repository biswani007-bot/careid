import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Manages persistent document capture session across low-memory Android Activity destruction.
class DocumentCaptureSessionManager {
  static final DocumentCaptureSessionManager instance = DocumentCaptureSessionManager._internal();
  DocumentCaptureSessionManager._internal();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );

  static const String _kPendingScanActive = 'careid_pending_scan_active';
  static const String _kPendingCategory = 'careid_pending_scan_category';
  static const String _kPendingSubcategory = 'careid_pending_scan_subcategory';
  static const String _kPendingTimestamp = 'careid_pending_scan_timestamp';
  static const String _kPendingImageFilename = 'pending_capture_image.tmp';

  /// Saves the pending scan metadata and caches the raw photo bytes safely to app temporary storage
  Future<void> savePendingSession({
    required String category,
    String? subcategory,
    Uint8List? imageBytes,
  }) async {
    try {
      await _storage.write(key: _kPendingScanActive, value: 'true');
      await _storage.write(key: _kPendingCategory, value: category);
      if (subcategory != null) {
        await _storage.write(key: _kPendingSubcategory, value: subcategory);
      }
      await _storage.write(
        key: _kPendingTimestamp,
        value: DateTime.now().millisecondsSinceEpoch.toString(),
      );

      if (imageBytes != null && imageBytes.isNotEmpty) {
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/$_kPendingImageFilename');
        await file.writeAsBytes(imageBytes, flush: true);
      }
    } catch (e) {
      debugPrint('[DocumentCaptureSessionManager] Error saving session: $e');
    }
  }

  /// Checks if a valid pending scan session exists (within a 10-minute expiry window)
  Future<Map<String, dynamic>?> checkAndRestoreSession() async {
    try {
      final isActive = await _storage.read(key: _kPendingScanActive);
      if (isActive != 'true') return null;

      final tsStr = await _storage.read(key: _kPendingTimestamp);
      final timestamp = int.tryParse(tsStr ?? '0') ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      // Expire session if older than 10 minutes to prevent stale preview loops
      if (now - timestamp > 10 * 60 * 1000) {
        await clearSession();
        return null;
      }

      final category = await _storage.read(key: _kPendingCategory) ?? 'GENERAL_MEDICAL';
      final subcategory = await _storage.read(key: _kPendingSubcategory);

      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/$_kPendingImageFilename');
      Uint8List? bytes;
      if (await file.exists()) {
        bytes = await file.readAsBytes();
      }

      return {
        'category': category,
        'subcategory': subcategory,
        'imageBytes': bytes,
        'hasImage': bytes != null && bytes.isNotEmpty,
      };
    } catch (e) {
      debugPrint('[DocumentCaptureSessionManager] Error restoring session: $e');
      return null;
    }
  }

  /// Gets the currently recorded pending category, if any
  Future<String?> getPendingCategory() async {
    try {
      final isActive = await _storage.read(key: _kPendingScanActive);
      if (isActive == 'true') {
        return await _storage.read(key: _kPendingCategory);
      }
    } catch (_) {}
    return null;
  }

  /// Clears the session and securely removes temporary cached images
  Future<void> clearSession() async {
    try {
      await _storage.delete(key: _kPendingScanActive);
      await _storage.delete(key: _kPendingCategory);
      await _storage.delete(key: _kPendingSubcategory);
      await _storage.delete(key: _kPendingTimestamp);

      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/$_kPendingImageFilename');
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('[DocumentCaptureSessionManager] Error clearing session: $e');
    }
  }
}
