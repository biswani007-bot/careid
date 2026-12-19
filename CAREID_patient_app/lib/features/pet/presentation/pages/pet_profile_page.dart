import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../appointments/data/appointments_repository.dart';
import '../../../appointments/domain/models/appointment_models.dart';
import '../../../qr/data/qr_service.dart';
import '../../data/pet_service.dart';
import 'pet_document_detail_page.dart';

class PetProfilePage extends StatefulWidget {
  final Map<String, dynamic> initialPet;
  final Future<Map<String, dynamic>?> Function(String petId)? loadPetDetail;
  final Future<List<Map<String, dynamic>>> Function(String petId)? loadPetRecords;
  final Future<List<PatientAppointment>> Function(String petId)?
      loadPetAppointments;
  final Future<QrMeData?> Function(String petId)? loadPetQr;
  final Future<ApiResponse<dynamic>> Function(String petId)? deletePetOverride;
  final Future<({Uint8List bytes, String filename, String? mimeType})?> Function(
    bool fromCamera,
  )? testPhotoPicker;
  final Future<ApiResponse<Map<String, dynamic>>> Function(
    String petId,
    List<int> fileBytes,
    String filename,
    String? mimeType,
  )? uploadPetPhotoOverride;
  final Future<ApiResponse<Map<String, dynamic>>> Function(String petId)?
      deletePetPhotoOverride;
  final Future<ApiResponse<dynamic>> Function(
    String petId,
    Map<String, dynamic> fields,
  )? updatePetOverride;

  const PetProfilePage({
    super.key,
    required this.initialPet,
    this.loadPetDetail,
    this.loadPetRecords,
    this.loadPetAppointments,
    this.loadPetQr,
    this.deletePetOverride,
    this.testPhotoPicker,
    this.uploadPetPhotoOverride,
    this.deletePetPhotoOverride,
    this.updatePetOverride,
  });

  @override
  State<PetProfilePage> createState() => _PetProfilePageState();
}

