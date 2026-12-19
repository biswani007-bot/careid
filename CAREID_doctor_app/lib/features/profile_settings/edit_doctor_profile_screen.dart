import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/widgets/doctor_avatar_widget.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../core/services/session_service.dart';
import '../../data/models/api_models.dart';
import '../../data/services/careid_api_services.dart';

/// Screen for editing permitted Doctor Professional Information fields
/// (Specialty, Years of Experience, Standard Consultation Fee, Languages, Bio).
/// Synchronized with PostgreSQL via PUT /api/v1/doctors/:id and
/// /api/v1/doctors/me/consultation-services.
class EditDoctorProfileScreen extends StatefulWidget {
  final DoctorProfile profile;
  final String? initialConsultationFee;
  final String? initialCurrency;
  final String? standardServiceId;

  const EditDoctorProfileScreen({
    super.key,
    required this.profile,
    this.initialConsultationFee,
    this.initialCurrency,
    this.standardServiceId,
  });

  @override
  State<EditDoctorProfileScreen> createState() =>
      _EditDoctorProfileScreenState();
}

class _EditDoctorProfileScreenState extends State<EditDoctorProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _specialtyCtrl;
  late final TextEditingController _experienceCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _languagesCtrl;
  late final TextEditingController _bioCtrl;
  late String _currency;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;
  bool _photoUpdated = false;
  String? _photoUrl;
  String? _authToken;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _photoUrl = PatientAvatarHelper.resolvePhotoUrl(widget.profile.profilePhotoUrl);
    SessionService().getAccessToken().then((t) {
      if (mounted) setState(() => _authToken = t);
    });
    _specialtyCtrl = TextEditingController(
      text: widget.profile.primarySpecialization,
    );
    _experienceCtrl = TextEditingController(
      text: widget.profile.yearsOfExperience != null
          ? widget.profile.yearsOfExperience.toString()
          : '',
    );
    _feeCtrl = TextEditingController(
      text: widget.initialConsultationFee ?? '',
    );
    _languagesCtrl = TextEditingController(
      text: widget.profile.languagesSpoken.join(', '),
    );
    _bioCtrl = TextEditingController(
      text: widget.profile.professionalSummary ??
          widget.profile.biography ??
          '',
    );
    _currency = (widget.initialCurrency?.isNotEmpty == true)
        ? widget.initialCurrency!
        : 'USD';
  }

  @override
  void dispose() {
    _specialtyCtrl.dispose();
    _experienceCtrl.dispose();
    _feeCtrl.dispose();
    _languagesCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        if (!mounted) return;
        setState(() => _errorMessage = 'Profile photo must be 2 MB or smaller.');
        return;
      }
      DoctorService.detectAllowedImageFormat(bytes, picked.name);
      setState(() {
        _isUploadingPhoto = true;
        _errorMessage = null;
      });
      final updated = await DoctorService().uploadDoctorPhoto(
        doctorId: widget.profile.id,
        fileName: picked.name,
        bytes: bytes,
      );
      DoctorAvatarWidget.invalidateCache(newPhotoUrl: updated.profilePhotoUrl);
      if (!mounted) return;
      setState(() {
        _isUploadingPhoto = false;
        _photoUpdated = true;
        _photoUrl = PatientAvatarHelper.resolvePhotoUrl(updated.profilePhotoUrl);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo updated'),
          backgroundColor: Color(0xFF006971),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploadingPhoto = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final specialty = _specialtyCtrl.text.trim();
      final yearsRaw = _experienceCtrl.text.trim();
      final years = yearsRaw.isNotEmpty ? int.parse(yearsRaw) : null;
      final languages = _languagesCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final bio = _bioCtrl.text.trim();

      await DoctorService().updateDoctorProfile(
        widget.profile.id,
        primarySpecialization: specialty,
        yearsOfExperience: years,
        languagesSpoken: languages,
        professionalSummary: bio,
        biography: bio,
      );

      final feeRaw = _feeCtrl.text.trim();
      if (feeRaw.isNotEmpty) {
        final feeVal = double.parse(feeRaw);
        await DoctorService().upsertStandardConsultationFee(
          existingServiceId: widget.standardServiceId,
          fee: feeVal,
          currency: _currency,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Professional information updated'),
          backgroundColor: Color(0xFF006971),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF7ED),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF3F4F5),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Color(0xFF191C1D), size: 20),
          onPressed: _isSaving ? null : () => Navigator.pop(context, _photoUpdated),
        ),
        title: const Text(
          'Edit Professional Profile',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Color(0xFF191C1D),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Column(
                    children: [
                      PatientAvatarHelper.buildAvatar(
                        name: widget.profile.fullName,
                        photoUrl: _photoUrl,
                        authToken: _authToken,
                        radius: 44,
                        backgroundColor: const Color(0xFFE8DDFF),
                        textColor: const Color(0xFF28006D),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _isUploadingPhoto ? null : _pickAndUploadPhoto,
                        icon: _isUploadingPhoto
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.camera_alt_outlined, size: 18),
                        label: Text(
                          _isUploadingPhoto ? 'Uploading...' : 'Change Profile Photo',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFEF4444)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 13,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _buildFieldLabel('Specialty *'),
                const SizedBox(height: 6),
                TextFormField(
                  key: const Key('edit_profile_specialty_field'),
                  controller: _specialtyCtrl,
                  decoration: _inputDecoration('e.g. Cardiology'),
                  validator: (v) {
                    if (v == null || v.trim().length < 2) {
                      return 'Please enter a valid specialty';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                _buildFieldLabel('Years of Experience'),
                const SizedBox(height: 6),
                TextFormField(
                  key: const Key('edit_profile_experience_field'),
                  controller: _experienceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _inputDecoration('e.g. 12'),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final n = int.tryParse(v.trim());
                    if (n == null || n < 0 || n > 80) {
                      return 'Enter a whole number between 0 and 80';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                _buildFieldLabel('Consultation Fee (Standard)'),
                const SizedBox(height: 6),
                Row(
                  children: [
                    SizedBox(
                      width: 112,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _currency,
                        decoration: _inputDecoration(''),
                        items: const [
                          DropdownMenuItem(value: 'USD', child: Text('USD')),
                          DropdownMenuItem(value: 'INR', child: Text('INR')),
                          DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                          DropdownMenuItem(value: 'GBP', child: Text('GBP')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _currency = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        key: const Key('edit_profile_fee_field'),
                        controller: _feeCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: _inputDecoration('e.g. 150'),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          final d = double.tryParse(v.trim());
                          if (d == null || d < 0) {
                            return 'Enter a valid non-negative fee';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildFieldLabel('Languages Spoken (comma-separated)'),
                const SizedBox(height: 6),
                TextFormField(
                  key: const Key('edit_profile_languages_field'),
                  controller: _languagesCtrl,
                  decoration: _inputDecoration('e.g. English, Spanish'),
                ),
                const SizedBox(height: 16),
                _buildFieldLabel('Bio'),
                const SizedBox(height: 6),
                TextFormField(
                  key: const Key('edit_profile_bio_field'),
                  controller: _bioCtrl,
                  maxLines: 5,
                  maxLength: 2000,
                  decoration: _inputDecoration(
                    'Enter your clinical summary and professional background',
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  key: const Key('edit_profile_save_button'),
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9999),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Save Changes',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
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

  Widget _buildFieldLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: 'Plus Jakarta Sans',
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Color(0xFF494552),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBC4D4)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBC4D4)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
      ),
    );
  }
}
