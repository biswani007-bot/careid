import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/network/api_client.dart';

/// Legal & Policy Viewer for Terms of Service and Privacy Policy.
/// Fetches published platform policies from GET /api/v1/cms/policies.
class TermsPrivacyPolicyPage extends StatefulWidget {
  const TermsPrivacyPolicyPage({super.key});

  @override
  State<TermsPrivacyPolicyPage> createState() => _TermsPrivacyPolicyPageState();
}

class _TermsPrivacyPolicyPageState extends State<TermsPrivacyPolicyPage> {
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _policies = [];

  @override
  void initState() {
    super.initState();
    _loadPolicies();
  }

  Future<void> _loadPolicies() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final res = await ApiClient.instance.get('/cms/policies');
    if (!mounted) return;
    if (res.isSuccess) {
      dynamic raw = res.data;
      if (raw is Map && raw['data'] != null) {
        raw = raw['data'];
      }
      if (raw is List) {
        final seenKeys = <String>{};
        final parsed = <Map<String, dynamic>>[];
        for (final item in raw.whereType<Map>()) {
          final map = Map<String, dynamic>.from(item);
          final type = (map['policyType'] ?? map['type'] ?? '').toString().toUpperCase().trim();
          final version = (map['version'] ?? '').toString().trim();
          final key = '$type::$version';
          if (seenKeys.add(key)) {
            parsed.add(map);
          }
        }
        setState(() {
          _policies = parsed;
          _isLoading = false;
        });
        return;
      }
    }
    setState(() {
      _isLoading = false;
      _errorMessage = res.errorMessage ?? 'Unable to load published legal policies.';
    });
  }

  String _formatPolicyType(String? rawType) {
    final t = (rawType ?? '').trim();
    if (t.isEmpty) return 'Platform Policy';
    return t
        .split('_')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: Color(0xFF28006D)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          context.tr('terms_privacy'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF28006D)),
            )
          : _errorMessage != null
              ? _buildMessageState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Legal Policies Unavailable',
                  subtitle: _errorMessage!,
                  actionLabel: 'Retry',
                  onAction: _loadPolicies,
                )
              : _policies.isEmpty
                  ? _buildMessageState(
                      icon: Icons.description_outlined,
                      title: 'No Published Policies',
                      subtitle: 'No published Terms of Service or Privacy Policy documents are currently available.',
                      actionLabel: 'Refresh',
                      onAction: _loadPolicies,
                    )
                  : RefreshIndicator(
                      onRefresh: _loadPolicies,
                      color: const Color(0xFF28006D),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _policies.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final policy = _policies[index];
                          final title = policy['title']?.toString().trim();
                          final version = policy['version']?.toString().trim();
                          final content = policy['content']?.toString().trim() ?? '';
                          final policyType = _formatPolicyType(policy['policyType']?.toString());
                          final effectiveDate = policy['effectiveDate']?.toString().split('T').first;
                          return Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: const Color(0xFFE5EEFF)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE8DDFF),
                                        borderRadius: BorderRadius.circular(9999),
                                      ),
                                      child: Text(
                                        policyType,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF28006D),
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (version != null && version.isNotEmpty)
                                      Text(
                                        'v$version',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF494552),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  (title != null && title.isNotEmpty) ? title : policyType,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0B1C30),
                                  ),
                                ),
                                if (effectiveDate != null && effectiveDate.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Effective: $effectiveDate',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12,
                                      color: const Color(0xFF494552),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                Text(
                                  content.isNotEmpty ? content : 'Policy content not provided.',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    height: 1.5,
                                    color: const Color(0xFF191B23),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }

  Widget _buildMessageState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: const Color(0xFF28006D)),
            const SizedBox(height: 12),
            Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: const Color(0xFF494552),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                actionLabel,
                style: GoogleFonts.plusJakartaSans(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
