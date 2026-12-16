import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/care_id_notification_button.dart';
import '../../data/pet_service.dart';

class AddPetPage extends StatefulWidget {
  const AddPetPage({super.key});

  @override
  State<AddPetPage> createState() => _AddPetPageState();
}

class _AddPetPageState extends State<AddPetPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _breedController = TextEditingController();
  final _weightController = TextEditingController();
  final _notesController = TextEditingController();

  List<Map<String, dynamic>> _speciesOptions = [];
  String? _selectedSpecies;
  String _selectedGender = 'MALE';
  bool _isLoadingSpecies = true;
  bool _isSubmitting = false;

  final List<Map<String, String>> _genderOptions = [
    {'value': 'MALE', 'label': 'Male'},
    {'value': 'FEMALE', 'label': 'Female'},
    {'value': 'NEUTERED_MALE', 'label': 'Neutered Male'},
    {'value': 'SPAYED_FEMALE', 'label': 'Spayed Female'},
  ];

  @override
  void initState() {
    super.initState();
    _loadSpecies();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _breedController.dispose();
    _weightController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadSpecies() async {
    setState(() => _isLoadingSpecies = true);
    final res = await PetService.instance.getActiveSpecies();
    if (mounted) {
      setState(() {
        _isLoadingSpecies = false;
        if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
          _speciesOptions = res.data!;
        } else {
          // Fallback defaults if offline
          _speciesOptions = [
            {'name': 'DOG', 'label': 'Canine (Dog)'},
            {'name': 'CAT', 'label': 'Feline (Cat)'},
            {'name': 'BIRD', 'label': 'Avian (Bird)'},
            {'name': 'RABBIT', 'label': 'Rabbit'},
            {'name': 'REPTILE', 'label': 'Reptile'},
            {'name': 'OTHER', 'label': 'Other Companion'},
          ];
        }
      });
    }
  }

  Future<void> _submitPet() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedSpecies == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please select a companion species.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    double? weight;
    if (_weightController.text.trim().isNotEmpty) {
      weight = double.tryParse(_weightController.text.trim());
    }

    final res = await PetService.instance.createPet(
      name: _nameController.text.trim(),
      species: _selectedSpecies!,
      breed: _breedController.text.trim(),
      gender: _selectedGender,
      weight: weight,
      notes: _notesController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Text(
                'Companion animal registered successfully!',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF00696B),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.errorMessage ?? 'Failed to register companion animal',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(
                top: 72,
                bottom: 32,
                left: 16,
                right: 16,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Intro Narrative
                    Text(
                      'COMPANION REGISTRATION',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Register Pet in Vault',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF28006D),
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Store clinical profiles, species classification, and health milestones securely in your encrypted Care ID Pet Vault.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF494552),
                        height: 1.45,
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Card container
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE7ECF6)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0C28006D),
                            blurRadius: 16,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Pet Name Field
                          _buildFieldLabel('Pet Name *'),
                          TextFormField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter your pet’s name' : null,
                            decoration: _inputDecoration(
                              hintText: 'e.g. Luna, Milo, Bella',
                              prefixIcon: Icons.pets_rounded,
                            ),
                          ),

                          const SizedBox(height: 18),

                          // Species Dropdown
                          _buildFieldLabel('Companion Species *'),
                          _isLoadingSpecies
                              ? Container(
                                  height: 52,
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF7FAFF),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFCBC4D4)),
                                  ),
                                  child: Row(
                                    children: [
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        'Loading live species from CareID registry...',
                                        style: GoogleFonts.plusJakartaSans(fontSize: 13, color: const Color(0xFF7A7583)),
                                      ),
                                    ],
                                  ),
                                )
                              : DropdownButtonFormField<String>(
                                  value: _selectedSpecies,
                                  hint: Text(
                                    'Select Pet Type',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 14,
                                      color: const Color(0xFF7A7583),
                                    ),
                                  ),
                                  validator: (val) =>
                                      (val == null || val.trim().isEmpty)
                                          ? 'Please select a pet type'
                                          : null,
                                  items: _speciesOptions.map((s) {
                                    return DropdownMenuItem<String>(
                                      value: s['name'] as String,
                                      child: Text(
                                        s['label'] as String? ?? s['name'] as String,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF0B1C30),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    setState(() => _selectedSpecies = val);
                                  },
                                  decoration: _inputDecoration(
                                    hintText: 'Select Pet Type',
                                    prefixIcon: Icons.category_rounded,
                                  ),
                                ),

                          const SizedBox(height: 18),

                          // Breed Field
                          _buildFieldLabel('Breed / Variety'),
                          TextFormField(
                            controller: _breedController,
                            textCapitalization: TextCapitalization.words,
                            decoration: _inputDecoration(
                              hintText: 'e.g. Golden Retriever, Persian Cat',
                              prefixIcon: Icons.badge_outlined,
                            ),
                          ),

                          const SizedBox(height: 18),

                          // Gender & Weight Row
                          Row(
                            children: [
                              // Gender Dropdown
                              Expanded(
                                flex: 1,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildFieldLabel('Gender'),
                                    DropdownButtonFormField<String>(
                                      initialValue: _selectedGender,
                                      isExpanded: true,
                                      items: _genderOptions.map((g) {
                                        return DropdownMenuItem<String>(
                                          value: g['value'],
                                          child: Text(
                                            g['label']!,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: const Color(0xFF0B1C30),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() => _selectedGender = val);
                                        }
                                      },
                                      decoration: _inputDecoration(
                                        hintText: 'Gender',
                                        prefixIcon: Icons.male_rounded,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(width: 12),

                              // Weight Field
                              Expanded(
                                flex: 1,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildFieldLabel('Weight (kg)'),
                                    TextFormField(
                                      controller: _weightController,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                                      ],
                                      decoration: _inputDecoration(
                                        hintText: 'e.g. 14.5',
                                        prefixIcon: Icons.monitor_weight_outlined,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // Clinical Notes Field
                          _buildFieldLabel('Clinical & Dietary Notes (Optional)'),
                          TextFormField(
                            controller: _notesController,
                            maxLines: 3,
                            decoration: _inputDecoration(
                              hintText: 'Allergies, chronic conditions, behavioral notes...',
                              prefixIcon: Icons.notes_rounded,
                            ),
                          ),

                          const SizedBox(height: 28),

                          // Submit Button
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: _isSubmitting ? null : _submitPet,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF28006D),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.check_rounded, size: 20),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Save Companion Animal',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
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
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF28006D),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hintText,
    required IconData prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.plusJakartaSans(
        fontSize: 13,
        color: const Color(0xFF7A7583),
      ),
      filled: true,
      isDense: true,
      fillColor: const Color(0xFFF7FAFF),
      prefixIcon: Icon(prefixIcon, size: 19, color: const Color(0xFF00696B)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBC4D4)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE7ECF6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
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
                    onTap: () => Navigator.of(context).pop(),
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
                    'Add Companion',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                      letterSpacing: -0.2,
                    ),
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
