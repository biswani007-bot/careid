import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/qr_pdf_and_share_service.dart';
import '../../data/qr_service.dart';

enum QrDashboardViewState {
  loading,
  active,
  expired,
  revoked,
  disabled,
  none,
  error,
}

/// Page 15: QR Dashboard (Figma node 20:22771)
///
/// Central hub for Patient QR code sharing, lifecycle management, preferences,
/// PDF download, native sharing, and access history navigation.
class QrDashboardPage extends StatefulWidget {
  const QrDashboardPage({super.key});

  @override
  State<QrDashboardPage> createState() => _QrDashboardPageState();
}

class _QrDashboardPageState extends State<QrDashboardPage> {
  static const String _requiredSharingNotice =
      'Anyone with this QR code or its link can view the information you enable until you disable sharing or the QR expires.';

  QrDashboardViewState _viewState = QrDashboardViewState.loading;
  QrMeData? _qrData;
  QrPreferencesData _savedPrefs = QrPreferencesData.defaults();
  QrPreferencesData _draftPrefs = QrPreferencesData.defaults();
  String? _errorMessage;
  bool _isBusy = false;
  bool _isSavingPrefs = false;
  bool _isDownloadingPdf = false;
  bool _isSharing = false;
  QrPdfDownloadResult? _lastDownloadedPdf;
  Timer? _expiryTimer;

  @override
  void initState() {
    super.initState();
    _loadQrDashboard();
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    super.dispose();
  }

  void _scheduleExpiryTimer() {
    _expiryTimer?.cancel();
    _expiryTimer = null;

    if (_viewState != QrDashboardViewState.active) return;
    final expiresAt = _qrData?.expiresAt;
    if (expiresAt == null) return;

    final remaining = expiresAt.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      _expiryTimer = Timer(Duration.zero, () {
        if (!mounted || _qrData == null) return;
        setState(() {
          _viewState = _resolveViewState(_qrData!, _savedPrefs);
        });
      });
      return;
    }

