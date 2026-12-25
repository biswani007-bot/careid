import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/family_service.dart';
import '../widgets/family_member_avatar.dart';

/// Page 45: Member Permissions & Sharing (Figma node 20:22307)
/// Exact implementation matching Figma node 20:22307
class MemberPermissionsSharingPage extends StatefulWidget {
  const MemberPermissionsSharingPage({super.key});

  @override
  State<MemberPermissionsSharingPage> createState() =>
      _MemberPermissionsSharingPageState();
}

class _MemberPermissionsSharingPageState
    extends State<MemberPermissionsSharingPage> {
  bool _medicalRecords = true;
  bool _dentalRecords = true;
  bool _visionRecords = false;
  bool _emergencyContact = true;
  bool _temporaryAccess = false;
  bool _isSaving = false;
  bool _initializedConsents = false;
  List<Map<String, dynamic>> _existingConsents = const [];
  String? _memberId;
  String? _memberPhotoUrl;
  String _memberName = 'Family Member';

  static String _formatMemberDisplayName(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return 'Family Member';
    final uuidRegex = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    if (uuidRegex.hasMatch(trimmed)) return 'Family Member';
    final cleaned = trimmed
        .replaceAll(RegExp(r'\[[^\]]*[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[^\]]*\]\s*'), '')
        .replaceAll(
          RegExp(r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'),
          '',
        )
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return cleaned.isEmpty ? 'Family Member' : cleaned;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedConsents) return;
    _initializedConsents = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    final data = args is Map<String, dynamic> ? args : <String, dynamic>{};
    _memberId = (data['id'] ?? data['familyMemberId'])?.toString();
    _memberPhotoUrl = (data['photoUrl'] ?? data['profilePhotoUrl'])?.toString();
    _loadExistingConsents();
  }

  Future<void> _loadExistingConsents() async {
    if (_memberId == null || _memberId!.isEmpty) return;
    final res = await FamilyService.instance.getConsents();
    if (!mounted) return;
    if (!res.isSuccess || res.data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.errorMessage ?? 'Unable to load current permissions.',
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    final memberConsents = res.data!
        .where((c) => c['familyMemberId']?.toString() == _memberId && c['isActive'] == true)
        .toList();
    setState(() {
      _existingConsents = memberConsents;
      final cats = memberConsents.map((c) => c['category']?.toString() ?? '').toSet();
      _medicalRecords = cats.contains('MEDICAL_RECORDS');
      _dentalRecords = cats.contains('DENTAL_RECORDS');
      _visionRecords = cats.contains('VISION_RECORDS');
      _emergencyContact = cats.contains('EMERGENCY_ACCESS');
      _temporaryAccess = memberConsents.any((c) => c['expiresAt'] != null);
    });
  }

  Future<void> _onSave() async {
    if (_memberId == null || _memberId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Missing family member ID')),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final expiresAt = _temporaryAccess
          ? DateTime.now().add(const Duration(days: 365)).toIso8601String().split('T').first
          : null;

      final desired = <String, bool>{
        'MEDICAL_RECORDS': _medicalRecords,
        'DENTAL_RECORDS': _dentalRecords,
        'VISION_RECORDS': _visionRecords,
        'EMERGENCY_ACCESS': _emergencyContact,
      };

      for (final entry in desired.entries) {
        final existing = _existingConsents
            .where((c) => c['category']?.toString() == entry.key && c['isActive'] == true)
            .toList();
        if (entry.value) {
          final hasMatchingExpiry = existing.any(
            (c) => _temporaryAccess ? c['expiresAt'] != null : c['expiresAt'] == null,
          );
          if (existing.isEmpty) {
            final grantRes = await FamilyService.instance.grantConsent(
              familyMemberId: _memberId!,
              category: entry.key,
              expiresAt: expiresAt,
              notes: 'Updated member permissions',
            );
            if (!grantRes.isSuccess) {
              throw Exception(grantRes.errorMessage ?? 'Unable to grant ${entry.key}');
            }
          } else if (!hasMatchingExpiry) {
            for (final c in existing) {
              final cid = c['id']?.toString();
              if (cid != null && cid.isNotEmpty) {
                final revRes = await FamilyService.instance.revokeConsent(cid);
                if (!revRes.isSuccess) {
                  throw Exception(revRes.errorMessage ?? 'Unable to update ${entry.key}');
                }
              }
            }
            final grantRes = await FamilyService.instance.grantConsent(
              familyMemberId: _memberId!,
              category: entry.key,
              expiresAt: expiresAt,
              notes: 'Updated member permissions',
            );
            if (!grantRes.isSuccess) {
              throw Exception(grantRes.errorMessage ?? 'Unable to grant ${entry.key}');
            }
          }
        } else {
          for (final c in existing) {
            final cid = c['id']?.toString();
            if (cid != null && cid.isNotEmpty) {
              final revRes = await FamilyService.instance.revokeConsent(cid);
              if (!revRes.isSuccess) {
                throw Exception(revRes.errorMessage ?? 'Unable to revoke ${entry.key}');
              }
            }
          }
        }
      }
      await _loadExistingConsents();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Permissions saved for $_memberName',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF006971),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save permissions: $e'),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _onShareWithDoctor() async {
    if (_memberId == null || _memberId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Missing family member ID')),
      );
      return;
    }
    final categories = <String>[
      if (_medicalRecords) 'MEDICAL_RECORDS',
      if (_dentalRecords) 'DENTAL_RECORDS',
      if (_visionRecords) 'VISION_RECORDS',
      if (_emergencyContact) 'EMERGENCY_ACCESS',
    ];
    if (categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one record category to share')),
      );
      return;
    }

    List<dynamic> doctors = [];
    try {
      final res = await ApiClient().get('/doctors');
      final payload = res.data;
      if (payload is List) {
        doctors = payload;
      } else if (payload is Map && payload['data'] is List) {
        doctors = payload['data'] as List;
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to load doctors: $e')),
      );
      return;
    }

    if (!mounted) return;
    String query = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = doctors.where((d) {
            final name = (d['fullName'] ?? '').toString().toLowerCase();
            final spec = (d['primarySpecialization'] ?? '').toString().toLowerCase();
            return query.isEmpty || name.contains(query) || spec.contains(query);
          }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Share $_memberName\'s Records with Doctor',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search doctor by name or specialty...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setModalState(() => query = v.toLowerCase()),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollCtrl,
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final doc = filtered[i];
                        return ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.medical_services)),
                          title: Text(doc['fullName'] ?? 'Doctor'),
                          subtitle: Text(doc['primarySpecialization'] ?? 'General'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            Navigator.pop(ctx);
                            try {
                              final shareRes = await ApiClient().post('/family/members/$_memberId/share-doctor', body: {
                                'doctorProfileId': doc['id'],
                                'categories': categories,
                              });
                              if (!mounted) return;
                              if (shareRes.isSuccess) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Shared with ${doc['fullName']}'),
                                    backgroundColor: const Color(0xFF006971),
                                  ),
                                );
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(shareRes.errorMessage ?? 'Share failed'),
                                    backgroundColor: const Color(0xFFBA1A1A),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Share failed: $e'),
                                  backgroundColor: const Color(0xFFBA1A1A),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    final data = args is Map<String, dynamic> ? args : <String, dynamic>{};
    _memberId = (data['id'] ?? data['familyMemberId'])?.toString();
    final String memberName = _formatMemberDisplayName(
      (data['fullName'] ?? data['name'])?.toString(),
    );
    _memberName = memberName;
    final String role = data['relationship'] ?? data['role'] ?? 'Family Member';

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: _buildTopAppBar(context),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section - Member Header
            _buildMemberHeaderCard(memberName, role),

            const SizedBox(height: 24),

            // Section - Access Levels
            Text(
              'ACCESS LEVELS',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: const Color(0xFF7A7583),
              ),
            ),
            const SizedBox(height: 12),
            _buildAccessLevelsCard(),

            const SizedBox(height: 24),

            // Section - Expiry Settings
            Text(
              'EXPIRY SETTINGS',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: const Color(0xFF7A7583),
              ),
            ),
            const SizedBox(height: 12),
            _buildExpiryCard(),

            const SizedBox(height: 24),

            // Save Permissions Button
            _buildSaveButton(),

            const SizedBox(height: 12),

            // Share with Doctor Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
                onPressed: _onShareWithDoctor,
                icon: const Icon(Icons.medical_services_outlined, color: Color(0xFF28006D), size: 20),
                label: Text(
                  'Share with Doctor',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF28006D),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
      bottomNavigationBar: CareIDBottomNavBar(
        currentIndex: (ModalRoute.of(context)?.settings.arguments is Map &&
                (ModalRoute.of(context)?.settings.arguments as Map)['originTabIndex'] is int)
            ? (ModalRoute.of(context)?.settings.arguments as Map)['originTabIndex'] as int
            : 1,
      ),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FF),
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
                  onTap: () => Navigator.of(context).pop(),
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
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    context.tr('manage_permissions'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                      letterSpacing: -0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 18,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
                const SizedBox(width: 8),
                ListenableBuilder(
                  listenable: DemoPatientProfileStore.instance,
                  builder: (context, _) => GestureDetector(
                    onTap: () => Navigator.of(context).pushNamed(AppRoutes.smartHealthCard),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF3F1D8B), width: 2),
                      ),
                      child: ClipOval(
                        child: CareIDAvatarImage(
                          avatarUrl: DemoPatientProfileStore.instance.currentProfile.avatarAsset,
                          width: 34,
                          height: 34,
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

  Widget _buildMemberHeaderCard(String name, String role) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE8DDFF), width: 2),
                ),
                child: FamilyMemberAvatar(
                  memberId: _memberId,
                  photoUrl: _memberPhotoUrl,
                  size: 60,
                  borderRadius: 30,
                ),
              ),
              Positioned(
                bottom: -2,
                right: -2,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF006971),
                  ),
                  child: const Icon(Icons.check, size: 14, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF28006D),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  role,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccessLevelsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4)),
      ),
      child: Column(
        children: [
          _buildPermissionRow(
            icon: Icons.menu_book_rounded,
            title: 'Medical Records',
            subtitle: 'View and share digital Medical Records',
            value: _medicalRecords,
            onChanged: (v) => setState(() => _medicalRecords = v),
          ),
          const Divider(height: 1, color: Color(0x4DCBC4D4)),
          _buildPermissionRow(
            icon: Icons.description_outlined,
            title: 'Dental Records',
            subtitle: 'Dental history, reports and procedures',
            value: _dentalRecords,
            onChanged: (v) => setState(() => _dentalRecords = v),
          ),
          const Divider(height: 1, color: Color(0x4DCBC4D4)),
          _buildPermissionRow(
            icon: Icons.remove_red_eye_outlined,
            title: 'Vision Records',
            subtitle: 'Information of your eyes',
            value: _visionRecords,
            onChanged: (v) => setState(() => _visionRecords = v),
          ),
          const Divider(height: 1, color: Color(0x4DCBC4D4)),
          _buildPermissionRow(
            icon: Icons.emergency_outlined,
            title: 'Emergency Contact',
            subtitle: 'Auto-share with verified first responders',
            value: _emergencyContact,
            onChanged: (v) => setState(() => _emergencyContact = v),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFE8DDFF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: const Color(0xFF28006D), size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: const Color(0xFF006971),
            activeTrackColor: const Color(0xFF006971).withValues(alpha: 0.3),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: const Color(0xFFCBC4D4),
          ),
        ],
      ),
    );
  }

  Widget _buildExpiryCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4)),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF75F2FE).withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.timer_outlined, color: Color(0xFF006971), size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Temporary Access',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Revoke all permissions automatically',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: _temporaryAccess,
            onChanged: (v) => setState(() => _temporaryAccess = v),
            activeColor: const Color(0xFF006971),
            activeTrackColor: const Color(0xFF006971).withValues(alpha: 0.3),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: const Color(0xFFCBC4D4),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
        ),
        borderRadius: BorderRadius.circular(9999),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
        ),
        onPressed: _isSaving ? null : _onSave,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _isSaving ? 'Saving...' : context.tr('save_permissions'),
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
