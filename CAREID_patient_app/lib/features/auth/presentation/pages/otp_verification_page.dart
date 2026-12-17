import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../main.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_brand_logo.dart';
import '../../../../core/session/session_manager.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/auth_service.dart';

/// Page 11: OTP Verification - Refined States (Figma node 20:25032)
///
/// 4-Digit OTP verification screen for returning user login and account recovery.
/// Includes dynamic timer countdown, active resend action, 4 separate input cells,
/// encrypted vault & clinical support cards, plus full interactive Success Overlay
/// ("Identity Verified") and Network Error Snackbar states.
class OtpVerificationPage extends StatefulWidget {
  final String? phoneNumber;

  const OtpVerificationPage({
    super.key,
    this.phoneNumber,
  });

  @override
  State<OtpVerificationPage> createState() => _OtpVerificationPageState();
}

class _OtpVerificationPageState extends State<OtpVerificationPage> {
  // 6-Digit OTP Controllers & FocusNodes
  final List<TextEditingController> _controllers = List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());

  // Timer & Resend State (60s cooldown)
  int _secondsRemaining = 60;
  Timer? _timer;
  String? _email;
  String _purpose = 'LOGIN';
  String? _challengeIdArg;
  bool _argsParsed = false;

  // Refined State Flags
  bool _showSuccessOverlay = false;
  bool _showErrorSnackbar = false;
  bool _isVerifying = false;
  String? _lastErrorMessage;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (var c in _controllers) {
      c.dispose();
    }
    for (var f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_argsParsed) {
      _argsParsed = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map) {
        _email = args['email']?.toString();
        _purpose = args['purpose']?.toString() ?? 'LOGIN';
        _challengeIdArg = args['challengeId']?.toString();
      } else if (args is String && args.contains('@')) {
        _email = args;
      }
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsRemaining = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        t.cancel();
      }
    });
  }

  String get _otpCode => _controllers.map((c) => c.text).join();

  void _onVerify() async {
    if (_isVerifying) return;
    final code = _otpCode;
    if (code.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('enter_full_6_digit'),
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _showErrorSnackbar = false;
      _lastErrorMessage = null;
      _isVerifying = true;
    });

    final phone = widget.phoneNumber ?? SessionManager.instance.phone;
    final challengeId = _challengeIdArg ?? SessionManager.instance.lastChallengeId ?? '00000000-0000-0000-0000-000000000000';

    final response = (_email != null && _email!.isNotEmpty)
        ? await AuthService.instance.verifyEmailOtp(
            challengeId: challengeId,
            otpCode: code,
            email: _email!,
            purpose: _purpose,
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
    setState(() => _isVerifying = false);

    if (response.isSuccess) {
      // Success State from Figma: "Identity Verified"
      setState(() {
        _showErrorSnackbar = false;
        _showSuccessOverlay = true;
      });

      // Preload patient profile in background
      try {
        await DemoPatientProfileStore.instance.loadFromBackend();
      } catch (_) {}

      // Auto-redirect to Home Vault after 1.5 seconds
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.home, (route) => false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            CareIDPatientApp.handlePendingNotificationNavigation();
          });
        }
      });
    } else {
      setState(() {
        _showErrorSnackbar = true;
        _lastErrorMessage = response.errorMessage;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            response.errorMessage ?? context.tr('invalid_otp_code'),
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _onResendCode() async {
    if (_secondsRemaining > 0) return;
    final phone = widget.phoneNumber ?? SessionManager.instance.phone;
    final challengeId = _challengeIdArg ?? SessionManager.instance.lastChallengeId ?? '';
    final response = (_email != null && _email!.isNotEmpty)
        ? await AuthService.instance.resendEmailOtp(
            challengeId: challengeId,
            purpose: _purpose,
            email: _email,
          )
        : await AuthService.instance.requestOtp(phone, role: 'PATIENT');
    if (!mounted) return;

    if (response.isSuccess && response.data != null) {
      _startCountdown();
      _challengeIdArg = response.data!;
      SessionManager.instance.setChallengeId(response.data!);
      final dest = (_email != null && _email!.isNotEmpty)
          ? AuthService.maskEmail(_email!)
          : phone;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${context.tr('new_code_sent_to')} $dest',
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFF00696B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      if (response.statusCode == 429) {
        int waitSec = 60;
        final match = RegExp(r'(\d+)\s*seconds').firstMatch(response.errorMessage ?? '');
        if (match != null) {
          waitSec = int.tryParse(match.group(1) ?? '60') ?? 60;
        }
        setState(() => _secondsRemaining = waitSec);
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted) {
            t.cancel();
            return;
          }
          if (_secondsRemaining > 0) {
            setState(() => _secondsRemaining--);
          } else {
            t.cancel();
          }
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            response.errorMessage ?? context.tr('failed_resend_code'),
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _onSupportTapped() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          context.tr('clinical_support_team'),
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, color: const Color(0xFF0B1C30)),
        ),
        content: Text(
          context.tr('clinical_support_body'),
          style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF494552), height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              context.tr('close'),
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, color: const Color(0xFF5B14B8)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9FF),
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _buildTopHeader(),
                    const SizedBox(height: 16),
                    if (_showErrorSnackbar) ...[
                      _buildNetworkErrorSnackbar(),
                      const SizedBox(height: 16),
                    ],
                    _buildHeroSection(),
                    const SizedBox(height: 28),
                    _buildOtpCard(),
                    const SizedBox(height: 24),
                    _buildContextualCards(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            if (_showSuccessOverlay) _buildSuccessOverlay(),
          ],
        ),
      ),
    );
  }

  /// Top Branding Header with Dead-Centered CareID Logo
  Widget _buildTopHeader() {
    return SizedBox(
      width: double.infinity,
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Left back arrow to return to login
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Color(0xFFEFF4FF),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 14,
                    color: Color(0xFF005AB3),
                  ),
                ),
              ),
            ),
          ),

          // Centered CareID Logo
          const Center(
            child: CareIdBrandLogo.compact(height: 28),
          ),
        ],
      ),
    );
  }

  /// Branding Hero Section (Blue Circular Shield Icon, Headline, Subtitle)
  Widget _buildHeroSection() {
    return Column(
      children: [
        // 64x64 Blue Circular Icon
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: Color(0xFF0073E0),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 15,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Center(
            child: SvgPicture.asset(
              'assets/icons/otp_hero_security_lock.svg',
              width: 22,
              height: 27,
              colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Headline: "Verify Account"
        Text(
          (_email != null && _email!.isNotEmpty) ? 'Verify Email' : context.tr('verify_phone'),
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF181C23),
            height: 1.3,
          ),
        ),

        const SizedBox(height: 8),

        // Subtitle
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            (_email != null && _email!.isNotEmpty)
                ? 'Enter the 6-digit code sent to\n${AuthService.maskEmail(_email!)}.\nCode expires in 5 minutes.'
                : (widget.phoneNumber != null
                    ? '${context.tr('enter_code')}\n${widget.phoneNumber}.'
                    : '${context.tr('enter_code')}${context.tr('your_mobile')}'),
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF414754),
              letterSpacing: 0.5,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }

  /// Main OTP Verification Card (Frosted Glass Container with 4 Input Cells & Verify CTA)
  Widget _buildOtpCard() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(25),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            children: [
              // 6 Individual OTP Input Cells
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(6, (index) => _buildOtpCell(index)),
              ),

              const SizedBox(height: 28),

              // Timer & Resend Row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SvgPicture.asset(
                    'assets/icons/otp_timer_clock.svg',
                    width: 15,
                    height: 15,
                    colorFilter: const ColorFilter.mode(Color(0xFF414754), BlendMode.srcIn),
                  ),
                  const SizedBox(width: 8),
                  if (_secondsRemaining > 0)
                    Text(
                      '${context.tr('resend_in')} 00:${_secondsRemaining.toString().padLeft(2, '0')}',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF414754),
                        letterSpacing: 0.1,
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: _onResendCode,
                      child: Text(
                        context.tr('resend_otp'),
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF4648D4),
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 28),

              // Primary "Verify" CTA Button
              GestureDetector(
                onTap: _isVerifying ? null : _onVerify,
                child: Container(
                  height: 56,
                  width: double.infinity,
                  constraints: const BoxConstraints(maxWidth: 310),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(9999),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x335B14B8),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: _isVerifying
                      ? const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _isVerifying ? context.tr('verifying') : context.tr('verify_proceed'),
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: -0.8,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SvgPicture.asset(
                              'assets/icons/arrow_verify_otp.svg',
                              width: 16,
                              height: 14,
                              colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Individual OTP Digit Cell (44x72, rounded 16)
  Widget _buildOtpCell(int index) {
    final bool isFocused = _focusNodes[index].hasFocus;
    return Container(
      width: 44,
      height: 72,
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isFocused ? const Color(0xFF4648D4) : const Color(0xFFC0C6D6),
          width: isFocused ? 1.5 : 1.0,
        ),
      ),
      child: Center(
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 1,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF181C23),
          ),
          decoration: const InputDecoration(
            counterText: '',
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
          ],
          onChanged: (val) {
            if (val.isNotEmpty) {
              if (index < 5) {
                _focusNodes[index + 1].requestFocus();
              } else {
                _focusNodes[index].unfocus();
              }
            } else {
              if (index > 0) {
                _focusNodes[index - 1].requestFocus();
              }
            }
            setState(() {});
          },
        ),
      ),
    );
  }

  /// Contextual Information Cards (Secure Vault & 24/7 Clinical Support)
  Widget _buildContextualCards() {
    return Column(
      children: [
        // 1. Secure Vault Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F3FE),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFC0C6D6).withValues(alpha: 0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SvgPicture.asset(
                'assets/icons/otp_vault_lock.svg',
                width: 16,
                height: 20,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('secure_vault'),
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF181C23),
                        letterSpacing: 0.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.tr('data_encrypted_aes256'),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF414754),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. Need Help? Card
        GestureDetector(
          onTap: _onSupportTapped,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3FE),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFC0C6D6).withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SvgPicture.asset(
                  'assets/icons/otp_support_headset.svg',
                  width: 20,
                  height: 18,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('need_help'),
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF181C23),
                          letterSpacing: 0.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr('contact_support_24_7'),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF414754),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Network Error Alert Banner from Figma (Rose Pink Container with Retry CTA)
  Widget _buildNetworkErrorSnackbar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFFFFDAD6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFBA1A1A).withValues(alpha: 0.2)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 15,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          SvgPicture.asset(
            'assets/icons/otp_network_error_alert.svg',
            width: 18,
            height: 17,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _lastErrorMessage ?? context.tr('connection_error_retry'),
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF93000A),
              ),
            ),
          ),
          GestureDetector(
            onTap: () {
              setState(() => _showErrorSnackbar = false);
              _onVerify();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF93000A),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                context.tr('retry'),
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFFF9F9FF),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Success Message Overlay from Figma (Identity Verified + Mint Check Badge + Auto Redirect)
  Widget _buildSuccessOverlay() {
    return Positioned.fill(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Container(
          color: const Color(0xFFF9F9FF).withValues(alpha: 0.95),
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 128x128 Mint Check Badge
                Container(
                  width: 128,
                  height: 128,
                  decoration: const BoxDecoration(
                    color: Color(0xFF68FADD),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x1A000000),
                        blurRadius: 25,
                        offset: Offset(0, 20),
                      ),
                    ],
                  ),
                  child: Center(
                    child: SvgPicture.asset(
                      'assets/icons/otp_success_check.svg',
                      width: 53,
                      height: 53,
                      colorFilter: const ColorFilter.mode(
                        Color(0xFF007261),
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // "Identity Verified"
                Text(
                  context.tr('identity_verified'),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 32,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF181C23),
                  ),
                ),

                const SizedBox(height: 12),

                // "Redirecting to CareID..."
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                  ).createShader(bounds),
                  child: Text(
                    context.tr('redirecting_to_careid'),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      letterSpacing: 0.5,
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
}
