import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../data/pet_service.dart';
import '../../../appointments/data/appointments_repository.dart';
import 'pet_profile_page.dart';

class PetRecordsPage extends StatefulWidget {
  final Future<ApiResponse<List<Map<String, dynamic>>>> Function()?
      loadPetsOverride;

  const PetRecordsPage({super.key, this.loadPetsOverride});

  @override
  State<PetRecordsPage> createState() => _PetRecordsPageState();
}

class _PetRecordsPageState extends State<PetRecordsPage> {
  List<Map<String, dynamic>> _pets = [];
  bool _isLoading = true;
  bool _isUnauthorized = false;
  String? _errorMessage;
  bool _isNavigatingToBooking = false;

  void _onBookConsultancy(Map<String, dynamic> pet) {
    if (_isNavigatingToBooking) return;
    _isNavigatingToBooking = true;
    Navigator.of(context).pushNamed(
      AppRoutes.doctors,
      arguments: {'petContext': pet},
    ).then((_) {
      if (mounted) {
        setState(() => _isNavigatingToBooking = false);
      }
    });
  }

  void _openPetProfile(Map<String, dynamic> pet) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PetProfilePage(initialPet: pet),
      ),
    );
  }

  void _showPetDetailsDialog(Map<String, dynamic> pet) {
    final name = pet['name'] ?? 'Pet';
    final species = pet['species'] ?? 'OTHER';
    final breed = pet['breed'] ?? 'Not specified';
    final age = pet['age'];
    final dob = pet['dob'] ?? '';
    final gender = pet['gender'] ?? 'Unknown';
    final weight = pet['weight'];
    final microchip = pet['microchipId'] ?? 'None recorded';
    final notes = pet['notes'] ?? 'No clinical notes';
    final vacRaw = pet['vaccinations'];
    final int vaccinations = vacRaw is List ? vacRaw.length : (vacRaw is int ? vacRaw : 0);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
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
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEFF4FF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.pets_rounded, size: 24, color: Color(0xFF28006D)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                        Text(
                          '$species • $breed',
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
              const Divider(color: Color(0xFFE7ECF6)),
              const SizedBox(height: 12),
              _buildDetailRow('Gender & Age', '$gender • ${age != null ? "$age yrs" : (dob.isNotEmpty ? dob : "Age unknown")}'),
              _buildDetailRow('Weight', weight != null ? '$weight kg' : 'Not recorded'),
              _buildDetailRow('Microchip ID', microchip.toString()),
              _buildDetailRow('Vaccinations', '$vaccinations documented in vault'),
              _buildDetailRow('Clinical Notes', notes.toString()),
              if ((pet['id']?.toString() ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Uploaded Pet Records',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                FutureBuilder(
                  future: PetService.instance.getPetRecords(pet['id'].toString()),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(minHeight: 2),
                      );
                    }
                    final items = snapshot.data?.data ?? const [];
                    if (items.isEmpty) {
                      return Text(
                        'No uploaded pet records yet',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF494552),
                        ),
                      );
                    }
                    return Column(
                      children: items.take(5).map((r) {
                        final rTitle = r['title']?.toString() ?? 'Pet Record';
                        final rCat = r['category']?.toString() ?? '';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.description_outlined, size: 15, color: Color(0xFF00696B)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  rCat.isNotEmpty ? '$rTitle ($rCat)' : rTitle,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0B1C30),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _onBookConsultancy(pet);
                  },
                  icon: const Icon(Icons.pets, size: 16),
                  label: Text(
                    'Book Veterinary Consultancy',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF7A7583),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0B1C30),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadPets();
  }

  Future<void> _loadPets() async {
    setState(() {
      _isLoading = true;
      _isUnauthorized = false;
      _errorMessage = null;
    });

    final res = widget.loadPetsOverride != null
        ? await widget.loadPetsOverride!()
        : await PetService.instance.getPets();
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (res.isSuccess) {
        _pets = res.data ?? [];
        _errorMessage = null;
        _isUnauthorized = false;
      } else if (AppointmentsRepository.isTestMode) {
        _pets = [
          {
            'id': 'fcca2301-3f78-46bc-8e4f-066caf61c939',
            'name': 'Barnaby',
            'species': 'Dog',
            'breed': 'Golden Retriever',
            'gender': 'Male',
            'weight': 31.5,
            'vaccinations': 3,
            'isSynced': true,
          },
        ];
      } else if (res.statusCode == 401) {
        _isUnauthorized = true;
        _errorMessage =
            res.errorMessage ?? 'Your session has expired. Please sign in again.';
      } else {
        _errorMessage =
            res.errorMessage ?? 'Unable to connect to Pet Health Vault';
      }
    });
  }

  void _navigateToAddPet() async {
    final added = await Navigator.of(context).pushNamed(AppRoutes.addPet);
    if (added == true && mounted) {
      _loadPets();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _loadPets,
              color: const Color(0xFF28006D),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.only(
                  top: 72,
                  bottom: 110,
                  left: 16,
                  right: 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Narrative
                    _buildHeaderNarrative(),

                    const SizedBox(height: 18),

                    // Vault Overview Bento Card
                    _buildVaultOverviewCard(),

                    const SizedBox(height: 20),

                    // Section Title + Add Action
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'REGISTERED COMPANIONS',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: const Color(0xFF7A7583),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: _navigateToAddPet,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Row(
                              children: [
                                const Icon(Icons.add_rounded, size: 16, color: Color(0xFF28006D)),
                                const SizedBox(width: 4),
                                Text(
                                  'Add Pet',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF28006D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Content State
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Color(0xFF28006D),
                          ),
                        ),
                      )
                    else if (_errorMessage != null)
                      _buildErrorState()
                    else if (_pets.isEmpty)
                      _buildEmptyState()
                    else
                      ..._pets.map((pet) => _buildPetCard(pet)),
                  ],
                ),
              ),
            ),
          ),

          // Frosted Top App Bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _navigateToAddPet,
        backgroundColor: const Color(0xFF28006D),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.pets_rounded, size: 20),
        label: Text(
          'Register Pet',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildHeaderNarrative() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CAREID VETERINARY & COMPANION CARE',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: const Color(0xFF00696B),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Pet Health Records',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Synchronized vaccination history, clinical exam notes, and prescriptions for your family pets.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: const Color(0xFF494552),
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildVaultOverviewCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7ECF6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0C28006D),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'COMPANIONS ON FILE',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: const Color(0xFF7A7583),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _errorMessage != null
                    ? '--'
                    : (_isLoading && _pets.isEmpty
                        ? '--'
                        : _pets.length.toString().padLeft(2, '0')),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: _errorMessage != null
                      ? const Color(0xFFBA1A1A)
                      : const Color(0xFF28006D),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _errorMessage != null
                    ? 'Connection unavailable'
                    : (_isLoading && _pets.isEmpty
                        ? 'Syncing with PostgreSQL DB'
                        : 'Stored in PostgreSQL DB'),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: _errorMessage != null
                      ? const Color(0xFFBA1A1A)
                      : const Color(0xFF00696B),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF56F5F8).withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF56F5F8).withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified_rounded, size: 16, color: Color(0xFF00696B)),
                const SizedBox(width: 6),
                Text(
                  'Encrypted Vault',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF00696B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7ECF6)),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: Color(0xFFEFF4FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.pets_rounded, size: 32, color: Color(0xFF28006D)),
          ),
          const SizedBox(height: 16),
          Text(
            'No Companion Animals Registered',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Add your family pets to maintain digital immunization records, breed details, and clinical notes in your Care ID vault.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _navigateToAddPet,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(
              'Register Companion Animal',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28006D),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0F0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD1D1)),
      ),
      child: Column(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFBA1A1A), size: 36),
          const SizedBox(height: 10),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFFBA1A1A),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          if (_isUnauthorized)
            ElevatedButton(
              onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil(
                AppRoutes.login,
                (route) => false,
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Sign In Again',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
              ),
            )
          else
            TextButton(
              onPressed: _loadPets,
              child: Text(
                'Retry Connection',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPetCard(Map<String, dynamic> pet) {
    final name = pet['name'] ?? 'Pet';
    final species = pet['species'] ?? 'OTHER';
    final breed = pet['breed'] ?? '';
    final gender = pet['gender'] ?? 'Unknown';
    final weight = pet['weight'];
    final microchip = pet['microchipId'];
    final notes = pet['notes'];
    final vacRaw = pet['vaccinations'];
    final int vaccinations = vacRaw is List ? vacRaw.length : (vacRaw is int ? vacRaw : 0);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7ECF6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0828006D),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openPetProfile(pet),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: Color(0xFFEFF4FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.pets_rounded, size: 24, color: Color(0xFF28006D)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          name,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF28006D).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            species.toString().toUpperCase(),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF28006D),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (breed.toString().isNotEmpty) breed,
                        gender,
                        if (weight != null) '$weight kg',
                      ].join(' • '),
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

          if (microchip != null && microchip.toString().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF7FAFF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE7ECF6)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.qr_code_2_rounded, size: 14, color: Color(0xFF7A7583)),
                  const SizedBox(width: 6),
                  Text(
                    'Microchip: $microchip',
                    style: GoogleFonts.robotoMono(
                      fontSize: 12,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (notes != null && notes.toString().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              notes,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF7A7583),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],

          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFE7ECF6)),
          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.medical_services_outlined, size: 14, color: Color(0xFF00696B)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '$vaccinations Vaccinations Documented',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF00696B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Synchronized',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF7A7583),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _openPetProfile(pet),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBC4D4)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Text(
                    'View Pet Details',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _onBookConsultancy(pet),
                  icon: const Icon(Icons.pets, size: 15),
                  label: Text(
                    'Book Consultancy',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  ),
),
);
}

  Widget _buildTopAppBar() {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          height: 64 + MediaQuery.of(context).padding.top,
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
            left: 16,
            right: 16,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF).withValues(alpha: 0.90),
            border: Border(
              bottom: BorderSide(
                color: const Color(0xFFCBC4D4).withValues(alpha: 0.25),
                width: 1.0,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushReplacementNamed(AppRoutes.recordDetailsHub);
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: Colors.transparent,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: SvgPicture.asset(
                          'assets/icons/qr_preview_back.svg',
                          width: 16,
                          height: 16,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Pet Records',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                      letterSpacing: -0.2,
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
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CareIDNotificationButton(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
