import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';

import '../../data/health_records_service.dart';

/// Fetches and renders an authenticated record attachment (JPG, JPEG, PNG, WEBP, or PDF)
/// with loading, error/retry, full aspect-ratio fit, and tap-to-fullscreen support.
class AuthenticatedAttachmentPreview extends StatefulWidget {
  final String? fileUrl;
  final String? filename;
  final String? attachmentId;
  final String? recordId;
  final String? mimeType;
  final bool isPdf;
  final VoidCallback? onTap;

  const AuthenticatedAttachmentPreview({
    super.key,
    this.fileUrl,
    this.filename,
    this.attachmentId,
    this.recordId,
    this.mimeType,
    this.isPdf = false,
    this.onTap,
  });

  @override
  State<AuthenticatedAttachmentPreview> createState() =>
      _AuthenticatedAttachmentPreviewState();
}

class _AuthenticatedAttachmentPreviewState
    extends State<AuthenticatedAttachmentPreview> {
  bool _loading = true;
  String? _error;
  Uint8List? _bytes;
  bool _resolvedPdf = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AuthenticatedAttachmentPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileUrl != widget.fileUrl ||
        oldWidget.filename != widget.filename ||
        oldWidget.recordId != widget.recordId) {
      _load();
    }
  }

  bool _looksLikePdf(Uint8List data) {
    if (data.length >= 4 &&
        data[0] == 0x25 &&
        data[1] == 0x50 &&
        data[2] == 0x44 &&
        data[3] == 0x46) {
      return true;
    }
    final mime = (widget.mimeType ?? '').toLowerCase();
    final name = (widget.filename ?? widget.fileUrl ?? '').toLowerCase();
    return widget.isPdf || mime.contains('pdf') || name.endsWith('.pdf');
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _bytes = null;
      });
    }

    try {
      final pathOrName = widget.fileUrl ?? widget.filename ?? '';
      final hasAttachmentRef =
          pathOrName.trim().isNotEmpty || (widget.attachmentId?.trim().isNotEmpty ?? false);
      if (hasAttachmentRef) {
        final res = await HealthRecordsService.instance.downloadAttachmentBytes(
          pathOrName,
          attachmentId: widget.attachmentId,
        );
        if (!mounted) return;
        if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
          final bytes = Uint8List.fromList(res.data!);
          setState(() {
            _bytes = bytes;
            _resolvedPdf = _looksLikePdf(bytes);
            _loading = false;
          });
          return;
        }
        if (widget.recordId == null || widget.recordId!.trim().isEmpty) {
          setState(() {
            _error = res.errorMessage ?? 'Unable to load original attachment.';
            _loading = false;
          });
          return;
        }
      }

      if (widget.recordId != null && widget.recordId!.trim().isNotEmpty) {
        final exp = await HealthRecordsService.instance
            .exportRecordsPdf(recordId: widget.recordId!);
        if (!mounted) return;
        if (exp.isSuccess && exp.data != null && exp.data!.isNotEmpty) {
          final bytes = Uint8List.fromList(exp.data!);
          setState(() {
            _bytes = bytes;
            _resolvedPdf = true;
            _loading = false;
          });
          return;
        }
        setState(() {
          _error = exp.errorMessage ?? 'Document preview unavailable.';
          _loading = false;
        });
        return;
      }

      if (mounted) {
        setState(() {
          _error = 'No attachment file available for preview.';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load preview: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        color: const Color(0xFF1E293B),
        child: const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Color(0xFF56F5F8),
            ),
          ),
        ),
      );
    }

    if (_error != null || _bytes == null) {
      return Container(
        color: const Color(0xFF1E293B),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: Color(0xFFFCA5A5), size: 32),
            const SizedBox(height: 8),
            Text(
              _error ?? 'Preview unavailable',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh, size: 16, color: Color(0xFF56F5F8)),
              label: Text(
                'Retry',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF56F5F8),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_resolvedPdf) {
      return GestureDetector(
        onTap: widget.onTap,
        child: Container(
          color: const Color(0xFFF1F5F9),
          child: IgnorePointer(
            child: PdfPreview(
              build: (_) async => _bytes!,
              useActions: false,
              allowPrinting: false,
              allowSharing: false,
              canChangeOrientation: false,
              canChangePageFormat: false,
              canDebug: false,
              scrollViewDecoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
              ),
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        color: const Color(0xFF0F172A),
        width: double.infinity,
        height: double.infinity,
        child: Image.memory(
          _bytes!,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.broken_image_outlined,
                    color: Color(0xFFFCA5A5), size: 36),
                const SizedBox(height: 6),
                Text(
                  'Unsupported or corrupted image file',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: Colors.white70,
                  ),
                ),
                TextButton(
                  onPressed: _load,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
