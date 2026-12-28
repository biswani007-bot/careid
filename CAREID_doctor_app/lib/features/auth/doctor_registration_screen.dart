import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/network/api_client.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/country_code_picker.dart';
import '../../data/services/careid_api_services.dart';

class DoctorRegistrationScreen extends StatefulWidget {
  const DoctorRegistrationScreen({super.key});

  @override
  State<DoctorRegistrationScreen> createState() =>
      _DoctorRegistrationScreenState();
}

class _DoctorRegistrationScreenState extends State<DoctorRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  final _issuingBodyCtrl = TextEditingController();
  final _licenseExpiryCtrl = TextEditingController();
  final _experienceCtrl = TextEditingController();
  final _subSpecialtyCtrl = TextEditingController();
  final _deaLicenseCtrl = TextEditingController();
  final _educationCreditCtrl = TextEditingController();
  final _certificationsCtrl = TextEditingController();
  final _npdbLettersCtrl = TextEditingController();
  final _personalNpiCtrl = TextEditingController();
  final _groupNpiCtrl = TextEditingController();
  final _einNumberCtrl = TextEditingController();
  final _departmentCtrl = TextEditingController();
  final _officeNumberCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  CountryDialCode _selectedCountry = defaultCountryDialCode();

  String _gender = 'MALE';
  String? _practiceType;
  String? _primarySpecialty;
  String? _additionalSpecialty;
  String? _primaryFacilityId;
  bool _acceptedTerms = false;

  bool _loadingDropdowns = false;
  bool _submitting = false;
  File? _profilePhotoFile;
  String? _profilePhotoError;
  String? _licenseDocName;
  String? _govIdDocName;
  String? _affiliationDocName;

  @override
  void initState() {
    super.initState();
    _loadDynamicDropdowns();
  }

  List<Map<String, dynamic>> _practiceTypes = [];
  List<Map<String, dynamic>> _specialties = [];
  List<Map<String, dynamic>> _facilities = [];

  final Map<String, ({String name, Uint8List bytes})> _selectedDocs = {};
  final Map<String, String> _docUploadState = {};
  final Map<String, String> _docUploadErrors = {};
  final Map<String, String> _uploadedDocIds = {};
  String? _registeredDoctorId;
  String? _registrationUploadToken;
  bool _photoUploaded = false;
  static const MethodChannel _filePickerChannel = MethodChannel(
    'com.careid.doctor/file_picker',
  );

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _dobCtrl.dispose();
    _licenseCtrl.dispose();
    _issuingBodyCtrl.dispose();
    _licenseExpiryCtrl.dispose();
    _experienceCtrl.dispose();
    _subSpecialtyCtrl.dispose();
    _deaLicenseCtrl.dispose();
    _educationCreditCtrl.dispose();
    _certificationsCtrl.dispose();
    _npdbLettersCtrl.dispose();
    _personalNpiCtrl.dispose();
    _groupNpiCtrl.dispose();
    _einNumberCtrl.dispose();
    _departmentCtrl.dispose();
    _officeNumberCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickProfilePhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;
      final file = File(picked.path);
      final bytes = await file.length();
      if (bytes > 2 * 1024 * 1024) {
        setState(() => _profilePhotoError = 'Photo must be under 2 MB');
        return;
      }
      setState(() {
        _profilePhotoFile = file;
        _profilePhotoError = null;
      });
    } catch (e) {
      setState(() => _profilePhotoError = 'Failed to pick photo: $e');
    }
  }

  Future<void> _loadDynamicDropdowns() async {
    setState(() {
      _loadingDropdowns = true;
    });
    try {
      final client = ApiClient();
      final ptRes = await client.get<List<Map<String, dynamic>>>(
        '/doctors/clinical-practice-types',
        requiresAuth: false,
        fromJsonT: (json) => json is List
            ? json.whereType<Map<String, dynamic>>().toList()
            : [],
      );
      final spRes = await client.get<List<Map<String, dynamic>>>(
        '/doctors/specialties',
        requiresAuth: false,
        fromJsonT: (json) => json is List
            ? json.whereType<Map<String, dynamic>>().toList()
            : [],
      );
      final facRes = await client.get<List<Map<String, dynamic>>>(
        '/facilities',
        requiresAuth: false,
        fromJsonT: (json) {
          if (json is List) return json.whereType<Map<String, dynamic>>().toList();
          if (json is Map && json['data'] is List) {
            return (json['data'] as List).whereType<Map<String, dynamic>>().toList();
          }
          return [];
        },
      );
      if (!mounted) return;
      setState(() {
        _practiceTypes = ptRes.data ?? [];
        _specialties = spRes.data ?? [];
        _facilities = facRes.data ?? [];
        _loadingDropdowns = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDropdowns = false;
      });
    }
  }

  Future<void> _pickDocument(String key) async {
    try {
      final picked = await _filePickerChannel.invokeMapMethod<String, dynamic>(
        'pickCredentialDocument',
      );
      if (picked == null || !mounted) return;
      final fileName = picked['name']?.toString() ?? 'Selected file';
      final rawBytes = picked['bytes'];
      if (rawBytes is! Uint8List || rawBytes.isEmpty) {
        _showSnack('Selected file could not be read.', isError: true);
        return;
      }
      if (rawBytes.length > 10 * 1024 * 1024) {
        _showSnack('File exceeds 10 MB limit.', isError: true);
        return;
      }
      setState(() {
        _selectedDocs[key] = (name: fileName, bytes: rawBytes);
        _docUploadState[key] = 'selected';
        _docUploadErrors.remove(key);
      });
    } catch (e) {
      _showSnack('Could not pick file: $e', isError: true);
    }
  }

  Future<bool> _uploadSingleRegistrationDoc(String key) async {
    final doc = _selectedDocs[key];
    final doctorId = _registeredDoctorId;
    final token = _registrationUploadToken;
    if (doc == null || doctorId == null || token == null) return true;

    setState(() {
      _docUploadState[key] = 'uploading';
      _docUploadErrors.remove(key);
    });
    try {
      final uploaded = await DoctorService().uploadRegistrationDocument(
        doctorId: doctorId,
        registrationUploadToken: token,
        documentType: key,
        fileName: doc.name,
        bytes: doc.bytes,
      );
      if (!mounted) return true;
      setState(() {
        _docUploadState[key] = 'uploaded';
        if (uploaded.id.isNotEmpty) {
          _uploadedDocIds[key] = uploaded.id;
        }
      });
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _docUploadState[key] = 'failed';
        _docUploadErrors[key] = e.toString().replaceFirst('Exception: ', '');
      });
      return false;
    }
  }

  Future<void> _submitRegistration() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptedTerms) {
      _showSnack('Please accept Terms & Privacy Policy', isError: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      if (_registeredDoctorId == null || _registrationUploadToken == null) {
        final fullName =
            'Dr. ${_firstNameCtrl.text.trim()} ${_lastNameCtrl.text.trim()}'.trim();
        final body = <String, dynamic>{
          'fullName': fullName,
          'firstName': _firstNameCtrl.text.trim(),
          'lastName': _lastNameCtrl.text.trim(),
          'gender': _gender,
          'dateOfBirth': _dobCtrl.text.trim(),
          'registrationNumber': _licenseCtrl.text.trim(),
          'licenseNumber': _licenseCtrl.text.trim(),
          'medicalCouncil': _issuingBodyCtrl.text.trim(),
          'licenseExpiryDate': _licenseExpiryCtrl.text.trim(),
          'yearsOfExperience': int.tryParse(_experienceCtrl.text.trim()) ?? 0,
          if (_practiceType != null) 'clinicalPracticeType': _practiceType,
          if (_primarySpecialty != null) 'primarySpecialization': _primarySpecialty,
          if (_additionalSpecialty != null)
            'additionalSpecializations': [_additionalSpecialty],
          if (_subSpecialtyCtrl.text.trim().isNotEmpty)
            'subSpecialty': _subSpecialtyCtrl.text.trim(),
          'deaLicense': _deaLicenseCtrl.text.trim(),
          if (_educationCreditCtrl.text.trim().isNotEmpty)
            'educationCredit': _educationCreditCtrl.text.trim(),
          if (_certificationsCtrl.text.trim().isNotEmpty)
            'certificationsText': _certificationsCtrl.text.trim(),
          if (_npdbLettersCtrl.text.trim().isNotEmpty)
            'npdbLetters': _npdbLettersCtrl.text.trim(),
          'personalNpi': _personalNpiCtrl.text.trim(),
          if (_groupNpiCtrl.text.trim().isNotEmpty)
            'groupNpi': _groupNpiCtrl.text.trim(),
          if (_einNumberCtrl.text.trim().isNotEmpty)
            'einNumber': _einNumberCtrl.text.trim(),
          if (_primaryFacilityId != null) 'primaryFacilityId': _primaryFacilityId,
          'department': _departmentCtrl.text.trim(),
          'officeNumber': _officeNumberCtrl.text.trim(),
          'email': _emailCtrl.text.trim(),
          'phone': _selectedCountry.formatE164(_phoneCtrl.text),
        };

        final regRes = await ApiClient().post<Map<String, dynamic>>(
          '/doctors/self-register',
          body: body,
          requiresAuth: false,
          fromJsonT: (json) => Map<String, dynamic>.from(json as Map),
        );
        final regData = regRes.data ?? {};
        _registeredDoctorId = regData['id']?.toString();
        _registrationUploadToken = regData['registrationUploadToken']?.toString();
      }

      if (_profilePhotoFile != null &&
          !_photoUploaded &&
          _registeredDoctorId != null &&
          _registrationUploadToken != null) {
        try {
          final bytes = await _profilePhotoFile!.readAsBytes();
          final fileName = _profilePhotoFile!.path.split(Platform.pathSeparator).last;
          await DoctorService().uploadRegistrationPhoto(
            doctorId: _registeredDoctorId!,
            registrationUploadToken: _registrationUploadToken!,
            fileName: fileName,
            bytes: bytes,
          );
          _photoUploaded = true;
        } catch (e) {
          _showSnack('Profile registered, but photo upload failed: $e', isError: true);
        }
      }

      bool allDocsOk = true;
      for (final key in _selectedDocs.keys.toList()) {
        if (_docUploadState[key] == 'uploaded') continue;
        final ok = await _uploadSingleRegistrationDoc(key);
        if (!ok) allDocsOk = false;
      }

      if (!mounted) return;
      if (!allDocsOk) {
        _showSnack(
          'Profile created, but one or more documents failed to upload. Tap Retry or Submit again.',
          isError: true,
        );
        return;
      }

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const DoctorRegistrationSuccessScreen(),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack('Registration failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? const Color(0xFFBA1A1A) : const Color(0xFF006971),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          'Doctor Registration',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF191C1D),
        elevation: 0.5,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sectionTitle('1. Account Security & Mobile OTP'),
                TextFormField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Email Address *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    CountryCodeSelectorButton(
                      selected: _selectedCountry,
                      onSelected: (country) =>
                          setState(() => _selectedCountry = country),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(
                          labelText: 'Mobile Number *',
                          border: OutlineInputBorder(),
                        ),
                        validator: _selectedCountry.validateNationalNumber,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                _sectionTitle('2. Personal Details'),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: const Color(0xFFEDE7F6),
                      backgroundImage: _profilePhotoFile != null
                          ? FileImage(_profilePhotoFile!)
                          : null,
                      child: _profilePhotoFile == null
                          ? const Icon(Icons.person, size: 32, color: Color(0xFF28006D))
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('upload_photo_gallery_btn'),
                            onPressed: () => _pickProfilePhoto(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined, size: 18),
                            label: Text(_profilePhotoFile == null ? 'Upload Photo' : 'Replace'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('upload_photo_camera_btn'),
                            onPressed: () => _pickProfilePhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined, size: 18),
                            label: const Text('Camera'),
                          ),
                          if (_profilePhotoFile != null)
                            TextButton(
                              onPressed: () => setState(() => _profilePhotoFile = null),
                              child: const Text('Remove'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (_profilePhotoError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _profilePhotoError!,
                      style: const TextStyle(color: Color(0xFFBA1A1A), fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _firstNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'First Name *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _lastNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Last Name *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _gender,
                  decoration: const InputDecoration(
                    labelText: 'Gender *',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'MALE', child: Text('Male')),
                    DropdownMenuItem(value: 'FEMALE', child: Text('Female')),
                    DropdownMenuItem(value: 'OTHER', child: Text('Other')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _gender = v);
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('dob_field'),
                  controller: _dobCtrl,
                  readOnly: true,
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime(now.year - 30, now.month, now.day),
                      firstDate: DateTime(1920),
                      lastDate: now,
                    );
                    if (picked != null) {
                      _dobCtrl.text =
                          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Date of Birth (YYYY-MM-DD) *',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    final parsed = DateTime.tryParse(v.trim());
                    if (parsed == null) return 'Invalid date format (YYYY-MM-DD)';
                    if (parsed.isAfter(DateTime.now())) {
                      return 'Date of birth cannot be in the future';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),

                _sectionTitle('3. Professional Details'),
                TextFormField(
                  controller: _experienceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Experience in Years *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                if (_loadingDropdowns)
                  const LinearProgressIndicator()
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _practiceType,
                    decoration: const InputDecoration(
                      labelText: 'Clinical Practice Type *',
                      border: OutlineInputBorder(),
                    ),
                    items: _practiceTypes
                        .map(
                          (pt) => DropdownMenuItem<String>(
                            value: pt['code']?.toString() ?? pt['name']?.toString(),
                            child: Text(pt['name']?.toString() ?? pt['code']?.toString() ?? ''),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _practiceType = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _primarySpecialty,
                    decoration: const InputDecoration(
                      labelText: 'Primary Specialty *',
                      border: OutlineInputBorder(),
                    ),
                    items: _specialties
                        .map(
                          (sp) => DropdownMenuItem<String>(
                            value: sp['name']?.toString() ?? sp['id']?.toString(),
                            child: Text(sp['name']?.toString() ?? ''),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _primarySpecialty = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _additionalSpecialty,
                    decoration: const InputDecoration(
                      labelText: 'Additional Specialty (Optional)',
                      border: OutlineInputBorder(),
                    ),
                    items: _specialties
                        .where((sp) => (sp['name']?.toString() ?? '') != _primarySpecialty)
                        .map(
                          (sp) => DropdownMenuItem<String>(
                            value: sp['name']?.toString() ?? sp['id']?.toString(),
                            child: Text(sp['name']?.toString() ?? ''),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _additionalSpecialty = v),
                  ),
                ],
                const SizedBox(height: 10),
                TextFormField(
                  controller: _subSpecialtyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Sub-specialty (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),

                _sectionTitle('4. Hospital Assignment'),
                DropdownButtonFormField<String>(
                  initialValue: _primaryFacilityId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Primary Hospital *',
                    border: OutlineInputBorder(),
                  ),
                  items: _facilities
                      .map(
                        (f) => DropdownMenuItem<String>(
                          value: f['id']?.toString(),
                          child: Text(
                            f['name']?.toString() ?? 'Facility',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _primaryFacilityId = v),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _departmentCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Department *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _officeNumberCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Office Number *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 20),

                _sectionTitle('Professional Credentials'),
                // Row 1 (2 columns): DEA * | Personal NPI *
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _deaLicenseCtrl,
                        decoration: const InputDecoration(
                          labelText: 'DEA *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'DEA is required' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _personalNpiCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Personal NPI *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.isEmpty) return 'Personal NPI is required';
                          final digits = t.replaceAll(RegExp(r'\D'), '');
                          if (digits.length != 10 || t.replaceAll(RegExp(r'[\s-]'), '') != digits) {
                            return 'Personal NPI must be 10 digits';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Row 2 (3 columns on wide screens, readable stack on narrow screens)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final licenseField = TextFormField(
                      controller: _licenseCtrl,
                      decoration: const InputDecoration(
                        labelText: 'License *',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'License is required' : null,
                    );
                    final issuingField = TextFormField(
                      controller: _issuingBodyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Issuing Body',
                        border: OutlineInputBorder(),
                      ),
                    );
                    final expiryField = TextFormField(
                      key: const Key('license_expiry_field'),
                      controller: _licenseExpiryCtrl,
                      readOnly: true,
                      onTap: () async {
                        final now = DateTime.now();
                        final existing = DateTime.tryParse(_licenseExpiryCtrl.text.trim());
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: existing ?? DateTime(now.year + 1, now.month, now.day),
                          firstDate: DateTime(now.year - 10),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          _licenseExpiryCtrl.text =
                              '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'License Expiry Date (YYYY-MM-DD)',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Icons.calendar_today),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final parsed = DateTime.tryParse(v.trim());
                        if (parsed == null) return 'Invalid date format (YYYY-MM-DD)';
                        final today = DateTime.now();
                        final todayOnly = DateTime(today.year, today.month, today.day);
                        if (parsed.isBefore(todayOnly)) {
                          return 'License is expired';
                        }
                        return null;
                      },
                    );

                    if (constraints.maxWidth >= 580) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: licenseField),
                          const SizedBox(width: 12),
                          Expanded(child: issuingField),
                          const SizedBox(width: 12),
                          Expanded(child: expiryField),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        licenseField,
                        const SizedBox(height: 12),
                        issuingField,
                        const SizedBox(height: 12),
                        expiryField,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                // Row 3 (2 columns): Group NPI | EIN Number
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _groupNpiCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Group NPI',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.isEmpty) return null;
                          final digits = t.replaceAll(RegExp(r'\D'), '');
                          if (digits.length != 10 || t.replaceAll(RegExp(r'[\s-]'), '') != digits) {
                            return 'Group NPI must be 10 digits';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _einNumberCtrl,
                        decoration: const InputDecoration(
                          labelText: 'EIN Number',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim().replaceAll(RegExp(r'\s+'), '');
                          if (t.isEmpty) return null;
                          if (!RegExp(r'^\d{2}-?\d{7}$').hasMatch(t)) {
                            return 'EIN Number must be XX-XXXXXXX';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Row 4: Education Credit
                TextFormField(
                  controller: _educationCreditCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Education Credit',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),

                _sectionTitle('Professional Documents (Optional)'),
                _docPickerRow('Certification Upload (Optional — PDF/Image, max 10MB)', 'CERTIFICATION_UPLOAD'),
                _docPickerRow('NPDB Letters Upload (Optional — PDF/Image, max 10MB)', 'NPDB_LETTERS_UPLOAD'),
                _docPickerRow('License Upload (Optional — PDF/Image, max 10MB)', 'LICENSE_UPLOAD'),
                const SizedBox(height: 12),

                CheckboxListTile(
                  value: _acceptedTerms,
                  onChanged: (v) => setState(() => _acceptedTerms = v ?? false),
                  title: const Text(
                    'I accept the CareID Terms of Service and Privacy Policy.',
                    style: TextStyle(fontSize: 13),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _submitting ? null : _submitRegistration,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Submit Registration'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF28006D),
        ),
      ),
    );
  }

  Future<void> _removeDocument(String key) async {
    final uploadedDocId = _uploadedDocIds[key];
    final isUploaded = _docUploadState[key] == 'uploaded' && uploadedDocId != null;

    if (!isUploaded) {
      setState(() {
        _selectedDocs.remove(key);
        _docUploadState.remove(key);
        _docUploadErrors.remove(key);
      });
      return;
    }

    final doctorId = _registeredDoctorId;
    final token = _registrationUploadToken;
    if (doctorId == null || token == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Delete Document?'),
        content: const Text(
          'Are you sure you want to delete this uploaded document? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFBA1A1A)),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _docUploadState[key] = 'deleting';
      _docUploadErrors.remove(key);
    });
    try {
      await DoctorService().deleteRegistrationDocument(
        doctorId: doctorId,
        registrationUploadToken: token,
        docId: uploadedDocId,
      );
      if (!mounted) return;
      setState(() {
        _selectedDocs.remove(key);
        _docUploadState.remove(key);
        _docUploadErrors.remove(key);
        _uploadedDocIds.remove(key);
      });
      _showSnack('Document deleted successfully.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _docUploadState[key] = 'uploaded';
        _docUploadErrors[key] = e.toString().replaceFirst('Exception: ', '');
      });
      _showSnack('Failed to delete document: ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    }
  }

  Widget _docPickerRow(String label, String key) {
    final doc = _selectedDocs[key];
    final state = _docUploadState[key];
    final err = _docUploadErrors[key];
    final isBusy = state == 'uploading' || state == 'deleting';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isBusy ? null : () => _pickDocument(key),
                  icon: Icon(
                    state == 'uploaded'
                        ? Icons.check_circle_outline
                        : state == 'failed'
                        ? Icons.error_outline
                        : Icons.upload_file_rounded,
                    color: state == 'uploaded'
                        ? const Color(0xFF006971)
                        : state == 'failed'
                        ? const Color(0xFFBA1A1A)
                        : null,
                  ),
                  label: Text(
                    doc != null ? '$label: ${doc.name}' : label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (doc != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  key: Key('remove_doc_$key'),
                  tooltip: 'Remove document',
                  onPressed: isBusy ? null : () => _removeDocument(key),
                  icon: isBusy && state == 'deleting'
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.close_rounded, color: Color(0xFFBA1A1A)),
                ),
              ],
            ],
          ),
          if (state == 'uploading' || state == 'deleting')
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (state == 'uploaded')
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Uploaded (Pending Admin Verification)',
                style: TextStyle(fontSize: 12, color: Color(0xFF006971)),
              ),
            ),
          if (state == 'failed')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      err ?? 'Upload failed',
                      style: const TextStyle(fontSize: 12, color: Color(0xFFBA1A1A)),
                    ),
                  ),
                  TextButton(
                    onPressed: _registeredDoctorId != null
                        ? () => _uploadSingleRegistrationDoc(key)
                        : null,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class DoctorRegistrationSuccessScreen extends StatelessWidget {
  const DoctorRegistrationSuccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle_outline,
                  size: 72, color: Color(0xFF006971)),
              const SizedBox(height: 20),
              Text(
                'Registration Submitted Successfully',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your doctor registration has been submitted for verification. Please wait for administrator approval.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRoutes.pendingApproval,
                    (route) => false,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Check Approval Status'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () => Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRoutes.login,
                    (route) => false,
                  ),
                  child: const Text('Back to Login'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
