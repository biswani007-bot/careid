import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../widgets/family_member_avatar.dart';
import '../../../home/data/google_wallet_service.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../../qr/data/qr_service.dart';
import '../../data/family_service.dart';

/// Page 46: Shared Health Card - Dependent View (Figma node 20:22459)
/// Renders authoritative dependent profile, real backend dependent QR
/// (`CAREID-DEP-QR-V1:...`), Google Wallet dependent save link, and real PDF/share.
class SharedHealthCardDependentPage extends StatefulWidget {
  final String? familyMemberId;
  final Map<String, dynamic>? initialMember;
  final Future<bool> Function(Uri uri, {LaunchMode mode})? urlLauncherOverride;

  const SharedHealthCardDependentPage({
    super.key,
    this.familyMemberId,
    this.initialMember,
    this.urlLauncherOverride,
  });

  @override
  State<SharedHealthCardDependentPage> createState() =>
      _SharedHealthCardDependentPageState();
}

class _SharedHealthCardDependentPageState
    extends State<SharedHealthCardDependentPage> {
  bool _didInitRouteArgs = false;
  String? _familyMemberId;
  Map<String, dynamic> _member = {};
  QrMeData? _qrData;
  bool _isLoadingMember = false;
  bool _isLoadingQr = false;
  bool _isMutatingQr = false;
  bool _isWalletLoading = false;
  String? _qrError;
  String? _memberError;

  int _originTabIndex(BuildContext context) {
    final raw = _member['originTabIndex'];
    if (raw is int && raw >= 0 && raw <= 3) return raw;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['originTabIndex'] is int) {
      final idx = args['originTabIndex'] as int;
      if (idx >= 0 && idx <= 3) return idx;
    }
    return 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitRouteArgs) return;
    _didInitRouteArgs = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    final mapArgs = args is Map ? Map<String, dynamic>.from(args) : <String, dynamic>{};
    if (widget.initialMember != null) {
      _member = {...mapArgs, ...widget.initialMember!};
    } else {
      _member = mapArgs;
    }

    final resolvedId = (widget.familyMemberId ??
            _member['familyMemberId'] ??
            _member['id'])
        ?.toString()
        .trim();

    if (resolvedId != null && resolvedId.isNotEmpty) {
      _familyMemberId = resolvedId;
      _qrData = QrService.instance.cachedFamilyQrFor(resolvedId);
      _loadDependentData();
    }
  }

  Future<void> _loadDependentData() async {
    final memberId = _familyMemberId;
    if (memberId == null || memberId.isEmpty) return;

    setState(() {
      _isLoadingMember = true;
      _isLoadingQr = true;
      _qrError = null;
      _memberError = null;
    });

    final results = await Future.wait([
      FamilyService.instance.getMemberById(memberId),
      QrService.instance.getFamilyQr(memberId),
    ]);

    if (!mounted) return;
    final memberRes = results[0] as ApiResponse<Map<String, dynamic>>;
    final qrRes = results[1] as ApiResponse<QrMeData>;

    setState(() {
      _isLoadingMember = false;
      _isLoadingQr = false;

      if (memberRes.isSuccess && memberRes.data != null) {
        _member = {..._member, ...memberRes.data!};
      } else if (_member.isEmpty) {
        _memberError = memberRes.errorMessage ?? 'Unable to load dependent details.';
      }

      if (qrRes.isSuccess && qrRes.data != null) {
        _qrData = qrRes.data;
        _qrError = null;
      } else {
        _qrError = qrRes.errorMessage ?? 'Unable to load dependent QR code.';
      }
    });
  }

  String get _resolvedMemberName {
    final qrName = _qrData?.patientName.trim() ?? '';
    if (qrName.isNotEmpty) return qrName;
    final full = (_member['fullName'] ?? _member['name'])?.toString().trim() ?? '';
    return full.isNotEmpty ? full : 'Family Member';
  }

  String get _resolvedRelationship {
    final qrRel = _qrData?.relationship?.trim() ?? '';
    if (qrRel.isNotEmpty) return qrRel;
    final raw = (_member['relationship'] ?? _member['relation'])?.toString().trim() ?? '';
    return raw.isNotEmpty ? raw : 'Dependent';
  }

  String get _resolvedCareIdNumber {
    final qrCid = _qrData?.careIdNumber.trim() ?? '';
    if (qrCid.isNotEmpty) return qrCid;
    return 'Not issued yet';
  }

  String get _resolvedGuardianName {
    final qrGuard = _qrData?.guardianName?.trim() ?? '';
    if (qrGuard.isNotEmpty) return qrGuard;
    final profileName = DemoPatientProfileStore.instance.currentProfile.fullName.trim();
    return profileName.isNotEmpty ? profileName : 'Account Guardian';
  }

  String get _resolvedDob {
    final direct = _member['dateOfBirth']?.toString().trim() ?? '';
    if (direct.isNotEmpty) return direct;
    final notes = _member['notes']?.toString() ?? '';
    final match = RegExp(r'DOB:\s*([^\n,|]+)', caseSensitive: false).firstMatch(notes);
    if (match != null) {
      final parsed = match.group(1)?.trim() ?? '';
      if (parsed.isNotEmpty) return parsed;
    }
    return 'Not provided';
  }

  String get _resolvedStatusLabel {
    final vs = _member['verificationStatus']?.toString().trim() ?? '';
    if (vs.isNotEmpty) return vs;
    final st = _member['status']?.toString().trim() ?? '';
    return st.isNotEmpty ? st : 'ACTIVE';
  }

  String get _resolvedAvatar {
    final av = _member['avatar']?.toString().trim() ?? '';
    return av.isNotEmpty ? av : 'assets/images/patient_avatar.png';
  }

  String? get _activeQrPayload {
    final qr = _qrData;
    if (qr != null && qr.isActiveAndUsable) {
      return qr.effectivePayload;
    }
    return null;
  }

  void _showSnack(String message, {Color backgroundColor = const Color(0xFF006971)}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _onEnsureDependentQr() async {
    final memberId = _familyMemberId;
    if (memberId == null || memberId.isEmpty || _isMutatingQr) return;
    final wasActive = _activeQrPayload != null;
    setState(() {
      _isMutatingQr = true;
      _qrError = null;
    });

    final res = await QrService.instance.ensureFamilyQr(memberId);
    if (!mounted) return;
    setState(() => _isMutatingQr = false);

    if (res.isSuccess && res.data != null) {
      final next = res.data!;
      setState(() => _qrData = next);
      if (next.isActiveAndUsable) {
        if (next.regenerated == true) {
          _showSnack('Dependent QR code generated.', backgroundColor: const Color(0xFF5B14B8));
        } else if (wasActive) {
          _showSnack('Dependent QR code is already up to date.');
        } else {
          _showSnack('Dependent QR code loaded.');
        }
      } else {
        _showSnack(
          'Dependent QR code could not be activated.',
          backgroundColor: const Color(0xFFBA1A1A),
        );
      }
    } else {
      setState(() => _qrError = res.errorMessage ?? 'Failed to issue dependent QR.');
      _showSnack(
        res.errorMessage ?? 'Failed to issue dependent QR.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<void> _onReplaceDependentQr() async {
    final memberId = _familyMemberId;
    if (memberId == null || memberId.isEmpty || _isMutatingQr) return;
    setState(() {
      _isMutatingQr = true;
      _qrError = null;
    });

    final res = await QrService.instance.replaceFamilyQr(memberId);
    if (!mounted) return;
    setState(() => _isMutatingQr = false);

    if (res.isSuccess && res.data != null) {
      setState(() => _qrData = res.data);
      _showSnack('Dependent QR code rotated.', backgroundColor: const Color(0xFF5B14B8));
    } else {
      _showSnack(
        res.errorMessage ?? 'Failed to rotate dependent QR.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<void> _onRevokeDependentQr() async {
    final memberId = _familyMemberId;
    if (memberId == null || memberId.isEmpty || _isMutatingQr) return;
    setState(() {
      _isMutatingQr = true;
      _qrError = null;
    });

    final res = await QrService.instance.revokeFamilyQr(memberId);
    if (!mounted) return;
    setState(() => _isMutatingQr = false);

    if (res.isSuccess && res.data != null) {
      setState(() => _qrData = res.data);
      _showSnack('Dependent QR code revoked.', backgroundColor: const Color(0xFFBA1A1A));
    } else {
      _showSnack(
        res.errorMessage ?? 'Failed to revoke dependent QR.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<void> _onSaveToGoogleWallet() async {
    final memberId = _familyMemberId;
    if (memberId == null || memberId.isEmpty || _isWalletLoading) return;

    setState(() => _isWalletLoading = true);
    _showSnack('Preparing dependent Google Wallet pass...', backgroundColor: const Color(0xFF0B1C30));

    try {
      final response = await GoogleWalletService.instance.createSaveLink(
        familyMemberId: memberId,
        recipientType: 'FAMILY_MEMBER',
      );
      if (!mounted) return;
      final result = response.data;
      if (response.isSuccess && result != null && result.hasValidSaveUrl) {
        final uri = Uri.parse(result.saveUrl);
        final launcher = widget.urlLauncherOverride ??
            ((Uri u, {LaunchMode mode = LaunchMode.externalApplication}) =>
                launchUrl(u, mode: mode));
        final launched = await launcher(uri, mode: LaunchMode.externalApplication);
        if (!mounted) return;
        setState(() => _isWalletLoading = false);

        if (launched) {
          final blocker = result.blocker;
          final msg = (result.walletApiVerified == false &&
                  blocker != null &&
                  blocker.isNotEmpty)
              ? 'Google Wallet opened. Note: $blocker'
              : 'Google Wallet opened for $_resolvedMemberName.';
          _showSnack(msg);
        } else {
          _showSnack(
            'Unable to open Google Wallet on this device.',
            backgroundColor: const Color(0xFFBA1A1A),
          );
        }
      } else {
        setState(() => _isWalletLoading = false);
        final blockerMsg = result?.blocker;
        _showSnack(
          (blockerMsg != null && blockerMsg.isNotEmpty)
              ? blockerMsg
              : (response.errorMessage ?? 'Google Wallet pass generation failed.'),
          backgroundColor: const Color(0xFFBA1A1A),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isWalletLoading = false);
      _showSnack(
        'Unable to connect to Google Wallet service: $e',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<File> _generateFamilyHealthPdf() async {
    final name = _resolvedMemberName;
    final relation = _resolvedRelationship;
    final careId = _resolvedCareIdNumber;
    final guardian = _resolvedGuardianName;
    final payload = _activeQrPayload;
    final expiresText = _qrData?.expiresAt != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(_qrData!.expiresAt!.toLocal())
        : 'Not active';

    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context ctx) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(32),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'CAREID DEPENDENT HEALTH CARD',
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900,
                      ),
                    ),
                    pw.Text(
                      DateFormat('dd MMM yyyy').format(DateTime.now()),
                      style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700),
                    ),
                  ],
                ),
                pw.Divider(thickness: 1.5, color: PdfColors.blue800),
                pw.SizedBox(height: 16),
                pw.Text('Dependent Name: $name',
                    style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Text('CareID Number: $careId',
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey800)),
                pw.Text('Relationship: $relation',
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey800)),
                pw.Text('Authorized Guardian: $guardian',
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey800)),
                pw.Text('Status: $_resolvedStatusLabel',
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey800)),
                pw.Text('QR Expires: $expiresText',
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey800)),
                pw.SizedBox(height: 24),
                if (payload != null && payload.isNotEmpty)
                  pw.Center(
                    child: pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(
                        errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                      ),
                      data: payload,
                      width: 180,
                      height: 180,
                      color: PdfColors.black,
                      backgroundColor: PdfColors.white,
                      drawText: false,
                    ),
                  )
                else
                  pw.Text(
                    'No active QR credential issued for this dependent.',
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.red800),
                  ),
                pw.SizedBox(height: 24),
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  ),
                  child: pw.Text(
                    'Notice: This CareID dependent credential is verified by CareID Clinical Systems and restricted to authorized healthcare provider review.',
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    final outputDir = await getTemporaryDirectory();
    final sanitized = name.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
    final file = File('${outputDir.path}/CareID_Dependent_${sanitized}_Card.pdf');
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  Future<void> _onShareWithProvider() async {
    if (_activeQrPayload == null) {
      _showSnack(
        'Generate an active dependent QR code before sharing.',
        backgroundColor: const Color(0xFF92400E),
      );
      return;
    }
    try {
      final file = await _generateFamilyHealthPdf();
      final sanitized = _resolvedMemberName.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType: 'application/pdf',
              name: 'CareID_${sanitized}_Health_Card.pdf',
            ),
          ],
          subject: 'CareID Dependent Health Card — $_resolvedMemberName',
        ),
      );
    } catch (e) {
      _showSnack(
        'Failed to open provider share sheet: $e',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<void> _onDownloadPdf() async {
    if (_activeQrPayload == null) {
      _showSnack(
        'Generate an active dependent QR code before downloading a PDF.',
        backgroundColor: const Color(0xFF92400E),
      );
      return;
    }
    try {
      final file = await _generateFamilyHealthPdf();
      final bytes = await file.readAsBytes();
      final safeName =
          _resolvedMemberName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      await Printing.sharePdf(
        bytes: bytes,
        filename: '${safeName}_careid_card.pdf',
      );
      _showSnack(
        'Saved $_resolvedMemberName\'s Health Card PDF (${file.path.split(Platform.pathSeparator).last})',
      );
    } catch (e) {
      _showSnack(
        'Failed to download PDF: $e',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  void _showQrDialog() {
    final payload = _activeQrPayload;
    if (payload == null) {
      _onEnsureDependentQr();
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _resolvedMemberName,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$_resolvedRelationship • $_resolvedCareIdNumber',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFCBC4D4)),
                ),
                child: QrImageView(
                  key: const Key('dependent_dialog_qr_image'),
                  data: payload,
                  version: QrVersions.auto,
                  size: 200.0,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF28006D),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Scan with CareID Doctor App to verify dependent clinical identity',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    'Close',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final missingId = _familyMemberId == null || _familyMemberId!.isEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: _buildTopAppBar(context),
      body: missingId
          ? _buildMissingMemberState(context)
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_memberError != null) ...[
                    _buildErrorBanner(_memberError!),
                    const SizedBox(height: 16),
                  ],

                  // Dependent Digital Card with live CAREID-DEP-QR-V1 QR
                  _buildWalletCard(context),

                  const SizedBox(height: 16),

                  // QR Lifecycle Controls (Generate / Rotate / Revoke / Refresh)
                  _buildQrLifecycleControls(),

                  const SizedBox(height: 16),

                  // Google Wallet Dependent Pass Button
                  _buildGoogleWalletButton(),

                  const SizedBox(height: 20),

                  // Share / Download PDF Actions
                  _buildActionButtons(),

                  const SizedBox(height: 24),

                  // Dependent Health Records & Prescriptions Navigation
                  _buildQuickStatsBento(context),

                  const SizedBox(height: 32),
                ],
              ),
            ),
      bottomNavigationBar: CareIDBottomNavBar(
        currentIndex: _originTabIndex(context),
      ),
    );
  }

  Widget _buildMissingMemberState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.person_off_outlined, size: 52, color: Color(0xFFBA1A1A)),
            const SizedBox(height: 16),
            Text(
              'Dependent Profile Not Specified',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Select a family member from Family Management to view their CareID card and QR credential.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: const Color(0xFF494552),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  Navigator.of(context).pushReplacementNamed(AppRoutes.familyMemberList);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'Go Back',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFDAD8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBA1A1A).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFBA1A1A)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFBA1A1A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FF).withValues(alpha: 0.8),
          border: Border(
            bottom: BorderSide(
              color: Colors.black.withValues(alpha: 0.05),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context).pushReplacementNamed(
                        AppRoutes.familyDashboard,
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.arrow_back_ios_new,
                      size: 18,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Family Member',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                      letterSpacing: -0.3,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 20,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                const Spacer(),
                const CareIDNotificationButton(),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Edit Family Member',
                  icon: const Icon(Icons.edit_outlined, color: Color(0xFF28006D)),
                  onPressed: () async {
                    await Navigator.of(context).pushNamed(
                      AppRoutes.editFamilyMember,
                      arguments: _member,
                    );
                    if (mounted && _familyMemberId != null) {
                      _loadDependentData();
                    }
                  },
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  key: const Key('family_member_header_main_avatar'),
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.smartHealthCard),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF3F1D8B),
                        width: 2,
                      ),
                    ),
                    child: ClipOval(
                      child: ListenableBuilder(
                        listenable: DemoPatientProfileStore.instance,
                        builder: (context, _) => CareIDAvatarImage(
                          avatarUrl: DemoPatientProfileStore
                              .instance
                              .currentProfile
                              .avatarAsset,
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWalletCard(BuildContext context) {
    final activePayload = _activeQrPayload;
    final qrStatusText = _isLoadingQr
        ? 'SYNCING...'
        : (activePayload != null
            ? 'ACTIVE QR'
            : (_qrData?.status.apiValue ?? 'NO QR'));

    return Container(
      constraints: const BoxConstraints(minHeight: 400),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment(-0.8, -0.6),
          end: Alignment(0.8, 0.6),
          colors: [
            Color(0xFF28006D),
            Color(0xFF3F1D8B),
            Color(0xFF006971),
          ],
          stops: [0.0, 0.5, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withValues(alpha: 0.25),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.15),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Card Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 75,
                          height: 54,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(6),
                          child: Image.asset(
                            'assets/images/care_id_logo_small.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Image.asset(
                              'assets/images/care_id_logo_wordmark.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => Text(
                                'CARE ID',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF28006D),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Dependent CareID',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),

                    // Dependent Status Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF75F2FE).withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(9999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.verified_user_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            qrStatusText,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Card Body
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.3),
                          width: 2,
                        ),
                      ),
                      child: FamilyMemberAvatar(
                        memberId: _familyMemberId,
                        photoUrl: _member['photoUrl']?.toString(),
                        size: 92,
                        borderRadius: 18,
                        backgroundColor: const Color(0xFF3F1D8B),
                        iconColor: Colors.white70,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Full Name',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                          Text(
                            _isLoadingMember && _member.isEmpty
                                ? 'Loading...'
                                : _resolvedMemberName,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Relationship',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        color: Colors.white.withValues(alpha: 0.7),
                                      ),
                                    ),
                                    Text(
                                      _resolvedRelationship,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'DOB',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        color: Colors.white.withValues(alpha: 0.7),
                                      ),
                                    ),
                                    Text(
                                      _resolvedDob,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Card Footer (CareID # + Guardian + Live QR Thumbnail)
                Container(
                  padding: const EdgeInsets.only(top: 18),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                        width: 1,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CareID Number',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                            Text(
                              _resolvedCareIdNumber,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF75F2FE),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Guardian: $_resolvedGuardianName',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                            if (_qrError != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _qrError!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  color: const Color(0xFFFFDAD8),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      InkWell(
                        key: const Key('dependent_qr_thumbnail_tap'),
                        onTap: _showQrDialog,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 72,
                          height: 72,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.15),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: _isLoadingQr
                              ? const Center(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Color(0xFF28006D),
                                    ),
                                  ),
                                )
                              : (activePayload != null
                                  ? QrImageView(
                                      key: const Key('dependent_active_qr_image'),
                                      data: activePayload,
                                      version: QrVersions.auto,
                                      size: 60.0,
                                      padding: EdgeInsets.zero,
                                      backgroundColor: Colors.white,
                                      eyeStyle: const QrEyeStyle(
                                        eyeShape: QrEyeShape.square,
                                        color: Color(0xFF28006D),
                                      ),
                                      dataModuleStyle: const QrDataModuleStyle(
                                        dataModuleShape: QrDataModuleShape.square,
                                        color: Color(0xFF28006D),
                                      ),
                                    )
                                  : const Center(
                                      child: Icon(
                                        Icons.qr_code_2_rounded,
                                        size: 36,
                                        color: Color(0xFF28006D),
                                      ),
                                    )),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQrLifecycleControls() {
    final hasActiveQr = _activeQrPayload != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBC4D4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  key: const Key('dependent_generate_qr_button'),
                  onPressed: _isMutatingQr ? null : _onEnsureDependentQr,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF5B14B8),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.qr_code_rounded, size: 18),
                  label: Text(
                    hasActiveQr ? 'View / Refresh QR' : 'Generate Dependent QR',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (hasActiveQr) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('dependent_rotate_qr_button'),
                  onPressed: _isMutatingQr ? null : _onReplaceDependentQr,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF28006D),
                    side: const BorderSide(color: Color(0xFFCBC4D4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    'Rotate',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('dependent_revoke_qr_button'),
                  onPressed: _isMutatingQr ? null : _onRevokeDependentQr,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFBA1A1A),
                    side: const BorderSide(color: Color(0xFFFFDAD8)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    'Revoke',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (_qrData?.expiresAt != null) ...[
            const SizedBox(height: 8),
            Text(
              _activeQrPayload != null
                  ? 'Expires: ${DateFormat('dd MMM yyyy, hh:mm a').format(_qrData!.expiresAt!.toLocal())}'
                  : 'QR Status: ${_qrData!.status.apiValue}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF494552),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(color: Color(0xFF006971), width: 4),
          top: BorderSide(color: Color(0xFFCBC4D4), width: 1),
          right: BorderSide(color: Color(0xFFCBC4D4), width: 1),
          bottom: BorderSide(color: Color(0xFFCBC4D4), width: 1),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF006971).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: Color(0xFF006971),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dependent Profile Status',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  Text(
                    _resolvedRelationship,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Text(
            _resolvedStatusLabel,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF006971),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoogleWalletButton() {
    return GestureDetector(
      key: const Key('dependent_google_wallet_button'),
      onTap: _isWalletLoading ? null : _onSaveToGoogleWallet,
      child: Container(
        height: 54,
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFF75F2FE).withValues(alpha: 0.20),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFCBC4D4)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              'assets/icons/google-tile.svg',
              height: 22,
              width: 22,
            ),
            const SizedBox(width: 10),
            Text(
              _isWalletLoading ? 'Preparing Wallet Pass...' : 'Add to Google Wallet',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9999),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
            ),
          ),
          child: ElevatedButton(
            onPressed: _onShareWithProvider,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.share_outlined, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Share with Provider',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9999),
            border: Border.all(color: const Color(0xFF006971), width: 2),
          ),
          child: OutlinedButton(
            onPressed: _onDownloadPdf,
            style: OutlinedButton.styleFrom(
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.download_rounded, color: Color(0xFF006971), size: 20),
                const SizedBox(width: 8),
                Text(
                  'Download Health PDF',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF006971),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickStatsBento(BuildContext context) {
    return InkWell(
      key: const Key('dependent_view_records_button'),
      onTap: () {
        Navigator.of(context).pushNamed(
          AppRoutes.sharedMedicalRecords,
          arguments: {
            'familyMemberId': _familyMemberId,
            'id': _familyMemberId,
            'memberName': _resolvedMemberName,
            'relationship': _resolvedRelationship,
            'photoUrl': _member['photoUrl'] ?? _member['avatar'],
            'recipientType': 'FAMILY_MEMBER',
            'originTabIndex': _originTabIndex(context),
          },
        );
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: const Color(0xFFE5EEFF),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFBED8FE)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.medical_services_outlined,
                color: Color(0xFF006971),
                size: 26,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Family Health Records & Prescriptions',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'View authorized medical summaries, prescriptions, and scans',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              color: Color(0xFF006971),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
