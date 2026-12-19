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
  static Future<void>? _inFlightFetch;
  static bool _listenerRegistered = false;
  static final ValueNotifier<int> cacheVersion = ValueNotifier<int>(0);

  static void _ensureListenerRegistered() {
    if (!_listenerRegistered) {
      _listenerRegistered = true;
      SessionService.registerSessionResetListener(invalidateCache);
    }
  }

  /// Updates the shared avatar cache directly from an already-fetched profile.
  static void syncFromProfile({
    required String? photoUrl,
    required String? doctorName,
    String? authToken,
  }) {
    final resolved = PatientAvatarHelper.resolvePhotoUrl(photoUrl);
    final changed = resolved != _cachedPhotoUrl ||
        (doctorName != null &&
            doctorName.trim().isNotEmpty &&
            doctorName.trim() != _cachedDoctorName) ||
        (authToken != null && authToken != _cachedToken);
    _cachedPhotoUrl = resolved;
    if (doctorName != null && doctorName.trim().isNotEmpty) {
      _cachedDoctorName = doctorName.trim();
    }
    if (authToken != null && authToken.isNotEmpty) {
      _cachedToken = authToken;
    }
    _hasFetched = true;
    if (changed) {
      cacheVersion.value++;
    }
  }

  static void invalidateCache({String? newPhotoUrl}) {
    _cachedPhotoUrl = newPhotoUrl != null
        ? PatientAvatarHelper.resolvePhotoUrl(newPhotoUrl)
        : null;
    if (newPhotoUrl == null) {
      _cachedDoctorName = null;
      _cachedToken = null;
      _hasFetched = false;
      _inFlightFetch = null;
    } else {
      _hasFetched = true;
    }
    cacheVersion.value++;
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
    _photoUrl = DoctorAvatarWidget._cachedPhotoUrl;
    _doctorName = DoctorAvatarWidget._cachedDoctorName;
    _authToken = DoctorAvatarWidget._cachedToken;
    DoctorAvatarWidget.cacheVersion.addListener(_onCacheChanged);
    _load();
  }

  @override
  void dispose() {
    DoctorAvatarWidget.cacheVersion.removeListener(_onCacheChanged);
    super.dispose();
  }

  void _onCacheChanged() {
    if (mounted) {
      _load();
    }
  }

  Future<void> _load() async {
    DoctorAvatarWidget._ensureListenerRegistered();
    final token = await SessionService().getAccessToken();
    final sessionName = await SessionService().getDoctorName();

    final hasValidToken = token != null && token.isNotEmpty;
    if (hasValidToken &&
        (!DoctorAvatarWidget._hasFetched ||
            DoctorAvatarWidget._cachedToken != token)) {
      if (DoctorAvatarWidget._cachedToken != token) {
        DoctorAvatarWidget._cachedPhotoUrl = null;
        DoctorAvatarWidget._cachedDoctorName = null;
        DoctorAvatarWidget._hasFetched = false;
      }
      DoctorAvatarWidget._inFlightFetch ??= () async {
        try {
          final profile = await DoctorService().getMyProfile();
          DoctorAvatarWidget._cachedPhotoUrl =
              PatientAvatarHelper.resolvePhotoUrl(profile.profilePhotoUrl);
          DoctorAvatarWidget._cachedDoctorName = profile.fullName;
          DoctorAvatarWidget._cachedToken = token;
          DoctorAvatarWidget._hasFetched = true;
        } catch (_) {
          // Leave _hasFetched = false so a subsequent load retries cleanly.
          DoctorAvatarWidget._hasFetched = false;
        } finally {
          DoctorAvatarWidget._inFlightFetch = null;
        }
      }();
      await DoctorAvatarWidget._inFlightFetch;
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
