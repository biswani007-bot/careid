import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

class PickedDocument {
  final Uint8List bytes;
  final String name;
  final String path;
  final String mimeType;
  final int size;

  const PickedDocument({
    required this.bytes,
    required this.name,
    required this.path,
    required this.mimeType,
    required this.size,
  });

  bool get isPdf =>
      mimeType.toLowerCase() == 'application/pdf' ||
      name.toLowerCase().endsWith('.pdf');

  bool get isImage => mimeType.toLowerCase().startsWith('image/');

  bool get isDicom =>
      mimeType.toLowerCase() == 'application/dicom' ||
      name.toLowerCase().endsWith('.dcm');
}

class DocumentPickerResult {
  final PickedDocument? document;
  final bool isCancelled;
  final String? errorMessage;

  const DocumentPickerResult({
    this.document,
    this.isCancelled = false,
    this.errorMessage,
  });

  bool get isSuccess => document != null && errorMessage == null;
}

class DocumentPickerHelper {
  DocumentPickerHelper._();
  static final DocumentPickerHelper instance = DocumentPickerHelper._();

  final ImagePicker _picker = ImagePicker();

  /// Test fixture injection hook exclusively for automated tests.
  /// In real app runtime, this is null.
  static PickedDocument? testDocumentFixture;

  static const int maxInsuranceFileSizeBytes = 10 * 1024 * 1024; // 10 MB
  static const int maxMedicalFileSizeBytes = 15 * 1024 * 1024;   // 15 MB

  static const Set<String> allowedExtensions = {
    'png',
    'jpg',
    'jpeg',
    'webp',
    'pdf',
    'dcm',
  };

  static const Set<String> imageExtensions = {
    'png',
    'jpg',
    'jpeg',
    'webp',
  };

