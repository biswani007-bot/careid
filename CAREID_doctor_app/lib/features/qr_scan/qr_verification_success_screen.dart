import 'package:flutter/material.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/clinical_models.dart';
import '../../data/models/api_models.dart';

/// Exact implementation of Figma Node 10:708
/// "Care ID Doctor - Verification Success"
class QrVerificationSuccessScreen extends StatelessWidget {
  final dynamic patientArg;

  const QrVerificationSuccessScreen({super.key, this.patientArg});

  String _formatSpecies(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Not specified';
    return trimmed
        .split(RegExp(r'[\s_]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  String _formatWeight(double? weightKg) {
    if (weightKg == null || weightKg <= 0) return 'Not recorded';
    final formatted = weightKg % 1 == 0
        ? weightKg.toInt().toString()
        : weightKg.toStringAsFixed(1);
    return '$formatted kg';
  }

  String _formatBloodGroup(String bg) {
    if (bg.trim().isEmpty) return 'Not Specified';
    final upper = bg.toUpperCase().trim();
    if (upper == 'B+' || upper == 'B POSITIVE' || upper == 'B_POSITIVE') {
      return 'B Positive';
    }
    if (upper == 'A+' || upper == 'A POSITIVE' || upper == 'A_POSITIVE') {
      return 'A Positive';
    }
    if (upper == 'O+' || upper == 'O POSITIVE' || upper == 'O_POSITIVE') {
      return 'O Positive';
    }
    if (upper == 'AB+' || upper == 'AB POSITIVE' || upper == 'AB_POSITIVE') {
      return 'AB Positive';
    }
    return bg;
  }

  String _formatHvId(String careId) {
    final clean = careId.replaceAll('#', '').trim();
    if (clean.isEmpty) return 'CareID Unavailable';
    if (clean.toUpperCase().startsWith('HV-ID:') ||
        clean.toUpperCase().startsWith('CAREID')) {
      return clean;
    }
    return 'HV-ID: $clean';
  }

  Patient? _resolveVerifiedPatient(dynamic arg) {
    if (arg is Patient) {
      return arg;
    }
    if (arg is QrVerificationResult) {
      if (!arg.isValid) return null;
      if (arg.isPet) {
        final petMap = arg.pet ?? const <String, dynamic>{};
        final petId = arg.petId ?? arg.clinicalSubjectId ?? petMap['id']?.toString() ?? arg.entityId;
        final petName = (petMap['name'] ?? 'Verified Pet').toString().trim();
        final petSpecies = (petMap['species'] ?? 'Pet').toString().trim();
        final petBreed = (petMap['breed'] ?? '').toString().trim();
        final rawWeight = petMap['weight'] ?? petMap['weightKg'];
        final weightKg = rawWeight is num
            ? rawWeight.toDouble()
            : double.tryParse(rawWeight?.toString() ?? '');
        if (petId.isEmpty && petName.isEmpty) return null;
        return Patient(
          id: petId,
          name: petName.isNotEmpty ? petName : 'Verified Pet',
          age: PatientAvatarHelper.calculateAge(petMap['age'], petMap['dateOfBirth']),
          gender: PatientAvatarHelper.formatGender(petMap['gender']?.toString()),
          bloodGroup: petSpecies,
          careId: petSpecies,
          avatarUrl: petMap['photoUrl']?.toString(),
          clinicalSubjectType: 'PET',
          clinicalSubjectId: petId,
          bookingAccountId: arg.bookingAccountId ?? arg.ownerId,
          guardianName: arg.guardian?['fullName']?.toString(),
          relationship: petBreed.isNotEmpty ? '$petSpecies • $petBreed' : petSpecies,
          weightKg: weightKg,
        );
      }
      final isFamily = arg.isFamilyMember;
      final subjectMap = isFamily ? (arg.familyMember ?? const <String, dynamic>{}) : (arg.patient ?? const <String, dynamic>{});
      final subjectId = isFamily
          ? (arg.familyMemberId ?? arg.clinicalSubjectId ?? arg.entityId)
          : (arg.bookingAccountId ?? arg.ownerId ?? arg.entityId);
      final bookingAccountId = arg.bookingAccountId ?? arg.ownerId;
      final fullName = (subjectMap['fullName'] ??
              ('${subjectMap['firstName'] ?? ''} ${subjectMap['lastName'] ?? ''}'))
          .toString()
          .trim();
      final careId = (subjectMap['careIdNumber'] ??
              subjectMap['patientNumber'] ??
              subjectMap['careId'] ??
              arg.entityId)
          .toString()
          .trim();
      if (subjectId.isEmpty && fullName.isEmpty) return null;
      return Patient(
        id: subjectId,
        name: fullName.isNotEmpty ? fullName : 'Verified CareID Subject',
        age: PatientAvatarHelper.calculateAge(
          subjectMap['age'],
          subjectMap['dateOfBirth'],
        ),
        gender: PatientAvatarHelper.formatGender(subjectMap['gender']?.toString()),
        bloodGroup: subjectMap['bloodGroup']?.toString() ?? '',
        careId: careId,
        allergies: (subjectMap['allergies'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        chronicConditions:
            (subjectMap['chronicConditions'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        avatarUrl: subjectMap['photoUrl']?.toString(),
        clinicalSubjectType: isFamily ? 'FAMILY_MEMBER' : 'SELF',
        clinicalSubjectId: subjectId,
        familyMemberId: isFamily ? subjectId : null,
        bookingAccountId: bookingAccountId,
        guardianName: arg.guardian?['fullName']?.toString() ?? arg.patient?['fullName']?.toString(),
        relationship: subjectMap['relationship']?.toString(),
      );
    }
    if (arg is Map<String, dynamic>) {
      if (arg['patient'] is Patient) {
        return arg['patient'] as Patient;
      }
      final firstName = (arg['firstName'] ?? '').toString().trim();
      final lastName = (arg['lastName'] ?? '').toString().trim();
      final combined = ('$firstName $lastName').trim();
      final name = (arg['fullName'] ?? arg['name'] ?? combined).toString().trim();
      final fmId = arg['familyMemberId']?.toString();
      final isFamily = arg['clinicalSubjectType']?.toString().toUpperCase() == 'FAMILY_MEMBER' ||
          (fmId != null && fmId.isNotEmpty);
      final id = (isFamily ? fmId : null) ??
          arg['clinicalSubjectId']?.toString() ??
          arg['id']?.toString() ??
          '';
      if (id.isEmpty && name.isEmpty) return null;
      return Patient(
        id: id,
        name: name.isNotEmpty ? name : 'Verified CareID Subject',
        age: PatientAvatarHelper.calculateAge(arg['age'], arg['dateOfBirth']),
        gender: PatientAvatarHelper.formatGender(arg['gender']?.toString()),
        bloodGroup: arg['bloodGroup']?.toString() ?? '',
        careId: (arg['careIdNumber'] ?? arg['patientNumber'] ?? arg['careId'] ?? '').toString(),
        allergies: (arg['allergies'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        chronicConditions:
            (arg['chronicConditions'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        avatarUrl: arg['photoUrl']?.toString() ?? arg['avatarUrl']?.toString(),
        clinicalSubjectType: isFamily ? 'FAMILY_MEMBER' : 'SELF',
        clinicalSubjectId: arg['clinicalSubjectId']?.toString() ?? id,
        familyMemberId: fmId,
        bookingAccountId: arg['bookingAccountId']?.toString(),
        guardianName: arg['guardianName']?.toString(),
        relationship: arg['relationship']?.toString(),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final arg = patientArg ?? ModalRoute.of(context)?.settings.arguments;
    final rawPatient = _resolveVerifiedPatient(arg);

    if (rawPatient == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        appBar: _buildTopAppBar(context),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.qr_code_scanner_rounded,
                  size: 56,
                  color: Color(0xFF7A7583),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Verification Data Unavailable',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF191C1D),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'No verified patient or dependent identity was provided. Please scan a valid CareID QR code.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    color: Color(0xFF494552),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushReplacementNamed(
                      context,
                      AppRoutes.cameraPermission,
                    );
                  },
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Scan Another QR'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final patientName = rawPatient.name;
    final hvId = _formatHvId(rawPatient.careId);
    final bloodGroup = _formatBloodGroup(rawPatient.bloodGroup);
    final patientAge = rawPatient.age > 0 ? '${rawPatient.age} Years' : 'Not Specified';

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: _buildTopAppBar(context),
      bottomNavigationBar: AppBottomNav(
        currentIndex: 0, // Home tab active as shown in Figma
        onTap: (index) {
          switch (index) {
            case 0:
              Navigator.pushNamed(context, AppRoutes.dashboard);
              break;
            case 1:
              Navigator.pushNamed(context, AppRoutes.patientDirectory);
              break;
            case 2:
              Navigator.pushNamed(context, AppRoutes.appointmentsOverview);
              break;
            case 3:
              Navigator.pushNamed(context, AppRoutes.doctorProfile);
              break;
          }
        },
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0.0, 0.5, 1.0],
            colors: [
              Color(0xFFFFF7ED), // rgb(255, 247, 237)
              Color(0xFFF5F3FF), // rgb(245, 243, 255)
              Color(0xFFF8F9FA),
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              children: [
                // 1. Success Header Area (Node 10:747)
                const SizedBox(height: 12),
                _buildSuccessHeader(isPet: rawPatient.clinicalSubjectType.toUpperCase() == 'PET'),
                const SizedBox(height: 28),

                // 2. Central Verification Card (Node 10:759)
                _buildCentralVerificationCard(
                  context: context,
                  patient: rawPatient,
                  patientName: patientName,
                  hvId: hvId,
                  bloodGroup: bloodGroup,
                  patientAge: patientAge,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- Top App Bar (Node 10:733) ---
  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF8F9FA),
          boxShadow: [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 1,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: SafeArea(
          bottom: false,
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Back Button (Node 10:735)
                GestureDetector(
                  onTap: () => Navigator.maybePop(context),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.arrow_back_rounded,
                      size: 22,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                ),

                // CareID Logo (Node 10:739)
                Image.asset(
                  'assets/images/careid_appbar_clean.png',
                  width: 98,
                  height: 22.05,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Text(
                    'CareID',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),

                // Notification Bell (Node 10:740)
                GestureDetector(
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.notificationCenter,
                  ),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.notifications_none_rounded,
                      size: 22,
                      color: Color(0xFF28006D),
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

  // --- 1. Success Header (Node 10:747) ---
  Widget _buildSuccessHeader({bool isPet = false}) {
    return Column(
      children: [
        // Verified Success Icon Badge (Node 10:750)
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: const Color(0xFF006971),
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 15,
                offset: Offset(0, 10),
              ),
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 6,
                offset: Offset(0, 4),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.verified_user_rounded,
            size: 52,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 20),

        // Title: Patient Verified (Node 10:756)
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
          ).createShader(bounds),
          child: Text(
            isPet ? 'Pet Identified' : 'Patient Verified',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: Colors.white, // Color is masked by shader
              letterSpacing: -0.5,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 10),

        // Subtitle (Node 10:758)
        Text(
          isPet
              ? 'Veterinary identity check complete. Authorized\npet clinical records are now accessible for\nyour review.'
              : 'Secure identity check complete. Encrypted\nhealth records are now accessible for your\nclinical review.',
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            fontWeight: FontWeight.w400,
            color: Color(0xFF494552),
            height: 1.5,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // --- 2. Central Verification Card (Node 10:759) ---
  Widget _buildCentralVerificationCard({
    required BuildContext context,
    required Patient patient,
    required String patientName,
    required String hvId,
    required String bloodGroup,
    required String patientAge,
  }) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 448),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Patient Profile Header (Node 10:760)
          Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Avatar with cyan ring (Node 10:767)
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF76F1FF),
                      width: 4,
                    ),
                  ),
                  child: PatientAvatarHelper.buildAvatar(
                    name: patientName,
                    photoUrl: patient.avatarUrl,
                    radius: 44,
                  ),
                ),

                // Verified Badge at bottom right of avatar (Node 10:768)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: const Color(0xFF006971),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1A000000),
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Patient Name (Node 10:762)
          Text(
            patientName,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),

          // HV-ID (Node 10:764)
          Text(
            patient.clinicalSubjectType.toUpperCase() == 'PET'
                ? (patient.relationship ?? patient.careId)
                : hvId,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF7A7583),
              letterSpacing: 0.6,
            ),
            textAlign: TextAlign.center,
          ),
          if (patient.clinicalSubjectType.toUpperCase() == 'PET') ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8DDFF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: const Text(
                    'VETERINARY PATIENT',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4B2AAD),
                    ),
                  ),
                ),
              ],
            ),
            if (patient.guardianName != null &&
                patient.guardianName!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Guardian: ${patient.guardianName}',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  color: Color(0xFF494552),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
          if (patient.isFamilyMember) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8DDFF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: const Text(
                    'FAMILY_MEMBER',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4B2AAD),
                    ),
                  ),
                ),
                if (patient.relationship != null &&
                    patient.relationship!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F5),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      patient.relationship!,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF494552),
                      ),
                    ),
                  ),
              ],
            ),
            if (patient.guardianName != null &&
                patient.guardianName!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Booked / Managed by ${patient.guardianName}',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  color: Color(0xFF494552),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
          const SizedBox(height: 20),

          // Divider
          const Divider(color: Color(0xFFCBC4D4), height: 1, thickness: 1),
          const SizedBox(height: 20),

          // Clinical Quick Info Grid (Node 10:770)
          Row(
            children: [
              // Left Tile: Species (for Pet) / Blood Group (for Human)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        patient.clinicalSubjectType.toUpperCase() == 'PET'
                            ? 'Species'
                            : 'Blood Group',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF494552),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            patient.clinicalSubjectType.toUpperCase() == 'PET'
                                ? Icons.pets_rounded
                                : Icons.water_drop_rounded,
                            size: 16,
                            color: patient.clinicalSubjectType.toUpperCase() == 'PET'
                                ? const Color(0xFF28006D)
                                : const Color(0xFFBA1A1A),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              patient.clinicalSubjectType.toUpperCase() == 'PET'
                                  ? _formatSpecies(patient.bloodGroup)
                                  : bloodGroup,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF191C1D),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // Right Tile: Weight (for Pet) / Patient Age (for Human)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        patient.clinicalSubjectType.toUpperCase() == 'PET'
                            ? 'Weight'
                            : 'Patient Age',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF494552),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            patient.clinicalSubjectType.toUpperCase() == 'PET'
                                ? Icons.monitor_weight_outlined
                                : Icons.calendar_today_rounded,
                            size: 15,
                            color: const Color(0xFF006971),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              patient.clinicalSubjectType.toUpperCase() == 'PET'
                                  ? _formatWeight(patient.weightKg)
                                  : patientAge,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF191C1D),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Access Badge Banner (Node 10:785)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0x1A3F1D8B), // rgba(63, 29, 139, 0.1)
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF3F1D8B)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: const [
                      Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: Color(0xFF28006D),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Verified Doctor Access',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF28006D),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF28006D),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: const Text(
                    'ACTIVE',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFCFBDFF),
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Action Buttons (Node 10:793)
          // Primary Button: Open Patient Profile (Node 10:794)
          Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFA44CFF), // #A44CFF
                  Color(0xFF5B14B8), // #5B14B8
                ],
              ),
              borderRadius: BorderRadius.circular(9999),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x335B14B8),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(9999),
                onTap: () {
                  if (patient.clinicalSubjectType.toUpperCase() == 'PET') {
                    Navigator.pushReplacementNamed(
                      context,
                      AppRoutes.petRecords,
                      arguments: {
                        'petId': patient.id,
                        'patient': patient,
                        'source': 'qr_scan',
                        'lockedToPet': true,
                      },
                    );
                    return;
                  }
                  showDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Patient QR Scanned Successfully'),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Patient: ${patient.name}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (patient.isFamilyMember) ...[
                            const SizedBox(height: 4),
                            Text(
                              patient.relationship != null &&
                                      patient.relationship!.isNotEmpty
                                  ? 'FAMILY_MEMBER • ${patient.relationship}'
                                  : 'FAMILY_MEMBER',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF4B2AAD),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (patient.guardianName != null &&
                                patient.guardianName!.isNotEmpty)
                              Text(
                                'Booked / Managed by ${patient.guardianName}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF494552),
                                ),
                              ),
                          ],
                          const SizedBox(height: 8),
                          const Text('What would you like to view?'),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                          },
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            Navigator.pushReplacementNamed(
                              context,
                              AppRoutes.medicalRecords,
                              arguments: patient,
                            );
                          },
                          child: const Text('View Patient Records'),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            Navigator.pushReplacementNamed(
                              context,
                              AppRoutes.patientProfile,
                              arguments: patient,
                            );
                          },
                          child: const Text('View Patient Profile'),
                        ),
                      ],
                    ),
                  );
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      patient.clinicalSubjectType.toUpperCase() == 'PET'
                          ? 'View Profile'
                          : 'Open Patient Profile',
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Secondary Button: Scan Another QR (Node 10:798)
          Container(
            width: double.infinity,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(9999),
              border: Border.all(color: const Color(0xFF7A7583)),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(9999),
                onTap: () {
                  Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.cameraPermission,
                  );
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.qr_code_scanner_rounded,
                      size: 20,
                      color: Color(0xFF28006D),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Scan Another QR',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
