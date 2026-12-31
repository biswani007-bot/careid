import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../data/appointments_repository.dart';
import '../../domain/models/appointment_models.dart';
import '../../../pet/data/pet_service.dart';
import '../../../../core/network/api_client.dart';

/// Screen 49: Doctor Profile Page
/// Node ID: 20:28961
class DoctorProfilePage extends StatefulWidget {
  final Doctor? doctor;
  final Map<String, dynamic>? pet;

  const DoctorProfilePage({super.key, this.doctor, this.pet});

  @override
  State<DoctorProfilePage> createState() => _DoctorProfilePageState();
}

class _DoctorProfilePageState extends State<DoctorProfilePage> {
  static const _defaultDoctor = Doctor(
    id: '',
    name: 'Doctor Profile',
    specialty: 'Specialist',
    category: 'Medical',
    clinic: 'CareID Medical Network',
    address: 'CareID Medical Network',
    rating: null,
    reviewsCount: 0,
    yearsExperience: 0,
    patientsCount: '',
    successRate: '',
    isVerified: true,
    isPrimary: false,
    avatarAsset: '',
    bio: '',
    education: [],
    languages: [],
    acceptedInsurances: [],
    copayAmount: '',
  );

  late Doctor _doctor;
  Map<String, dynamic>? _pet;
  bool _isSaved = false;
  int _userRating = 0;
  int? _savedRating;
  double? _averageRating;
  int _totalRatings = 0;
  bool _isSubmittingRating = false;
  String? _loadedRatingDoctorId;

  // Primary Facility Gallery (isolated state; never touches unrelated models/services)
  List<_FacilityGalleryImage> _facilityGalleryImages = const [];
  bool _isLoadingFacilityGallery = false;
  bool _facilityGalleryError = false;
  String? _loadedGalleryDoctorId;