class _PetProfilePageState extends State<PetProfilePage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Map<String, dynamic> _pet;
  List<Map<String, dynamic>> _clinicalRecords = const [];
  List<Map<String, dynamic>> _vaccinations = const [];
  List<Map<String, dynamic>> _uploadedRecords = const [];
  List<PatientAppointment> _appointments = const [];
  bool _isLoading = true;
  bool _isDeleting = false;
  bool _hasChanges = false;
  String? _errorMessage;

  String get _petId => (_pet['id'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _pet = Map<String, dynamic>.from(widget.initialPet);
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (_petId.isEmpty) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Pet identifier missing.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final detailFuture = widget.loadPetDetail != null
          ? widget.loadPetDetail!(_petId)
          : PetService.instance.getPetById(_petId).then(
              (res) => res.isSuccess && res.data != null ? res.data : null,
            );

      final recordsFuture = widget.loadPetRecords != null
          ? widget.loadPetRecords!(_petId)
          : PetService.instance.getPetRecords(_petId).then(
              (res) => res.isSuccess && res.data != null
                  ? res.data!
                  : <Map<String, dynamic>>[],
            );

      final appointmentsFuture = widget.loadPetAppointments != null
          ? widget.loadPetAppointments!(_petId)
          : AppointmentsRepository.instance
              .fetchAppointmentsForPet(_petId)
              .then(
                (res) => res.isSuccess && res.data != null
                    ? res.data!
                    : <PatientAppointment>[],
              );

      final results = await Future.wait([
        detailFuture.catchError((_) => null),
        recordsFuture.catchError((_) => <Map<String, dynamic>>[]),
        appointmentsFuture.catchError((_) => <PatientAppointment>[]),
      ]);

      final detail = results[0] as Map<String, dynamic>?;
      final uploaded = results[1] as List<Map<String, dynamic>>;
      final appointments = results[2] as List<PatientAppointment>;

      final mergedPet = detail != null
          ? <String, dynamic>{..._pet, ...detail}
          : _pet;

      final rawClinical = mergedPet['clinicalRecords'];
      final clinical = rawClinical is List
          ? rawClinical
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];

      final rawVax = mergedPet['vaccinations'];
      final vax = rawVax is List
          ? rawVax
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _pet = mergedPet;
        _clinicalRecords = clinical;
        _vaccinations = vax;
        _uploadedRecords = uploaded;
        _appointments = appointments;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load pet health records right now.';
      });
    }
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return 'Not specified';
    final s = raw.toString().trim();
    if (s.isEmpty) return 'Not specified';
    final dt = DateTime.tryParse(s);
    if (dt == null) return s;
    final local = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  String _formatTitleCase(dynamic raw, {String fallback = 'Not specified'}) {
    final value = (raw ?? '').toString().trim();
    if (value.isEmpty) return fallback;
    return value
        .split(RegExp(r'[\s_]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final name = (_pet['name'] ?? 'Pet').toString();
    final species = _formatTitleCase(_pet['species'], fallback: 'Pet');
    final breed = (_pet['breed'] ?? '').toString().trim();
    final gender = _formatTitleCase(_pet['gender'], fallback: 'Unspecified');
    final weight = _pet['weightKg'] ?? _pet['weight'];
    final dob = _pet['dob'] ?? _pet['dateOfBirth'];
    final age = _pet['age'];
    final microchip =
        (_pet['microchipId'] ?? _pet['microchipNumber'] ?? '').toString().trim();
    final owner = _pet['owner'];
    final ownerName = owner is Map
        ? (owner['fullName'] ?? owner['name'] ?? '').toString().trim()
        : (_pet['ownerName'] ?? '').toString().trim();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          Navigator.of(context).pop(_hasChanges);
        }
      },
      child: Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFF7ED),
              Color(0xFFF5F3FF),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(context, name),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _loadData,
                  color: const Color(0xFF28006D),
                  child: NestedScrollView(
                    headerSliverBuilder: (context, innerBoxIsScrolled) => [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          child: _buildProfileCard(
                            name: name,
                            species: species,
                            breed: breed,
                            gender: gender,
                            weight: weight,
                            dob: dob,
                            age: age,
                            microchip: microchip,
                            ownerName: ownerName,
                          ),
                        ),
                      ),
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _TabHeaderDelegate(
                          TabBar(
                            controller: _tabController,
                            labelColor: const Color(0xFF28006D),
                            unselectedLabelColor: const Color(0xFF494552),
                            indicatorColor: const Color(0xFF28006D),
                            indicatorWeight: 3,
                            labelStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                            unselectedLabelStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                            tabs: const [
                              Tab(text: 'Clinical Record'),
                              Tab(text: 'Medical Record'),
                              Tab(text: 'Vaccination'),
                            ],
                          ),
                        ),
                      ),
                    ],
                    body: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildClinicalRecordTab(),
                        _buildMedicalRecordTab(),
                        _buildVaccinationTab(),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: OutlinedButton.icon(
                    key: const Key('pet_profile_delete_button'),
                    onPressed: _isDeleting ? null : _confirmAndDeletePet,
                    icon: _isDeleting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFBA1A1A),
                            ),
                          )
                        : const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: Color(0xFFBA1A1A),
                          ),
                    label: Text(
                      _isDeleting ? 'Deleting...' : 'Delete Pet',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFBA1A1A),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFBA1A1A)),
                      backgroundColor: Colors.white.withValues(alpha: 0.9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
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

  Future<void> _confirmAndDeletePet() async {
    if (_isDeleting || _petId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Pet?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
          ),
        ),
        content: Text(
          'Are you sure you want to delete this pet profile?\n\nThis action will remove the pet from your registered companions.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: const Color(0xFF494552),
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            key: const Key('delete_pet_cancel_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF6B7280),
              ),
            ),
          ),
          ElevatedButton(
            key: const Key('delete_pet_confirm_button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Delete Pet',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);
    final res = widget.deletePetOverride != null
        ? await widget.deletePetOverride!(_petId)
        : await PetService.instance.deletePet(_petId);
    if (!mounted) return;
    setState(() => _isDeleting = false);

    if (res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pet profile removed from registered companions.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: const Color(0xFF006971),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.errorMessage ?? 'Failed to delete pet. Please try again.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildAppBar(BuildContext context, String petName) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FA),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Color(0xFF28006D),
            ),
            onPressed: () => Navigator.of(context).pop(_hasChanges),
          ),
          Expanded(
            child: Text(
              petName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF191C1D),
              ),
            ),
          ),
          IconButton(
            key: const Key('edit_pet_details_button'),
            icon: const Icon(
              Icons.edit_outlined,
              color: Color(0xFF28006D),
            ),
            onPressed: _showEditPetDialog,
            tooltip: 'Edit Pet Details',
          ),
          IconButton(
            icon: const Icon(
              Icons.refresh_rounded,
              color: Color(0xFF28006D),
            ),
            onPressed: _loadData,
            tooltip: 'Refresh pet chart',
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCard({
    required String name,
    required String species,
    required String breed,
    required String gender,
    required dynamic weight,
    required dynamic dob,
    required dynamic age,
    required String microchip,
    required String ownerName,
  }) {
    final ageLabel = age != null
        ? '$age yrs'
        : (dob != null && dob.toString().trim().isNotEmpty)
            ? _formatDate(dob)
            : 'Not specified';
    final weightLabel = weight != null ? '$weight kg' : 'Not recorded';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEAE7F2)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            offset: Offset(0, 4),
            blurRadius: 12,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3E8FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: CareIDAvatarImage(
                    avatarUrl: _pet['photoUrl']?.toString(),
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    placeholder: const Center(
                      child: Icon(
                        Icons.pets_rounded,
                        color: Color(0xFF28006D),
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF191C1D),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      breed.isNotEmpty ? '$species • $breed' : species,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F4F1),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  species,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF006971),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _infoPill(Icons.wc_rounded, 'Sex: $gender'),
              _infoPill(Icons.cake_outlined, 'Age / DOB: $ageLabel'),
              _infoPill(Icons.monitor_weight_outlined, 'Weight: $weightLabel'),
              _infoPill(
                Icons.qr_code_2_rounded,
                microchip.isNotEmpty
                    ? 'Microchip: $microchip'
                    : 'Microchip: Not recorded',
              ),
              _infoPill(
                Icons.person_outline_rounded,
                ownerName.isNotEmpty
                    ? 'Guardian: $ownerName'
                    : 'Guardian: Verified Owner',
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pushNamed(
                      AppRoutes.doctors,
                      arguments: {'petContext': _pet},
                    );
                  },
                  icon: const Icon(Icons.calendar_month_rounded, size: 18),
                  label: Text(
                    'Book Visit',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  key: const Key('pet_qr_button'),
                  onPressed: () => _showPetQrDialog(name: name, species: species, breed: breed),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: Text(
                    'Pet QR',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF28006D),
                    side: const BorderSide(color: Color(0xFF28006D)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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

  Future<void> _showPetQrDialog({
    required String name,
    required String species,
    required String breed,
  }) async {
    if (_petId.isEmpty) return;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => FutureBuilder<QrMeData?>(
        future: widget.loadPetQr != null
            ? widget.loadPetQr!(_petId)
            : QrService.instance.getPetQr(_petId).then(
                (res) => res.isSuccess ? res.data : null,
              ),
        builder: (dialogCtx, snapshot) {
          final qrData = snapshot.data;
          final payload = qrData?.effectivePayload;
          final subtitle = breed.isNotEmpty ? '$species • $breed' : species;

          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.pets_rounded,
                        size: 18,
                        color: Color(0xFF28006D),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'CareID Pet Identity',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF191C1D),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const SizedBox(
                      height: 220,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF28006D),
                        ),
                      ),
                    )
                  else if (payload == null || payload.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Text(
                        'Unable to load Pet QR right now. Please check your connection and try again.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          color: const Color(0xFF991B1B),
                        ),
                      ),
                    )
                  else ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFCBC4D4)),
                      ),
                      child: QrImageView(
                        key: const Key('pet_dialog_qr_image'),
                        data: payload,
                        version: QrVersions.auto,
                        size: 200.0,
                        backgroundColor: Colors.white,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: Color(0xFF28006D),
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: Color(0xFF28006D),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Scan with CareID Veterinary Doctor App to access $name\'s clinical profile',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF28006D),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        'Close',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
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
    );
  }

  Widget _infoPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFF28006D)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF494552),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _classifyUploadedPetDoc(Map<String, dynamic> doc) {
    Map<String, dynamic>? ocr;
    final rawNotes = doc['clinicalNotes']?.toString();
    if (rawNotes != null && rawNotes.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(rawNotes.trim());
        if (decoded is Map) {
          ocr = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    String? matchExplicitCategory(Object? raw) {
      if (raw == null) return null;
      final v = raw.toString().trim().toUpperCase();
      if (v.isEmpty || v == 'PET' || v == 'GENERAL_MEDICAL') return null;
      if (v == 'VACCINATION' || v.contains('VACCIN') || v.contains('IMMUNIZ')) {
        return 'VACCINATION';
      }
      if (v == 'CLINICAL_RECORD' || v == 'CLINICAL RECORD') {
        return 'CLINICAL_RECORD';
      }
      if (v == 'MEDICAL_RECORD' || v == 'MEDICAL RECORD') {
        return 'MEDICAL_RECORD';
      }
      return null;
    }

    // 1. Honor explicit user-selected category first (never overwritten by OCR documentType).
    for (final candidate in [
      doc['petCategory'],
      ocr?['petCategory'],
      doc['recordCategory'],
      ocr?['recordCategory'],
      doc['documentCategory'],
      ocr?['documentCategory'],
      doc['category'],
      ocr?['category'],
    ]) {
      final matched = matchExplicitCategory(candidate);
      if (matched != null) return matched;
    }

    // 2. Fallback for legacy records without explicit persisted category.
    final legacy = [
      doc['recordType'],
      doc['documentType'],
      ocr?['documentType'],
      doc['title'],
    ]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .map((e) => e.toString().toUpperCase());

    for (final v in legacy) {
      if (v.contains('VACCIN') || v.contains('IMMUNIZ')) {
        return 'VACCINATION';
      }
    }
    for (final v in legacy) {
      if (v.contains('CLINICAL_RECORD') ||
          v.contains('CLINICAL RECORD') ||
          v.contains('CONSULTATION') ||
          v.contains('ENCOUNTER') ||
          v.contains('VET_VISIT') ||
          v.contains('VET VISIT') ||
          v.contains('EXAMINATION')) {
        return 'CLINICAL_RECORD';
      }
    }
    return 'MEDICAL_RECORD';
  }

  Widget _buildClinicalRecordTab() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF28006D)),
      );
    }
    if (_errorMessage != null) return _buildMedicalTab();

    final docs = _uploadedRecords
        .where((d) => _classifyUploadedPetDoc(d) == 'CLINICAL_RECORD')
        .toList();
    if (_clinicalRecords.isEmpty && _appointments.isEmpty && docs.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _emptySectionCard(
            icon: Icons.medical_services_outlined,
            title: 'No Clinical Records Yet',
            message:
                'Veterinary consultations, encounters, and uploaded clinical records will appear here.',
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _buildSectionTitle('Clinical Encounters', _clinicalRecords.length),
        const SizedBox(height: 8),
        if (_clinicalRecords.isEmpty)
          _emptyInlineCard('No clinical encounters recorded yet.')
        else
          ..._clinicalRecords.map(_buildEncounterCard),
        if (docs.isNotEmpty) ...[
          const SizedBox(height: 20),
          _buildSectionTitle('Uploaded Clinical Records', docs.length),
          const SizedBox(height: 8),
          ...docs.map(_buildUploadedRecordCard),
        ],
        const SizedBox(height: 20),
        _buildSectionTitle('Veterinary Appointments', _appointments.length),
        const SizedBox(height: 8),
        if (_appointments.isEmpty)
          _emptyInlineCard('No veterinary appointments scheduled.')
        else
          ..._appointments.map(_buildAppointmentCard),
      ],
    );
  }

  Widget _buildMedicalRecordTab() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF28006D)),
      );
    }
    if (_errorMessage != null) return _buildMedicalTab();

    final docs = _uploadedRecords
        .where((d) => _classifyUploadedPetDoc(d) == 'MEDICAL_RECORD')
        .toList();
    if (docs.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _emptySectionCard(
            icon: Icons.description_outlined,
            title: 'No Medical Records Yet',
            message:
                'Uploaded veterinary medical reports, lab results, and prescriptions will appear here.',
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _buildSectionTitle('Uploaded Medical Records', docs.length),
        const SizedBox(height: 8),
        ...docs.map(_buildUploadedRecordCard),
      ],
    );
  }

  Widget _buildVaccinationTab() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF28006D)),
      );
    }
    if (_errorMessage != null) return _buildMedicalTab();

    final docs = _uploadedRecords
        .where((d) => _classifyUploadedPetDoc(d) == 'VACCINATION')
        .toList();
    if (_vaccinations.isEmpty && docs.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _emptySectionCard(
            icon: Icons.vaccines_outlined,
            title: 'No Vaccination Records Yet',
            message:
                'Vaccination certificates and immunization records will appear here.',
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _buildSectionTitle('Vaccinations', _vaccinations.length),
        const SizedBox(height: 8),
        if (_vaccinations.isEmpty)
          _emptyInlineCard('No vaccinations recorded yet.')
        else
          ..._vaccinations.map(_buildVaccinationCard),
        if (docs.isNotEmpty) ...[
          const SizedBox(height: 20),
          _buildSectionTitle('Vaccination Certificates', docs.length),
          const SizedBox(height: 8),
          ...docs.map(_buildUploadedRecordCard),
        ],
      ],
    );
  }

  Future<void> _showEditPetDialog() async {
    if (_petId.isEmpty) return;
    final nameCtrl = TextEditingController(text: (_pet['name'] ?? '').toString());
    final speciesCtrl = TextEditingController(text: (_pet['species'] ?? '').toString());
    final breedCtrl = TextEditingController(text: (_pet['breed'] ?? '').toString());
    final genderCtrl = TextEditingController(text: (_pet['gender'] ?? '').toString());
    final dobCtrl = TextEditingController(text: (_pet['dob'] ?? _pet['dateOfBirth'] ?? '').toString());
    final weightVal = _pet['weightKg'] ?? _pet['weight'];
    final weightCtrl = TextEditingController(text: weightVal != null ? weightVal.toString() : '');
    final chipCtrl = TextEditingController(
      text: (_pet['microchipId'] ?? _pet['microchipNumber'] ?? '').toString(),
    );
    bool saving = false;
    String? errText;
    Uint8List? selectedPhotoBytes;
    String? selectedPhotoName;
    String? selectedPhotoMime;
    bool removeExistingPhoto = false;
    final existingPhotoUrl = _pet['photoUrl']?.toString().trim();

    Future<void> pickDialogPhoto(
      bool fromCamera,
      StateSetter setDialogState,
    ) async {
      try {
        Uint8List? bytes;
        String? filename;
        String? mime;
        if (widget.testPhotoPicker != null) {
          final picked = await widget.testPhotoPicker!(fromCamera);
          if (picked == null) return;
          bytes = picked.bytes;
          filename = picked.filename;
          mime = picked.mimeType;
        } else {
          final picked = await ImagePicker().pickImage(
            source: fromCamera ? ImageSource.camera : ImageSource.gallery,
            imageQuality: 88,
            maxWidth: 1600,
          );
          if (picked == null) return;
          bytes = await picked.readAsBytes();
          filename = picked.name;
          mime = picked.mimeType;
        }

        if (bytes.length > PetService.maxPhotoBytes) {
          setDialogState(() {
            errText = 'Pet photo must be 5 MiB or smaller.';
          });
          return;
        }
        final resolvedMime = PetService.normalizePhotoMime(mime, filename);
        if (resolvedMime == null) {
          setDialogState(() {
            errText = 'Please select a JPG, PNG, or WebP image.';
          });
          return;
        }
        setDialogState(() {
          selectedPhotoBytes = bytes;
          selectedPhotoName = filename;
          selectedPhotoMime = resolvedMime;
          removeExistingPhoto = false;
          errText = null;
        });
      } catch (e) {
        setDialogState(() {
          errText = 'Unable to select image: $e';
        });
      }
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'Edit Pet Details',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF28006D),
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF3E8FF),
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(
                        child: selectedPhotoBytes != null
                            ? Image.memory(
                                selectedPhotoBytes!,
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                              )
                            : (!removeExistingPhoto &&
                                    existingPhotoUrl != null &&
                                    existingPhotoUrl.isNotEmpty)
                                ? CareIDAvatarImage(
                                    avatarUrl: existingPhotoUrl,
                                    width: 56,
                                    height: 56,
                                    fit: BoxFit.cover,
                                    placeholder: const Center(
                                      child: Icon(
                                        Icons.pets_rounded,
                                        color: Color(0xFF28006D),
                                        size: 26,
                                      ),
                                    ),
                                  )
                                : const Center(
                                    child: Icon(
                                      Icons.pets_rounded,
                                      color: Color(0xFF28006D),
                                      size: 26,
                                    ),
                                  ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('edit_pet_photo_gallery_button'),
                            onPressed: saving
                                ? null
                                : () => pickDialogPhoto(false, setDialogState),
                            icon: const Icon(Icons.photo_library_outlined, size: 16),
                            label: const Text('Gallery'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('edit_pet_photo_camera_button'),
                            onPressed: saving
                                ? null
                                : () => pickDialogPhoto(true, setDialogState),
                            icon: const Icon(Icons.camera_alt_outlined, size: 16),
                            label: const Text('Camera'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          if (selectedPhotoBytes != null ||
                              (!removeExistingPhoto &&
                                  existingPhotoUrl != null &&
                                  existingPhotoUrl.isNotEmpty))
                            TextButton(
                              key: const Key('edit_pet_photo_remove_button'),
                              onPressed: saving
                                  ? null
                                  : () => setDialogState(() {
                                        selectedPhotoBytes = null;
                                        selectedPhotoName = null;
                                        selectedPhotoMime = null;
                                        removeExistingPhoto = true;
                                      }),
                              child: const Text(
                                'Remove',
                                style: TextStyle(color: Color(0xFFBA1A1A)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Pet Name'),
                ),
                TextField(
                  controller: speciesCtrl,
                  decoration: const InputDecoration(labelText: 'Species'),
                ),
                TextField(
                  controller: breedCtrl,
                  decoration: const InputDecoration(labelText: 'Breed'),
                ),
                TextField(
                  controller: genderCtrl,
                  decoration: const InputDecoration(labelText: 'Sex (MALE / FEMALE)'),
                ),
                TextField(
                  controller: dobCtrl,
                  decoration: const InputDecoration(labelText: 'Date of Birth (YYYY-MM-DD)'),
                ),
                TextField(
                  controller: weightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Weight (kg)'),
                ),
                TextField(
                  controller: chipCtrl,
                  decoration: const InputDecoration(labelText: 'Microchip Number'),
                ),
                if (errText != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    errText!,
                    style: const TextStyle(color: Color(0xFFBA1A1A), fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final trimmedName = nameCtrl.text.trim();
                      final trimmedSpecies = speciesCtrl.text.trim();
                      if (trimmedName.isEmpty || trimmedSpecies.isEmpty) {
                        setDialogState(() {
                          errText = 'Pet name and species are required.';
                        });
                        return;
                      }
                      final rawWeight = weightCtrl.text.trim();
                      final parsedWeight = rawWeight.isEmpty ? null : double.tryParse(rawWeight);
                      if (rawWeight.isNotEmpty && (parsedWeight == null || parsedWeight <= 0)) {
                        setDialogState(() {
                          errText = 'Enter a valid weight in kg.';
                        });
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        errText = null;
                      });
                      final res = widget.updatePetOverride != null
                          ? await widget.updatePetOverride!(_petId, {
                              'name': trimmedName,
                              'species': trimmedSpecies,
                              'breed': breedCtrl.text.trim(),
                              'gender': genderCtrl.text.trim().isNotEmpty
                                  ? genderCtrl.text.trim()
                                  : null,
                              'dob': dobCtrl.text.trim(),
                              'weight': parsedWeight,
                              'microchipId': chipCtrl.text.trim(),
                            })
                          : await PetService.instance.updatePet(
                              petId: _petId,
                              name: trimmedName,
                              species: trimmedSpecies,
                              breed: breedCtrl.text.trim(),
                              gender: genderCtrl.text.trim().isNotEmpty
                                  ? genderCtrl.text.trim()
                                  : null,
                              dob: dobCtrl.text.trim(),
                              weight: parsedWeight,
                              microchipId: chipCtrl.text.trim(),
                            );
                      if (!mounted) return;
                      if (res.isSuccess) {
                        String? photoErr;
                        if (selectedPhotoBytes != null) {
                          final photoRes = widget.uploadPetPhotoOverride != null
                              ? await widget.uploadPetPhotoOverride!(
                                  _petId,
                                  selectedPhotoBytes!,
                                  selectedPhotoName ?? 'pet_photo.jpg',
                                  selectedPhotoMime,
                                )
                              : await PetService.instance.uploadPetPhoto(
                                  _petId,
                                  fileBytes: selectedPhotoBytes!,
                                  filename: selectedPhotoName ?? 'pet_photo.jpg',
                                  mimeType: selectedPhotoMime,
                                );
                          if (!photoRes.isSuccess) {
                            photoErr = photoRes.errorMessage ??
                                'Pet photo update failed.';
                          } else if (photoRes.data?['photoUrl'] != null) {
                            _pet['photoUrl'] = photoRes.data!['photoUrl'];
                          }
                        } else if (removeExistingPhoto &&
                            existingPhotoUrl != null &&
                            existingPhotoUrl.isNotEmpty) {
                          final delRes = widget.deletePetPhotoOverride != null
                              ? await widget.deletePetPhotoOverride!(_petId)
                              : await PetService.instance.deletePetPhoto(_petId);
                          if (!delRes.isSuccess) {
                            photoErr = delRes.errorMessage ??
                                'Pet photo removal failed.';
                          } else {
                            _pet['photoUrl'] = null;
                          }
                        }
                        if (!mounted) return;
                        _hasChanges = true;
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              photoErr == null
                                  ? 'Pet details updated.'
                                  : 'Pet details updated, but $photoErr',
                            ),
                            backgroundColor: photoErr == null
                                ? const Color(0xFF006971)
                                : const Color(0xFFB45309),
                          ),
                        );
                        await _loadData();
                      } else {
                        setDialogState(() {
                          saving = false;
                          errText = res.errorMessage ?? 'Failed to update pet details.';
                        });
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMedicalTab() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF28006D)),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: Color(0xFFBA1A1A),
              ),
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _loadData,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final hasAnyData = _clinicalRecords.isNotEmpty ||
        _vaccinations.isNotEmpty ||
        _uploadedRecords.isNotEmpty ||
        _appointments.isNotEmpty;

    if (!hasAnyData) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _emptySectionCard(
            icon: Icons.medical_services_outlined,
            title: 'No Medical Records Yet',
            message:
                'Veterinary encounters, vaccinations, and uploaded pet records will appear here after your vet documents a visit.',
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _buildSectionTitle(
          'Clinical Encounters',
          _clinicalRecords.length,
        ),
        const SizedBox(height: 8),
        if (_clinicalRecords.isEmpty)
          _emptyInlineCard('No clinical encounters recorded yet.')
        else
          ..._clinicalRecords.map(_buildEncounterCard),
        const SizedBox(height: 20),
        _buildSectionTitle('Vaccinations', _vaccinations.length),
        const SizedBox(height: 8),
        if (_vaccinations.isEmpty)
          _emptyInlineCard('No vaccinations recorded yet.')
        else
          ..._vaccinations.map(_buildVaccinationCard),
        const SizedBox(height: 20),
        _buildSectionTitle('Veterinary Appointments', _appointments.length),
        const SizedBox(height: 8),
        if (_appointments.isEmpty)
          _emptyInlineCard('No veterinary appointments scheduled.')
        else
          ..._appointments.map(_buildAppointmentCard),
        if (_uploadedRecords.isNotEmpty) ...[
          const SizedBox(height: 20),
          _buildSectionTitle('Uploaded Documents', _uploadedRecords.length),
          const SizedBox(height: 8),
          ..._uploadedRecords.map(_buildUploadedRecordCard),
        ],
      ],
    );
  }

  Widget _buildSectionTitle(String title, int count) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF191C1D),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF3E8FF),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Text(
            '$count',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF28006D),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEncounterCard(Map<String, dynamic> rec) {
    final diagnosis = (rec['diagnosis'] ?? 'Veterinary Encounter').toString();
    final treatment = (rec['treatmentPlan'] ?? '').toString().trim();
    final notes = (rec['notes'] ?? '').toString().trim();
    final clinician = (rec['clinicianName'] ??
            rec['doctorName'] ??
            rec['vetName'] ??
            'Veterinarian')
        .toString()
        .trim();
    final visitDate = _formatDate(rec['visitDate'] ?? rec['createdAt']);
    final vitals = <String>[
      if (rec['weightKg'] != null) 'Weight: ${rec['weightKg']} kg',
      if (rec['temperatureC'] != null) 'Temp: ${rec['temperatureC']} °C',
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.medical_services_outlined,
                size: 18,
                color: Color(0xFF28006D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  diagnosis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF191C1D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$visitDate • $clinician',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF006971),
            ),
          ),
          if (treatment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Treatment: $treatment',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: const Color(0xFF494552),
              ),
            ),
          ],
          if (vitals.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              vitals.join(' • '),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              notes,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF7A7583),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVaccinationCard(Map<String, dynamic> vax) {
    final vaccine = (vax['vaccineName'] ?? 'Vaccination').toString();
    final administered = _formatDate(vax['administeredDate']);
    final rawDue = vax['nextDueDate'] ?? vax['dueDate'];
    final nextDue = (rawDue != null && rawDue.toString().trim().isNotEmpty)
        ? _formatDate(rawDue)
        : 'Not scheduled';
    final dose = vax['dose']?.toString().trim();
    final source = vax['source']?.toString().trim().toUpperCase();
    final status = source == 'DOCTOR_RECORDED'
        ? 'Doctor'
        : (source == 'OWNER_REPORTED'
            ? 'Owner'
            : (vax['status'] ?? 'Recorded').toString());

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFE6F4F1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.vaccines_outlined,
              size: 20,
              color: Color(0xFF006971),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vaccine,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF191C1D),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Given: $administered${(dose != null && dose.isNotEmpty) ? ' • $dose' : ''} • Due: $nextDue',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF3E8FF),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Text(
              status,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF28006D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppointmentCard(PatientAppointment apt) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.event_available_rounded,
            size: 22,
            color: Color(0xFF28006D),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  apt.doctor.name,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF191C1D),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatDate(apt.appointmentDateStr ?? apt.appointmentDate.toIso8601String())} • ${apt.timeSlot}${apt.appointmentNumber != null ? ' • ${apt.appointmentNumber}' : ''}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFE6F4F1),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Text(
              apt.status.name.toUpperCase(),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF006971),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadedRecordCard(Map<String, dynamic> doc) {
    final title = (doc['title'] ?? doc['fileName'] ?? 'Pet Record').toString();
    final category =
        (doc['recordType'] ?? doc['category'] ?? 'Document').toString();
    final date = _formatDate(doc['recordDate'] ?? doc['createdAt']);
    final petName = (_pet['name'] ?? 'Pet').toString();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PetDocumentDetailPage(
                petName: petName,
                document: doc,
              ),
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFEAE7F2)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.description_outlined,
                size: 20,
                color: Color(0xFF006971),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF191C1D),
                      ),
                    ),
                    Text(
                      '$category • $date',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF494552),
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
      ),
    );
  }

  Widget _emptyInlineCard(String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Text(
        message,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          color: const Color(0xFF7A7583),
        ),
      ),
    );
  }

  Widget _buildUnsupportedTab({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _emptySectionCard(
          icon: icon,
          title: title,
          message: message,
        ),
      ],
    );
  }

  Widget _emptySectionCard({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFFF3E8FF),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 28, color: const Color(0xFF28006D)),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              height: 1.45,
              color: const Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabHeaderDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;

  _TabHeaderDelegate(this._tabBar);

  @override
  double get minExtent => _tabBar.preferredSize.height;

  @override
  double get maxExtent => _tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: const Color(0xFFF8F9FA),
      child: _tabBar,
    );
  }

  @override
  bool shouldRebuild(_TabHeaderDelegate oldDelegate) => false;
}
