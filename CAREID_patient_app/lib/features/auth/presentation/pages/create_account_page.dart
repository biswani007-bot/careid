import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_brand_logo.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/utils/country_code_helper.dart';
import '../../data/auth_service.dart';

/// Page 3: Create Account Screen
/// Figma Frame: `CareID-Create Account` (node-id `20:30644`)
/// Dimensions: 390 x 911
class CreateAccountPage extends StatefulWidget {
  const CreateAccountPage({super.key});

  @override
  State<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends State<CreateAccountPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _dobController = TextEditingController();
  final TextEditingController _addressLineController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _stateController = TextEditingController();
  final TextEditingController _postalCodeController = TextEditingController();
  final TextEditingController _countryController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  static const List<Map<String, String>> _genderOptions = [
    {'label': 'Male', 'value': 'MALE'},
    {'label': 'Female', 'value': 'FEMALE'},
    {'label': 'Other', 'value': 'OTHER'},
    {'label': 'Prefer not to say', 'value': 'PREFER_NOT_TO_SAY'},
  ];

  String _selectedCountryCode = '+1';
  DateTime? _selectedDob;
  String? _selectedGender;
  String? _fullNameError;
  String? _mobileError;
  String? _emailError;
  String? _dobError;
  String? _genderError;
  String? _passwordError;
  String? _confirmPasswordError;

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _agreedToTerms = true;
  bool _isSubmitting = false;

  Uint8List? _selectedPhotoBytes;
  String? _selectedPhotoFilename;
  String _selectedPhotoMimeType = 'image/jpeg';
  final ImagePicker _imagePicker = ImagePicker();

