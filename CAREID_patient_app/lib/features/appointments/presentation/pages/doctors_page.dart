import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../data/appointments_repository.dart';
import '../../data/appointments_service.dart';
import '../../domain/models/appointment_models.dart';
import '../../../pet/data/pet_service.dart';

/// Screen 1: Doctors & Providers Directory (`20:28020`)
class DoctorsPage extends StatefulWidget {
  final Map<String, dynamic>? petContext;
  const DoctorsPage({super.key, this.petContext});

  @override
  State<DoctorsPage> createState() => _DoctorsPageState();
}

class _DoctorsPageState extends State<DoctorsPage> {
  String _selectedCategory = 'All Providers';
  final TextEditingController _searchController = TextEditingController();
  final repo = AppointmentsRepository.instance;
  bool _isLoading = false;
  int _syncGeneration = 0;
  Map<String, int> _categoryCounts = {};
  Map<String, dynamic>? _petContext;
  bool _initializedFromArgs = false;

  final List<String> _categories = [
    'All Providers',
    'Medical',
    'Dental',
    'Vision',
    'General Medicine',
    'Veterinary',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.petContext != null) {
      _petContext = widget.petContext;
      _selectedCategory = 'Veterinary';
    }
    _syncDoctors();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromArgs) {
      if (_petContext == null) {
        final args = ModalRoute.of(context)?.settings.arguments;
        if (args is Map && args['petContext'] is Map) {
          _petContext = Map<String, dynamic>.from(args['petContext'] as Map);
          _selectedCategory = 'Veterinary';
        }
      }
      _initializedFromArgs = true;
    }
  }

  void _clearPetContext() {
    setState(() {
      _petContext = null;
      _selectedCategory = 'All Providers';
    });
  }

  Future<void> _openPetSelectorForDoctor(Doctor doc) async {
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
            final isLoading =
                snapshot.connectionState == ConnectionState.waiting;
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
                    'Choose which registered pet you are scheduling with ${doc.name}.',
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
                        child: CircularProgressIndicator(
                          color: Color(0xFF28006D),
                        ),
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
                          const Icon(
                            Icons.pets_rounded,
                            size: 36,
                            color: Color(0xFF28006D),
                          ),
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
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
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
                            child: Icon(
                              Icons.pets,
                              color: Color(0xFF28006D),
                              size: 18,
                            ),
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
                          trailing: const Icon(
                            Icons.arrow_forward_ios,
                            size: 14,
                            color: Color(0xFF28006D),
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            setState(() {
                              _petContext = p;
                              _selectedCategory = 'Veterinary';
                            });
                            Navigator.of(context).pushNamed(
                              AppRoutes.bookAppointmentType,
                              arguments: {'doctor': doc, 'pet': p},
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

  Widget _buildPetBanner() {
    if (_petContext == null) return const SizedBox.shrink();
    final pName = _petContext!['name'] ?? 'Pet';
    final pSpecies = _petContext!['species'] ?? 'PET';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCFDCFF)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: Color(0xFF28006D),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.pets, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Book Veterinary Consultation',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF00696B),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Selected Pet: $pName ($pSpecies)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              // Open pet selector or switch to another pet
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
                              'Change Selected Companion',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0B1C30),
                              ),
                            ),
                            const SizedBox(height: 16),
                            ...pets.map(
                              (p) => ListTile(
                                leading: const Icon(
                                  Icons.pets,
                                  color: Color(0xFF28006D),
                                ),
                                title: Text(
                                  p['name'] ?? 'Pet',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${p['species'] ?? ""} • ${p['breed'] ?? ""}',
                                ),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  setState(() => _petContext = p);
                                },
                              ),
                            ),
                            ListTile(
                              leading: const Icon(
                                Icons.clear,
                                color: Color(0xFFBA1A1A),
                              ),
                              title: Text(
                                'Clear Pet Context (Switch to Human Doctors)',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFFBA1A1A),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _clearPetContext();
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              );
            },
            child: Text(
              'Change Pet',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF28006D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _syncDoctors() async {
    if (AppointmentsRepository.isTestMode) return;
    final gen = ++_syncGeneration;
    if (mounted && repo.getDoctors().isEmpty) setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        repo.syncDoctorsOnly(),
        AppointmentsService.instance.getDoctorCategories(),
      ]);
      if (!mounted || gen != _syncGeneration) return;
      final catRes = results[1] as ApiResponse<Map<String, dynamic>>;
      if (catRes.isSuccess && catRes.data != null) {
        final d = catRes.data!;
        _categoryCounts = {
          'All Providers': (d['all'] as num?)?.toInt() ?? 0,
          'Medical': (d['medical'] as num?)?.toInt() ?? 0,
          'Veterinary': (d['veterinary'] as num?)?.toInt() ?? 0,
          'Dental': (d['dental'] as num?)?.toInt() ?? 0,
          'Vision': (d['vision'] as num?)?.toInt() ?? 0,
        };
      }
    } catch (_) {
      // Error surfaced via repo.lastDoctorsError or fallback UI
    } finally {
      if (mounted && gen == _syncGeneration) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final queryCategory = _selectedCategory == 'All Providers'
        ? 'All'
        : _selectedCategory;
    var doctors = repo.getDoctors(
      category: queryCategory,
      query: _searchController.text.trim(),
    );
    if (_petContext != null) {
      doctors = doctors.where((d) => d.isVeterinary).toList();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Top App Bar
            _buildTopAppBar(),

            Expanded(
              child: RefreshIndicator(
                onRefresh: _syncDoctors,
                color: const Color(0xFF28006D),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 110),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Greeting & Search Header Area
                      _buildHeader(),
                      if (_petContext != null) _buildPetBanner(),
                      const SizedBox(height: 12),

                      // Search Bar
                      _buildSearchBar(),
                      const SizedBox(height: 16),

                      // Horizontal Category Filter Chips
                      _buildCategoryFilter(),
                      const SizedBox(height: 24),

                      // Section Header (only show authoritative count when not in loading/error empty state)
                      if (!_isLoading &&
                          !(repo.lastDoctorsError != null &&
                              doctors.isEmpty)) ...[
                        _buildSectionHeader(doctors.length),
                        const SizedBox(height: 16),
                      ],

                      if (_isLoading && doctors.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 24,
                          ),
                          child: Column(
                            children: [
                              LinearProgressIndicator(
                                color: Color(0xFF28006D),
                                backgroundColor: Color(0xFFE8DDFF),
                              ),
                              SizedBox(height: 12),
                              Text('Loading verified providers...'),
                            ],
                          ),
                        )
                      else if (!_isLoading &&
                          repo.lastDoctorsError != null &&
                          doctors.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFBA1A1A)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _classifyErrorTitle(repo.lastDoctorsError!),
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFBA1A1A),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  repo.lastDoctorsError!,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    color: const Color(0xFF494552),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  onPressed: _syncDoctors,
                                  icon: const Icon(Icons.refresh, size: 18),
                                  label: const Text('Retry'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF28006D),
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (doctors.isEmpty)
                        _buildEmptyState()
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            children: doctors
                                .map((doc) => _buildDoctorCard(doc))
                                .toList(),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const CareIDBottomNavBar(
        currentIndex: 2, // Highlight clinician / services tab
      ),
    );
  }

  String _classifyErrorTitle(String error) {
    final lower = error.toLowerCase();
    if (lower.contains('401') ||
        lower.contains('403') ||
        lower.contains('unauthorized') ||
        lower.contains('forbidden')) {
      return 'Authentication required to load providers';
    }
    if (lower.contains('408') ||
        lower.contains('timed out') ||
        lower.contains('timeout')) {
      return 'Connection timed out while loading providers';
    }
    if (lower.contains('500') ||
        lower.contains('502') ||
        lower.contains('503') ||
        lower.contains('server error')) {
      return 'Server error while loading providers';
    }
    return 'Unable to connect to CareID server';
  }

  Widget _buildTopAppBar() {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: const Color(0xFFF8F9FF),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.arrow_back_ios_new,
                        size: 16,
                        color: Color(0xFF28006D),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Find Doctors',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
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
          ),
          const SizedBox(width: 8),
          const CareIDNotificationButton(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sub-badge: Secure Clinician Vault
          Row(
            children: [
              SvgPicture.asset(
                'assets/icons/shield_encrypted.svg',
                width: 16,
                height: 16,
                colorFilter: const ColorFilter.mode(
                  Color(0xFF00696B),
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Secure Clinician Vault',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF00696B),
                  height: 20 / 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Heading 1 + Doctor Chat button
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('doctors_providers_title'),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF28006D),
                    letterSpacing: -0.7,
                    height: 36 / 28,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pushNamed(AppRoutes.liveChat);
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: Text(
                  context.tr('doctor_chat'),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF28006D),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Subtitle
          Text(
            context.tr('find_manage_doctors'),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
              height: 22 / 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF28006D).withValues(alpha: 0.06),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            SvgPicture.asset(
              'assets/icons/access_search.svg',
              width: 18,
              height: 18,
              colorFilter: const ColorFilter.mode(
                Color(0xFF7A7583),
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFF0B1C30),
                ),
                decoration: InputDecoration(
                  hintText: 'Search by name, clinic, or specialty...',
                  hintStyle: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF7A7583),
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            if (_searchController.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _searchController.clear();
                  setState(() {});
                },
                child: const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.close, size: 18, color: Color(0xFF7A7583)),
                ),
              ),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFFE5EEFF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: SvgPicture.asset(
                  'assets/icons/access_filter.svg',
                  width: 15,
                  height: 15,
                  colorFilter: const ColorFilter.mode(
                    Color(0xFF28006D),
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryFilter() {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: _categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isSelected = cat == _selectedCategory;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedCategory = cat;
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF28006D)
                    : const Color(0xFFDCE9FF),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 1,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Text(
                  _categoryCounts.containsKey(cat)
                      ? '$cat (${_categoryCounts[cat]})'
                      : cat,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF0B1C30),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              'VERIFIED DOCTORS ($count)',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
                letterSpacing: 0.7,
              ),
            ),
          ),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF00696B),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                'Sync Active',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF00696B),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDoctorCard(Doctor doc) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header info row: Avatar + Name + Specialty + Clinic
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar with verified badge
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFE5EEFF),
                    ),
                    child: ClipOval(
                      child: CareIDAvatarImage(
                        avatarUrl: doc.profilePhotoUrl ?? doc.avatarAsset,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        placeholder: const Center(
                          child: Icon(
                            Icons.person,
                            size: 36,
                            color: Color(0xFF28006D),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -2,
                    right: -2,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        color: Color(0xFF00696B),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(Icons.check, size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              // Name, specialty & clinic
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doc.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF28006D),
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      doc.specialty,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        SvgPicture.asset(
                          'assets/icons/emergency_location_pin.svg',
                          width: 12,
                          height: 12,
                          colorFilter: const ColorFilter.mode(
                            Color(0xFF494552),
                            BlendMode.srcIn,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            doc.clinic,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF494552),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Rating summary
          Row(
            children: [
              if (doc.rating != null) ...[
                Row(
                  children: List.generate(
                    5,
                    (i) => const Icon(
                      Icons.star,
                      size: 14,
                      color: Color(0xFFFFB800),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${doc.rating}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF00696B),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '(${doc.reviewsCount} reviews)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF7A7583),
                  ),
                ),
              ] else ...[
                Row(
                  children: List.generate(
                    5,
                    (i) => Icon(
                      Icons.star_border,
                      size: 14,
                      color: Colors.grey.shade400,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Unrated',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF00696B),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'Rate in profile',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF7A7583),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),

          // Verification Tag
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: doc.isPrimary
                  ? const Color(0xFFE8DDFF)
                  : const Color(0xFF56F5F8).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified,
                  size: 13,
                  color: doc.isPrimary
                      ? const Color(0xFF21005D)
                      : const Color(0xFF00696B),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    doc.isVeterinary
                        ? 'Care ID Verified • Veterinary Specialist'
                        : (doc.isPrimary
                              ? 'Care ID Verified • Primary Physician'
                              : 'Care ID Verified • Medical Clinician'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: doc.isPrimary
                          ? const Color(0xFF21005D)
                          : const Color(0xFF00696B),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Card Action Buttons
          Row(
            children: [
              // View Profile
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pushNamed(
                        AppRoutes.doctorProfile,
                        arguments: _petContext != null
                            ? {'doctor': doc, 'pet': _petContext}
                            : doc,
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFDCE9FF),
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.person_outline,
                          size: 16,
                          color: Color(0xFF28006D),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'View Profile',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF28006D),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Book Appointment
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: doc.isVeterinary
                        ? () {
                            if (_petContext != null) {
                              Navigator.of(context).pushNamed(
                                AppRoutes.bookAppointmentType,
                                arguments: {'doctor': doc, 'pet': _petContext},
                              );
                            } else {
                              _openPetSelectorForDoctor(doc);
                            }
                          }
                        : (_petContext != null
                              ? null // Disabled for human doctor in veterinary booking mode
                              : () {
                                  Navigator.of(context).pushNamed(
                                    AppRoutes.bookAppointmentRecipient,
                                    arguments: doc,
                                  );
                                }),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (doc.isVeterinary || _petContext == null)
                          ? const Color(0xFF28006D)
                          : const Color(0xFFE0E2EC),
                      disabledBackgroundColor: const Color(0xFFE0E2EC),
                      elevation: (doc.isVeterinary || _petContext == null)
                          ? 2
                          : 0,
                      shadowColor: const Color(0xFF28006D)
                          .withValues(alpha: 0.25),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          doc.isVeterinary ? Icons.pets : Icons.calendar_month,
                          size: 16,
                          color: (doc.isVeterinary || _petContext == null)
                              ? Colors.white
                              : const Color(0xFF5F5A6A),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              doc.isVeterinary
                                  ? 'Book Pet Appointment'
                                  : 'Book Appointment',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: (doc.isVeterinary || _petContext == null)
                                    ? Colors.white
                                    : const Color(0xFF5F5A6A),
                              ),
                            ),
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
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          children: [
            const Icon(Icons.search_off, size: 48, color: Color(0xFF7A7583)),
            const SizedBox(height: 12),
            Text(
              'No Clinicians Found',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try clearing search filters or selecting another category.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
