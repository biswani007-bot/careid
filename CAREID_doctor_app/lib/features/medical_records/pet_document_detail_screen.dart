import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';

import '../../core/constants/api_constants.dart';
import '../../core/services/session_service.dart';

class PetDocumentDetailScreen extends StatefulWidget {
  final String petId;
  final String petName;
  final Map<String, dynamic> document;
  final Future<Uint8List?> Function(String url, String? token)? fetchBytes;

  const PetDocumentDetailScreen({
    super.key,
    required this.petId,
    required this.petName,
    required this.document,
    this.fetchBytes,
  });

  @override
  State<PetDocumentDetailScreen> createState() =>
      _PetDocumentDetailScreenState();
}

class _PetDocumentDetailScreenState extends State<PetDocumentDetailScreen> {
  Uint8List? _bytes;
  bool _isLoadingFile = false;
  String? _fileError;
  Map<String, dynamic>? _ocrData;
  String? _attachmentName;
  String? _mimeType;
  String? _scanStatus;

  @override
  void initState() {
    super.initState();
    _ocrData = _parseOcr(widget.document);
    _initAttachment();
  }

  Map<String, dynamic>? _parseOcr(Map<String, dynamic> doc) {
    final extracted = doc['extractedData'];
    if (extracted is Map) {
      return Map<String, dynamic>.from(extracted);
    }
    final raw = doc['clinicalNotes'];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    if (raw is String && raw.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(raw.trim());
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return null;
  }

  Map<String, dynamic>? _firstAttachment() {
    final atts = widget.document['attachments'];
    if (atts is List && atts.isNotEmpty && atts.first is Map) {
      return Map<String, dynamic>.from(atts.first as Map);
    }
    return null;
  }

  Future<void> _initAttachment() async {
    final att = _firstAttachment();
    if (att == null) return;

    final documentId = (widget.document['id'] ?? '').toString().trim();
    final attachmentId = (att['id'] ?? '').toString().trim();
    _attachmentName = (att['originalName'] ?? att['fileName'] ?? 'Attachment').toString();
    _mimeType = (att['mimeType'] ?? '').toString().toLowerCase();
    _scanStatus = (att['virusScanStatus'] ?? '').toString().trim();

    if (widget.petId.isEmpty || documentId.isEmpty || attachmentId.isEmpty) {
      return;
    }

    final base = ApiConstants.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final url =
        '$base/doctors/pets/${Uri.encodeComponent(widget.petId)}/documents/${Uri.encodeComponent(documentId)}/attachments/${Uri.encodeComponent(attachmentId)}/content';

    setState(() {
      _isLoadingFile = true;
      _fileError = null;
    });

    try {
      final token = await SessionService().getAccessToken();
      Uint8List? data;
      if (widget.fetchBytes != null) {
        data = await widget.fetchBytes!(url, token);
      } else {
        final headers = <String, String>{};
        if (token != null && token.isNotEmpty) {
          headers['Authorization'] = 'Bearer $token';
        }
        final res = await http.get(Uri.parse(url), headers: headers);
        if (res.statusCode == 403) {
          throw Exception('Access denied: you are not authorized to view this document.');
        }
        if (res.statusCode >= 200 && res.statusCode < 300) {
          data = res.bodyBytes;
        } else {
          throw Exception('Unable to load document (HTTP ${res.statusCode})');
        }
      }
      if (!mounted) return;
      setState(() {
        _bytes = data;
        _isLoadingFile = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fileError = e.toString().replaceFirst('Exception: ', '');
        _isLoadingFile = false;
      });
    }
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return 'Not available';
    final s = raw.toString().trim();
    if (s.isEmpty) return 'Not available';
    final dt = DateTime.tryParse(s);
    if (dt == null) return s;
    final local = dt.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  bool get _isPdf {
    final mime = (_mimeType ?? '').toLowerCase();
    final name = (_attachmentName ?? '').toLowerCase();
    return mime.contains('pdf') || name.endsWith('.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final title = (widget.document['title'] ?? 'Pet Document').toString();
    final category = (widget.document['category'] ?? 'MEDICAL').toString().toUpperCase();
    final docType = (_ocrData?['documentType'] ??
            widget.document['documentType'] ??
            widget.document['recordType'] ??
            category)
        .toString();
    final uploadDate = _formatDate(widget.document['createdAt']);
    final docDate = _formatDate(
      _ocrData?['documentDate'] ?? widget.document['documentDate'] ?? widget.document['recordDate'],
    );
    final isVerified = widget.document['isVerified'] == true;
    final statusLabel = isVerified
        ? 'Verified'
        : (_scanStatus != null && _scanStatus!.isNotEmpty
            ? 'Scan: $_scanStatus'
            : (widget.document['status']?.toString() ?? 'Uploaded'));

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF191C1D)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Document Details',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: Color(0xFF191C1D),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeaderCard(
              title: title,
              category: category,
              docType: docType,
              uploadDate: uploadDate,
              docDate: docDate,
              statusLabel: statusLabel,
            ),
            const SizedBox(height: 16),
            _buildDocumentPreviewSection(),
            const SizedBox(height: 16),
            _buildExtractedInfoSection(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard({
    required String title,
    required String category,
    required String docType,
    required String uploadDate,
    required String docDate,
    required String statusLabel,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _badge(category, const Color(0xFFE6F4F1), const Color(0xFF006971)),
              _badge(statusLabel, const Color(0xFFF3E8FF), const Color(0xFF28006D)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 10),
          _metaRow('Pet', widget.petName),
          _metaRow('Document Type', docType),
          _metaRow('Document Date', docDate),
          _metaRow('Uploaded', uploadDate),
          if (_ocrData?['attendingDoctor'] != null)
            _metaRow('Attending Doctor', _ocrData!['attendingDoctor'].toString()),
          if (_ocrData?['facilityName'] != null)
            _metaRow('Facility', _ocrData!['facilityName'].toString()),
        ],
      ),
    );
  }

  Widget _buildDocumentPreviewSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Original Uploaded Document',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF28006D),
            ),
          ),
          if (_attachmentName != null && _attachmentName!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              _attachmentName!,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 12,
                color: Color(0xFF7A7583),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 12),
          if (_isLoadingFile)
            const SizedBox(
              height: 220,
              child: Center(
                child: CircularProgressIndicator(color: Color(0xFF28006D)),
              ),
            )
          else if (_fileError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      color: Color(0xFFBA1A1A), size: 32),
                  const SizedBox(height: 8),
                  Text(
                    _fileError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 13,
                      color: Color(0xFFBA1A1A),
                    ),
                  ),
                ],
              ),
            )
          else if (_bytes == null || _bytes!.isEmpty)
            const Text(
              'No attachment file is linked to this document.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF7A7583),
              ),
            )
          else if (_isPdf)
            SizedBox(
              height: 420,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PdfPreview(
                  build: (_) async => _bytes!,
                  allowPrinting: false,
                  allowSharing: false,
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                  canDebug: false,
                ),
              ),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Image.memory(
                  _bytes!,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Unable to render image preview.'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildExtractedInfoSection() {
    final ocr = _ocrData;
    final plainNotes = (widget.document['clinicalNotes'] is String &&
            !widget.document['clinicalNotes'].toString().trim().startsWith('{'))
        ? widget.document['clinicalNotes'].toString().trim()
        : '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Extracted Document Information',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF28006D),
            ),
          ),
          const SizedBox(height: 12),
          if (ocr == null && plainNotes.isEmpty)
            const Text(
              'No extracted clinical information is available for this document yet.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF7A7583),
              ),
            )
          else if (ocr == null)
            Text(
              plainNotes,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF191C1D),
                height: 1.45,
              ),
            )
          else ...[
            if ((ocr['clinicalNotes'] ?? '').toString().trim().isNotEmpty) ...[
              _sectionTitle('Clinical Notes'),
              Text(
                ocr['clinicalNotes'].toString().trim(),
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF191C1D),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (ocr['vitals'] is Map && (ocr['vitals'] as Map).isNotEmpty) ...[
              _sectionTitle('Vitals'),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: (ocr['vitals'] as Map)
                    .entries
                    .where((e) => e.value != null && e.value.toString().trim().isNotEmpty)
                    .map((e) => _badge(
                          '${e.key}: ${e.value}',
                          const Color(0xFFF3F4F5),
                          const Color(0xFF191C1D),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 12),
            ],
            if (ocr['symptoms'] is List && (ocr['symptoms'] as List).isNotEmpty) ...[
              _sectionTitle('Symptoms'),
              ...(ocr['symptoms'] as List).map((s) => _bullet(s.toString())),
              const SizedBox(height: 12),
            ],
            if (ocr['medications'] is List && (ocr['medications'] as List).isNotEmpty) ...[
              _sectionTitle('Medications'),
              ...(ocr['medications'] as List).whereType<Map>().map((m) {
                final name = (m['name'] ?? 'Medication').toString();
                final freq = (m['frequency'] ?? '').toString().trim();
                final instr = (m['instructions'] ?? '').toString().trim();
                final detail = [if (freq.isNotEmpty) freq, if (instr.isNotEmpty) instr].join(' • ');
                return _bullet(detail.isNotEmpty ? '$name — $detail' : name);
              }),
              const SizedBox(height: 12),
            ],
            if (ocr['laboratoryInvestigations'] is List &&
                (ocr['laboratoryInvestigations'] as List).isNotEmpty) ...[
              _sectionTitle('Laboratory Investigations'),
              ...(ocr['laboratoryInvestigations'] as List).whereType<Map>().map((l) {
                final test = (l['test'] ?? 'Test').toString();
                final val = (l['value'] ?? '').toString().trim();
                return _bullet(val.isNotEmpty ? '$test: $val' : test);
              }),
              const SizedBox(height: 12),
            ],
            if (ocr['recommendations'] is List &&
                (ocr['recommendations'] as List).isNotEmpty) ...[
              _sectionTitle('Recommendations'),
              ...(ocr['recommendations'] as List).map((r) => _bullet(r.toString())),
              const SizedBox(height: 12),
            ],
            if (ocr['additionalFields'] is List &&
                (ocr['additionalFields'] as List).isNotEmpty) ...[
              _sectionTitle('Additional Details'),
              ...(ocr['additionalFields'] as List)
                  .whereType<Map>()
                  .where((f) =>
                      f['label'] != null &&
                      f['value'] != null &&
                      f['value'].toString().trim().isNotEmpty)
                  .map((f) => _metaRow(f['label'].toString(), f['value'].toString())),
            ],
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Color(0xFF006971),
          ),
        ),
      );

  Widget _bullet(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('• ', style: TextStyle(fontWeight: FontWeight.w700)),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF191C1D),
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _metaRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF7A7583),
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF191C1D),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _badge(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      );
}
