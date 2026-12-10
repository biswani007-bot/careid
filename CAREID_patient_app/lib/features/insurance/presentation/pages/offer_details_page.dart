import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:open_filex/open_filex.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../data/financing_api_service.dart';
import '../../data/treatment_offer_api_service.dart';
import '../widgets/insurance_assets.dart';
import 'patient_offer_pdf_viewer_page.dart';

class OfferDetailsPage extends StatefulWidget {
  final String? offerId;
  final PatientTreatmentOffer? initialOfferForTesting;
  final TreatmentOfferApiService? apiServiceForTesting;
  final FinancingApiService? financingApiServiceForTesting;
  final FinancingApplicationItem? initialFinancingApplicationForTesting;

  const OfferDetailsPage({
    super.key,
    this.offerId,
    this.initialOfferForTesting,
    this.apiServiceForTesting,
    this.financingApiServiceForTesting,
    this.initialFinancingApplicationForTesting,
  });

  @override
  State<OfferDetailsPage> createState() => _OfferDetailsPageState();
}

class _OfferDetailsPageState extends State<OfferDetailsPage> {
  static const Color _purple = Color(0xFF28006D);
  static const Color _purpleMid = Color(0xFF3F1D8B);
  static const Color _turquoise = Color(0xFF00696B);
  static const Color _bg = Color(0xFFF8F9FF);

  PatientTreatmentOffer? _offer;
  String? _resolvedOfferId;
  bool _didInitRouteArgs = false;
  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _isLoadingFinancing = false;
  bool _isDownloadingOfferPdf = false;
  FinancingApplicationItem? _financingApplication;
  String? _loadError;
  String? _actionBannerMessage;
  bool _actionBannerIsSuccess = true;
  final TextEditingController _notesController = TextEditingController();

  TreatmentOfferApiService get _api =>
      widget.apiServiceForTesting ?? TreatmentOfferApiService.instance;

  FinancingApiService get _financingApi =>
      widget.financingApiServiceForTesting ?? FinancingApiService.instance;

