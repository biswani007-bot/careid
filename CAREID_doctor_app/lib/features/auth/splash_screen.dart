import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  // Swipe slider state
  double _dragPosition = 0.0;
  bool _isCompleted = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );
    _fadeController.forward();

    // Auto-advance immediately if session is already active
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final isLoggedIn = await SessionService().isLoggedIn();
      if (isLoggedIn && mounted) {
        Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
      }
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _onSwipeComplete() async {
    if (_isCompleted) return;
    setState(() {
      _isCompleted = true;
    });
    final isLoggedIn = await SessionService().isLoggedIn();
    if (!mounted) return;
    if (isLoggedIn) {
      Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.start);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final screenWidth = mediaQuery.size.width;

    if (screenWidth <= 0 || screenHeight <= 0) {
      return const Scaffold(backgroundColor: Color(0xFF0A1633));
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0A1633),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-screen edge-to-edge doctor photograph
          Positioned.fill(
            child: Image.asset(
              'assets/images/splash_doctor_portrait.jpg',
              key: const Key('splash_doctor_portrait'),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              semanticLabel: 'CareID Doctor Portrait',
            ),
          ),

          // 2. Subtle bottom gradient overlay for logo & slider legibility
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.48, 0.72, 1.0],
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    const Color(0xFF091430).withValues(alpha: 0.58),
                    const Color(0xFF060E24).withValues(alpha: 0.88),
                  ],
                ),
              ),
            ),
          ),

          // 3. Bottom-anchored CareID logo (~50% smaller) + Swipe to start slider
          FadeTransition(
            opacity: _fadeAnimation,
            child: SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final availWidth = constraints.maxWidth;
                  final horizPad = (availWidth * 0.055).clamp(16.0, 28.0);
                  final isCompact = constraints.maxHeight < 680;
                  final logoWidth = (availWidth * 0.44).clamp(150.0, 210.0);

                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        horizPad,
                        0,
                        horizPad,
                        isCompact ? 46.0 : 54.0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: logoWidth,
                            child: AspectRatio(
                              aspectRatio: 1230.0 / 1013.0,
                              child: Image.asset(
                                'assets/images/splash_careid_logo_transparent.png',
                                key: const Key('splash_careid_logo'),
                                fit: BoxFit.contain,
                                semanticLabel: 'CareID Logo',
                              ),
                            ),
                          ),
                          SizedBox(height: isCompact ? 12.0 : 18.0),
                          _buildSwipeSlider(availWidth - (horizPad * 2)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwipeSlider(double totalWidth) {
    // Increased by +8dp (0.2 cm): 54.0 -> 62.0
    const double sliderHeight = 62.0;
    // Thumb scaled proportionally: 40.0 -> 48.0, centered with equal 7.0dp inset
    const double thumbSize = 48.0;
    const double paddingX = 7.0;
    const double paddingY = (sliderHeight - thumbSize) / 2; // 7.0px
    const double sliderRadius = sliderHeight / 2; // 31.0px rounded capsule
    final double rawMaxDrag = totalWidth - thumbSize - (paddingX * 2);
    final double maxDrag = rawMaxDrag > 0 ? rawMaxDrag : 0.0;

    return Container(
      width: totalWidth,
      height: sliderHeight,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(sliderRadius),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFA44CFF), // #a44cff
            Color(0xFF7F7CF0), // #7f7cf0
            Color(0xFFCFCDF8), // #cfcdf8
          ],
          stops: [0.0, 0.55, 1.0],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x337F7CF0),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(sliderRadius),
          onTap: _onSwipeComplete,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Centered label "Swipe to start" (Node 10:70)
              Center(
                child: Text(
                  'Swipe to start',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                    letterSpacing: 0.1,
                  ),
                ),
              ),

              // Draggable Thumb Button (Node 10:67, 10:68)
              Positioned(
                left:
                    paddingX +
                    (maxDrag > 0 ? _dragPosition.clamp(0.0, maxDrag) : 0.0),
                top: paddingY,
                child: GestureDetector(
                  onHorizontalDragUpdate: (details) {
                    setState(() {
                      _dragPosition += details.delta.dx;
                      if (_dragPosition < 0) _dragPosition = 0;
                      if (_dragPosition > maxDrag) _dragPosition = maxDrag;
                    });
                  },
                  onHorizontalDragEnd: (details) {
                    if (_dragPosition >= maxDrag * 0.55) {
                      setState(() {
                        _dragPosition = maxDrag;
                      });
                      _onSwipeComplete();
                    } else {
                      setState(() {
                        _dragPosition = 0.0;
                      });
                    }
                  },
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(
                        color: const Color(0xFF6B63E8),
                        width: 1.0,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x26000000),
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        '››',
                        style: GoogleFonts.poppins(
                          color: const Color(0xFF3A34C9),
                          fontSize: 23,
                          fontWeight: FontWeight.w400,
                          letterSpacing: -2.0,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