  @override
  void initState() {
    super.initState();
    if (widget.doctor != null) {
      _doctor = widget.doctor!;
    } else {
      final doctors = AppointmentsRepository.instance.getDoctors();
      _doctor = doctors.isNotEmpty ? doctors.first : _defaultDoctor;
    }
    _loadDoctorRating();
    _loadPrimaryFacilityGallery();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Doctor) {
      _doctor = args;
    } else if (args is Map) {
      if (args['doctor'] is Doctor) _doctor = args['doctor'];
      if (args['pet'] is Map) _pet = Map<String, dynamic>.from(args['pet'] as Map);
      if (args['petContext'] is Map) _pet = Map<String, dynamic>.from(args['petContext'] as Map);
    }
    if (_doctor.id.isNotEmpty && _loadedRatingDoctorId != _doctor.id) {
      _loadDoctorRating();
    }
    if (_doctor.id.isNotEmpty && _loadedGalleryDoctorId != _doctor.id) {
      _loadPrimaryFacilityGallery();
    }
  }

  Future<void> _loadPrimaryFacilityGallery() async {
    final doctorId = _doctor.id.trim();
    if (doctorId.isEmpty) {
      if (mounted) {
        setState(() {
          _facilityGalleryImages = const [];
          _isLoadingFacilityGallery = false;
          _facilityGalleryError = false;
        });
      }
      return;
    }
    _loadedGalleryDoctorId = doctorId;
    if (mounted) {
      setState(() {
        _isLoadingFacilityGallery = true;
        _facilityGalleryError = false;
      });
    }
    try {
      final res = await ApiClient.instance
          .get('/doctors/${Uri.encodeComponent(doctorId)}/primary-facility-gallery');
      if (!mounted || _doctor.id.trim() != doctorId) return;
      if (res.isSuccess && res.data is Map) {
        final top = Map<String, dynamic>.from(res.data as Map);
        final raw = top['data'] is Map
            ? Map<String, dynamic>.from(top['data'] as Map)
            : top;
        final rawImages = raw['images'] is List ? raw['images'] as List : const [];
        final parsed = <_FacilityGalleryImage>[];
        for (final item in rawImages) {
          if (item is Map) {
            final img = _FacilityGalleryImage.fromJson(
              Map<String, dynamic>.from(item),
            );
            if (img.url.isNotEmpty) parsed.add(img);
          }
        }
        setState(() {
          _facilityGalleryImages = parsed;
          _isLoadingFacilityGallery = false;
          _facilityGalleryError = false;
        });
      } else {
        setState(() {
          _facilityGalleryImages = const [];
          _isLoadingFacilityGallery = false;
          _facilityGalleryError = true;
        });
      }
    } catch (_) {
      if (!mounted || _doctor.id.trim() != doctorId) return;
      setState(() {
        _facilityGalleryImages = const [];
        _isLoadingFacilityGallery = false;
        _facilityGalleryError = true;
      });
    }
  }

  void _openFacilityGalleryPreview(_FacilityGalleryImage image) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                color: Colors.black,
                constraints: const BoxConstraints(maxHeight: 540),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 4,
                        child: CareIDAvatarImage(
                          avatarUrl: image.url,
                          fit: BoxFit.contain,
                          placeholder: Container(
                            width: 280,
                            height: 220,
                            color: const Color(0xFF1F1D2B),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.apartment_rounded,
                              color: Colors.white70,
                              size: 40,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (image.caption != null && image.caption!.trim().isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        color: const Color(0xFF14121D),
                        child: Text(
                          image.caption!.trim(),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadDoctorRating() async {
    final doctorId = _doctor.id.trim();
    if (doctorId.isEmpty) return;
    _loadedRatingDoctorId = doctorId;
    try {
      final res = await ApiClient.instance.get('/doctors/$doctorId/ratings');
      if (!mounted || _doctor.id.trim() != doctorId) return;
      if (res.isSuccess && res.data is Map) {
        final top = Map<String, dynamic>.from(res.data as Map);
        final raw = top['data'] is Map
            ? Map<String, dynamic>.from(top['data'] as Map)
            : top;
        final myRating = (raw['myRating'] as num?)?.toInt();
        final avgRating = (raw['averageRating'] as num?)?.toDouble();
        final total = (raw['totalRatings'] as num?)?.toInt() ?? 0;
        setState(() {
          _savedRating = myRating;
          _userRating = myRating ?? 0;
          _averageRating = avgRating;
          _totalRatings = total;
        });
      }
    } catch (_) {
      // Keep neutral state when rating fetch fails
    }
  }

  Future<void> _submitDoctorRating() async {
    final doctorId = _doctor.id.trim();
    if (doctorId.isEmpty || _userRating < 1 || _userRating > 5 || _isSubmittingRating) {
      return;
    }
    setState(() => _isSubmittingRating = true);
    try {
      final res = await ApiClient.instance.post(
        '/doctors/$doctorId/ratings',
        body: {'rating': _userRating},
      );
      if (!mounted) return;
      if (res.isSuccess && res.data is Map) {
        final top = Map<String, dynamic>.from(res.data as Map);
        final raw = top['data'] is Map
            ? Map<String, dynamic>.from(top['data'] as Map)
            : top;
        final myRating = (raw['myRating'] as num?)?.toInt() ?? _userRating;
        final avgRating = (raw['averageRating'] as num?)?.toDouble();
        final total = (raw['totalRatings'] as num?)?.toInt() ?? _totalRatings;
        setState(() {
          _savedRating = myRating;
          _userRating = myRating;
          _averageRating = avgRating;
          _totalRatings = total;
          _isSubmittingRating = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Rating submitted ($myRating/5). Thank you for your feedback!',
              style: GoogleFonts.plusJakartaSans(),
            ),
            backgroundColor: const Color(0xFF00696B),
          ),
        );
      } else {
        setState(() => _isSubmittingRating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.errorMessage ?? 'Could not submit rating. Please try again.',
              style: GoogleFonts.plusJakartaSans(),
            ),
            backgroundColor: const Color(0xFFBA1A1A),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSubmittingRating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not submit rating. Please check your connection and retry.',
            style: GoogleFonts.plusJakartaSans(),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  Future<void> _openPetSelectorForDoctor() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return FutureBuilder<ApiResponse<List<Map<String, dynamic>>>>(
          future: PetService.instance.getPets(),
          builder: (context, snapshot) {
            final isLoading = snapshot.connectionState == ConnectionState.waiting;
            final pets = snapshot.data?.data ?? [];

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 28,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0E2EC),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Select Companion Animal',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Choose which registered pet you are scheduling with ${_doctor.name}.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(color: Color(0xFF28006D)),
                      ),
                    )
                  else if (pets.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF4FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.pets_rounded, size: 36, color: Color(0xFF28006D)),
                          const SizedBox(height: 10),
                          Text(
                            'No Registered Pets Found',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'You must register your companion animal before booking veterinary care.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF494552),
                            ),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              Navigator.of(context).pushNamed(AppRoutes.addPet);
                            },
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Register Pet'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF28006D),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...pets.map((p) {
                      final pName = p['name'] ?? 'Pet';
                      final pSpecies = p['species'] ?? 'PET';
                      final pBreed = p['breed'] ?? '';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F9FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE0E2EC)),
                        ),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFD3E4FE),
                            child: Icon(Icons.pets, color: Color(0xFF28006D), size: 18),
                          ),
                          title: Text(
                            pName,
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          subtitle: Text(
                            '$pSpecies ${pBreed.isNotEmpty ? "• $pBreed" : ""}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF494552),
                            ),
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF28006D)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            setState(() {
                              _pet = p;
                            });
                            Navigator.of(context).pushNamed(
                              AppRoutes.bookAppointmentType,
                              arguments: {
                                'doctor': _doctor,
                                'pet': p,
                              },
                            );
                          },
                        ),
                      );
                    }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          // Background Gradient
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFF8F9FF),
                    Color(0xFFFFFFFF),
                  ],
                ),
              ),
            ),
          ),

          // Main Scrollable Content
          SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.only(
                top: 64,
                left: 16,
                right: 16,
                bottom: 248, // Space for bottom persistent CTA panel + nav bar + Submit Rating button
              ),
              children: [
                const SizedBox(height: 8),

                // Top Action Breadcrumb Sub-bar
                _buildTopActionBreadcrumb(),
                const SizedBox(height: 16),

                // Doctor Header Card with Care ID Watermark Glass Frame
                _buildDoctorHeaderCard(),
                const SizedBox(height: 16),

                // Associated Patient Connection Context (Personalized History)
                _buildPatientConnectionContext(),
                const SizedBox(height: 16),

                // Clinical Specializations & Practice Highlights
                _buildClinicalSpecializations(),
                const SizedBox(height: 16),

                // Practice Facility Gallery Showcase
                _buildPracticeFacilityGallery(),
                const SizedBox(height: 16),

                // Verified Care ID Security Assurance Note
                _buildSecurityAssuranceNote(),
                const SizedBox(height: 16),

                // Rate this Doctor Card
                _buildRateThisDoctorCard(),
                const SizedBox(height: 16),
              ],
            ),
          ),

          // Top AppBar (CareID logo, Back, Notification bell)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),

          // Persistent Bottom Floating Action Panel & Bottom Nav Bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildPersistentBottomPanel(),
                const CareIDBottomNavBar(currentIndex: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Top App Bar (Node 20:28995)
  Widget _buildTopAppBar() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Back Button + Title + Badge
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushReplacementNamed(AppRoutes.doctors);
                      }
                    },
                    borderRadius: BorderRadius.circular(9999),
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFCBC4D4).withOpacity(0.3),
                        ),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new,
                        size: 16,
                        color: Color(0xFF28006D),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Doctor Profile',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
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

              const SizedBox(width: 40),
            ],
          ),
        ),
      ),
    );
  }

  /// Top Action Breadcrumb Sub-bar (Node 20:29016)
  Widget _buildTopActionBreadcrumb() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        InkWell(
          onTap: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).pushReplacementNamed(AppRoutes.doctors);
            }
          },
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.arrow_back_ios_new,
                  size: 14,
                  color: Color(0xFF494552),
                ),
                const SizedBox(width: 6),
                Text(
                  'Back to Doctors',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Bookmark / Favorite Button
        InkWell(
          onTap: () {
            setState(() {
              _isSaved = !_isSaved;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  _isSaved
                      ? 'Doctor added to favorites.'
                      : 'Doctor removed from favorites.',
                  style: GoogleFonts.plusJakartaSans(),
                ),
                duration: const Duration(seconds: 1),
              ),
            );
          },
          borderRadius: BorderRadius.circular(9999),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 1,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Icon(
              _isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: const Color(0xFF28006D),
              size: 18,
            ),
          ),
        ),
      ],
    );
  }

  /// Doctor Header Card with Care ID Watermark Glass Frame (Node 20:29025)
  Widget _buildDoctorHeaderCard() {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        children: [
          // CareID Watermark Accent in Top-Right
          Positioned(
            top: -24,
            right: -24,
            child: Opacity(
              opacity: 0.05,
              child: Image.asset(
                'assets/images/home_card_watermark.png',
                width: 140,
                height: 140,
                fit: BoxFit.contain,
                errorBuilder: (ctx, err, stack) => const SizedBox(),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Avatar + Title Details
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Doctor Portrait with Verified Ring (Node 20:29030)
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.bottomRight,
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCE9FF),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: CareIDAvatarImage(
                              avatarUrl: _doctor.profilePhotoUrl ?? _doctor.avatarAsset,
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                              placeholder: Container(
                                color: const Color(0xFFDCE9FF),
                                child: const Icon(
                                  Icons.person,
                                  size: 44,
                                  color: Color(0xFF28006D),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Verified Badge at bottom right of avatar
                        Positioned(
                          bottom: -2,
                          right: -2,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: const Color(0xFF28006D),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 2,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.check,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),

                    // Credentials & Title (Node 20:29036)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // CARE ID VERIFIED Pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF56F5F8).withOpacity(0.25),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.shield_outlined,
                                  size: 11,
                                  color: Color(0xFF006E70),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'CARE ID VERIFIED',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF006E70),
                                    letterSpacing: -0.275,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),

                          // Doctor Name
                          Text(
                            _doctor.name.isNotEmpty
                                ? _doctor.name
                                : 'Doctor Profile',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0B1C30),
                              letterSpacing: -0.6,
                            ),
                          ),
                          const SizedBox(height: 2),

                          // Specialty
                          Text(
                            _doctor.specialty.isNotEmpty
                                ? _doctor.specialty
                                : 'Specialty not specified',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF28006D),
                            ),
                          ),

                          // Subtitle / Practice type detail
                          Text(
                            _doctor.isVeterinary
                                ? 'Veterinary Specialist'
                                : 'Medical Specialist',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              color: const Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Practice Location & License Band (Node 20:29050)
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: Color(0xFF28006D),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _doctor.clinic.trim().isNotEmpty
                            ? (_doctor.address.trim().isNotEmpty &&
                                    _doctor.address.trim() != _doctor.clinic.trim()
                                ? '${_doctor.clinic.trim()} • ${_doctor.address.trim()}'
                                : _doctor.clinic.trim())
                            : (_doctor.address.trim().isNotEmpty
                                ? _doctor.address.trim()
                                : 'Affiliation not provided'),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.badge_outlined,
                      size: 15,
                      color: Color(0xFF494552),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        (_doctor.registrationNumber ?? '').trim().isNotEmpty
                            ? 'License: ${_doctor.registrationNumber!.trim()} • CareID Verified'
                            : 'License not provided',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Vault Connected Status Pill (Node 20:29061)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF4FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFF00696B),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Connected to CareID',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                        ],
                      ),
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: Color(0xFF00696B),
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

  /// Associated Patient Connection Context (Personalized History) (Node 20:29068)
  Widget _buildPatientConnectionContext() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.people_alt_outlined,
                    size: 16,
                    color: Color(0xFF28006D),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Your Patient Relationship',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
              Text(
                (_doctor.registrationNumber ?? '').trim().isNotEmpty
                    ? _doctor.registrationNumber!.trim()
                    : 'Not linked',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2 Bento Cards Row
          Row(
            children: [
              // Card 1: Last Consultation
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Last Consultation',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF494552),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'No prior visits',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.normal,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Not yet recorded',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF00696B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Card 2: Synced Records
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Synced Records',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF494552),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '0 Care Documents',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.normal,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'No records shared yet',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Clinical Specializations & Practice Highlights (Node 20:29094)
  Widget _buildClinicalSpecializations() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Clinical Specializations & Practice',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0B1C30),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Primary Clinical Focus Tag Cloud
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.medical_services_outlined,
                    size: 16,
                    color: Color(0xFF28006D),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Primary Clinical Focus',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _doctor.specialty.trim().isNotEmpty
                    ? [_buildTagPill(_doctor.specialty.trim())]
                    : [_buildTagPill('General Practice')],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Facility & Languages Detail Bento Stack
        _buildBentoDetailTile(
          icon: Icons.local_hospital_outlined,
          title: 'Hospital Affiliation',
          body: _doctor.clinic.trim().isNotEmpty
              ? _doctor.clinic.trim()
              : 'Affiliation not provided',
          sub: _doctor.address.trim().isNotEmpty
              ? _doctor.address.trim()
              : (_doctor.yearsExperience > 0
                  ? '${_doctor.yearsExperience} Years Experience'
                  : 'Experience not specified'),
          subColor: const Color(0xFF00696B),
        ),
        const SizedBox(height: 12),
        _buildBentoDetailTile(
          icon: Icons.translate_rounded,
          title: 'Spoken Languages',
          body: _doctor.languages.isNotEmpty
              ? _doctor.languages.join(', ')
              : 'Not specified',
          sub: _doctor.languages.isNotEmpty
              ? 'Listed on provider profile'
              : 'No languages listed',
          subColor: const Color(0xFF494552),
        ),
        const SizedBox(height: 12),
        _buildBentoDetailTile(
          icon: Icons.verified_user_outlined,
          title: 'Coverage & Network Status',
          body: 'Care ID Verified Provider',
          sub: 'In-Network Direct Electronic Verification',
          subColor: const Color(0xFF00696B),
          hasDot: true,
        ),
      ],
    );
  }

  Widget _buildTagPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE5EEFF),
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF0B1C30),
        ),
      ),
    );
  }

  Widget _buildBentoDetailTile({
    required IconData icon,
    required String title,
    required String body,
    required String sub,
    required Color subColor,
    bool hasDot = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Color(0xFFDCE9FF),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 20,
              color: const Color(0xFF28006D),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (hasDot) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: subColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        sub,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight:
                              hasDot ? FontWeight.bold : FontWeight.w500,
                          color: subColor,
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
    );
  }

  /// Practice Facility Gallery Showcase (Node 20:29154)
  Widget _buildPracticeFacilityGallery() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Practice Facility',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
              Text(
                _doctor.clinic.trim().isNotEmpty
                    ? _doctor.clinic.trim()
                    : 'Not specified',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF28006D),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        if (_isLoadingFacilityGallery)
          Row(
            children: List.generate(
              2,
              (index) => Expanded(
                child: Container(
                  height: 112,
                  margin: EdgeInsets.only(left: index == 0 ? 0 : 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3EFFA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
              ),
            ),
          )
        else if (_facilityGalleryError)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F6FC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5DFF2)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.broken_image_outlined,
                  size: 18,
                  color: Color(0xFF6B5E80),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Unable to load facility images.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _loadPrimaryFacilityGallery,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Retry',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_facilityGalleryImages.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F6FC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5DFF2)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAE2FA),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.apartment_rounded,
                    size: 18,
                    color: Color(0xFF28006D),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'No facility photos available yet.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF5D566A),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 124,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _facilityGalleryImages.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (ctx, idx) {
                final image = _facilityGalleryImages[idx];
                final hasCaption =
                    image.caption != null && image.caption!.trim().isNotEmpty;
                return GestureDetector(
                  onTap: () => _openFacilityGalleryPreview(image),
                  child: Container(
                    width: _facilityGalleryImages.length == 1 ? 260 : 186,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5EEFF),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CareIDAvatarImage(
                          avatarUrl: image.url,
                          fit: BoxFit.cover,
                          placeholder: Container(
                            color: const Color(0xFFE5EEFF),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.apartment_rounded,
                              color: Color(0xFF28006D),
                            ),
                          ),
                        ),
                        if (hasCaption)
                          Positioned(
                            bottom: 6,
                            left: 8,
                            right: 8,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  image.caption!.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0B1C30),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// Verified Care ID Security Assurance Note (Node 20:29169)
  Widget _buildSecurityAssuranceNote() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE5EEFF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.shield_outlined,
            size: 20,
            color: Color(0xFF28006D),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  height: 1.4,
                  color: const Color(0xFF0B1C30),
                ),
                children: const [
                  TextSpan(
                    text: 'Care ID Trust Standard: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF28006D),
                    ),
                  ),
                  TextSpan(
                    text:
                        'Medical history is only released when you authorize an in-person or scheduled consultation check-in.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Rate this Doctor Card (Node 20:29174)
  Widget _buildRateThisDoctorCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Rate this doctor',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
              Text(
                _savedRating != null
                    ? 'Your rating: $_savedRating/5'
                    : (_totalRatings > 0 && _averageRating != null
                        ? '${_averageRating!.toStringAsFixed(1)} avg · $_totalRatings ${_totalRatings == 1 ? 'rating' : 'ratings'}'
                        : 'Your rating'),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _savedRating != null
                ? 'Tap a star to update your saved rating.'
                : 'How was your visit? Choose a rating to share your experience.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 12),

          // 5 Stars Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(5, (index) {
              final starNum = index + 1;
              final isFilled = starNum <= _userRating;
              return InkWell(
                onTap: _isSubmittingRating
                    ? null
                    : () {
                        setState(() {
                          _userRating = starNum;
                        });
                      },
                borderRadius: BorderRadius.circular(9999),
                child: Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: Icon(
                    isFilled ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 38,
                    color: isFilled ? const Color(0xFFF59E0B) : const Color(0xFFCBC4D4),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '1 = Poor · 5 = Excellent',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF00696B),
                ),
              ),
              if (_totalRatings > 0 && _averageRating != null && _savedRating != null)
                Text(
                  '${_averageRating!.toStringAsFixed(1)} avg · $_totalRatings',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF494552),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (_userRating >= 1 &&
                      _userRating <= 5 &&
                      !_isSubmittingRating &&
                      _doctor.id.trim().isNotEmpty)
                  ? _submitDoctorRating
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                disabledBackgroundColor: const Color(0xFFE7E0EC),
                foregroundColor: Colors.white,
                disabledForegroundColor: const Color(0xFF79747E),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9999),
                ),
                elevation: 0,
              ),
              child: _isSubmittingRating
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      _savedRating != null ? 'Update Rating' : 'Submit Rating',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// Persistent Bottom Floating Action Panel (Node 20:29192)
  Widget _buildPersistentBottomPanel() {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF).withOpacity(0.95),
            border: Border(
              top: BorderSide(
                color: const Color(0xFFCBC4D4).withOpacity(0.3),
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_doctor.isVeterinary) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4E5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.pets, size: 16, color: Color(0xFFB45309)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Veterinary appointments require a registered pet profile and veterinary booking workflow (not yet enabled for human patient accounts).',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF78350F),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              // Primary Action CTA: Book an Appointment
              InkWell(
                onTap: () {
                  if (_doctor.isVeterinary) {
                    if (_pet != null) {
                      Navigator.of(context).pushNamed(
                        AppRoutes.bookAppointmentType,
                        arguments: {
                          'doctor': _doctor,
                          'pet': _pet,
                        },
                      );
                    } else {
                      _openPetSelectorForDoctor();
                    }
                  } else {
                    Navigator.of(context).pushNamed(
                      AppRoutes.bookAppointmentRecipient,
                      arguments: _doctor,
                    );
                  }
                },
                borderRadius: BorderRadius.circular(9999),
                child: Container(
                  width: double.infinity,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFA44CFF),
                        Color(0xFF5B14B8),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(9999),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF28006D).withOpacity(0.2),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _doctor.isVeterinary ? Icons.pets : Icons.calendar_month_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _doctor.isVeterinary
                            ? (_pet != null ? 'Book Appointment for ${_pet!["name"]}' : 'Book Pet Appointment')
                            : 'Book an Appointment',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Secondary Actions CTA Row
              Row(
                children: [
                  // View Shared Records (5) Button
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).pushNamed(AppRoutes.medicalRecords);
                      },
                      borderRadius: BorderRadius.circular(9999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(9999),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.description_outlined,
                              size: 15,
                              color: Color(0xFF28006D),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'View Health Records',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF28006D),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Directory Button
                  InkWell(
                    onTap: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushReplacementNamed(AppRoutes.doctors);
                      }
                    },
                    borderRadius: BorderRadius.circular(9999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF4FF),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        'Directory',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF494552),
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
}

class _FacilityGalleryImage {
  final String id;
  final String url;
  final String? caption;
  final int sortOrder;

  const _FacilityGalleryImage({
    required this.id,
    required this.url,
    this.caption,
    this.sortOrder = 0,
  });

  factory _FacilityGalleryImage.fromJson(Map<String, dynamic> json) {
    final rawCaption = json['caption']?.toString().trim();
    return _FacilityGalleryImage(
      id: json['id']?.toString() ?? '',
      url: json['url']?.toString().trim() ?? '',
      caption: (rawCaption != null && rawCaption.isNotEmpty) ? rawCaption : null,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }
}
