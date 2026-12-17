import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_brand_logo.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/utils/country_code_helper.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../../profile/data/patient_profile_service.dart';
import '../../data/auth_service.dart';

/// Page 4: Mobile Number Verification Screen
/// Figma Frame: `Mobile_number` (node-id `20:30756`)
/// Dimensions: 390 x 1207
class MobileNumberPage extends StatefulWidget {
  const MobileNumberPage({super.key});

  @override
  State<MobileNumberPage> createState() => _MobileNumberPageState();
}

class _MobileNumberPageState extends State<MobileNumberPage> {
  // Language toggle selection ('EN' or 'ESP')
  String _selectedLanguage = 'EN';

  // Navigation arguments & session state
  String _phone = '';
  String _fullName = '';
  String _email = '';
  String _dateOfBirth = '';
  String _gender = '';
  Map<String, String> _address = const {};
  List<int>? _photoBytes;
  String? _photoFilename;
  String _photoMimeType = 'image/jpeg';
  String _challengeId = '';
  bool _isArgsLoaded = false;
  bool _isVerifying = false;
  String _errorMessage = 'Please check the verification code and try again.';

  // 6-digit OTP code state
  final List<String> _otpDigits = ['', '', '', '', '', ''];
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());
  final List<TextEditingController> _controllers = List.generate(
    6,
    (_) => TextEditingController(),
  );

  int _focusedIndex = 0;

  // Error alert banner visibility
  bool _showErrorBanner = false;

  // Countdown timer (60 seconds resend cooldown)
  int _secondsRemaining = 60;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isArgsLoaded) {
      _isArgsLoaded = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map) {
        _phone = args['phone']?.toString() ?? '';
        _fullName = args['fullName']?.toString() ?? '';
        _email = args['email']?.toString() ?? '';
        _dateOfBirth = args['dateOfBirth']?.toString() ?? '';
        _gender = args['gender']?.toString() ?? '';
        if (args['address'] is Map) {
          _address = Map<String, dynamic>.from(args['address'] as Map)
              .map((k, v) => MapEntry(k, (v ?? '').toString()));
        }
        if (args['photoBytes'] is List<int>) {
          _photoBytes = args['photoBytes'] as List<int>;
          _photoFilename = args['photoFilename']?.toString();
          _photoMimeType = args['photoMimeType']?.toString() ?? 'image/jpeg';
        }
        _challengeId = args['challengeId']?.toString() ?? '';
      }
      if (_phone.isEmpty) {
        _phone = SessionManager.instance.phone;
      }
      if (_challengeId.isEmpty) {
        _challengeId = SessionManager.instance.lastChallengeId ?? '';
      }
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    for (final node in _focusNodes) {
      node.dispose();
    }
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onDigitChanged(int index, String value) {
    if (value.isNotEmpty) {
      setState(() {
        _otpDigits[index] = value.characters.last;
        _controllers[index].text = value.characters.last;
      });
      if (index < 5) {
        _focusNodes[index + 1].requestFocus();
        setState(() => _focusedIndex = index + 1);
      }
    } else {
      setState(() {
        _otpDigits[index] = '';
        _controllers[index].text = '';
      });
      if (index > 0) {
        _focusNodes[index - 1].requestFocus();
        setState(() => _focusedIndex = index - 1);
      }
    }
  }

  String _formatMaskedPhone(String phone) {
    return CountryCodeHelper.formatMaskedPhone(phone);
  }

  void _onResendOtp() async {
    if (_secondsRemaining > 0) return;
    final email = _email.trim();
    final response = email.isNotEmpty
        ? await AuthService.instance.resendEmailOtp(
            challengeId: _challengeId,
            purpose: 'SIGNUP',
            email: email,
          )
        : await AuthService.instance.requestOtp(
            _phone.isNotEmpty ? _phone : SessionManager.instance.phone,
            role: 'PATIENT',
          );
    if (!mounted) return;

    if (response.isSuccess && response.data != null) {
      _challengeId = response.data!;
      SessionManager.instance.setChallengeId(_challengeId);
      setState(() {
        _secondsRemaining = 60;
        _showErrorBanner = false;
      });
      _startCountdown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'New verification code sent to ${email.isNotEmpty ? AuthService.maskEmail(email) : _phone}',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFF00696B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      setState(() {
        _showErrorBanner = true;
        _errorMessage = response.errorMessage ?? 'Failed to resend code';
      });
    }
  }

  void _verifyAndContinue() async {
    if (_isVerifying) return;
    final code = _otpDigits.join();
    if (code.length < 6) {
      setState(() {
        _showErrorBanner = true;
        _errorMessage = 'Please enter the complete 6-digit verification code.';
      });
      return;
    }

    setState(() {
      _isVerifying = true;
      _showErrorBanner = false;
    });

    final phone = _phone.isNotEmpty ? _phone : SessionManager.instance.phone;
    final challengeId = _challengeId.isNotEmpty ? _challengeId : (SessionManager.instance.lastChallengeId ?? '');

    final response = _email.trim().isNotEmpty
        ? await AuthService.instance.verifyEmailOtp(
            challengeId: challengeId,
            otpCode: code,
            email: _email.trim(),
            purpose: 'SIGNUP',
            role: 'PATIENT',
          )
        : await AuthService.instance.verifyOtp(
            challengeId: challengeId,
            otpCode: code,
            phone: phone,
            role: 'PATIENT',
            isDemo: AuthService.instance.isDemoFlow,
          );

    if (!mounted) return;

    if (response.isSuccess) {
      // 1. Initialize draft patient profile on backend if not already registered
      try {
        final regRes = await ApiClient.instance.post('/patients/register', body: {});
        if (regRes.isSuccess && regRes.data is Map) {
          final regData = regRes.data as Map;
          final profileId = regData['profileId']?.toString() ?? regData['data']?['profileId']?.toString();
          if (profileId != null && profileId.isNotEmpty) {
            await SessionManager.instance.updatePatientId(profileId);
          }
        }
      } catch (_) {}

      // 2. Persist initial registration profile demographics to backend
      if (_fullName.isNotEmpty || _email.isNotEmpty || _dateOfBirth.isNotEmpty || _gender.isNotEmpty) {
        final names = _fullName.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
        final firstName = names.isNotEmpty ? names.first : 'CareID';
        final lastName = names.length > 1 ? names.sublist(1).join(' ') : '';

        await PatientProfileService.instance.updateBasicDetails(
          firstName: firstName,
          lastName: lastName,
          dateOfBirth: _dateOfBirth.isNotEmpty ? _dateOfBirth : null,
          gender: _gender.isNotEmpty ? _gender : null,
        );

        if (_email.isNotEmpty) {
          await PatientProfileService.instance.updateContactDetails(
            email: _email,
            phone: phone,
          );
        }

        final hasAddress = _address.values.any((v) => v.trim().isNotEmpty);
        if (hasAddress) {
          await ApiClient.instance.patch('/patients/me/address', body: {
            'currentAddress': {
              if ((_address['line1'] ?? '').isNotEmpty) 'line1': _address['line1'],
              if ((_address['city'] ?? '').isNotEmpty) 'city': _address['city'],
              if ((_address['state'] ?? '').isNotEmpty) 'state': _address['state'],
              if ((_address['postalCode'] ?? '').isNotEmpty) 'postalCode': _address['postalCode'],
              if ((_address['country'] ?? '').isNotEmpty) 'country': _address['country'],
            },
          });
        }
      }

      // 2b. Upload optional signup profile photo AFTER authenticated patient exists
      if (_photoBytes != null && _photoBytes!.isNotEmpty) {
        try {
          final uploadRes = await PatientProfileService.instance.uploadPhotoFile(
            fileBytes: _photoBytes!,
            filename: (_photoFilename != null && _photoFilename!.isNotEmpty)
                ? _photoFilename!
                : 'profile_photo.jpg',
            mimeType: _photoMimeType,
          );
          if (!uploadRes.isSuccess && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text(
                  'Account created. Profile photo upload failed — you can retry in Profile.',
                ),
                backgroundColor: const Color(0xFFBA1A1A),
              ),
            );
          }
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Account created. Profile photo upload failed — you can retry in Profile.',
                ),
                backgroundColor: Color(0xFFBA1A1A),
              ),
            );
          }
        }
      }

      // 3. Load authoritative profile from backend
      await DemoPatientProfileStore.instance.loadFromBackend();

      if (!mounted) return;
      setState(() => _isVerifying = false);

      // 4. Navigate forward to Step 3 of 6: Health Info Intake
      Navigator.of(context).pushNamed(AppRoutes.healthInfo);
    } else {
      setState(() {
        _isVerifying = false;
        _showErrorBanner = true;
        _errorMessage = response.errorMessage ?? 'Invalid verification code. Please check and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Top App Bar Header
              _buildTopHeader(),

              const SizedBox(height: 16),

              // 2. Step Progress Indicator ("VERIFICATION STEP" + "Step 2 of 6")
              _buildStepProgressIndicator(),

              const SizedBox(height: 20),

              // 3. Title & Context Area
              _buildTitleAndContext(),

              const SizedBox(height: 20),

              // 4. Masked Recipient Phone Badge with Action ("Change")
              _buildMaskedPhoneBadge(),

              const SizedBox(height: 16),

              // 5. Autofill Chip Suggestion ("Autofill code: 482910")
              _buildAutofillChip(),

              const SizedBox(height: 16),

              // 6. 6-Digit OTP Code Input Cells
              _buildOtpInputSection(),

              const SizedBox(height: 16),

              // 7. Interactive Error Alert Banner
              if (_showErrorBanner) ...[
                _buildErrorAlertBanner(),
                const SizedBox(height: 20),
              ],

              // 8. Timer & Resend Controls Card
              _buildTimerAndResendCard(),

              const SizedBox(height: 24),

              // 9. Primary Action Button ("Verify & Continue")
              _buildPrimaryActionButton(),

              const SizedBox(height: 16),

              // Secondary link: "Preview Verified Confirmation Screen →"
              Center(
                child: GestureDetector(
                  onTap: _verifyAndContinue,
                  child: Text(
                    'Preview Verified Confirmation Screen →',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF00696B),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // 10. Trust & Security Reassurance Card ("Two-Step Clinical Safeguard")
              _buildClinicalSafeguardCard(),

              const SizedBox(height: 20),

              // 11. Support Footer Action
              _buildSupportFooter(),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  /// Top App Bar Header matching Figma frame 20:30890 (Dead-centered logo)
  Widget _buildTopHeader() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Circular Back Button (Left aligned)
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFDCE9FF),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SvgPicture.asset(
                  'assets/icons/back_arrow_blue.svg',
                  width: 15,
                  height: 15,
                ),
              ),
            ),
          ),

          // Dead Center: CareID Logo
          const Center(
            child: CareIdBrandLogo.compact(height: 28),
          ),

          // Language Selector Pill (Right aligned)
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              height: 32,
              width: 92,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F3FE),
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: const Color(0xFFC0C6D6), width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    blurRadius: 1,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                    onTap: () => setState(() => _selectedLanguage = 'EN'),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(
                        color: _selectedLanguage == 'EN'
                            ? const Color(0xFF5B14B8)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'EN',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: _selectedLanguage == 'EN'
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _selectedLanguage == 'EN'
                              ? Colors.white
                              : const Color(0xFF414754),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedLanguage = 'ESP'),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(
                        color: _selectedLanguage == 'ESP'
                            ? const Color(0xFF5B14B8)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'ESP',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: _selectedLanguage == 'ESP'
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _selectedLanguage == 'ESP'
                              ? Colors.white
                              : const Color(0xFF414754),
                        ),
                      ),
                    ),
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

  /// Step Progress Indicator matching Figma frame 20:30760
  Widget _buildStepProgressIndicator() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'VERIFICATION STEP',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: const Color(0xFF00696B),
              ),
            ),
            Text(
              'Step 2 of 6',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 6,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFDCE9FF),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: 2.0 / 6.0, // 33.3% progress (Step 2 of 6)
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF28006D),
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Title & Context Area matching Figma frame 20:30769
  Widget _buildTitleAndContext() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _email.trim().isNotEmpty ? 'Verify your email' : 'Verify your mobile number',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 35 / 28,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _email.trim().isNotEmpty
              ? 'We sent a 6-digit verification code to your\nregistered email address. Expires in 5 minutes.'
              : 'We sent a 6-digit verification code to your\nregistered mobile number.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w400,
            height: 22 / 16,
            color: const Color(0xFF494552),
          ),
        ),
      ],
    );
  }

  /// Masked Recipient Phone Badge matching Figma frame 20:30776
  Widget _buildMaskedPhoneBadge() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCE9FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: SvgPicture.asset(
                  'assets/icons/phone_recipient.svg',
                  width: 20,
                  height: 20,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _email.trim().isNotEmpty ? 'Recipient Email' : 'Recipient Number',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _email.trim().isNotEmpty
                        ? AuthService.maskEmail(_email)
                        : _formatMaskedPhone(_phone),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
            ],
          ),
          GestureDetector(
            onTap: () {
              Navigator.of(context).maybePop();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0x80E8DDFF),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                children: [
                  SvgPicture.asset(
                    'assets/icons/edit_pencil.svg',
                    width: 12,
                    height: 12,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Change',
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
        ],
      ),
    );
  }

  /// Autofill Chip Suggestion matching Figma frame 20:30792
  Widget _buildAutofillChip() {
    return const SizedBox.shrink();
  }

  /// 6-Digit OTP Code Input Cells matching Figma frame 20:30798
  Widget _buildOtpInputSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Enter verification code',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0B1C30),
              ),
            ),
            Row(
              children: [
                SvgPicture.asset(
                  'assets/icons/lock_encrypted.svg',
                  width: 10,
                  height: 12,
                ),
                const SizedBox(width: 4),
                Text(
                  'Encrypted OTP',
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
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(6, (index) {
            final isFilled = _otpDigits[index].isNotEmpty;
            final isFocused = _focusedIndex == index;

            return Expanded(
              child: Container(
                height: 56,
                margin: EdgeInsets.only(
                  left: index == 0 ? 0 : 4,
                  right: index == 5 ? 0 : 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isFocused
                        ? const Color(0xFF28006D)
                        : (isFilled ? const Color(0xFF28006D) : Colors.transparent),
                    width: 2.0,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    TextField(
                      controller: _controllers[index],
                      focusNode: _focusNodes[index],
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      maxLength: 1,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        border: InputBorder.none,
                        hintText: isFilled ? null : '•',
                        hintStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFCBC4D4),
                        ),
                      ),
                      onChanged: (val) => _onDigitChanged(index, val),
                      onTap: () => setState(() => _focusedIndex = index),
                    ),
                    if (isFocused && isFilled)
                      Positioned(
                        bottom: 8,
                        child: Container(
                          width: 16,
                          height: 2,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  /// Interactive Error Alert Banner matching Figma frame 20:30832
  Widget _buildErrorAlertBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xFFFFDAD6),
        borderRadius: BorderRadius.circular(12.0),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SvgPicture.asset(
            'assets/icons/alert_circle.svg',
            width: 16,
            height: 16,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Verification failed',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF93000A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _errorMessage,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    height: 18 / 12,
                    color: const Color(0xFF93000A),
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () {
              setState(() => _showErrorBanner = false);
            },
            child: SvgPicture.asset(
              'assets/icons/close_x.svg',
              width: 12,
              height: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Timer & Resend Controls Card matching Figma frame 20:30844
  Widget _buildTimerAndResendCard() {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(16.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Didn't receive the code?",
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF494552),
                ),
              ),
              Row(
                children: [
                  SvgPicture.asset(
                    'assets/icons/clock_timer.svg',
                    width: 14,
                    height: 14,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Resend code in $minutes:$seconds',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _onResendOtp,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          blurRadius: 2,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SvgPicture.asset(
                          'assets/icons/resend_sms.svg',
                          width: 14,
                          height: 14,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Resend SMS',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _secondsRemaining = 45;
                      _showErrorBanner = false;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          blurRadius: 2,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SvgPicture.asset(
                          'assets/icons/phone_call.svg',
                          width: 14,
                          height: 14,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Call me with code',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0B1C30),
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

  /// Primary Action Button ("Verify & Continue") matching Figma frame 20:30866
  Widget _buildPrimaryActionButton() {
    return GestureDetector(
      onTap: _isVerifying ? null : _verifyAndContinue,
      child: Container(
        height: 56,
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
              color: Color(0x29000000),
              blurRadius: 6,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _isVerifying ? 'Verifying...' : 'Verify & Continue',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            if (_isVerifying)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            else
              SvgPicture.asset(
                'assets/icons/arrow_right.svg',
                width: 14,
                height: 14,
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

  /// Trust & Security Reassurance Card matching Figma frame 20:30875
  Widget _buildClinicalSafeguardCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: Color(0x4D56F5F8),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SvgPicture.asset(
              'assets/icons/shield_safeguard.svg',
              width: 16,
              height: 16,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Two-Step Clinical Safeguard',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your verified mobile number protects patient health privacy and authorizes critical medical data sharing with your care team.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    height: 19.5 / 12,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Support Footer Action matching Figma frame 20:30886
  Widget _buildSupportFooter() {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Having trouble? ',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
            ),
          ),
          Text(
            'Contact Care ID Support',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF28006D),
            ),
          ),
        ],
      ),
    );
  }
}
