import 'package:flutter/material.dart';
import '../routes/app_routes.dart';
import '../services/session_service.dart';

/// Blocks veterinary sessions from opening human-only clinical routes
/// (such as Treatment Offers and Accepted Offer Queue) while leaving
/// human doctor navigation completely unchanged.
class VetRestrictedRouteGuard extends StatelessWidget {
  final Widget child;
  final String featureName;
  final Future<bool> Function()? isVeterinarianOverride;

  const VetRestrictedRouteGuard({
    super.key,
    required this.child,
    required this.featureName,
    this.isVeterinarianOverride,
  });

  Future<bool> _checkIsVet() {
    if (isVeterinarianOverride != null) {
      return isVeterinarianOverride!();
    }
    return SessionService().isVeterinarianSession();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _checkIsVet(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: Color(0xFFF8F9FA),
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFF28006D)),
            ),
          );
        }
        final isVet = snapshot.data == true;
        if (!isVet) {
          return child;
        }
        return Scaffold(
          backgroundColor: const Color(0xFFF8F9FA),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            iconTheme: const IconThemeData(color: Color(0xFF28006D)),
            title: const Text(
              'Access Restricted',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF191C1D),
              ),
            ),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFEAE7F2)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3E8FF),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.pets_rounded,
                        size: 28,
                        color: Color(0xFF28006D),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$featureName Unavailable',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Treatment Offer workflows apply only to human clinical practices and are not available for Veterinary Medicine accounts.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 13,
                        height: 1.45,
                        color: Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(context).pushNamedAndRemoveUntil(
                            AppRoutes.dashboard,
                            (route) => false,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF28006D),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Return to Veterinary Dashboard',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontWeight: FontWeight.w700,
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
      },
    );
  }
}