    _expiryTimer = Timer(remaining + const Duration(milliseconds: 50), () {
      if (!mounted || _qrData == null) return;
      setState(() {
        _viewState = _resolveViewState(_qrData!, _savedPrefs);
      });
    });
  }

  QrDashboardViewState _resolveViewState(QrMeData data, QrPreferencesData prefs) {
    if (!prefs.qrSharingEnabled ||
        !data.qrSharingEnabled ||
        data.status == QrStatus.disabled) {
      return QrDashboardViewState.disabled;
    }
    if (data.status == QrStatus.revoked) {
      return QrDashboardViewState.revoked;
    }
    if (data.status == QrStatus.expired ||
        (data.status == QrStatus.active && data.isExpiredByClock)) {
      return QrDashboardViewState.expired;
    }
    if (data.status == QrStatus.active && data.effectivePayload != null) {
      return QrDashboardViewState.active;
    }
    return QrDashboardViewState.none;
  }

  Future<void> _loadQrDashboard() async {
    if (mounted) {
      setState(() {
        _viewState = QrDashboardViewState.loading;
        _errorMessage = null;
      });
    }

    if (DemoPatientProfileStore.instance.currentProfile.fullName.isEmpty &&
        SessionManager.instance.isAuthenticated) {
      await DemoPatientProfileStore.instance.loadFromBackend();
    }

    final results = await Future.wait([
      QrService.instance.getMyQr(),
      QrService.instance.getPreferences(),
    ]);

    if (!mounted) return;

    final qrRes = results[0] as ApiResponse<QrMeData>;
    final prefsRes = results[1] as ApiResponse<QrPreferencesData>;

    if (!qrRes.isSuccess || qrRes.data == null) {
      setState(() {
        _viewState = QrDashboardViewState.error;
        _errorMessage = qrRes.errorMessage ??
            'Unable to load CareID QR status. Please check your connection and try again.';
      });
      return;
    }

    final data = qrRes.data!;
    final resolvedPrefs = prefsRes.isSuccess && prefsRes.data != null
        ? prefsRes.data!
        : QrPreferencesData(
            qrSharingEnabled: data.qrSharingEnabled,
            fields: _savedPrefs.fields,
          );

    setState(() {
      _qrData = data;
      _savedPrefs = resolvedPrefs;
      _draftPrefs = resolvedPrefs;
      _viewState = _resolveViewState(data, resolvedPrefs);
      if (_lastDownloadedPdf != null &&
          _lastDownloadedPdf!.qrUrl != data.effectivePayload) {
        _lastDownloadedPdf = null;
      }
    });
    _scheduleExpiryTimer();
  }

  String _resolvedPatientName() {
    final qrName = _qrData?.patientName.trim() ?? '';
    if (qrName.isNotEmpty) return qrName;
    final profileName = DemoPatientProfileStore.instance.currentProfile.fullName.trim();
    if (profileName.isNotEmpty) return profileName;
    return 'Not provided';
  }

  String _resolvedCareIdNumber() {
    final qrCid = _qrData?.careIdNumber.trim() ?? '';
    if (qrCid.isNotEmpty) return qrCid;
    final store = DemoPatientProfileStore.instance;
    if (store.healthCardNumber.trim().isNotEmpty) {
      return store.healthCardNumber.trim();
    }
    if (store.currentProfile.ciNumber.trim().isNotEmpty) {
      return store.currentProfile.ciNumber.trim();
    }
    if (store.currentProfile.patientId.trim().isNotEmpty) {
      return store.currentProfile.patientId.trim();
    }
    return 'Not provided';
  }

  String get _activeQrUrl {
    if (_viewState != QrDashboardViewState.active) return '';
    return _qrData?.effectivePayload ?? '';
  }

  String get _footerTimestampText {
    final fmt = DateFormat('dd MMM yyyy, hh:mm a');
    switch (_viewState) {
      case QrDashboardViewState.loading:
        return 'Syncing QR status...';
      case QrDashboardViewState.active:
        final expiresAt = _qrData?.expiresAt;
        if (expiresAt != null) {
          return 'Expires: ${fmt.format(expiresAt.toLocal())}';
        }
        final issuedAt = _qrData?.issuedAt;
        if (issuedAt != null) {
          return 'Issued: ${fmt.format(issuedAt.toLocal())}';
        }
        return 'Active 24-hour encrypted pass';
      case QrDashboardViewState.expired:
        final expiresAt = _qrData?.expiresAt;
        return expiresAt != null
            ? 'Expired: ${fmt.format(expiresAt.toLocal())}'
            : 'QR pass expired — tap Generate New to renew';
      case QrDashboardViewState.revoked:
        final revokedAt = _qrData?.revokedAt;
        return revokedAt != null
            ? 'Revoked: ${fmt.format(revokedAt.toLocal())}'
            : 'QR pass revoked';
      case QrDashboardViewState.disabled:
        return 'Public QR sharing is disabled';
      case QrDashboardViewState.none:
        return 'No QR issued yet';
      case QrDashboardViewState.error:
        return 'Unable to sync with CareID server';
    }
  }

  void _showSnack(String message, {Color backgroundColor = const Color(0xFF28006D), SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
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
        action: action,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _onRefreshQr() async {
    if (_isBusy) return;
    await _loadQrDashboard();
  }

  Future<void> _onGenerateNew() async {
    if (_isBusy) return;
    if (!_savedPrefs.qrSharingEnabled || _viewState == QrDashboardViewState.disabled) {
      _showSnack(
        'Enable Public QR Sharing in QR Sharing Preferences below before generating a QR code.',
        backgroundColor: const Color(0xFF92400E),
      );
      return;
    }

    final prevViewState = _viewState;
    final shouldRotate = prevViewState == QrDashboardViewState.active && _qrData != null;
    setState(() => _isBusy = true);
    final res = shouldRotate
        ? await QrService.instance.replaceMyQr()
        : await QrService.instance.ensureMyQr();
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (res.isSuccess && res.data != null) {
      final data = res.data!;
      final nextPrefs = _savedPrefs.copyWith(qrSharingEnabled: data.qrSharingEnabled);
      final nextViewState = _resolveViewState(data, nextPrefs);
      setState(() {
        _qrData = data;
        _savedPrefs = nextPrefs;
        _draftPrefs = nextPrefs;
        _viewState = nextViewState;
        if (_lastDownloadedPdf != null &&
            _lastDownloadedPdf!.qrUrl != data.effectivePayload) {
          _lastDownloadedPdf = null;
        }
      });
      _scheduleExpiryTimer();

      if (nextViewState == QrDashboardViewState.active &&
          _activeQrUrl.isNotEmpty) {
        final regenerated = shouldRotate || data.regenerated == true;
        final String msg;
        final Color bgColor;
        if (regenerated) {
          msg = shouldRotate
              ? 'New 24-hour CareID QR code generated. Previous QR codes are now inactive.'
              : 'New 24-hour CareID QR code generated.';
          bgColor = const Color(0xFF5B14B8);
        } else if (prevViewState == QrDashboardViewState.active) {
          msg = 'Active QR code is already up to date.';
          bgColor = const Color(0xFF006971);
        } else {
          msg = 'Active CareID QR code loaded.';
          bgColor = const Color(0xFF006971);
        }
        _showSnack(msg, backgroundColor: bgColor);
      } else if (nextViewState == QrDashboardViewState.disabled) {
        _showSnack(
          'Public QR sharing is disabled. Enable it in preferences below first.',
          backgroundColor: const Color(0xFF92400E),
        );
      } else {
        _showSnack(
          'No active QR code could be issued. Please try again.',
          backgroundColor: const Color(0xFFBA1A1A),
        );
      }
    } else {
      final code = QrService.instance.extractErrorCode(res);
      if (res.statusCode == 409 || code == 'QR_SHARING_DISABLED') {
        _expiryTimer?.cancel();
        _expiryTimer = null;
        setState(() {
          _viewState = QrDashboardViewState.disabled;
          _savedPrefs = _savedPrefs.copyWith(qrSharingEnabled: false);
          _draftPrefs = _draftPrefs.copyWith(qrSharingEnabled: false);
        });
        _showSnack(
          'Public QR sharing is disabled. Enable it in preferences below first.',
          backgroundColor: const Color(0xFF92400E),
        );
      } else {
        _showSnack(
          res.errorMessage ?? 'Failed to generate QR code. Please try again.',
          backgroundColor: const Color(0xFFBA1A1A),
        );
      }
    }
  }

  Future<void> _onReplaceQr() async {
    if (_isBusy) return;
    if (!_savedPrefs.qrSharingEnabled || _viewState == QrDashboardViewState.disabled) {
      _showSnack(
        'Enable Public QR Sharing before replacing your QR code.',
        backgroundColor: const Color(0xFF92400E),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Replace Active QR Code?',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        content: Text(
          'Replacing your QR code will immediately invalidate your current QR code and any previously downloaded PDFs or shared links. Your CareID number will remain unchanged.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: const Color(0xFF494552),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF5B14B8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Replace QR',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isBusy = true);
    final res = await QrService.instance.replaceMyQr();
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (res.isSuccess && res.data != null) {
      final data = res.data!;
      setState(() {
        _qrData = data;
        _lastDownloadedPdf = null;
        _viewState = _resolveViewState(data, _savedPrefs);
      });
      _scheduleExpiryTimer();
      _showSnack(
        'QR code replaced. Previous QR codes are now inactive.',
        backgroundColor: const Color(0xFF5B14B8),
      );
    } else {
      _showSnack(
        res.errorMessage ?? 'Failed to replace QR code.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<void> _onRevokeQr() async {
    if (_isBusy || _viewState != QrDashboardViewState.active) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Revoke QR Code?',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        content: Text(
          'This will immediately deactivate your active CareID QR code. Anyone scanning it or opening the link will no longer see your details.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: const Color(0xFF494552),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Revoke',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isBusy = true);
    final res = await QrService.instance.revokeMyQr();
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (res.isSuccess && res.data != null) {
      final data = res.data!;
      setState(() {
        _qrData = data;
        _lastDownloadedPdf = null;
        _viewState = _resolveViewState(data, _savedPrefs);
      });
      _scheduleExpiryTimer();
      _showSnack(
        'QR code revoked successfully.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    } else {
      _showSnack(
        res.errorMessage ?? 'Failed to revoke QR code.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<void> _onDownloadPdf() async {
    if (_isDownloadingPdf) return;
    final qrUrl = _activeQrUrl;
    if (qrUrl.isEmpty) {
      _showSnack(
        'Generate an active QR code before downloading a PDF.',
        backgroundColor: const Color(0xFF92400E),
      );
      return;
    }

    setState(() => _isDownloadingPdf = true);
    try {
      final result = await QrPdfAndShareService.instance.downloadQrPdf(
        qrUrl: qrUrl,
        patientName: _resolvedPatientName(),
        careIdNumber: _resolvedCareIdNumber(),
        issuedAt: _qrData?.issuedAt,
        expiresAt: _qrData?.expiresAt,
      );
      QrService.instance.recordDownloadedPdf(
        filePath: result.filePath,
        qrUrl: result.qrUrl,
      );
      if (!mounted) return;
      setState(() {
        _lastDownloadedPdf = result;
        _isDownloadingPdf = false;
      });
      _showSnack(
        'Saved ${result.fileName}',
        backgroundColor: const Color(0xFF006971),
        action: SnackBarAction(
          label: 'Open PDF',
          textColor: const Color(0xFF75F2FE),
          onPressed: () => _openDownloadedPdf(result.filePath),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDownloadingPdf = false);
      _showSnack(
        'Unable to save PDF: $e',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  Future<void> _openDownloadedPdf(String filePath) async {
    final error = await QrPdfAndShareService.instance.openPdf(filePath);
    if (!mounted) return;
    if (error != null) {
      _showSnack(error, backgroundColor: const Color(0xFFBA1A1A));
    }
  }

  Future<void> _onTogglePublicSharing(bool nextEnabled) async {
    if (_isBusy) return;

    if (nextEnabled) {
      final f = _draftPrefs.fields;
      final selectedLabels = <String>[
        if (f.fullName) 'Full name',
        if (f.careIdNumber) 'CareID number',
        if (f.dateOfBirth) 'Date of birth',
        if (f.bloodGroup) 'Blood group',
        if (f.gender) 'Gender',
        if (f.profilePhoto) 'Profile photo',
        if (f.mobileNumber) 'Mobile number',
        if (f.emailAddress) 'Email address',
        if (f.residentialAddress) 'Residential address',
      ];
      final summary = selectedLabels.isEmpty
          ? 'No fields are currently selected.'
          : 'Selected fields: ${selectedLabels.join(', ')}.';

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'Enable Public QR Sharing?',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          content: Text(
            'This will activate your CareID QR code using your selected preferences.\n\n$summary',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF494552),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF494552),
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF5B14B8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                'Enable',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;
    }

    final nextPrefs = _draftPrefs.copyWith(qrSharingEnabled: nextEnabled);
    setState(() => _isBusy = true);

    final prefRes = await QrService.instance.updatePreferences(nextPrefs);
    if (!mounted) return;

    if (!prefRes.isSuccess) {
      setState(() => _isBusy = false);
      _showSnack(
        prefRes.errorMessage ?? 'Failed to update QR sharing setting.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
      return;
    }

    final saved = prefRes.data ?? nextPrefs;
    var updatedQr = _qrData;

    if (nextEnabled) {
      final qrRes = await QrService.instance.ensureMyQr();
      if (!mounted) return;
      if (qrRes.isSuccess && qrRes.data != null) {
        updatedQr = qrRes.data;
      }
    } else if (_viewState == QrDashboardViewState.active ||
        _qrData?.status == QrStatus.active) {
      final revokeRes = await QrService.instance.revokeMyQr();
      if (!mounted) return;
      if (revokeRes.isSuccess && revokeRes.data != null) {
        updatedQr = revokeRes.data;
      }
    }

    setState(() {
      _isBusy = false;
      _savedPrefs = saved;
      _draftPrefs = saved;
      _qrData = updatedQr;
      _lastDownloadedPdf = null;
      _viewState = updatedQr != null
          ? _resolveViewState(updatedQr, saved)
          : (saved.qrSharingEnabled
              ? QrDashboardViewState.none
              : QrDashboardViewState.disabled);
    });
    _scheduleExpiryTimer();

    _showSnack(
      nextEnabled
          ? 'Public QR sharing enabled and QR code activated.'
          : 'Public QR sharing disabled and active QR code revoked.',
      backgroundColor: nextEnabled ? const Color(0xFF006971) : const Color(0xFF494552),
    );
  }

  Future<void> _onShareQr() async {
    if (_isSharing) return;
    if (!_savedPrefs.qrSharingEnabled || _viewState == QrDashboardViewState.disabled) {
      _showSnack(
        'Enable Public QR Sharing before sharing your QR code.',
        backgroundColor: const Color(0xFF92400E),
      );
      return;
    }
    final qrUrl = _activeQrUrl;
    if (qrUrl.isEmpty) {
      _showSnack(
        'Generate an active QR code before sharing.',
        backgroundColor: const Color(0xFF92400E),
      );
      return;
    }

    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null ? box.localToGlobal(Offset.zero) & box.size : null;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Share CareID QR',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Share your active QR code without attaching private health records.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  key: const Key('share_qr_image_option'),
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5EEFF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF28006D)),
                  ),
                  title: Text(
                    'Share QR Image',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  subtitle: Text(
                    'High-contrast scannable PNG',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _executeShareImage(qrUrl, origin);
                  },
                ),
                const Divider(height: 12),
                ListTile(
                  key: const Key('share_qr_pdf_option'),
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5EEFF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFF006971)),
                  ),
                  title: Text(
                    'Share PDF',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  subtitle: Text(
                    '1-page A4 CareID Secure Health Identity PDF',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _executeSharePdf(qrUrl, origin);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _executeShareImage(String qrUrl, Rect? origin) async {
    setState(() => _isSharing = true);
    final res = await QrPdfAndShareService.instance.shareQrImage(
      qrUrl: qrUrl,
      careIdNumber: _resolvedCareIdNumber(),
      sharePositionOrigin: origin,
    );
    if (!mounted) return;
    setState(() => _isSharing = false);
    if (!res.completed && !res.cancelled) {
      _showSnack(res.message, backgroundColor: const Color(0xFFBA1A1A));
    } else if (res.cancelled) {
      _showSnack(res.message, backgroundColor: const Color(0xFF494552));
    }
  }

  Future<void> _executeSharePdf(String qrUrl, Rect? origin) async {
    setState(() => _isSharing = true);
    final res = await QrPdfAndShareService.instance.shareQrPdf(
      qrUrl: qrUrl,
      patientName: _resolvedPatientName(),
      careIdNumber: _resolvedCareIdNumber(),
      issuedAt: _qrData?.issuedAt,
      expiresAt: _qrData?.expiresAt,
      existingPdfPath: _lastDownloadedPdf?.filePath,
      existingPdfQrUrl: _lastDownloadedPdf?.qrUrl,
      sharePositionOrigin: origin,
    );
    if (!mounted) return;
    setState(() => _isSharing = false);
    if (!res.completed && !res.cancelled) {
      _showSnack(res.message, backgroundColor: const Color(0xFFBA1A1A));
    } else if (res.cancelled) {
      _showSnack(res.message, backgroundColor: const Color(0xFF494552));
    }
  }

  Future<void> _onSavePreferences() async {
    if (_isSavingPrefs) return;
    setState(() => _isSavingPrefs = true);
    final res = await QrService.instance.updatePreferences(_draftPrefs);
    if (!mounted) return;

    if (res.isSuccess && res.data != null) {
      final saved = res.data!;
      final qrRes = await QrService.instance.getMyQr();
      if (!mounted) return;
      setState(() {
        _isSavingPrefs = false;
        _savedPrefs = saved;
        _draftPrefs = saved;
        if (qrRes.isSuccess && qrRes.data != null) {
          _qrData = qrRes.data!;
          _viewState = _resolveViewState(qrRes.data!, saved);
          if (_lastDownloadedPdf != null &&
              _lastDownloadedPdf!.qrUrl != qrRes.data!.effectivePayload) {
            _lastDownloadedPdf = null;
          }
        } else if (!saved.qrSharingEnabled) {
          _viewState = QrDashboardViewState.disabled;
          _lastDownloadedPdf = null;
        }
      });
      _scheduleExpiryTimer();
      _showSnack(
        'QR sharing preferences saved.',
        backgroundColor: const Color(0xFF006971),
      );
    } else {
      setState(() => _isSavingPrefs = false);
      _showSnack(
        res.errorMessage ?? 'Failed to save QR sharing preferences.',
        backgroundColor: const Color(0xFFBA1A1A),
      );
    }
  }

  void _onAccessHistory() {
    Navigator.of(context).pushNamed(AppRoutes.accessHistory);
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = 120.0 + MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(top: 72, bottom: bottomPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(height: 8),

                        // Section 1: Main White QR Card
                        _buildMainQrCard(),

                        if (_lastDownloadedPdf != null &&
                            _lastDownloadedPdf!.qrUrl == _activeQrUrl &&
                            _activeQrUrl.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _buildDownloadedPdfCard(_lastDownloadedPdf!),
                        ],

                        const SizedBox(height: 24),

                        // Section 2: 2x2 Bento Quick Actions Grid
                        _buildQuickActionGrid(),

                        const SizedBox(height: 24),

                        // Section 3: QR Sharing Preferences
                        _buildSharingPreferencesCard(),

                        const SizedBox(height: 24),

                        // Section 4: Data Privacy Guard Banner
                        _buildDataPrivacyBanner(),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Fixed Glassmorphic Top App Bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),

          // Persistent Unified Bottom Navigation Bar
          const Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: CareIDBottomNavBar(currentIndex: -1),
          ),
        ],
      ),
    );
  }

  Widget _buildTopAppBar() {
    final topPadding = MediaQuery.paddingOf(context).top;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          constraints: BoxConstraints(minHeight: 64 + topPadding),
          padding: EdgeInsets.only(
            top: topPadding + 8,
            bottom: 8,
            left: 16,
            right: 16,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF).withValues(alpha: 0.90),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: 0.8),
                width: 1.0,
              ),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x05000000),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/icons/qr_back_chevron.svg',
                            width: 16,
                            height: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'QR Sharing',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0B1C30),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Image.asset(
                      'assets/images/card_id_badge.png',
                      height: 20,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CareIDNotificationButton(),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub);
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFE8DDFF),
                          width: 2,
                        ),
                      ),
                      child: ClipOval(
                        child: ListenableBuilder(
                          listenable: DemoPatientProfileStore.instance,
                          builder: (context, _) => CareIDAvatarImage(
                            avatarUrl: DemoPatientProfileStore
                                .instance.currentProfile.avatarAsset,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusPill() {
    Color bgColor;
    Color textColor;
    String label;
    IconData? iconData;

    switch (_viewState) {
      case QrDashboardViewState.loading:
        bgColor = const Color(0xFFE5EEFF);
        textColor = const Color(0xFF28006D);
        label = 'Syncing QR...';
        iconData = Icons.sync_rounded;
        break;
      case QrDashboardViewState.active:
        bgColor = const Color(0xFF75F2FE);
        textColor = const Color(0xFF006D76);
        label = 'Active & Encrypted';
        iconData = null;
        break;
      case QrDashboardViewState.expired:
        bgColor = const Color(0xFFFEF3C7);
        textColor = const Color(0xFF92400E);
        label = 'Expired';
        iconData = Icons.timer_off_outlined;
        break;
      case QrDashboardViewState.revoked:
        bgColor = const Color(0xFFFFDAD8);
        textColor = const Color(0xFFBA1A1A);
        label = 'Revoked';
        iconData = Icons.block_rounded;
        break;
      case QrDashboardViewState.disabled:
        bgColor = const Color(0xFFE5EEFF);
        textColor = const Color(0xFF494552);
        label = 'Sharing Disabled';
        iconData = Icons.visibility_off_outlined;
        break;
      case QrDashboardViewState.none:
        bgColor = const Color(0xFFE5EEFF);
        textColor = const Color(0xFF28006D);
        label = 'No Active QR';
        iconData = Icons.qr_code_2_rounded;
        break;
      case QrDashboardViewState.error:
        bgColor = const Color(0xFFFFDAD8);
        textColor = const Color(0xFFBA1A1A);
        label = 'Connection Error';
        iconData = Icons.wifi_off_rounded;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (iconData == null)
            SvgPicture.asset(
              'assets/icons/active_encrypted_badge.svg',
              width: 12,
              height: 15,
            )
          else
            Icon(iconData, size: 14, color: textColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: textColor,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQrBoxContent(double qrBoxSize) {
    switch (_viewState) {
      case QrDashboardViewState.loading:
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Color(0xFF5B14B8)),
            const SizedBox(height: 14),
            Text(
              'Loading your CareID QR...',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        );

      case QrDashboardViewState.active:
        final qrUrl = _activeQrUrl;
        return QrImageView(
          key: const Key('careid_active_qr_image'),
          data: qrUrl,
          version: QrVersions.auto,
          size: qrBoxSize - 8,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          backgroundColor: Colors.white,
          padding: const EdgeInsets.all(16),
          eyeStyle: const QrEyeStyle(
            eyeShape: QrEyeShape.square,
            color: Colors.black,
          ),
          dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square,
            color: Colors.black,
          ),
        );

      case QrDashboardViewState.expired:
        return _buildQrUnavailablePlaceholder(
          icon: Icons.timer_off_outlined,
          iconColor: const Color(0xFF92400E),
          title: 'QR Code Expired',
          subtitle: 'Tap Generate New below to issue a new 24-hour QR code.',
        );

      case QrDashboardViewState.revoked:
        return _buildQrUnavailablePlaceholder(
          icon: Icons.block_rounded,
          iconColor: const Color(0xFFBA1A1A),
          title: 'QR Code Revoked',
          subtitle: 'This QR code is inactive. Tap Generate New to create a new code.',
        );

      case QrDashboardViewState.disabled:
        return _buildQrUnavailablePlaceholder(
          icon: Icons.visibility_off_outlined,
          iconColor: const Color(0xFF494552),
          title: 'Public Sharing Disabled',
          subtitle: 'Turn on Enable Public QR Sharing below to activate your QR code.',
        );

      case QrDashboardViewState.none:
        return _buildQrUnavailablePlaceholder(
          icon: Icons.qr_code_2_rounded,
          iconColor: const Color(0xFF28006D),
          title: 'No Active QR Code',
          subtitle: 'Tap Generate New below to create your 24-hour CareID QR code.',
        );

      case QrDashboardViewState.error:
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                size: 40,
                color: Color(0xFFBA1A1A),
              ),
              const SizedBox(height: 10),
              Text(
                _errorMessage ?? 'Unable to load QR status.',
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                key: const Key('qr_retry_button'),
                onPressed: _loadQrDashboard,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF5B14B8),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  'Retry',
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _buildQrUnavailablePlaceholder({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: iconColor),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainQrCard() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final qrBoxSize = math.min(256.0, math.max(184.0, screenWidth - 104));

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 440),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A3F1D8B),
            blurRadius: 20,
            offset: Offset(0, 0),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        child: Column(
          children: [
            // Header Row: Revoke, Status Badge, Refresh
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (_viewState == QrDashboardViewState.active)
                  GestureDetector(
                    key: const Key('revoke_qr_button'),
                    onTap: _onRevokeQr,
                    behavior: HitTestBehavior.opaque,
                    child: Tooltip(
                      message: 'Revoke QR',
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFBA1A1A).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.block_rounded,
                            size: 18,
                            color: Color(0xFFBA1A1A),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 40),

                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: _buildStatusPill(),
                  ),
                ),

                GestureDetector(
                  key: const Key('refresh_qr_button'),
                  onTap: _onRefreshQr,
                  behavior: HitTestBehavior.opaque,
                  child: Tooltip(
                    message: 'Sync QR status',
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFF28006D).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: AnimatedRotation(
                          turns: (_isBusy || _viewState == QrDashboardViewState.loading)
                              ? 1.0
                              : 0.0,
                          duration: const Duration(milliseconds: 600),
                          child: SvgPicture.asset(
                            'assets/icons/card_header_refresh.svg',
                            width: 16,
                            height: 16,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Centered Responsive QR Box
            Container(
              width: qrBoxSize,
              height: qrBoxSize,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF28006D).withValues(alpha: 0.12),
                  width: 2,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Center(child: _buildQrBoxContent(qrBoxSize)),
            ),

            const SizedBox(height: 20),

            // Identity Details: Patient Name & CareID Number
            ListenableBuilder(
              listenable: DemoPatientProfileStore.instance,
              builder: (context, _) {
                final name = _resolvedPatientName();
                final cidText = _resolvedCareIdNumber();
                return Column(
                  children: [
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      cidText,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF494552),
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                );
              },
            ),

            if (_viewState == QrDashboardViewState.active) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const Key('replace_qr_button'),
                onPressed: _isBusy ? null : _onReplaceQr,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF5B14B8),
                  side: const BorderSide(color: Color(0xFFCBC4D4)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
                icon: const Icon(Icons.autorenew_rounded, size: 16),
                label: Text(
                  'Replace QR',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 18),

            // Footer Divider + Timestamp Row
            Container(
              padding: const EdgeInsets.only(top: 14),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: const Color(0xFFD3E4FE).withValues(alpha: 0.70),
                    width: 1.0,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SvgPicture.asset(
                    'assets/icons/last_updated_clock.svg',
                    width: 14,
                    height: 14,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _footerTimestampText,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadedPdfCard(QrPdfDownloadResult pdfResult) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F8FA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF75F2FE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Color(0xFF006D76), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Saved ${pdfResult.fileName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                key: const Key('open_pdf_button'),
                onPressed: () => _openDownloadedPdf(pdfResult.filePath),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF006971),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(
                  'Open PDF',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('share_downloaded_pdf_button'),
                onPressed: () {
                  final box = context.findRenderObject() as RenderBox?;
                  final origin = box != null ? box.localToGlobal(Offset.zero) & box.size : null;
                  _executeSharePdf(pdfResult.qrUrl, origin);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF28006D),
                  side: const BorderSide(color: Color(0xFF28006D)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.share_rounded, size: 16),
                label: Text(
                  'Share',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionGrid() {
    final bool canUseActiveQr = _viewState == QrDashboardViewState.active;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                key: const Key('bento_generate_new'),
                onTap: _onGenerateNew,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 128),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFA44CFF),
                        Color(0xFF5B14B8),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x335B14B8),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F9FF).withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/icons/bento_generate_new.svg',
                            width: 18,
                            height: 18,
                            colorFilter: const ColorFilter.mode(
                              Colors.white,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Generate New',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.28,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: GestureDetector(
                key: const Key('bento_share_qr'),
                onTap: _onShareQr,
                behavior: HitTestBehavior.opaque,
                child: Opacity(
                  opacity: canUseActiveQr ? 1.0 : 0.65,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 128),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCE9FF),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0A000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF28006D).withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/icons/bento_share_qr.svg',
                              width: 18,
                              height: 20,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Share QR',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B1C30),
                            letterSpacing: 0.28,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                key: const Key('bento_download_pdf'),
                onTap: _onDownloadPdf,
                behavior: HitTestBehavior.opaque,
                child: Opacity(
                  opacity: canUseActiveQr ? 1.0 : 0.65,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 128),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCE9FF),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0A000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF28006D).withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: _isDownloadingPdf
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF28006D),
                                    ),
                                  )
                                : SvgPicture.asset(
                                    'assets/icons/bento_download_pdf.svg',
                                    width: 20,
                                    height: 20,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Download PDF',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B1C30),
                            letterSpacing: 0.28,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: GestureDetector(
                key: const Key('bento_access_history'),
                onTap: _onAccessHistory,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 128),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCE9FF),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF28006D).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/icons/bento_access_history.svg',
                            width: 18,
                            height: 18,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Access History',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                          letterSpacing: 0.28,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSharingPreferencesCard() {
    final fields = _draftPrefs.fields;
    final enabledCount = [
      fields.fullName,
      fields.careIdNumber,
      fields.dateOfBirth,
      fields.bloodGroup,
      fields.gender,
      fields.profilePhoto,
      fields.mobileNumber,
      fields.emailAddress,
      fields.residentialAddress,
    ].where((v) => v).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'QR Sharing Preferences',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _draftPrefs.qrSharingEnabled
                      ? const Color(0xFF75F2FE)
                      : const Color(0xFFE5EEFF),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  _draftPrefs.qrSharingEnabled ? 'Enabled' : 'Disabled',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _draftPrefs.qrSharingEnabled
                        ? const Color(0xFF006D76)
                        : const Color(0xFF494552),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Master Opt-in Switch
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5EEFF)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enable Public QR Sharing',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$enabledCount of 9 fields selected',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const Key('qr_sharing_master_switch'),
                  value: _draftPrefs.qrSharingEnabled,
                  activeThumbColor: Colors.white,
                  activeTrackColor: const Color(0xFF28006D),
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: const Color(0xFFCBC4D4),
                  onChanged: (val) => _onTogglePublicSharing(val),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Required Notice Text
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE5EEFF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _requiredSharingNotice,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF0B1C30),
                height: 1.4,
              ),
            ),
          ),

          const SizedBox(height: 14),

          Text(
            'Visible Information When Scanned',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF28006D),
            ),
          ),
          const SizedBox(height: 6),

          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_fullName'),
            label: 'Full name',
            value: fields.fullName,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(fullName: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_careIdNumber'),
            label: 'CareID number',
            value: fields.careIdNumber,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(careIdNumber: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_dateOfBirth'),
            label: 'Date of birth',
            value: fields.dateOfBirth,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(dateOfBirth: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_bloodGroup'),
            label: 'Blood group',
            value: fields.bloodGroup,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(bloodGroup: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_gender'),
            label: 'Gender',
            value: fields.gender,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(gender: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_profilePhoto'),
            label: 'Profile photo',
            value: fields.profilePhoto,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(profilePhoto: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_mobileNumber'),
            label: 'Mobile number',
            value: fields.mobileNumber,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(mobileNumber: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_emailAddress'),
            label: 'Email address',
            value: fields.emailAddress,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(emailAddress: v),
              );
            }),
          ),
          _buildFieldToggleRow(
            switchKey: const Key('qr_field_switch_residentialAddress'),
            label: 'Residential address',
            value: fields.residentialAddress,
            onChanged: (v) => setState(() {
              _draftPrefs = _draftPrefs.copyWith(
                fields: fields.copyWith(residentialAddress: v),
              );
            }),
          ),

          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              key: const Key('save_qr_preferences_button'),
              onPressed: _isSavingPrefs ? null : _onSavePreferences,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isSavingPrefs
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Save Preferences',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldToggleRow({
    required Key switchKey,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF0B1C30),
              ),
            ),
          ),
          Switch(
            key: switchKey,
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: const Color(0xFF28006D),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: const Color(0xFFCBC4D4),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildDataPrivacyBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE5EEFF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Color(0xFF006971),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SvgPicture.asset(
                'assets/icons/privacy_guard_shield.svg',
                width: 16,
                height: 20,
                colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Data Privacy Guard',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                    letterSpacing: 0.28,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Your QR code expires automatically every 24 hours to ensure your health data stays secure.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF494552),
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