  @override
  void initState() {
    super.initState();
    _financingApplication = widget.initialFinancingApplicationForTesting;
    if (widget.initialOfferForTesting != null) {
      _offer = widget.initialOfferForTesting;
      _resolvedOfferId = widget.initialOfferForTesting!.id;
      if (_shouldLoadFinancing(_offer) &&
          widget.initialFinancingApplicationForTesting == null &&
          widget.financingApiServiceForTesting != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fetchFinancingApplication();
        });
      }
    } else if (widget.offerId != null && widget.offerId!.trim().isNotEmpty) {
      _resolvedOfferId = widget.offerId!.trim();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitRouteArgs) return;
    _didInitRouteArgs = true;

    if (widget.initialOfferForTesting != null) {
      return;
    }

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final passedOffer = args['offer'];
      if (passedOffer is PatientTreatmentOffer) {
        _offer = passedOffer;
        _resolvedOfferId ??= passedOffer.id;
      }
      final idArg = args['offerId']?.toString().trim();
      if (idArg != null && idArg.isNotEmpty) {
        _resolvedOfferId = idArg;
      }
    } else if (args is PatientTreatmentOffer) {
      _offer = args;
      _resolvedOfferId ??= args.id;
    } else if (args is String && args.trim().isNotEmpty) {
      _resolvedOfferId = args.trim();
    }

    if (_resolvedOfferId != null && _resolvedOfferId!.isNotEmpty) {
      _fetchOfferDetails();
    } else if (_offer == null) {
      setState(() {
        _loadError = 'No treatment offer ID was provided.';
      });
    } else if (_shouldLoadFinancing(_offer)) {
      _fetchFinancingApplication();
    }
  }

  bool _shouldLoadFinancing(PatientTreatmentOffer? offer) {
    if (offer == null) return false;
    final s = offer.status.toUpperCase();
    return offer.financingEligible &&
        (s == 'RATIFIED_ACCEPTED' || s == 'ACCEPTED' || offer.isAccepted);
  }

  Future<void> _fetchFinancingApplication() async {
    final offer = _offer;
    if (offer == null || !_shouldLoadFinancing(offer)) return;
    setState(() => _isLoadingFinancing = true);
    try {
      final apps = await _financingApi.getMyFinancingApplications();
      FinancingApplicationItem? match;
      for (final app in apps) {
        if (app.treatmentOfferId == offer.id) {
          match = app;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _financingApplication = match;
        _isLoadingFinancing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingFinancing = false);
    }
  }

  Future<void> _openFinancingApplyPage(PatientTreatmentOffer offer) async {
    final result = await Navigator.of(context).pushNamed(
      AppRoutes.offerFinancingApply,
      arguments: {
        'offer': offer,
        'existingApplication': _financingApplication,
      },
    );
    if (!mounted) return;
    if (result is FinancingApplicationItem) {
      setState(() {
        _financingApplication = result;
      });
    } else {
      await _fetchFinancingApplication();
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _fetchOfferDetails() async {
    final offerId = _resolvedOfferId;
    if (offerId == null || offerId.isEmpty) return;

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final fresh = await _api.getOfferDetails(offerId);
      if (!mounted) return;
      setState(() {
        _offer = fresh;
        _isLoading = false;
      });
      if (_shouldLoadFinancing(fresh)) {
        _fetchFinancingApplication();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (_offer == null) {
          _loadError = e.toString().replaceFirst('Exception: ', '');
        }
      });
    }
  }

  Future<void> _handleAcceptOffer() async {
    final offer = _offer;
    if (offer == null || _isSubmitting || !offer.canRespond) return;

    setState(() {
      _isSubmitting = true;
      _actionBannerMessage = null;
    });

    try {
      final updated = await _api.acceptOffer(
        offerId: offer.id,
        version: offer.version,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _offer = updated.status.isNotEmpty
            ? updated
            : offer.copyWith(status: 'RATIFIED_ACCEPTED');
        _isSubmitting = false;
        _actionBannerIsSuccess = true;
        _actionBannerMessage =
            'Treatment offer ${offer.offerNumber} has been accepted (${_offer!.status}).';
      });
      if (_shouldLoadFinancing(_offer)) {
        _fetchFinancingApplication();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _actionBannerIsSuccess = false;
        _actionBannerMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _showDeclineDialog() async {
    final offer = _offer;
    if (offer == null || _isSubmitting || !offer.canRespond) return;

    final reasons = [
      'Cost is higher than expected',
      'Seeking a second opinion',
      'Postponing treatment for now',
      'Prefer a different facility or doctor',
    ];
    String selectedReason = reasons.first;
    final customController = TextEditingController();

    final confirmedReason = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Text(
                'Decline Treatment Offer',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                  color: _purple,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Please select or enter a reason for declining ${offer.offerNumber}:',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...reasons.map(
                      (r) => RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeColor: _purple,
                        title: Text(
                          r,
                          style: GoogleFonts.plusJakartaSans(fontSize: 13),
                        ),
                        value: r,
                        groupValue: selectedReason,
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedReason = val);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: customController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Additional remarks (optional)',
                        hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final extra = customController.text.trim();
                    final finalReason = extra.isNotEmpty
                        ? '$selectedReason — $extra'
                        : selectedReason;
                    Navigator.of(ctx).pop(finalReason);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF93000A),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Confirm Decline'),
                ),
              ],
            );
          },
        );
      },
    );

    customController.dispose();

    if (confirmedReason == null || confirmedReason.trim().isEmpty) return;

    setState(() {
      _isSubmitting = true;
      _actionBannerMessage = null;
    });

    try {
      final updated = await _api.rejectOffer(
        offerId: offer.id,
        reason: confirmedReason.trim(),
        version: offer.version,
      );
      if (!mounted) return;
      setState(() {
        _offer = updated.status.isNotEmpty
            ? updated
            : offer.copyWith(
                status: 'DECLINED',
                declineReason: confirmedReason.trim(),
              );
        _isSubmitting = false;
        _actionBannerIsSuccess = true;
        _actionBannerMessage =
            'Treatment offer ${offer.offerNumber} has been declined.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _actionBannerIsSuccess = false;
        _actionBannerMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopAppBar(context),
            Expanded(
              child: _buildBody(context),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 1),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading && _offer == null) {
      return const Center(
        child: CircularProgressIndicator(color: _purple),
      );
    }

    if (_loadError != null && _offer == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 44,
                color: Color(0xFFBA1A1A),
              ),
              const SizedBox(height: 12),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
              const SizedBox(height: 16),
              if (_resolvedOfferId != null && _resolvedOfferId!.isNotEmpty)
                ElevatedButton(
                  onPressed: _fetchOfferDetails,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _purple,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Retry'),
                ),
            ],
          ),
        ),
      );
    }

    final offer = _offer;
    if (offer == null) {
      return const SizedBox.shrink();
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildNavStatusLine(offer),
          if (_actionBannerMessage != null) ...[
            const SizedBox(height: 12),
            _buildActionBanner(_actionBannerMessage!, _actionBannerIsSuccess),
          ] else if (offer.isAccepted) ...[
            const SizedBox(height: 12),
            _buildActionBanner(
              'Offer accepted and ratified (${offer.status}). Your care team has been notified.',
              true,
            ),
          ] else if (offer.isDeclined) ...[
            const SizedBox(height: 12),
            _buildActionBanner(
              'This treatment offer was declined (${offer.status}).',
              false,
            ),
          ] else if (offer.isExpired) ...[
            const SizedBox(height: 12),
            _buildActionBanner(
              'This treatment offer expired on ${offer.formattedValidUntil} and can no longer be accepted.',
              false,
            ),
          ],
          const SizedBox(height: 16),
          _buildExpiryAndPaymentBanner(offer),
          const SizedBox(height: 16),
          _buildProviderHeroCard(offer),
          const SizedBox(height: 16),
          _buildCostBreakdownCard(offer),
          const SizedBox(height: 16),
          _buildClinicalIndicationCard(offer),
          const SizedBox(height: 16),
          _buildDisclosureCard(),
          if (_shouldLoadFinancing(offer)) ...[
            const SizedBox(height: 16),
            _buildFinancingApplicationCard(offer),
          ],
          if (offer.isAccepted) ...[
            const SizedBox(height: 16),
            _buildAcceptedDocumentCard(offer),
          ],
          if (offer.canRespond) ...[
            const SizedBox(height: 16),
            _buildResponseNotesField(),
          ],
          const SizedBox(height: 20),
          _buildActionButtons(offer),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: _bg.withOpacity(0.95),
        border: Border(
          bottom: BorderSide(
            color: _purple.withOpacity(0.06),
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  } else {
                    Navigator.of(context)
                        .pushReplacementNamed(AppRoutes.treatmentOffers);
                  }
                },
                borderRadius: BorderRadius.circular(9999),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEFF4FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.arrow_back_ios_new,
                      size: 16,
                      color: _purple,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Offer Details',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _purple,
                ),
              ),
              const SizedBox(width: 8),
              Image.asset(
                'assets/images/card_id_badge.png',
                height: 20,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox(),
              ),
            ],
          ),
          GestureDetector(
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub);
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _purpleMid, width: 2),
              ),
              child: ClipOval(
                child: Image.asset(
                  InsuranceAssets.avatarUserHub,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.person, color: _purpleMid),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavStatusLine(PatientTreatmentOffer offer) {
    final Color pillBg;
    final Color pillFg;
    if (offer.isAccepted) {
      pillBg = _turquoise;
      pillFg = Colors.white;
    } else if (offer.isDeclined || offer.isExpired) {
      pillBg = const Color(0xFFFFDAD6);
      pillFg = const Color(0xFF93000A);
    } else {
      pillBg = const Color(0xFFFFDBC9);
      pillFg = const Color(0xFF71360D);
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Doctor-Issued Treatment Offer',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                  color: _purple,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Offer Reference: ${offer.offerNumber}',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Text(
            offer.status,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 11,
              color: pillFg,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionBanner(String message, bool isSuccess) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isSuccess
            ? _turquoise.withValues(alpha: 0.10)
            : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSuccess
              ? _turquoise.withValues(alpha: 0.35)
              : const Color(0xFFFCA5A5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isSuccess
                ? Icons.check_circle_rounded
                : Icons.info_outline_rounded,
            color: isSuccess ? _turquoise : const Color(0xFFB91C1C),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSuccess ? _turquoise : const Color(0xFF93000A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpiryAndPaymentBanner(PatientTreatmentOffer offer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_purple, _purpleMid, _turquoise],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: _purple.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF56F5F8),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.event_available_rounded,
              color: Color(0xFF002020),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Offer Expiration: ${offer.formattedValidUntil}',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Payment Option: ${offer.selectedPaymentOptionLabel}',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    color: const Color(0xFFD3E4FE),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderHeroCard(PatientTreatmentOffer offer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: _purple.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.local_hospital_outlined,
                  color: _purple,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      offer.facilityName,
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: _purple,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Doctor: ${offer.doctorName}',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: Color(0xFFE5EEFF)),
          Text(
            'RECOMMENDED PROCEDURE',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 11,
              color: const Color(0xFF7A7583),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            offer.procedureName,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: const Color(0xFF0B1C30),
            ),
          ),
          if (offer.procedureCode.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFE5EEFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'CPT Code: ${offer.procedureCode}',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                  color: _purple,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCostBreakdownCard(PatientTreatmentOffer offer) {
    final cur = offer.currency;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: _purple.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cost & Discount Breakdown',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: _purple,
            ),
          ),
          const SizedBox(height: 12),
          _costRow(
            'Standard Treatment Charge',
            '$cur ${offer.grossEstimate.toStringAsFixed(2)}',
          ),
          const SizedBox(height: 8),
          _costRow(
            'Discount (${offer.discountPercent.toStringAsFixed(0)}%)',
            '-$cur ${offer.discountAmount.toStringAsFixed(2)}',
            valueColor: _turquoise,
          ),
          const SizedBox(height: 8),
          _costRow(
            'Selected Payment Option',
            offer.selectedPaymentOptionLabel,
          ),
          const Divider(height: 22, color: Color(0xFFE5EEFF)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Final Patient Responsibility',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$cur ${offer.netPayable.toStringAsFixed(2)}',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                  color: _purple,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _costRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? const Color(0xFF0B1C30),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildClinicalIndicationCard(PatientTreatmentOffer offer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: _purple.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Clinical Indication & Remarks',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: _purple,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            offer.clinicalIndication.isNotEmpty
                ? offer.clinicalIndication
                : 'No clinical indication provided.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0B1C30),
              height: 1.4,
            ),
          ),
          if (offer.clinicalNotes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              offer.clinicalNotes,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: const Color(0xFF494552),
                height: 1.4,
              ),
            ),
          ],
          if (offer.declineReason != null &&
              offer.declineReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Decline Reason: ${offer.declineReason}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF93000A),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDisclosureCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _purple.withValues(alpha: 0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: _purple),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Disclosure: Accepting this treatment offer confirms your price acknowledgment with the issuing clinic only. It does NOT constitute lender credit approval, insurance authorization, payment collection, or clinical treatment consent.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF494552),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResponseNotesField() {
    return TextField(
      controller: _notesController,
      enabled: !_isSubmitting,
      maxLines: 2,
      decoration: InputDecoration(
        labelText: 'Optional Notes for Your Doctor',
        labelStyle: GoogleFonts.plusJakartaSans(fontSize: 13),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD3E4FE)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD3E4FE)),
        ),
      ),
    );
  }

  Widget _buildFinancingApplicationCard(PatientTreatmentOffer offer) {
    final app = _financingApplication;
    final statusLabel = app != null ? app.displayStatusLabel : 'Not Applied';
    final canApply = app == null || app.isRejected;

    Color badgeBg;
    Color badgeFg;
    switch (statusLabel) {
      case 'Approved':
        badgeBg = const Color(0xFFECFDF5);
        badgeFg = const Color(0xFF047857);
        break;
      case 'Under Review':
        badgeBg = const Color(0xFFEFF6FF);
        badgeFg = const Color(0xFF1D4ED8);
        break;
      case 'Submitted':
        badgeBg = const Color(0xFFFFFBEB);
        badgeFg = const Color(0xFFB45309);
        break;
      case 'Rejected':
        badgeBg = const Color(0xFFFEF2F2);
        badgeFg = const Color(0xFFB91C1C);
        break;
      default:
        badgeBg = const Color(0xFFF3F4F6);
        badgeFg = const Color(0xFF4B5563);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _purple.withOpacity(0.12)),
        boxShadow: [
          BoxShadow(
            color: _purple.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _purple.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 18,
                  color: _purple,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Financing Application Status',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: _purple,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  statusLabel,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_isLoadingFinancing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(color: _purple),
            )
          else if (app == null) ...[
            Text(
              'This accepted treatment offer is eligible for CareID partner financing. Select a package and submit your application.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: const Color(0xFF494552),
              ),
            ),
          ] else ...[
            if (app.applicationNumber.isNotEmpty)
              Text(
                'Application #${app.applicationNumber}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            if (app.partnerName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Partner: ${app.partnerName} • ${app.tenureMonths} months',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
            if (app.monthlyEstimatedEmi > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Estimated EMI: ${offer.currency} ${app.monthlyEstimatedEmi.toStringAsFixed(2)}/mo',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _turquoise,
                ),
              ),
            ],
            if (app.rejectionReason != null &&
                app.rejectionReason!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Reason: ${app.rejectionReason}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: const Color(0xFFB91C1C),
                ),
              ),
            ],
          ],
          if (canApply) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () => _openFinancingApplyPage(offer),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Container(
                    alignment: Alignment.center,
                    child: Text(
                      'Select Package & Apply for Financing',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _handleAcceptedOfferPdf(
    PatientTreatmentOffer offer, {
    required bool viewInApp,
  }) async {
    if (_isDownloadingOfferPdf || !offer.isAccepted) return;
    setState(() => _isDownloadingOfferPdf = true);
    try {
      if (viewInApp) {
        final bytes = await _api.downloadOfferPdfBytes(offer.id);
        if (!mounted) return;
        setState(() => _isDownloadingOfferPdf = false);
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PatientOfferPdfViewerPage(
              offerId: offer.id,
              offerNumber: offer.offerNumber,
              pdfBytes: bytes,
            ),
          ),
        );
      } else {
        final file = await _api.downloadOfferPdfFile(
          offerId: offer.id,
          offerNumber: offer.offerNumber,
        );
        if (!mounted) return;
        setState(() => _isDownloadingOfferPdf = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloaded ${file.uri.pathSegments.last}'),
            backgroundColor: _turquoise,
            action: SnackBarAction(
              label: 'Open',
              textColor: Colors.white,
              onPressed: () => OpenFilex.open(file.path),
            ),
          ),
        );
        await OpenFilex.open(file.path);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDownloadingOfferPdf = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFB91C1C),
        ),
      );
    }
  }

  Widget _buildAcceptedDocumentCard(PatientTreatmentOffer offer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _purple.withOpacity(0.18)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B1C30).withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _turquoise.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.verified_outlined,
                  color: _turquoise,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Accepted Treatment Offer Document',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _purple,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Official CareID record reflecting your ratified acceptance',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: _isDownloadingOfferPdf
                  ? null
                  : () => _handleAcceptedOfferPdf(offer, viewInApp: true),
              icon: _isDownloadingOfferPdf
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text(
                'View Accepted Offer PDF',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: _isDownloadingOfferPdf
                  ? null
                  : () => _handleAcceptedOfferPdf(offer, viewInApp: false),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                'Download Accepted Offer PDF',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _turquoise,
                side: const BorderSide(color: _turquoise),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(PatientTreatmentOffer offer) {
    final canAct = offer.canRespond && !_isSubmitting;

    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: canAct ? _handleAcceptOffer : null,
            style: ElevatedButton.styleFrom(
              padding: EdgeInsets.zero,
              disabledBackgroundColor: const Color(0xFFCBD5E1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9999),
              ),
              elevation: canAct ? 4 : 0,
              shadowColor: _purple.withOpacity(0.3),
            ),
            child: Ink(
              decoration: BoxDecoration(
                gradient: canAct
                    ? const LinearGradient(
                        colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      )
                    : null,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Container(
                alignment: Alignment.center,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 18,
                            color: canAct ? Colors.white : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Accept Treatment Offer',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: canAct
                                  ? Colors.white
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: TextButton(
            onPressed: canAct ? _showDeclineDialog : null,
            style: TextButton.styleFrom(
              backgroundColor: canAct
                  ? const Color(0xFFFFDAD6)
                  : const Color(0xFFE2E8F0),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.close,
                  size: 16,
                  color: canAct
                      ? const Color(0xFF93000A)
                      : const Color(0xFF64748B),
                ),
                const SizedBox(width: 8),
                Text(
                  'Decline Offer',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: canAct
                        ? const Color(0xFF93000A)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
