import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import '../../core/network/api_client.dart';
import '../../core/routes/app_routes.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

/// Referral Details Screen
///
/// Pixel-accurate implementation of Figma Frame: Node `10:3572` (CAREID-AIO-FIGMA)
/// "Referral Details - Refined Navigation"
///
/// 100% dynamic - backed by live backend referral records.
class ReferralDetailsScreen extends StatefulWidget {
  final dynamic referralArg;

  const ReferralDetailsScreen({super.key, this.referralArg});

  @override
  State<ReferralDetailsScreen> createState() => _ReferralDetailsScreenState();
}

class _ReferralDetailsScreenState extends State<ReferralDetailsScreen> {
  ReferralModel? _referralModel;
  bool _isLoading = true;
  String? _errorMessage;
  String? _referralId;
  bool _isGeneratingPdf = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_referralId == null) {
      _initReferral();
    }
  }

  void _initReferral() {
    final arg = widget.referralArg ?? ModalRoute.of(context)?.settings.arguments;

    if (arg is ReferralModel) {
      _referralModel = arg;
      _referralId = arg.id;
      _isLoading = false;
      // Also fetch enriched details in background if missing nested objects
      _fetchEnrichedReferral(arg.id);
    } else if (arg is ReferralItem) {
      _referralId = arg.id;
      _fetchEnrichedReferral(arg.id);
    } else if (arg is String) {
      _referralId = arg;
      _fetchEnrichedReferral(arg);
    } else if (arg is Map<String, dynamic>) {
      _referralId = arg['id']?.toString();
      if (_referralId != null) {
        _fetchEnrichedReferral(_referralId!);
      }
    } else {
      // Default to fetching latest referrals
      _loadDefaultReferral();
    }
  }

  Future<void> _loadDefaultReferral() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final list = await ReferralService().getReferrals(limit: 1);
      if (list.isNotEmpty) {
        _referralId = list.first.id;
        await _fetchEnrichedReferral(list.first.id);
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'No referrals found.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load referral details: $e';
        });
      }
    }
  }

  Future<void> _fetchEnrichedReferral(String id) async {
    try {
      final enriched = await ReferralService().getReferralById(id);
      if (mounted) {
        setState(() {
          _referralModel = enriched;
          _isLoading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (_referralModel == null) {
            _isLoading = false;
            _errorMessage = 'Failed to load referral: $e';
          }
        });
      }
    }
  }

  Future<void> _downloadOrSharePdf() async {
    final id = _referralModel?.id ?? _referralId;
    if (id == null) return;

    setState(() {
      _isGeneratingPdf = true;
    });

    try {
      final bytes = await ReferralService().getReferralPdf(id);
      if (bytes != null && bytes.isNotEmpty) {
        final refNum = _referralModel?.referralNumber ?? id.substring(0, 8);
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'CareID_Referral_$refNum.pdf',
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not generate PDF. Please try again.'),
              backgroundColor: Color(0xFFBA1A1A),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating PDF: $e'),
            backgroundColor: const Color(0xFFBA1A1A),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingPdf = false;
        });
      }
    }
  }

  Future<void> _printReferral() async {
    final id = _referralModel?.id ?? _referralId;
    if (id == null) return;

    setState(() {
      _isGeneratingPdf = true;
    });

    try {
      final bytes = await ReferralService().getReferralPdf(id);
      if (bytes != null && bytes.isNotEmpty) {
        final refNum = _referralModel?.referralNumber ?? id.substring(0, 8);
        await Printing.layoutPdf(
          name: 'CareID_Referral_$refNum',
          onLayout: (format) async => bytes,
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not prepare print document. Please try again.'),
              backgroundColor: Color(0xFFBA1A1A),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error printing referral: $e'),
            backgroundColor: const Color(0xFFBA1A1A),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingPdf = false;
        });
      }
    }
  }

  String _normalizeApiPath(String url) {
    if (url.startsWith('/api/v1/')) {
      return url.substring('/api/v1'.length);
    }
    return url;
  }

  void _openAttachmentViewer(Map<String, dynamic> att) async {
    final originalName = (att['originalName'] as String?)?.isNotEmpty == true
        ? att['originalName'] as String
        : ((att['fileName'] as String?) ?? 'Clinical_Document.pdf');
    final rawUrl = att['storageUrl'] as String?;
    final storageUrl = rawUrl != null ? _normalizeApiPath(rawUrl) : null;
    final mimeType = (att['mimeType'] as String?) ?? 'application/pdf';
    final isImage = mimeType.startsWith('image/') ||
        originalName.toLowerCase().endsWith('.png') ||
        originalName.toLowerCase().endsWith('.jpg') ||
        originalName.toLowerCase().endsWith('.jpeg');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            originalName,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Category: ${att['category'] ?? 'CLINICAL'}',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Type: $mimeType',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 16),
              if (storageUrl != null && isImage)
                FutureBuilder<Uint8List?>(
                  future: ApiClient().getBytes(storageUrl),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(color: Color(0xFF5B14B8)),
                        ),
                      );
                    }
                    if (snapshot.hasData && snapshot.data != null) {
                      return SizedBox(
                        height: 240,
                        width: double.maxFinite,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: InteractiveViewer(
                            minScale: 0.5,
                            maxScale: 4.0,
                            child: Image.memory(
                              snapshot.data!,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      );
                    }
                    return const Text('Preview not available.');
                  },
                )
              else
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FA),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFEDEEEF)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.description_outlined, color: Color(0xFF28006D), size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          originalName,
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
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close', style: TextStyle(color: Color(0xFF494552))),
            ),
            if (storageUrl != null)
              ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  try {
                    final bytes = await ApiClient().getBytes(storageUrl);
                    if (bytes != null && bytes.isNotEmpty) {
                      await Printing.sharePdf(bytes: bytes, filename: originalName);
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error downloading document: $e')),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF5B14B8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.download_rounded, size: 16, color: Colors.white),
                label: const Text('Download', style: TextStyle(color: Colors.white)),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom > 0
        ? MediaQuery.of(context).viewPadding.bottom
        : MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9FE),
      body: Stack(
        children: [
          // Background Gradient (Figma linear-gradient(99.13deg, #FFF7ED 0%, #F5F3FF 50%))
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFFF7ED), Color(0xFFF5F3FF), Colors.white],
                  stops: [0.0, 0.5, 1.0],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),

          // Main Content
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  // TopAppBar (Figma Node 10:3616 & 10:3611)
                  _buildTopAppBar(context),

                  // Body
                  Expanded(
                    child: _isLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Color(0xFF5B14B8),
                            ),
                          )
                        : _errorMessage != null
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24.0),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.error_outline_rounded,
                                        size: 48,
                                        color: Color(0xFFBA1A1A),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        _errorMessage!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontFamily: 'Plus Jakarta Sans',
                                          fontSize: 14,
                                          color: Color(0xFF494552),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      ElevatedButton(
                                        onPressed: () {
                                          if (_referralId != null) {
                                            _fetchEnrichedReferral(_referralId!);
                                          } else {
                                            _loadDefaultReferral();
                                          }
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF5B14B8),
                                        ),
                                        child: const Text(
                                          'Retry',
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: EdgeInsets.only(
                                  left: 24,
                                  right: 24,
                                  top: 24,
                                  bottom: 120 + bottomInset,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    // 1. Status & Priority Banner (Node 10:3623)
                                    _buildStatusAndPriorityBanner(),
                                    const SizedBox(height: 24),

                                    // 2. Patient Summary Card (Node 10:3639)
                                    _buildPatientSummaryCard(context),
                                    const SizedBox(height: 24),

                                    // 3. Clinical Justification & Notes (Node 10:3668)
                                    _buildClinicalNotesSection(context),
                                    const SizedBox(height: 24),

                                    // 4. Routing Network (Node 10:3707)
                                    _buildRoutingNetworkSection(),
                                    const SizedBox(height: 24),

                                    // 5. Activity Timeline (Node 10:3735)
                                    _buildActivityTimelineSection(),
                                    const SizedBox(height: 24),
                                  ],
                                ),
                              ),
                  ),
                ],
              ),
            ),
          ),

          // Sticky Actions (Figma Node 10:3602) elevated above Android system navigation bar
          if (!_isLoading && _referralModel != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildStickyActions(context, bottomInset),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TopAppBar (Figma Nodes 10:3616 and 10:3611)
  // ---------------------------------------------------------------------------
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(
            color: Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Row: Logo & Avatar (Node 10:3616)
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            color: const Color(0xFFF8F9FA),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox(width: 40),
                GestureDetector(
                  onTap: () {
                    Navigator.pushReplacementNamed(
                      context,
                      AppRoutes.dashboard,
                    );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Image.asset(
                    'assets/images/careid_appbar_clean.png',
                    width: 98,
                    height: 22.05,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Text(
                      'CAREiD',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF28006D),
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(context, AppRoutes.doctorProfile);
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0x4DCBC4D4),
                        width: 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          offset: Offset(0, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/doctor_avatar.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: const Color(0xFFE1E3E4),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.person,
                            size: 24,
                            color: Color(0xFF28006D),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Sub-bar: Back Arrow + "Referral Details" (Node 10:3611) + Action Buttons
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            color: Colors.white,
            child: Row(
              children: [
                GestureDetector(
                  key: const Key('referral_details_back_button'),
                  onTap: () => Navigator.pop(context),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    margin: const EdgeInsets.only(right: 12),
                    child: const Icon(
                      Icons.arrow_back,
                      size: 20,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    _referralModel?.referralNumber != null
                        ? 'Referral ${_referralModel!.referralNumber}'
                        : 'Referral Details',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF191C1D),
                      height: 1.33,
                    ),
                  ),
                ),
                if (_isGeneratingPdf)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF5B14B8),
                    ),
                  )
                else ...[
                  IconButton(
                    icon: const Icon(Icons.print_outlined, size: 20, color: Color(0xFF28006D)),
                    tooltip: 'Print Referral',
                    onPressed: _printReferral,
                  ),
                  IconButton(
                    icon: const Icon(Icons.download_rounded, size: 20, color: Color(0xFF28006D)),
                    tooltip: 'Download PDF',
                    onPressed: _downloadOrSharePdf,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Status & Priority Banner (Figma Node 10:3623)
  // ---------------------------------------------------------------------------
  Widget _buildStatusAndPriorityBanner() {
    final status = _referralModel?.status.toUpperCase() ?? 'PENDING';
    final statusText = status.contains('ACCEPT')
        ? 'Accepted - Awaiting Scheduling'
        : status.contains('COMPLETE')
            ? 'Completed - Visit Concluded'
            : '$status - Awaiting Review';

    final priority = _referralModel?.priority.toUpperCase() ?? 'ROUTINE';
    final isHighPriority = priority == 'URGENT' || priority == 'CRITICAL' || priority == 'HIGH';

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Referral Status
          const Text(
            'REFERRAL STATUS',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF494552),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                size: 20,
                color: Color(0xFF006971),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF006971),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Clinical Priority
          const Text(
            'CLINICAL PRIORITY',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF494552),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: isHighPriority
                  ? const Color(0xFF74001E)
                  : const Color(0xFF00373C),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isHighPriority
                      ? Icons.warning_amber_rounded
                      : Icons.calendar_today_rounded,
                  size: 13,
                  color: isHighPriority
                      ? const Color(0xFFFF7380)
                      : const Color(0xFF76F1FF),
                ),
                const SizedBox(width: 4),
                Text(
                  isHighPriority
                      ? 'HIGH - Urgent Consult'
                      : 'ROUTINE - Standard Consult',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isHighPriority
                        ? const Color(0xFFFF7380)
                        : const Color(0xFF76F1FF),
                    letterSpacing: 0.5,
                    height: 1.33,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Patient Summary Card (Figma Node 10:3639)
  // ---------------------------------------------------------------------------
  Widget _buildPatientSummaryCard(BuildContext context) {
    final patient = _referralModel?.patient;
    final patientName = (patient?['fullName'] as String?)?.isNotEmpty == true
        ? patient!['fullName'] as String
        : ((patient?['name'] as String?)?.isNotEmpty == true
            ? patient!['name'] as String
            : 'Not available');
    final patientId = (patient?['patientNumber'] as String?) ??
        (patient?['careId'] as String?) ??
        'Not available';

    // Calculate DOB & Age
    String patientDobAndAge = '--';
    final dobStr = patient?['dateOfBirth'] as String?;
    if (dobStr != null && dobStr.isNotEmpty) {
      try {
        final dob = DateTime.parse(dobStr);
        final now = DateTime.now();
        int age = now.year - dob.year;
        if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
          age--;
        }
        final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
        patientDobAndAge = '${dob.day} ${months[dob.month - 1]} ${dob.year} ($age yo)';
      } catch (_) {
        patientDobAndAge = dobStr;
      }
    } else if (patient?['age'] != null) {
      patientDobAndAge = '${patient!['age']} yo';
    }

    final contact = (patient?['phoneNumber'] as String?) ??
        (patient?['contact'] as String?) ??
        '--';

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with bottom divider
          Container(
            padding: const EdgeInsets.only(bottom: 9),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFFEDEEEF), width: 1),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: Color(0xFF28006D),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Patient Summary',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF28006D),
                      height: 1.4,
                    ),
                  ),
                ),
                // View Chart button
                GestureDetector(
                  key: const Key('referral_details_view_chart_button'),
                  onTap: () {
                    if (patient != null) {
                      Navigator.pushNamed(
                        context,
                        AppRoutes.patientProfile,
                        arguments: Patient(
                          id: patient['id'] ?? '',
                          name: patientName,
                          age: 0,
                          gender: patient['gender'] ?? '',
                          bloodGroup: patient['bloodGroup'] ?? '',
                          careId: patientId,
                          primaryComplaint: '',
                        ),
                      );
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      'View Chart',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF5B14B8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Patient Avatar (64x64 Circle)
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFE1E3E4),
            ),
            child: ClipOval(
              child: Container(
                color: const Color(0xFF3F1D8B),
                alignment: Alignment.center,
                child: Text(
                  patientName.isNotEmpty
                      ? patientName.substring(0, 1).toUpperCase()
                      : 'P',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFAB8EFD),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Details List
          _buildInfoItem('Full Name', patientName, isMedium: true),
          const SizedBox(height: 16),
          _buildInfoItem('MRN / Patient ID', patientId),
          const SizedBox(height: 16),
          _buildInfoItem('DOB & Age', patientDobAndAge),
          const SizedBox(height: 16),
          _buildInfoItem('Primary Contact', contact),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value, {bool isMedium = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Color(0xFF7A7583),
            letterSpacing: 0.5,
            height: 1.33,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            fontWeight: isMedium ? FontWeight.w500 : FontWeight.w400,
            color: const Color(0xFF191C1D),
            height: 1.5,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Clinical Justification & Notes (Figma Node 10:3668)
  // ---------------------------------------------------------------------------
  Widget _buildClinicalNotesSection(BuildContext context) {
    final reasonText = (_referralModel?.reasonForReferral.isNotEmpty == true)
        ? _referralModel!.reasonForReferral
        : 'Specialist consultation and clinical assessment';

    final notesText = (_referralModel?.clinicalSummary?.isNotEmpty == true)
        ? _referralModel!.clinicalSummary!
        : 'No additional clinical summary notes entered for this referral.';

    final attachments = _referralModel?.attachments ?? [];

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with bottom divider
          Container(
            padding: const EdgeInsets.only(bottom: 9),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFFEDEEEF), width: 1),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.assignment_outlined,
                  size: 20,
                  color: Color(0xFF28006D),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Clinical Justification &\nNotes',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF28006D),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Diagnosis / Reason
          const Text(
            'Diagnosis / Reason',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF7A7583),
              letterSpacing: 0.5,
              height: 1.33,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            reasonText,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Color(0xFF191C1D),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),

          // Referring Physician Notes
          const Text(
            'Referring Physician Notes',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF7A7583),
              letterSpacing: 0.5,
              height: 1.33,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFEDEEEF), width: 1),
            ),
            child: Text(
              notesText,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: Color(0xFF494552),
                height: 1.625,
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Attached Clinical Documents
          Text(
            'Attached Clinical Documents (${attachments.length})',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF7A7583),
              letterSpacing: 0.5,
              height: 1.33,
            ),
          ),
          const SizedBox(height: 12),

          if (attachments.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFEDEEEF)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 18, color: Color(0xFF7A7583)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No attached clinical documents for this referral.',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 13,
                        color: Color(0xFF7A7583),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...attachments.map((att) {
              final fileName = (att['originalName'] as String?)?.isNotEmpty == true
                  ? att['originalName'] as String
                  : ((att['fileName'] as String?) ?? 'Clinical_Document.pdf');
              final fileSize = att['fileSize'];
              String sizeFormatted = '';
              if (fileSize is num) {
                if (fileSize > 1024 * 1024) {
                  sizeFormatted = '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
                } else {
                  sizeFormatted = '${(fileSize / 1024).toStringAsFixed(1)} KB';
                }
              }
              final mime = (att['mimeType'] as String?) ?? 'Document';
              final meta = sizeFormatted.isNotEmpty ? '$mime • $sizeFormatted' : mime;

              final isImg = mime.startsWith('image/') ||
                  fileName.toLowerCase().endsWith('.png') ||
                  fileName.toLowerCase().endsWith('.jpg');

              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: _buildDocumentCard(
                  context,
                  icon: isImg ? Icons.image_outlined : Icons.description_outlined,
                  iconBg: const Color(0x1A28006D),
                  iconColor: const Color(0xFF28006D),
                  fileName: fileName,
                  fileMeta: meta,
                  onTap: () => _openAttachmentViewer(att),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildDocumentCard(
    BuildContext context, {
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String fileName,
    required String fileMeta,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFEDEEEF), width: 1),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF191C1D),
                      letterSpacing: 0.1,
                      height: 1.43,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    fileMeta,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF7A7583),
                      letterSpacing: 0.5,
                      height: 1.33,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: Color(0xFF7A7583),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Routing Network (Figma Node 10:3707)
  // ---------------------------------------------------------------------------
  Widget _buildRoutingNetworkSection() {
    final referringDoc = _referralModel?.referringDoctor;
    final referringFacility = _referralModel?.referringFacility;
    final referringName = (referringDoc?['fullName'] as String?)?.isNotEmpty == true
        ? referringDoc!['fullName'] as String
        : ((referringDoc?['name'] as String?)?.isNotEmpty == true
            ? referringDoc!['name'] as String
            : 'Not available');
    final referringSpecialty = (referringDoc?['primarySpecialization'] as String?)?.isNotEmpty == true
        ? referringDoc!['primarySpecialization'] as String
        : ((referringDoc?['specialty'] as String?)?.isNotEmpty == true
            ? referringDoc!['specialty'] as String
            : 'Attending Physician');
    final referringFacilityName = (referringFacility?['name'] as String?)?.isNotEmpty == true
        ? referringFacility!['name'] as String
        : 'Primary Care Facility';

    final receivingDoc = _referralModel?.receivingDoctor;
    final receivingFacility = _referralModel?.receivingFacility;
    final receivingName = (receivingDoc?['fullName'] as String?)?.isNotEmpty == true
        ? receivingDoc!['fullName'] as String
        : ((receivingDoc?['name'] as String?)?.isNotEmpty == true
            ? receivingDoc!['name'] as String
            : 'Not available');
    final specialtyRequired = _referralModel?.specialtyRequired ??
        (receivingDoc?['primarySpecialization'] as String?) ??
        (receivingDoc?['specialty'] as String?) ??
        'Cardiology';
    final receivingFacilityName = (receivingFacility?['name'] as String?)?.isNotEmpty == true
        ? receivingFacility!['name'] as String
        : 'Referral Center';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with bottom divider
          Container(
            padding: const EdgeInsets.only(bottom: 9),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFFEDEEEF), width: 1),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.alt_route_rounded,
                  size: 18,
                  color: Color(0xFF28006D),
                ),
                SizedBox(width: 8),
                Text(
                  'Routing Network',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF28006D),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Stepper / Routing nodes
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Markers & Vertical Line column
              Column(
                children: [
                  // Dot 1: Referred By
                  Container(
                    width: 16,
                    height: 16,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFCBC4D4),
                    ),
                  ),
                  // Connecting line
                  Container(
                    width: 2,
                    height: 90,
                    color: const Color(0xFFCBC4D4),
                  ),
                  // Dot 2: Referred To (Deep Purple with Lavender Halo)
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF28006D),
                      border: Border.all(
                        color: const Color(0xFFE8DDFF),
                        width: 3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),

              // Labels and Details column
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Node 1: REFERRED BY
                    const Text(
                      'REFERRED BY',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF7A7583),
                        letterSpacing: 0.6,
                        height: 1.33,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      referringName,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF191C1D),
                        height: 1.5,
                      ),
                    ),
                    Text(
                      referringSpecialty,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFF494552),
                        height: 1.43,
                      ),
                    ),
                    Text(
                      referringFacilityName,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFF494552),
                        height: 1.43,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Node 2: REFERRED TO
                    const Text(
                      'REFERRED TO',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF28006D),
                        letterSpacing: 0.6,
                        height: 1.33,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      receivingName,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF191C1D),
                        height: 1.5,
                      ),
                    ),
                    Text(
                      '$specialtyRequired Specialist',
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFF494552),
                        height: 1.43,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.apartment_rounded,
                          size: 14,
                          color: Color(0xFF006971),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            receivingFacilityName,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF006971),
                              height: 1.43,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 5. Activity Timeline (Figma Node 10:3735)
  // ---------------------------------------------------------------------------
  Widget _buildActivityTimelineSection() {
    final history = _referralModel?.statusHistory ?? [];

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with bottom divider
          Container(
            padding: const EdgeInsets.only(bottom: 9),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFFEDEEEF), width: 1),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.history_rounded, size: 18, color: Color(0xFF28006D)),
                SizedBox(width: 8),
                Text(
                  'Activity Timeline',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF28006D),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          if (history.isNotEmpty)
            ...history.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value;
              final isLast = idx == history.length - 1;
              final status = (item['toStatus'] as String?) ?? (item['status'] as String?) ?? 'UPDATED';
              final createdAtStr = item['createdAt'] as String?;
              String timeFormatted = 'Recent';
              if (createdAtStr != null) {
                try {
                  final dt = DateTime.parse(createdAtStr).toLocal();
                  timeFormatted = DateFormat('d MMM yyyy, hh:mm a').format(dt);
                } catch (_) {
                  timeFormatted = createdAtStr;
                }
              }

              Color badgeBg = const Color(0xFFEDEEEF);
              Color iconColor = const Color(0xFF494552);
              IconData icon = Icons.access_time_rounded;

              if (status.contains('ACCEPT')) {
                badgeBg = const Color(0xFF76F1FF);
                iconColor = const Color(0xFF004F55);
                icon = Icons.check_rounded;
              } else if (status.contains('SUBMIT')) {
                badgeBg = const Color(0xFF3F1D8B);
                iconColor = Colors.white;
                icon = Icons.send_rounded;
              }

              return _buildTimelineEvent(
                badgeBg: badgeBg,
                icon: icon,
                iconColor: iconColor,
                timestamp: timeFormatted,
                title: 'Referral $status',
                description: (item['reason'] as String?) ?? (item['comment'] as String?) ?? 'Referral status updated in system.',
                showDivider: !isLast,
              );
            })
          else
            _buildTimelineEvent(
              badgeBg: const Color(0xFF3F1D8B),
              icon: Icons.send_rounded,
              iconColor: Colors.white,
              timestamp: _referralModel?.createdAt != null
                  ? DateFormat('d MMM yyyy, hh:mm a')
                      .format(DateTime.tryParse(_referralModel!.createdAt!)?.toLocal() ?? DateTime.now())
                  : 'Referral Active',
              title: 'Referral Submitted',
              description: 'Created by ${_referralModel?.referringDoctor?['name'] ?? "Referring Physician"}.',
              showDivider: false,
            ),
        ],
      ),
    );
  }

  Widget _buildTimelineEvent({
    required Color badgeBg,
    required IconData icon,
    required Color iconColor,
    required String timestamp,
    required String title,
    required String description,
    required bool showDivider,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon badge & vertical divider
          Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 16, color: iconColor),
              ),
              if (showDivider)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: const Color(0xFFEDEEEF),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),

          // Text details
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: showDivider ? 20 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    timestamp,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF7A7583),
                      letterSpacing: 0.5,
                      height: 1.33,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF191C1D),
                      height: 1.43,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFF494552),
                      height: 1.43,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Mobile Sticky Actions (Figma Node 10:3602)
  // Elevated safely above Android 3-button system navigation
  // ---------------------------------------------------------------------------
  Widget _buildStickyActions(BuildContext context, double bottomInset) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 14,
        bottom: bottomInset > 0 ? bottomInset + 10 : 16,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE1E3E4), width: 1)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, -4),
            blurRadius: 5,
          ),
        ],
      ),
      child: Row(
        children: [
          // 1. Print Button (Node 10:3603)
          Expanded(
            child: GestureDetector(
              key: const Key('referral_details_print_button'),
              onTap: _printReferral,
              behavior: HitTestBehavior.opaque,
              child: Container(
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FA),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF7A7583), width: 1),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.print_outlined,
                      size: 18,
                      color: Color(0xFF494552),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Print',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF494552),
                        letterSpacing: 0.1,
                        height: 1.43,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // 2. Download / Share PDF Button (Node 10:3607)
          Expanded(
            child: GestureDetector(
              key: const Key('referral_details_download_pdf_button'),
              onTap: _downloadOrSharePdf,
              behavior: HitTestBehavior.opaque,
              child: Container(
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A000000),
                      offset: Offset(0, 2),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.download_rounded, size: 18, color: Colors.white),
                    SizedBox(width: 8),
                    Text(
                      'Download PDF',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                        letterSpacing: 0.1,
                        height: 1.43,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
