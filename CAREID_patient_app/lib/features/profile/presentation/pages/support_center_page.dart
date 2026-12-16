import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/network/api_client.dart';

/// Patient Support Center backed by /api/v1/support/tickets.
/// Keeps platform support separate from Doctor Messages / Live Chat.
class SupportCenterPage extends StatefulWidget {
  const SupportCenterPage({super.key});

  @override
  State<SupportCenterPage> createState() => _SupportCenterPageState();
}

class _SupportCenterPageState extends State<SupportCenterPage> {
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _tickets = [];

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final res = await ApiClient.instance.get('/support/tickets');
    if (!mounted) return;
    if (res.isSuccess) {
      dynamic raw = res.data;
      if (raw is Map && raw['data'] != null) {
        raw = raw['data'];
      }
      if (raw is Map && raw['data'] is List) {
        raw = raw['data'];
      } else if (raw is Map && raw['items'] is List) {
        raw = raw['items'];
      } else if (raw is Map && raw['tickets'] is List) {
        raw = raw['tickets'];
      }
      if (raw is List) {
        final parsed = raw
            .whereType<Map>()
            .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e))
            .toList();
        setState(() {
          _tickets = parsed;
          _isLoading = false;
        });
        return;
      }
    }
    setState(() {
      _isLoading = false;
      _errorMessage = res.errorMessage ?? 'Unable to load support tickets.';
    });
  }

  Future<void> _showCreateTicketDialog() async {
    final subjectCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedCategory = 'GENERAL';
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'New Support Request',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedCategory,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'GENERAL', child: Text('General Support')),
                    DropdownMenuItem(value: 'ACCOUNT', child: Text('Account & Access')),
                    DropdownMenuItem(value: 'BILLING', child: Text('Insurance & Billing')),
                    DropdownMenuItem(value: 'TECHNICAL', child: Text('Technical Issue')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedCategory = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Subject',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: _isSubmitting
                  ? null
                  : () async {
                      if (subjectCtrl.text.trim().isEmpty || descCtrl.text.trim().isEmpty) {
                        return;
                      }
                      setState(() => _isSubmitting = true);
                      final res = await ApiClient.instance.post(
                        '/support/tickets',
                        body: {
                          'subject': subjectCtrl.text.trim(),
                          'description': descCtrl.text.trim(),
                          'category': selectedCategory,
                        },
                      );
                      if (mounted) setState(() => _isSubmitting = false);
                      if (!ctx.mounted) return;
                      if (res.isSuccess) {
                        Navigator.of(ctx).pop(true);
                      } else {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(res.errorMessage ?? 'Could not submit ticket.'),
                            backgroundColor: const Color(0xFFBA1A1A),
                          ),
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
              ),
              child: const Text('Submit', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
    subjectCtrl.dispose();
    descCtrl.dispose();
    if (submitted == true) {
      await _loadTickets();
    }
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
          context.tr('support_center'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateTicketDialog,
        backgroundColor: const Color(0xFF28006D),
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          context.tr('new_ticket'),
          style: GoogleFonts.plusJakartaSans(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF28006D)),
            )
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.support_agent_outlined, size: 48, color: Color(0xFF28006D)),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage!,
                          style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF494552)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadTickets,
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF28006D)),
                          child: const Text('Retry', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                )
              : _tickets.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.headset_mic_outlined, size: 52, color: Color(0xFF28006D)),
                            const SizedBox(height: 12),
                            Text(
                              context.tr('no_support_tickets'),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0B1C30),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tap "New Ticket" to contact CareID Support for account, technical, or billing assistance.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                color: const Color(0xFF494552),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadTickets,
                      color: const Color(0xFF28006D),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        itemCount: _tickets.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final ticket = _tickets[index];
                          final subject = ticket['subject']?.toString() ?? 'Support Request';
                          final status = ticket['status']?.toString() ?? 'OPEN';
                          final category = ticket['category']?.toString() ?? 'GENERAL';
                          final desc = ticket['description']?.toString() ?? '';
                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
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
                                        status,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF28006D),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      category,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        color: const Color(0xFF494552),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  subject,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0B1C30),
                                  ),
                                ),
                                if (desc.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    desc,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      color: const Color(0xFF494552),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
