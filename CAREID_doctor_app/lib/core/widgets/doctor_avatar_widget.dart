import 'package:flutter/material.dart';
import '../../data/services/careid_api_services.dart';
import '../services/session_service.dart';
import 'patient_avatar_helper.dart';

/// Displays the authenticated doctor's real uploaded photo across all screens.
/// Never falls back to hardcoded stock photos (e.g. doctor_vance_avatar.png).
class DoctorAvatarWidget extends StatefulWidget {
  final double size;

  const DoctorAvatarWidget({super.key, this.size = 36});

  static String? _cachedPhotoUrl;
  static String? _cachedDoctorName;
  static String? _cachedToken;
  static bool _hasFetched = false;
  static bool _listenerRegistered = false;

  static void _ensureListenerRegistered() {
    if (!_listenerRegistered) {
      _listenerRegistered = true;
      SessionService.registerSessionResetListener(invalidateCache);
    }
  }

  static void invalidateCache() {
    _cachedPhotoUrl = null;
    _cachedDoctorName = null;
    _cachedToken = null;
    _hasFetched = false;
  }

  @override
  State<DoctorAvatarWidget> createState() => _DoctorAvatarWidgetState();
}

class _DoctorAvatarWidgetState extends State<DoctorAvatarWidget> {
  String? _photoUrl;
  String? _doctorName;
  String? _authToken;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    DoctorAvatarWidget._ensureListenerRegistered();
    final token = await SessionService().getAccessToken();
    final sessionName = await SessionService().getDoctorName();
    if (!DoctorAvatarWidget._hasFetched ||
        DoctorAvatarWidget._cachedToken != token) {
      DoctorAvatarWidget._hasFetched = true;
      DoctorAvatarWidget._cachedToken = token;
      try {
        final profile = await DoctorService().getMyProfile();
        DoctorAvatarWidget._cachedPhotoUrl =
            PatientAvatarHelper.resolvePhotoUrl(profile.profilePhotoUrl);
        DoctorAvatarWidget._cachedDoctorName = profile.fullName;
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _authToken = token;
      _photoUrl = DoctorAvatarWidget._cachedPhotoUrl;
      _doctorName = DoctorAvatarWidget._cachedDoctorName ?? sessionName;
    });
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2;
    return PatientAvatarHelper.buildAvatar(
      name: _doctorName ?? 'DR',
      photoUrl: _photoUrl,
      authToken: _authToken,
      radius: radius,
      backgroundColor: const Color(0xFFE8DDFF),
      textColor: const Color(0xFF28006D),
    );
  }
}