  Future<void> _showPhotoSourceSheet() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              key: const Key('signup_photo_gallery_option'),
              leading: const Icon(Icons.photo_library_outlined, color: Color(0xFF28006D)),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              key: const Key('signup_photo_camera_option'),
              leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFF28006D)),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            if (_selectedPhotoBytes != null)
              ListTile(
                key: const Key('signup_photo_remove_option'),
                leading: const Icon(Icons.delete_outline, color: Color(0xFFBA1A1A)),
                title: const Text(
                  'Remove Photo',
                  style: TextStyle(color: Color(0xFFBA1A1A)),
                ),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (action == null || !mounted) return;
    if (action == 'remove') {
      setState(() {
        _selectedPhotoBytes = null;
        _selectedPhotoFilename = null;
      });
      return;
    }

    final source = action == 'camera' ? ImageSource.camera : ImageSource.gallery;
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile photo must be 5 MB or smaller.'),
            backgroundColor: Color(0xFFBA1A1A),
          ),
        );
        return;
      }
      final name = picked.name.isNotEmpty ? picked.name : 'profile_photo.jpg';
      final lower = name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      if (!mounted) return;
      setState(() {
        _selectedPhotoBytes = bytes;
        _selectedPhotoFilename = name;
        _selectedPhotoMimeType = mime;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to select profile photo. Please try again.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _mobileController.dispose();
    _emailController.dispose();
    _dobController.dispose();
    _addressLineController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _postalCodeController.dispose();
    _countryController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String _formatDobDisplay(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }

  String _formatDobIsoDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '${date.year}-$m-$d';
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _selectedDob ?? DateTime(today.year - 25, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(today) ? today : initial,
      firstDate: DateTime(1900, 1, 1),
      lastDate: today,
      helpText: 'Select Date of Birth',
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDob = DateTime(picked.year, picked.month, picked.day);
        _dobController.text = _formatDobDisplay(_selectedDob!);
        _dobError = null;
      });
    }
  }

  void _submit() async {
    if (_isSubmitting) return;

    setState(() {
      _fullNameError = null;
      _mobileError = null;
      _emailError = null;
      _dobError = null;
      _genderError = null;
      _passwordError = null;
      _confirmPasswordError = null;
    });

    final fullName = _fullNameController.text.trim();
    final mobile = _mobileController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    bool hasError = false;

    if (fullName.isEmpty) {
      _fullNameError = 'Full name is required';
      hasError = true;
    } else if (fullName.length < 2) {
      _fullNameError = 'Please enter a valid full name';
      hasError = true;
    }

    final phoneResult = CountryCodeHelper.normalizeAndValidate(
      countryCode: _selectedCountryCode,
      rawMobile: mobile,
    );
    if (!phoneResult.isValid) {
      _mobileError = phoneResult.errorMessage ?? 'Enter a valid mobile number';
      hasError = true;
    }

    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (email.isEmpty) {
      _emailError = 'Email address is required';
      hasError = true;
    } else if (!emailRegex.hasMatch(email)) {
      _emailError = 'Enter a valid email address';
      hasError = true;
    }

    if (_selectedDob == null) {
      _dobError = 'Date of birth is required';
      hasError = true;
    } else {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      if (_selectedDob!.isAfter(today)) {
        _dobError = 'Date of birth cannot be in the future';
        hasError = true;
      }
    }

    if (_selectedGender == null || _selectedGender!.isEmpty) {
      _genderError = 'Please select your gender';
      hasError = true;
    }

    if (password.isEmpty) {
      _passwordError = 'Password is required';
      hasError = true;
    } else if (password.length < 8) {
      _passwordError = 'Password must be at least 8 characters';
      hasError = true;
    }

    if (confirmPassword.isEmpty) {
      _confirmPasswordError = 'Please confirm your password';
      hasError = true;
    } else if (password != confirmPassword) {
      _confirmPasswordError = 'Passwords do not match';
      hasError = true;
    }

    if (!_agreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please agree to the Terms of Service and Privacy Policy to continue.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      hasError = true;
    }

    if (hasError) {
      setState(() {});
      return;
    }

    final fullPhone = phoneResult.normalizedE164;

    setState(() => _isSubmitting = true);

    final response = await AuthService.instance.requestEmailOtp(
      email: email,
      purpose: 'SIGNUP',
      phone: fullPhone,
      role: 'PATIENT',
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (response.isSuccess && response.data != null) {
      final challengeId = response.data!;
      SessionManager.instance.setChallengeId(challengeId);
      SessionManager.instance.setPhone(fullPhone);

      Navigator.of(context).pushNamed(
        AppRoutes.mobileNumber,
        arguments: {
          'phone': fullPhone,
          'countryCode': _selectedCountryCode,
          'mobile': mobile,
          'fullName': fullName,
          'email': email,
          'dateOfBirth': _selectedDob != null ? _formatDobIsoDate(_selectedDob!) : '',
          'gender': _selectedGender ?? '',
          'address': {
            'line1': _addressLineController.text.trim(),
            'city': _cityController.text.trim(),
            'state': _stateController.text.trim(),
            'postalCode': _postalCodeController.text.trim(),
            'country': _countryController.text.trim(),
          },
          if (_selectedPhotoBytes != null && _selectedPhotoFilename != null) ...{
            'photoBytes': _selectedPhotoBytes,
            'photoFilename': _selectedPhotoFilename,
            'photoMimeType': _selectedPhotoMimeType,
          },
          'challengeId': challengeId,
        },
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            response.errorMessage ?? 'Failed to request verification code. Please try again.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w500),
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
      backgroundColor: const Color(0xFFF8F9FD),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Top Navigation row (Back button)
                Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        color: Color(0xFF0F172A),
                        size: 22,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // Care ID Brand Logo
                const Center(
                  child: CareIdBrandLogo(
                    width: 150,
                    height: 98,
                  ),
                ),

                const SizedBox(height: 12),

                // Heading 1: "Create your Care ID"
                Text(
                  'Create your Care ID',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 32 / 24,
                    letterSpacing: -0.6,
                    color: const Color(0xFF0F172A),
                  ),
                ),

                const SizedBox(height: 6),

                // Subtitle
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    'Create your secure account to access and manage your\nhealth information in one place.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      height: 19.5 / 12,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Optional Profile Photo Selector
                GestureDetector(
                  key: const Key('signup_profile_photo_selector'),
                  onTap: _showPhotoSourceSheet,
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFFE8DDFF),
                              border: Border.all(
                                color: const Color(0xFF28006D).withValues(alpha: 0.25),
                                width: 2,
                              ),
                            ),
                            child: ClipOval(
                              child: _selectedPhotoBytes != null
                                  ? Image.memory(
                                      _selectedPhotoBytes!,
                                      width: 84,
                                      height: 84,
                                      fit: BoxFit.cover,
                                    )
                                  : const Icon(
                                      Icons.person_outline_rounded,
                                      size: 40,
                                      color: Color(0xFF28006D),
                                    ),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: const Color(0xFF28006D),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _selectedPhotoBytes != null ? 'Change Profile Photo' : 'Add Profile Photo',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                      Text(
                        'Optional',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // 1. Full Name Input
                _buildFieldLabel('Full Name'),
                const SizedBox(height: 4),
                _buildTextInput(
                  controller: _fullNameController,
                  hintText: 'Enter your full name',
                  iconPath: 'assets/icons/input_user.svg',
                  errorText: _fullNameError,
                ),

                const SizedBox(height: 14),

                // 2. Mobile Number Input
                _buildFieldLabel('Mobile Number'),
                const SizedBox(height: 4),
                _buildMobileInput(
                  controller: _mobileController,
                  hintText: 'Enter your mobile number',
                  iconPath: 'assets/icons/input_phone.svg',
                  errorText: _mobileError,
                ),

                const SizedBox(height: 14),

                // 3. Email Address Input
                _buildFieldLabel('Email Address'),
                const SizedBox(height: 4),
                _buildTextInput(
                  controller: _emailController,
                  hintText: 'Enter your email address',
                  iconPath: 'assets/icons/input_mail.svg',
                  keyboardType: TextInputType.emailAddress,
                  errorText: _emailError,
                ),

                const SizedBox(height: 14),

                // 3b. Date of Birth Input
                _buildFieldLabel('Date of Birth'),
                const SizedBox(height: 4),
                GestureDetector(
                  key: const Key('signup_dob_field'),
                  onTap: _pickDateOfBirth,
                  child: AbsorbPointer(
                    child: TextField(
                      controller: _dobController,
                      readOnly: true,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        hintText: 'DD/MM/YYYY',
                        hintStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          color: const Color(0xFF94A3B8),
                        ),
                        prefixIcon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                          color: Color(0xFF94A3B8),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: _dobError != null ? const Color(0xFFBA1A1A) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_dobError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 4),
                    child: Text(
                      _dobError!,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFBA1A1A),
                      ),
                    ),
                  ),

                const SizedBox(height: 14),

                // 3c. Gender Selection
                _buildFieldLabel('Gender'),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  key: const Key('signup_gender_field'),
                  initialValue: _selectedGender,
                  decoration: InputDecoration(
                    hintText: 'Select gender',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: const Color(0xFF94A3B8),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: _genderError != null ? const Color(0xFFBA1A1A) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                    ),
                  ),
                  items: _genderOptions
                      .map((g) => DropdownMenuItem(
                            value: g['value'],
                            child: Text(g['label']!),
                          ))
                      .toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedGender = value;
                      _genderError = null;
                    });
                  },
                ),
                if (_genderError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 4),
                    child: Text(
                      _genderError!,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFBA1A1A),
                      ),
                    ),
                  ),

                const SizedBox(height: 14),

                // 3d. Address Section
                _buildFieldLabel('Address'),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('signup_address_line1'),
                  controller: _addressLineController,
                  style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF0F172A)),
                  decoration: InputDecoration(
                    hintText: 'Address line',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('signup_city'),
                        controller: _cityController,
                        style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF0F172A)),
                        decoration: InputDecoration(
                          hintText: 'City',
                          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF94A3B8)),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('signup_state'),
                        controller: _stateController,
                        style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF0F172A)),
                        decoration: InputDecoration(
                          hintText: 'State',
                          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF94A3B8)),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('signup_postal_code'),
                        controller: _postalCodeController,
                        style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF0F172A)),
                        decoration: InputDecoration(
                          hintText: 'Postal code',
                          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF94A3B8)),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('signup_country'),
                        controller: _countryController,
                        style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF0F172A)),
                        decoration: InputDecoration(
                          hintText: 'Country',
                          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF94A3B8)),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFF28006D), width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 4. Password Input
                _buildFieldLabel('Password'),
                const SizedBox(height: 4),
                _buildPasswordInput(
                  controller: _passwordController,
                  hintText: 'Create a password',
                  iconPath: 'assets/icons/input_lock.svg',
                  obscureText: _obscurePassword,
                  errorText: _passwordError,
                  onToggleObscure: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                ),

                const SizedBox(height: 6),

                // Password Strength Indicator
                _buildPasswordStrengthBar(),

                const SizedBox(height: 14),

                // 5. Confirm Password Input
                _buildFieldLabel('Confirm Password'),
                const SizedBox(height: 4),
                _buildPasswordInput(
                  controller: _confirmPasswordController,
                  hintText: 'Re-enter your password',
                  iconPath: 'assets/icons/input_refresh_lock.svg',
                  obscureText: _obscureConfirmPassword,
                  errorText: _confirmPasswordError,
                  onToggleObscure: () {
                    setState(() => _obscureConfirmPassword = !_obscureConfirmPassword);
                  },
                ),

                const SizedBox(height: 16),

                // Terms & Privacy Checkbox
                _buildTermsAgreementRow(),

                const SizedBox(height: 20),

                // Submit Button CTA: "Create Account ->"
                _buildSubmitButton(),

                const SizedBox(height: 16),

                // Sign In Link
                _buildSignInLink(),

                const SizedBox(height: 28),

                // Footer Trust Notice
                _buildFooterTrustNotice(),

                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String text) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          height: 16 / 12,
          color: const Color(0xFF0F172A),
        ),
      ),
    );
  }

  Widget _buildTextInput({
    required TextEditingController controller,
    required String hintText,
    required String iconPath,
    TextInputType keyboardType = TextInputType.text,
    String? errorText,
  }) {
    final bool hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasError ? const Color(0xFFBA1A1A) : const Color(0xFFE2E8F0),
              width: hasError ? 1.2 : 1.0,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
          child: Row(
            children: [
              SvgPicture.asset(
                iconPath,
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(
                  hasError ? const Color(0xFFBA1A1A) : const Color(0xFF94A3B8),
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF94A3B8),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              errorText,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFBA1A1A),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMobileInput({
    required TextEditingController controller,
    required String hintText,
    required String iconPath,
    String? errorText,
  }) {
    final bool hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasError ? const Color(0xFFBA1A1A) : const Color(0xFFE2E8F0),
              width: hasError ? 1.2 : 1.0,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
          child: Row(
            children: [
              SvgPicture.asset(
                iconPath,
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(
                  hasError ? const Color(0xFFBA1A1A) : const Color(0xFF94A3B8),
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () async {
                  final code = await CountryCodeHelper.showCountryPicker(
                    context,
                    currentCode: _selectedCountryCode,
                  );
                  if (code != null && mounted) {
                    setState(() => _selectedCountryCode = code);
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _selectedCountryCode,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.arrow_drop_down,
                      size: 16,
                      color: Color(0xFF64748B),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 1,
                height: 20,
                color: const Color(0xFFE2E8F0),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(15), // E.164 max national digits
                  ],
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF94A3B8),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              errorText,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFBA1A1A),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPasswordInput({
    required TextEditingController controller,
    required String hintText,
    required String iconPath,
    required bool obscureText,
    required VoidCallback onToggleObscure,
    String? errorText,
  }) {
    final bool hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasError ? const Color(0xFFBA1A1A) : const Color(0xFFE2E8F0),
              width: hasError ? 1.2 : 1.0,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
          child: Row(
            children: [
              SvgPicture.asset(
                iconPath,
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(
                  hasError ? const Color(0xFFBA1A1A) : const Color(0xFF94A3B8),
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscureText,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF94A3B8),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              GestureDetector(
                onTap: onToggleObscure,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8.0),
                  child: SvgPicture.asset(
                    'assets/icons/eye_off.svg',
                    width: 18,
                    height: 18,
                    colorFilter: ColorFilter.mode(
                      obscureText ? const Color(0xFF94A3B8) : const Color(0xFF5B14B8),
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              errorText,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFBA1A1A),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPasswordStrengthBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: 0.75,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Strong security standard',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 16.5 / 11,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTermsAgreementRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: () {
            setState(() => _agreedToTerms = !_agreedToTerms);
          },
          behavior: HitTestBehavior.opaque,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Container(
            width: 18,
            height: 18,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: _agreedToTerms ? const Color(0xFF3F1D8B) : Colors.white,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: _agreedToTerms ? const Color(0xFF3F1D8B) : const Color(0xFFCBD5E1),
                width: 1.5,
              ),
            ),
            child: _agreedToTerms
                ? const Icon(
                    Icons.check,
                    size: 13,
                    color: Colors.white,
                  )
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 19.5 / 12,
                  color: const Color(0xFF64748B),
                ),
                children: [
                  const TextSpan(text: 'I agree to the Care ID '),
                  TextSpan(
                    text: 'Terms of Service',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF3F1D8B),
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () {
                        Navigator.of(context).pushNamed(AppRoutes.termsPrivacyPolicy);
                      },
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy Policy',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF3F1D8B),
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () {
                        Navigator.of(context).pushNamed(AppRoutes.termsPrivacyPolicy);
                      },
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return GestureDetector(
      onTap: _submit,
      child: Container(
        height: 48,
        width: double.infinity,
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
          boxShadow: const [
            BoxShadow(
              color: Color(0x333F1D8B),
              blurRadius: 6,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Create Account',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            SvgPicture.asset(
              'assets/icons/arrow_right.svg',
              width: 12,
              height: 12,
              colorFilter: const ColorFilter.mode(
                Colors.white,
                BlendMode.srcIn,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignInLink() {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).pushNamed(AppRoutes.login);
      },
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Already have a Care ID account? ',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF64748B),
            ),
          ),
          Text(
            'Sign In',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF3F1D8B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterTrustNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 16),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(
            color: Color(0xB3E2E8F0),
            width: 1.0,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SvgPicture.asset(
            'assets/icons/shield_check.svg',
            width: 13,
            height: 13,
            colorFilter: const ColorFilter.mode(
              Color(0xFF64748B),
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Your information is protected with secure account controls.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF64748B),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
