import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../data/family_service.dart';

/// Displays a family member's profile photo via authenticated GET requests
/// (never unauthenticated Image.network and never JWT in query strings),
/// with immediate cache-busting on photoVersion changes and a neutral fallback.
class FamilyMemberAvatar extends StatefulWidget {
  final String? memberId;
  final String? photoUrl;
  final Uint8List? previewBytes;
  final double size;
  final double borderRadius;
  final Color backgroundColor;
  final Color iconColor;

  const FamilyMemberAvatar({
    super.key,
    this.memberId,
    this.photoUrl,
    this.previewBytes,
    this.size = 64,
    this.borderRadius = 16,
    this.backgroundColor = const Color(0xFFDCE9FF),
    this.iconColor = const Color(0xFF28006D),
  });

  @override
  State<FamilyMemberAvatar> createState() => _FamilyMemberAvatarState();
}

class _FamilyMemberAvatarState extends State<FamilyMemberAvatar> {
  Uint8List? _bytes;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    FamilyService.instance.photoVersion.addListener(_onPhotoVersionChanged);
    _loadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant FamilyMemberAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photoUrl != widget.photoUrl ||
        oldWidget.memberId != widget.memberId ||
        oldWidget.previewBytes != widget.previewBytes) {
      _loadIfNeeded();
    }
  }

  @override
  void dispose() {
    FamilyService.instance.photoVersion.removeListener(_onPhotoVersionChanged);
    super.dispose();
  }

  void _onPhotoVersionChanged() {
    if (!mounted) return;
    _loadIfNeeded(forceRefresh: true);
  }

  Future<void> _loadIfNeeded({bool forceRefresh = false}) async {
    if (widget.previewBytes != null) {
      if (_bytes != null) setState(() => _bytes = null);
      return;
    }
    final url = widget.photoUrl?.trim();
    if (url == null || url.isEmpty) {
      if (_bytes != null) setState(() => _bytes = null);
      return;
    }
    final req = ++_requestId;
    final res = await FamilyService.instance.getMemberPhotoBytes(
      url,
      forceRefresh: forceRefresh,
    );
    if (!mounted || req != _requestId) return;
    if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
      setState(() => _bytes = res.data);
    } else {
      setState(() => _bytes = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayBytes = widget.previewBytes ?? _bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: displayBytes != null
          ? Image.memory(
              displayBytes,
              key: ValueKey('family_avatar_${widget.memberId ?? ''}_${displayBytes.length}_${FamilyService.instance.photoVersion.value}'),
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _neutralFallback(),
            )
          : _neutralFallback(),
    );
  }

  Widget _neutralFallback() {
    return Container(
      width: widget.size,
      height: widget.size,
      color: widget.backgroundColor,
      alignment: Alignment.center,
      child: Icon(
        Icons.person_outline_rounded,
        size: widget.size * 0.5,
        color: widget.iconColor,
      ),
    );
  }
}