  /// Picks an image via device camera
  Future<DocumentPickerResult> captureFromCamera({
    int maxSizeBytes = maxInsuranceFileSizeBytes,
  }) async {
    // Security enforcement: test fixtures are completely disabled in release builds
    if (!kReleaseMode && testDocumentFixture != null) {
      return DocumentPickerResult(document: testDocumentFixture);
    }

    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (file == null) {
        // User cancelled capture
        return const DocumentPickerResult(isCancelled: true);
      }

      return await _processXFile(file, maxSizeBytes);
    } on PlatformException catch (pe) {
      if (pe.code == 'camera_access_denied' || pe.code.toLowerCase().contains('denied')) {
        return const DocumentPickerResult(
          errorMessage: 'Camera permission was denied. Please allow camera access in device settings.',
        );
      }
      return DocumentPickerResult(errorMessage: 'Camera error: ${pe.message ?? pe.code}');
    } catch (e) {
      return DocumentPickerResult(errorMessage: 'Unable to capture document: $e');
    }
  }

  /// Recovers lost data after Android low-memory activity destruction during camera capture
  Future<DocumentPickerResult?> retrieveLostData({
    int maxSizeBytes = maxInsuranceFileSizeBytes,
  }) async {
    if (kIsWeb) return null;
    try {
      final LostDataResponse response = await _picker.retrieveLostData();
      if (response.isEmpty) {
        return null;
      }
      if (response.file != null) {
        return await _processXFile(response.file!, maxSizeBytes);
      }
      if (response.exception != null) {
        return DocumentPickerResult(
          errorMessage: 'Camera recovery error: ${response.exception?.message ?? 'Unknown'}',
        );
      }
    } catch (e) {
      debugPrint('Error retrieving lost camera data: $e');
    }
    return null;
  }


  /// Picks a document file (PDF, PNG, JPG, WEBP, DCM) via system document/file picker
  Future<DocumentPickerResult> pickDocument({
    int maxSizeBytes = maxMedicalFileSizeBytes,
    List<String> allowedExtensions = const ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'dcm'],
  }) async {
    if (!kReleaseMode && testDocumentFixture != null) {
      return DocumentPickerResult(document: testDocumentFixture);
    }

    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: allowedExtensions,
      );

      if (file == null) {
        return const DocumentPickerResult(isCancelled: true);
      }

      final normalizedAllowed = allowedExtensions
          .map((e) => e.toLowerCase().trim())
          .where((e) => e.isNotEmpty)
          .toSet();
      final rawName = file.name.trim();
      final extFromProp = file.extension?.toLowerCase().trim() ?? '';
      final extFromName =
          rawName.contains('.') ? rawName.split('.').last.toLowerCase().trim() : '';
      final ext = extFromProp.isNotEmpty ? extFromProp : extFromName;

      if (ext.isEmpty || !normalizedAllowed.contains(ext)) {
        return const DocumentPickerResult(
          errorMessage:
              'Unsupported document format. Please select a PNG, JPG, WEBP, or PDF file.',
        );
      }

      final fileName = rawName.isNotEmpty
          ? rawName
          : 'document_${DateTime.now().millisecondsSinceEpoch}.$ext';

      final declaredSize = await file.length();
      if (declaredSize != null && declaredSize > maxSizeBytes) {
        final mbLimit = (maxSizeBytes / (1024 * 1024)).toStringAsFixed(0);
        return DocumentPickerResult(errorMessage: 'File size exceeds maximum allowable limit of ${mbLimit}MB.');
      }
      final Uint8List bytes = await file.readAsBytes();

      if (bytes.isEmpty) {
        return const DocumentPickerResult(
          errorMessage: 'Selected file is empty. Please select a valid document.',
        );
      }

      if (bytes.length > maxSizeBytes) {
        final mbLimit = (maxSizeBytes / (1024 * 1024)).toStringAsFixed(0);
        return DocumentPickerResult(
          errorMessage: 'File size exceeds maximum allowable limit of ${mbLimit}MB.',
        );
      }

      final mimeType = _resolveMimeType(ext);

      return DocumentPickerResult(
        document: PickedDocument(
          bytes: bytes,
          name: fileName,
          path: file.path ?? '',
          mimeType: mimeType,
          size: bytes.length,
        ),
      );
    } on PlatformException catch (pe) {
      if (pe.code.toLowerCase().contains('denied') || pe.code.toLowerCase().contains('permission')) {
        return const DocumentPickerResult(
          errorMessage: 'Storage access permission was denied. Please allow storage access in device settings.',
        );
      }
      return DocumentPickerResult(errorMessage: 'File picker error: ${pe.message ?? pe.code}');
    } catch (e) {
      return DocumentPickerResult(errorMessage: 'Unable to select file: $e');
    }
  }

  /// Picks an image via device gallery
  Future<DocumentPickerResult> pickFromGallery({
    int maxSizeBytes = maxInsuranceFileSizeBytes,
  }) async {
    // Security enforcement: test fixtures are completely disabled in release builds
    if (!kReleaseMode && testDocumentFixture != null) {
      return DocumentPickerResult(document: testDocumentFixture);
    }

    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 95,
      );

      if (file == null) {
        // User cancelled selection
        return const DocumentPickerResult(isCancelled: true);
      }

      return await _processXFile(file, maxSizeBytes);
    } on PlatformException catch (pe) {
      if (pe.code.toLowerCase().contains('denied') || pe.code.toLowerCase().contains('permission')) {
        return const DocumentPickerResult(
          errorMessage: 'Gallery access permission was denied. Please allow photo access in device settings.',
        );
      }
      return DocumentPickerResult(errorMessage: 'Gallery error: ${pe.message ?? pe.code}');
    } catch (e) {
      return DocumentPickerResult(errorMessage: 'Unable to select document from gallery: $e');
    }
  }

  Future<DocumentPickerResult> _processXFile(XFile file, int maxSizeBytes) async {
    final rawName = file.name.trim();
    String ext = '';
    if (rawName.contains('.')) {
      ext = rawName.split('.').last.toLowerCase().trim();
    } else {
      final rawMime = file.mimeType?.toLowerCase().trim() ?? '';
      if (rawMime == 'image/png') {
        ext = 'png';
      } else if (rawMime == 'image/webp') {
        ext = 'webp';
      } else if (rawMime == 'image/jpeg' || rawMime == 'image/jpg') {
        ext = 'jpg';
      } else if (rawMime == 'application/pdf') {
        ext = 'pdf';
      } else if (rawMime.isEmpty) {
        ext = 'jpg';
      } else if (rawMime.contains('/')) {
        ext = rawMime.split('/').last.trim();
      }
    }

    if (!imageExtensions.contains(ext)) {
      return DocumentPickerResult(
        errorMessage:
            'Unsupported image format${ext.isNotEmpty ? ' ($ext)' : ''}. Please select a PNG, JPG, or WEBP image.',
      );
    }

    final fileName = rawName.isNotEmpty
        ? (rawName.contains('.') ? rawName : '$rawName.$ext')
        : 'document_${DateTime.now().millisecondsSinceEpoch}.$ext';

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return const DocumentPickerResult(
        errorMessage: 'Selected image is empty. Please capture or choose a valid image.',
      );
    }
    if (bytes.length > maxSizeBytes) {
      final mbLimit = (maxSizeBytes / (1024 * 1024)).toStringAsFixed(0);
      return DocumentPickerResult(
        errorMessage: 'File size exceeds maximum allowable limit of ${mbLimit}MB.',
      );
    }

    final mimeType = _resolveMimeType(ext);

    return DocumentPickerResult(
      document: PickedDocument(
        bytes: bytes,
        name: fileName,
        path: file.path,
        mimeType: mimeType,
        size: bytes.length,
      ),
    );
  }

  String _resolveMimeType(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'pdf':
        return 'application/pdf';
      case 'dcm':
        return 'application/dicom';
      default:
        return 'application/octet-stream';
    }
  }

  /// Securely removes temporary cached picker files after memory loading
  static Future<void> cleanupFile(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }
}

