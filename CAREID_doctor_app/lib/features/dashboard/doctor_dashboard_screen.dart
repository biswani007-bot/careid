import 'dart:async';
import '../../core/network/api_client.dart';
import '../../core/theme/app_responsive.dart';
import '../../core/utils/appointment_metrics.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/doctor_avatar_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../core/services/session_service.dart';
import '../../data/services/careid_api_services.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart';

class DoctorDashboardScreen extends StatefulWidget {
  final DateTime Function()? clock;

  const DoctorDashboardScreen({super.key, this.clock});

  static String resolveGreeting(DateTime localTime) {
    final hour = localTime.hour;
    if (hour >= 5 && hour < 12) return 'Good Morning';
    if (hour >= 12 && hour < 17) return 'Good Afternoon';
    if (hour >= 17 && hour < 21) return 'Good Evening';
    return 'Good Night';
  }

  /// Formats a doctor's name with the `Dr.` prefix exactly once.
  static String formatDoctorDisplayName(String rawName) {
    var trimmed = rawName.trim();
    while (RegExp(r'^dr\.?\s+', caseSensitive: false).hasMatch(trimmed)) {
      trimmed = trimmed.replaceFirst(
        RegExp(r'^dr\.?\s+', caseSensitive: false),
        '',
      ).trim();
    }
    if (trimmed.isEmpty) return 'Dr. Doctor';
    return 'Dr. $trimmed';
  }

  @override
  State<DoctorDashboardScreen> createState() => _DoctorDashboardScreenState();
}

class _DoctorDashboardScreenState extends State<DoctorDashboardScreen>
    with WidgetsBindingObserver {
  int _selectedQueueTab = 0; // 0: Waiting, 1: In Progress, 2: Done
  String _doctorName = '';
  String _doctorTitle = '';
  String _doctorHospital = '';
  late String _greeting;
  Timer? _greetingTimer;
  int _unreadNotifications = 0;
  int _referralsCount = 0;
  int _todayPatientsCount = 0;
  int _criticalCount = 0;
  final int _pendingLabReportsCount = 0;
  final int _pendingPrescriptionsCount = 0;
  List<Patient> _livePatients = [];
  List<Patient> _recentPatients = [];
  bool _isLoading = true;
  bool _isVeterinarian = false;
  String? _dashboardError;
  String? _appointmentsError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _greeting = DoctorDashboardScreen.resolveGreeting(
      (widget.clock ?? DateTime.now)().toLocal(),
    );
    _greetingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _refreshGreeting();
    });
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
    );
    _loadLiveDashboardData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _greetingTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshGreeting();
    }
  }

  void _refreshGreeting() {
    final next = DoctorDashboardScreen.resolveGreeting(
      (widget.clock ?? DateTime.now)().toLocal(),
    );
    if (next != _greeting && mounted) {
      setState(() => _greeting = next);
    }
  }

  bool _isLoadingDashboard = false;

  Future<void> _loadLiveDashboardData() async {
    if (_isLoadingDashboard) return;
    _isLoadingDashboard = true;
    if (mounted) {
      setState(() {
        _isLoading = true;
        _dashboardError = null;
      });
    }

    try {
      final session = SessionService();
      final isVetSession = await session.isVeterinarianSession();
      final sessionMeta = await Future.wait<dynamic>([
        session.getDoctorName(),
        session.getDoctorSpecialization(),
        session.getDoctorFacility(),
        session.getDoctorPracticeType(),
        session.getRecentPatientIds(),
      ]);

      final cachedName = sessionMeta[0] as String;
      final cachedTitle = sessionMeta[1] as String;
      final cachedHosp = sessionMeta[2] as String;
      String practiceType = sessionMeta[3] as String;
      final recentIds = sessionMeta[4] as List<String>;

      if (mounted) {
        setState(() {
          _isVeterinarian = isVetSession;
          if (cachedName.isNotEmpty) {
            _doctorName = cachedName.startsWith('Dr. ')
                ? cachedName.substring(4)
                : cachedName;
          }
          if (cachedTitle.isNotEmpty) _doctorTitle = cachedTitle;
          if (cachedHosp.isNotEmpty) _doctorHospital = cachedHosp;
        });
      }

      DoctorProfile? profileRes;
      List<dynamic>? outgoingRes;
      List<dynamic>? incomingRes;
      List<dynamic>? notifsRes;
      List<AppointmentModel>? appointmentsRes;
      List<PetItem>? vetPetsRes;
      String? loadErr;

      if (isVetSession) {
        List<VeterinaryAppointmentItem>? vetAptsRes;
        await Future.wait([
          DoctorService().getMyProfile().then((v) {
            profileRes = v;
          }).catchError((e) {
            if (e is ApiException && e.statusCode == 401) {
              loadErr ??= 'Session expired. Please sign in again.';
            } else if (e is ApiException && e.statusCode == 403) {
              loadErr ??=
                  'Account access restricted (${e.message}). Please check approval status.';
            } else if (e is ApiException && e.statusCode == 0) {
              loadErr ??= 'Network unavailable: ${e.message}';
            } else if (e is ApiException && e.statusCode == 408) {
              loadErr ??= 'Request timeout (408): ${e.message}';
            } else if (e is ApiException && e.statusCode >= 500) {
              loadErr ??= 'Server unavailable (${e.statusCode}): ${e.message}';
            } else if (e is ApiException) {
              loadErr ??= 'Request error (${e.statusCode}): ${e.message}';
            } else {
              loadErr ??=
                  'Unable to connect to CareID server. Check connection and retry.';
            }
          }),
          NotificationService().getNotifications(limit: 20).then((v) {
            notifsRes = v;
          }).catchError((_) {}),
          PetService().getVeterinaryPetsDirectory(limit: 50).then((v) {
            vetPetsRes = v;
          }).catchError((e) {
            if (e is ApiException && e.statusCode == 403) {
              loadErr ??=
                  'Veterinary license verification required before accessing pet records.';
            }
          }),
          PetService().getAssignedPetAppointments(limit: 50).then((v) {
            vetAptsRes = v;
          }).catchError((_) {}),
        ]);

        int unread = _unreadNotifications;
        int critical = _criticalCount;
        if (notifsRes != null) {
          unread = notifsRes!.where((n) => n.status != 'READ').length;
          critical = notifsRes!
              .where((n) =>
                  (n.notificationType ?? '').toUpperCase() == 'CRITICAL' ||
                  (n.notificationType ?? '').toUpperCase() == 'ALERT')
              .length;
        }

        final mappedPets = (vetPetsRes ?? []).map((pet) {
          final shortId = pet.id.length >= 4
              ? pet.id.substring(0, 4).toUpperCase()
              : '0000';
          return Patient(
            id: pet.id,
            name: '${pet.name} (${pet.species})',
            age: pet.age ?? 0,
            gender: pet.gender ?? 'Unknown',
            bloodGroup: pet.breed ?? 'Mixed',
            careId: 'PET-$shortId',
            queueStatus: 'done',
            scheduledTime: 'Pet Registry',
            primaryComplaint: pet.breed ?? pet.species,
          );
        }).toList();

        final activeApts = (vetAptsRes ?? []).where((a) {
          final st = a.status.trim().toUpperCase();
          return st != 'CANCELLED' && st != 'NO_SHOW';
        }).toList();

        final mappedQueue = activeApts.map((a) {
          final shortId = a.petId.length >= 4
              ? a.petId.substring(0, 4).toUpperCase()
              : '0000';
          final st = a.status.trim().toUpperCase();
          final qStatus = st == 'COMPLETED'
              ? 'done'
              : (st == 'IN_PROGRESS' ? 'in_progress' : 'waiting');
          final guardian = (a.guardianName ?? '').trim().isNotEmpty
              ? 'Guardian: ${a.guardianName}'
              : a.species;
          return Patient(
            id: a.petId,
            name: '${a.petName} (${a.species})',
            age: 0,
            gender: a.species,
            bloodGroup: a.status,
            careId: 'PET-$shortId',
            queueStatus: qStatus,
            scheduledTime: '${a.appointmentDate} • ${a.startTime}',
            primaryComplaint: (a.reason ?? '').trim().isNotEmpty ? a.reason! : guardian,
          );
        }).toList();

        if (mounted) {
          setState(() {
            if (profileRes != null) {
              _doctorName = profileRes!.fullName.startsWith('Dr. ')
                  ? profileRes!.fullName.substring(4)
                  : profileRes!.fullName;
              _doctorTitle = profileRes!.primarySpecialization;
            }
            _unreadNotifications = unread;
            _criticalCount = critical;
            _todayPatientsCount = activeApts.length;
            _referralsCount = mappedPets.length;
            _livePatients = mappedQueue;
            _recentPatients = mappedPets;
            if (loadErr != null) {
              _dashboardError ??= loadErr;
            }
            _isLoading = false;
          });
        }
        return;
      }

      final now = DateTime.now();
      final todayStr = formatLocalCalendarDate(now);
      String? appointmentsErr;

      Future<List<AppointmentModel>> fetchTodaysAppointments() async {
        final List<AppointmentModel> allToday = [];
        final seenIds = <String>{};
        int page = 1;
        while (true) {
          final pageList = await AppointmentService().getMyAppointments(
            page: page,
            limit: 50,
            fromDate: todayStr,
            toDate: todayStr,
          );
          if (pageList.isEmpty) break;
          for (final apt in pageList) {
            if (seenIds.add(apt.id)) {
              allToday.add(apt);
            }
          }
          if (pageList.length < 50 || page >= 20) break;
          page++;
        }
        return allToday;
      }

      await Future.wait([
        DoctorService().getMyProfile().then((v) {
          profileRes = v;
        }).catchError((e) {
          if (e is ApiException && e.statusCode == 401) {
            loadErr ??= 'Session expired. Please sign in again.';
          } else if (e is ApiException && e.statusCode == 403) {
            loadErr ??=
                'Account access restricted (${e.message}). Please check approval status.';
          } else if (e is ApiException && e.statusCode == 0) {
            loadErr ??= 'Network unavailable: ${e.message}';
          } else if (e is ApiException && e.statusCode == 408) {
            loadErr ??= 'Request timeout (408): ${e.message}';
          } else if (e is ApiException && e.statusCode >= 500) {
            loadErr ??= 'Server unavailable (${e.statusCode}): ${e.message}';
          } else if (e is ApiException) {
            loadErr ??= 'Request error (${e.statusCode}): ${e.message}';
          } else {
            loadErr ??=
                'Unable to connect to CareID server. Check connection and retry.';
          }
        }),
        ReferralService().getOutgoingReferrals().then((v) {
          outgoingRes = v;
        }).catchError((e) {
          if (e is ApiException && e.statusCode == 401) {
            loadErr ??= 'Session expired. Please sign in again.';
          }
        }),
        ReferralService().getIncomingReferrals().then((v) {
          incomingRes = v;
        }).catchError((_) {}),
        NotificationService().getNotifications(limit: 20).then((v) {
          notifsRes = v;
        }).catchError((_) {}),
        fetchTodaysAppointments().then((v) {
          appointmentsRes = v;
        }).catchError((e) {
          appointmentsErr = e is ApiException
              ? 'Unable to load appointments (${e.statusCode})'
              : 'Unable to load today\'s appointments';
        }),
      ]);

      if (profileRes != null) {
        practiceType = profileRes!.clinicalPracticeType ?? practiceType;
      }

      final uniqueRefIds = <String>{};
      if (outgoingRes != null) {
        for (final r in outgoingRes!) {
          uniqueRefIds.add(r.id.toString());
        }
      }
      if (incomingRes != null) {
        for (final r in incomingRes!) {
          uniqueRefIds.add(r.id.toString());
        }
      }

      int unread = _unreadNotifications;
      int critical = _criticalCount;
      if (notifsRes != null) {
        unread = notifsRes!.where((n) => n.status != 'READ').length;
        critical = notifsRes!
            .where((n) =>
                (n.notificationType ?? '').toUpperCase() == 'CRITICAL' ||
                (n.notificationType ?? '').toUpperCase() == 'ALERT')
            .length;
      }

      List<Patient> mappedQueue = const [];
      int todayCount = 0;
      if (appointmentsRes != null && appointmentsErr == null) {
        final todayAppointments = appointmentsRes!
            .where((apt) =>
                extractCalendarDate(apt.appointmentDate) == todayStr &&
                isEligibleDailyStatus(apt.status))
            .toList();
        todayCount = countUniquePatientsForDate(todayAppointments, todayStr);
        mappedQueue = todayAppointments.map((apt) {
          final isVet =
              practiceType.toUpperCase().contains('VET') || apt.pet != null;
          final String name;
          final int age;
          final String gender;
          final String bloodGroup;
          final String careId;
          final String? photoUrl;
          final String complaint = apt.reason?.isNotEmpty == true
              ? apt.reason!
              : (apt.bookedServiceName?.isNotEmpty == true
                  ? apt.bookedServiceName!
                  : 'Consultation');

          if (isVet && apt.pet != null) {
            final petName = apt.pet!['name']?.toString() ?? 'Pet';
            final species = apt.pet!['species']?.toString() ?? 'Animal';
            final petId = apt.pet!['id']?.toString() ?? '';
            name = '$petName ($species)';
            age = 3;
            gender = apt.pet!['gender']?.toString() ?? 'Unknown';
            bloodGroup = apt.pet!['breed']?.toString() ?? 'Mixed';
            careId =
                'PET-${petId.length >= 4 ? petId.substring(0, 4).toUpperCase() : '0000'}';
            photoUrl = null;
          } else if (apt.patient != null) {
            final fn = apt.patient!['firstName']?.toString() ?? '';
            final ln = apt.patient!['lastName']?.toString() ?? '';
            final pid = apt.patient!['id']?.toString() ?? '';
            final mrn = apt.patient!['mrn']?.toString();
            final dobStr = apt.patient!['dateOfBirth']?.toString();
            final fallbackName =
                '$fn $ln'.trim().isNotEmpty ? '$fn $ln'.trim() : 'Patient';
            name = apt.displayPatientName.isNotEmpty
                ? apt.displayPatientName
                : fallbackName;
            age = PatientAvatarHelper.calculateAge(null, dobStr);
            gender = PatientAvatarHelper.formatGender(
                apt.patient!['gender']?.toString());
            bloodGroup = PatientAvatarHelper.formatBloodGroup(
                apt.patient!['bloodGroup']?.toString());
            careId = mrn?.isNotEmpty == true
                ? mrn!
                : 'CID-${pid.length >= 4 ? pid.substring(0, 4).toUpperCase() : '0000'}';
            photoUrl = apt.patient!['photoUrl']?.toString() ??
                apt.patient!['avatarUrl']?.toString();
          } else {
            name = 'Patient ${apt.appointmentNumber ?? ''}';
            age = 35;
            gender = 'Unknown';
            bloodGroup = 'O+';
            careId = apt.appointmentNumber ?? '';
            photoUrl = null;
          }

          final queueStatus =
              (apt.status == 'COMPLETED' || apt.status == 'DONE')
                  ? 'done'
                  : (apt.status == 'IN_PROGRESS' ? 'in_progress' : 'waiting');

          final profileId = apt.patientProfileId ?? apt.id;
          return Patient(
            id: profileId,
            name: name,
            age: age,
            gender: gender,
            bloodGroup: bloodGroup,
            careId: careId,
            queueStatus: queueStatus,
            scheduledTime:
                apt.startTime.isNotEmpty ? apt.startTime : '10:00 AM',
            primaryComplaint: complaint,
            isCritical: apt.status == 'EMERGENCY' ||
                complaint.toLowerCase().contains('critical') ||
                complaint.toLowerCase().contains('tachycardia'),
            avatarUrl: photoUrl,
          );
        }).toList();
      }

      List<Patient> recents = const [];
      if (recentIds.isNotEmpty) {
        final missingIds = <String>[];
        final resolvedMap = <String, Patient>{};
        for (final id in recentIds.take(5)) {
          final found = mappedQueue.where((p) => p.id == id).firstOrNull;
          if (found != null) {
            resolvedMap[id] = found;
          } else {
            missingIds.add(id);
          }
        }
        if (missingIds.isNotEmpty) {
          await Future.wait(
            missingIds.map((id) async {
              try {
                final raw = await DoctorService().getPatientById(id);
                if (raw.isNotEmpty) {
                  final fn = raw['firstName']?.toString() ?? '';
                  final ln = raw['lastName']?.toString() ?? '';
                  final fullName = '$fn $ln'.trim().isNotEmpty
                      ? '$fn $ln'.trim()
                      : 'Patient';
                  final rawPhoto = (raw['photoUrl'] ??
                          raw['avatarUrl'] ??
                          raw['profilePhotoUrl'])
                      ?.toString()
                      .trim();
                  final resolvedPhotoUrl = (rawPhoto != null &&
                          rawPhoto.isNotEmpty &&
                          rawPhoto.toLowerCase() != 'null')
                      ? rawPhoto
                      : null;
                  resolvedMap[id] = Patient(
                    id: id,
                    name: fullName,
                    age: 35,
                    gender: raw['gender']?.toString() ?? 'Unknown',
                    bloodGroup: raw['bloodGroup']?.toString() ?? 'O+',
                    careId: raw['mrn']?.toString() ??
                        'CID-${id.substring(0, 4).toUpperCase()}',
                    queueStatus: 'done',
                    scheduledTime: 'Recent',
                    primaryComplaint: 'Clinical Visit',
                    avatarUrl: resolvedPhotoUrl,
                  );
                }
              } catch (_) {}
            }),
          );
        }
        recents = recentIds
            .take(5)
            .map((id) => resolvedMap[id])
            .whereType<Patient>()
            .toList();
      }

      if (mounted) {
        setState(() {
          if (profileRes != null) {
            _doctorName = profileRes!.fullName.startsWith('Dr. ')
                ? profileRes!.fullName.substring(4)
                : profileRes!.fullName;
            _doctorTitle = profileRes!.primarySpecialization;
            DoctorAvatarWidget.syncFromProfile(
              photoUrl: profileRes!.profilePhotoUrl,
              doctorName: profileRes!.fullName,
              authToken: SessionService().cachedAccessToken,
            );
          }
          if (outgoingRes != null || incomingRes != null) {
            _referralsCount = uniqueRefIds.length;
          }
          _unreadNotifications = unread;
          _criticalCount = critical;
          _appointmentsError = appointmentsErr;
          if (appointmentsErr == null && appointmentsRes != null) {
            _todayPatientsCount = todayCount;
            _livePatients = mappedQueue;
          } else if (appointmentsErr != null) {
            _todayPatientsCount = 0;
            _livePatients = const [];
          }
          if (recents.isNotEmpty) {
            _recentPatients = recents;
          }
          if (loadErr != null) {
            _dashboardError ??= loadErr;
          }
          _isLoading = false;
        });
      }
    } finally {
      _isLoadingDashboard = false;
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<Patient> get _filteredPatients {
    if (_selectedQueueTab == 0) {
      return _livePatients.where((p) => p.queueStatus == 'waiting').toList();
    } else if (_selectedQueueTab == 1) {
      return _livePatients.where((p) => p.queueStatus == 'in_progress').toList();
    } else {
      return _livePatients.where((p) => p.queueStatus == 'done').toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      extendBody: false,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: _buildTopAppBar(context),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFF7ED), // rgb(255, 247, 237)
              Color(0xFFF5F3FF), // rgb(245, 243, 255)
            ],
            stops: [0.0, 0.5],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: const Color(0xFF28006D),
            onRefresh: _loadLiveDashboardData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
              AppResponsive.horizontalPadding(context),
              0,
              AppResponsive.horizontalPadding(context),
              AppResponsive.bottomNavClearance(context) + 32,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Section 1: Top Greeting (Figma 10:360)
                _buildGreetingSection(),
                const SizedBox(height: 20),

                if (_dashboardError != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFDAD6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBA1A1A).withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.cloud_off_rounded, color: Color(0xFFBA1A1A), size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _dashboardError!,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF410002),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            if (_dashboardError?.contains('Session expired') == true) {
                              Navigator.pushNamedAndRemoveUntil(
                                context,
                                AppRoutes.login,
                                (route) => false,
                              );
                            } else {
                              _loadLiveDashboardData();
                            }
                          },
                          child: Text(
                            _dashboardError?.contains('Session expired') == true ? 'Sign In' : 'Retry',
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFBA1A1A),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ] else
                  const SizedBox(height: 11),

                // Section 2: Stats Row (Figma 10:365)
                _buildStatsSection(context),
                const SizedBox(height: 31),

                // Section 3: Primary Quick Actions (Figma 10:393)
                _buildQuickActionsSection(context),
                const SizedBox(height: 32),

                // Section 4: Live Queue (Figma 10:413)
                _buildLiveQueueSection(context),
                const SizedBox(height: 32),

                // Section 6: Recently Viewed (Figma 10:493)
                _buildRecentlyViewedSection(context),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
        ),
      ),
      bottomNavigationBar: _buildBottomNavShell(context),
      ),
    );
  }

  // --- Top App Bar (Figma Node 10:350) ---
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FA),
        border: Border(bottom: BorderSide(color: Color(0xFFCBC4D4), width: 1)),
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SizedBox(
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Left: Doctor Avatar (Figma 10:351, 40x40 circle)
                Positioned(
                  left: 0,
                  child: GestureDetector(
                    onTap: () =>
                        Navigator.pushNamed(context, AppRoutes.doctorProfile),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFE8DDFF),
                        border: Border.all(
                          color: const Color(0x3328006D),
                          width: 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: const DoctorAvatarWidget(size: 36),
                    ),
                  ),
                ),

                // Center: CareID Horizontal Brand Wordmark (Figma 10:354, 98x22)
                GestureDetector(
                  onTap: () {},
                  child: Image.asset(
                    'assets/images/careid_appbar_clean.png',
                    width: 98,
                    height: 22,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RichText(
                          text: const TextSpan(
                            children: [
                              TextSpan(
                                text: 'Care',
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF191C1D),
                                  letterSpacing: -0.5,
                                ),
                              ),
                              TextSpan(
                                text: 'ID',
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF00A3AD),
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 16,
                          height: 16,
                          decoration: const BoxDecoration(
                            color: Color(0xFF00A3AD),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.fingerprint_rounded,
                              color: Colors.white,
                              size: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Right: Notification Bell Button (Figma 10:355, 40x40 circle)
                Positioned(
                  right: 0,
                  child: GestureDetector(
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.notificationCenter,
                    ),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(shape: BoxShape.circle),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const Icon(
                            Icons.notifications_none_rounded,
                            size: 24,
                            color: Color(0xFF28006D),
                          ),
                          // Red badge indicator (Figma 10:358, 8x8 circle)
                          if (_unreadNotifications > 0)
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: const Color(0xFFBA1A1A),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFF8F9FA),
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ],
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

  // --- Section 1: Top Greeting (Figma Node 10:360) ---
  Widget _buildGreetingSection() {
    final formattedDoctorName =
        DoctorDashboardScreen.formatDoctorDisplayName(_doctorName);
    final doctorTitleDisplay = _doctorTitle.isNotEmpty
        ? _doctorTitle
        : (_isVeterinarian ? 'Veterinary Practitioner' : 'Clinical Practitioner');
    final doctorHospitalDisplay = _doctorHospital.isNotEmpty ? ' • $_doctorHospital' : '';
    final heroSize = AppResponsive.heroFontSize(context);

    return Padding(
      padding: EdgeInsets.only(top: AppResponsive.isCompact(context) ? 16 : 24, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
            ).createShader(bounds),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greeting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: heroSize,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formattedDoctorName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: heroSize,
                    fontWeight: FontWeight.w600,
                    height: 1.22,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$doctorTitleDisplay$doctorHospitalDisplay',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w400,
              height: 24 / 16,
              color: Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }

  // --- Section 2: Stats Row (Figma Node 10:365) ---
  Widget _buildStatsSection(BuildContext context) {
    final hasLoadErr = _appointmentsError != null || _dashboardError != null;
    final todayCountDisplay = _isLoading
        ? '...'
        : (hasLoadErr ? '--' : '$_todayPatientsCount');
    final referralsCountDisplay = _isLoading
        ? '...'
        : (_dashboardError != null ? '--' : '$_referralsCount');
    final criticalCountDisplay = _isLoading
        ? '...'
        : (_dashboardError != null ? '--' : '$_criticalCount');

    return Column(
      children: [
        // Stat 1: Today's Patients / Pet Appointments (Figma 10:366)
        _buildStatCard(
          icon: Icons.people_alt_rounded,
          iconBg: const Color(0xFFE8DDFF),
          iconColor: const Color(0xFF28006D),
          label: _isVeterinarian ? 'PET APPOINTMENTS' : "TODAY'S PATIENTS",
          value: todayCountDisplay,
          valueColor: _appointmentsError != null
              ? const Color(0xFFBA1A1A)
              : const Color(0xFF28006D),
          bgColor: Colors.white,
          borderColor: _appointmentsError != null
              ? const Color(0xFFFFDAD6)
              : const Color(0xFFCBC4D4),
          onTap: () async {
            if (_appointmentsError != null) {
              _loadLiveDashboardData();
              return;
            }
            await Navigator.pushNamed(context, AppRoutes.appointmentsOverview);
            if (mounted) _loadLiveDashboardData();
          },
        ),
        const SizedBox(height: 16),

        // Stat 2: Review Referrals / Pet Patients (Figma 10:375)
        _buildStatCard(
          icon: _isVeterinarian ? Icons.pets_rounded : Icons.access_time_rounded,
          iconBg: const Color(0xFF87F3FF),
          iconColor: const Color(0xFF006971),
          label: _isVeterinarian ? 'PET PATIENTS' : 'REVIEW REFERRALS',
          value: referralsCountDisplay,
          valueColor: const Color(0xFF006971),
          bgColor: Colors.white,
          borderColor: const Color(0xFFCBC4D4),
          onTap: () => Navigator.pushNamed(
            context,
            _isVeterinarian ? AppRoutes.petRecords : AppRoutes.referralDashboard,
          ),
        ),
        const SizedBox(height: 16),

        // Stat 3: Critical (Figma 10:384)
        _buildStatCard(
          icon: Icons.priority_high_rounded,
          iconBg: const Color(0xFFBA1A1A),
          iconColor: Colors.white,
          label: 'CRITICAL',
          value: criticalCountDisplay,
          valueColor: const Color(0xFFBA1A1A),
          labelColor: const Color(0xFF93000A),
          bgColor: const Color(0xFFFFDAD6),
          borderColor: const Color(0x1ABA1A1A),
          onTap: () =>
              Navigator.pushNamed(context, AppRoutes.notificationCenter),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required String value,
    required Color valueColor,
    Color labelColor = const Color(0xFF494552),
    required Color bgColor,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(21),
            child: Row(
              children: [
                // 48x48 Circular Icon Container
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Center(child: Icon(icon, color: iconColor, size: 22)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.6,
                          height: 16 / 12,
                          color: labelColor,
                        ),
                      ),
                      Text(
                        value,
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          height: 32 / 24,
                          color: valueColor,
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
    );
  }

  // --- Section 3: Primary Quick Actions (Figma Node 10:393) ---
  Widget _buildQuickActionsSection(BuildContext context) {
    final isCompact = AppResponsive.isCompact(context);
    final actionHPad = isCompact ? 18.0 : 24.0;
    final titleSize = isCompact ? 17.0 : 19.0;

    return Column(
      children: [
        // Button 1: Find Patient / Find Pet Patient (Figma 10:394, Gradient)
        Container(
          constraints: const BoxConstraints(minHeight: 62),
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
            ),
            borderRadius: BorderRadius.circular(9999),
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
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(9999),
              onTap: () => Navigator.pushNamed(
                context,
                _isVeterinarian ? AppRoutes.petRecords : AppRoutes.patientSearch,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: actionHPad, vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      _isVeterinarian
                          ? Icons.pets_rounded
                          : Icons.person_search_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isVeterinarian ? 'Find Pet Patient' : 'Find Patient',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: titleSize,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            _isVeterinarian
                                ? 'Open Pet Medical Records'
                                : 'Search by Name or ID',
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w400,
                              height: 1.35,
                              color: Color(0xCCFFFFFF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Button 2: Scan QR (Figma 10:403, Solid Teal)
        Container(
          constraints: const BoxConstraints(minHeight: 62),
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF006971),
            borderRadius: BorderRadius.circular(9999),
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
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(9999),
              onTap: () =>
                  Navigator.pushNamed(context, AppRoutes.cameraPermission),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: actionHPad, vertical: 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scan QR',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: titleSize,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                              color: Colors.white,
                            ),
                          ),
                          const Text(
                            'Launch visit interface',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w400,
                              height: 1.35,
                              color: Color(0xCCFFFFFF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_isVeterinarian)
          _buildOutlinedActionPill(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'Pet Owner Messages',
            subtitle: 'Open two-way clinical chat',
            accentColor: const Color(0xFF0066CC),
            actionHPad: actionHPad,
            isCompact: isCompact,
            onTap: () => Navigator.pushNamed(context, AppRoutes.patientMessages),
          )
        else
          _buildActionGrid(context, isCompact: isCompact),
      ],
    );
  }

  Widget _buildActionGrid(
    BuildContext context, {
    required bool isCompact,
  }) {
    const gap = 12.0;
    final cardMinHeight = isCompact ? 124.0 : 128.0;

    return Column(
      key: const Key('doctor_dashboard_action_grid'),
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _buildActionGridCard(
                  key: const Key('dashboard_action_patient_messages'),
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'Patient Messages',
                  gradientColors: const [Color(0xFF2B8AFF), Color(0xFF0056B3)],
                  minHeight: cardMinHeight,
                  isCompact: isCompact,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.patientMessages),
                ),
              ),
              const SizedBox(width: gap),
              Expanded(
                child: _buildActionGridCard(
                  key: const Key('dashboard_action_create_offer'),
                  icon: Icons.add_circle_outline_rounded,
                  title: 'Create Treatment Offer',
                  gradientColors: const [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                  minHeight: cardMinHeight,
                  isCompact: isCompact,
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.treatmentOfferCreate,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: gap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _buildActionGridCard(
                  key: const Key('dashboard_action_treatment_offers'),
                  icon: Icons.assignment_outlined,
                  title: 'Treatment Offers',
                  gradientColors: const [Color(0xFF0D8F98), Color(0xFF005A61)],
                  minHeight: cardMinHeight,
                  isCompact: isCompact,
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.treatmentOffers,
                  ),
                ),
              ),
              const SizedBox(width: gap),
              Expanded(
                child: _buildActionGridCard(
                  key: const Key('dashboard_action_accepted_offers'),
                  icon: Icons.verified_outlined,
                  title: 'Accepted Treatment Offers Queue',
                  gradientColors: const [Color(0xFF10B981), Color(0xFF047857)],
                  minHeight: cardMinHeight,
                  isCompact: isCompact,
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.acceptedTreatmentOffers,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionGridCard({
    Key? key,
    required IconData icon,
    required String title,
    required List<Color> gradientColors,
    required double minHeight,
    required bool isCompact,
    required VoidCallback onTap,
  }) {
    return Container(
      key: key,
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(20),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          splashColor: Colors.white.withValues(alpha: 0.18),
          highlightColor: Colors.white.withValues(alpha: 0.08),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 12,
              vertical: 14,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: isCompact ? 13.5 : 14.0,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOutlinedActionPill({
    required IconData icon,
    required String title,
    String? subtitle,
    required Color accentColor,
    required double actionHPad,
    required bool isCompact,
    required VoidCallback onTap,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: accentColor, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(9999),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: actionHPad, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: accentColor,
                  size: 22,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: isCompact ? 15.5 : 16.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      if (subtitle != null && subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: Color(0xFF64748B),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: accentColor,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- Section 4: Live Queue (Figma Node 10:413) ---
  Widget _buildLiveQueueSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live Queue Header & Filter Tabs (Figma 10:414)
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            // Left: Title "Live Queue" & "View All"
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  _isVeterinarian ? 'Pet Queue' : 'Live Queue',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    height: 28 / 20,
                    color: Color(0xFF191C1D),
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    await Navigator.pushNamed(
                      context,
                      AppRoutes.appointmentsOverview,
                    );
                    if (mounted) _loadLiveDashboardData();
                  },
                  child: const Text(
                    'View All',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      height: 18 / 14,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
              ],
            ),

            // Right: Filter Tabs (Waiting, In Progress, Done)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDEEEF),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildQueueTabItem('Waiting', 0),
                    _buildQueueTabItem('In Progress', 1),
                    _buildQueueTabItem('Done', 2),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Patient Queue Cards
        if (_filteredPatients.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24),
            alignment: Alignment.center,
            child: Text(
              _isVeterinarian
                  ? 'No pet appointments in this queue'
                  : 'No patients in this queue',
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                color: Color(0xFF494552),
              ),
            ),
          )
        else
          ..._filteredPatients.map(
            (patient) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildPatientCard(context, patient),
            ),
          ),
      ],
    );
  }

  Widget _buildQueueTabItem(String title, int index) {
    final bool isSelected = _selectedQueueTab == index;
    final String displayTitle = title == 'In Progress' ? 'In\nProgress' : title;
    return GestureDetector(
      onTap: () => setState(() => _selectedQueueTab = index),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: title == 'In Progress' ? 12 : 14,
          vertical: title == 'In Progress' ? 4 : 8,
        ),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9999),
          boxShadow: isSelected
              ? const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    blurRadius: 2,
                    offset: Offset(0, 1),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          displayTitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            height: 1.15,
            color: isSelected
                ? const Color(0xFF28006D)
                : const Color(0xFF494552),
          ),
        ),
      ),
    );
  }

  Color _getPatientAvatarBg(String name) {
    if (name.contains('Arthur')) return const Color(0xFFD3E4FD);
    if (name.contains('Sarah')) return const Color(0xFFE8DDFF);
    if (name.contains('Liam')) return const Color(0xFFCCE8E9);
    return const Color(0xFFEDEEEF);
  }

  Color _getPatientAvatarTextColor(String name) {
    if (name.contains('Arthur')) return const Color(0xFF00468B);
    if (name.contains('Sarah')) return const Color(0xFF28006D);
    if (name.contains('Liam')) return const Color(0xFF004F55);
    return const Color(0xFF28006D);
  }

  String _getPatientSubtitle(Patient patient) {
    if (patient.name == 'Arthur Miller') {
      return 'Scheduled: 09:00\nAM • Tachycardia';
    }
    if (patient.name == 'Sarah Jenkins') {
      return 'Scheduled: 09:30 AM •\nAnnual Review';
    }
    if (patient.name == 'Liam Carter') {
      return 'Scheduled: 10:15 AM •\nPost-Op Check';
    }
    return 'Scheduled: ${patient.scheduledTime}\n${patient.primaryComplaint.split('&').first.trim()}';
  }

  Widget _buildPatientAvatar(Patient patient) {
    return PatientAvatarHelper.buildAvatar(
      name: patient.name,
      photoUrl: patient.avatarUrl,
      radius: 28,
      backgroundColor: _getPatientAvatarBg(patient.name),
      textColor: _getPatientAvatarTextColor(patient.name),
      fontSize: 18,
    );
  }

  Widget _buildPatientCard(BuildContext context, Patient patient) {
    final isCritical = patient.isCritical;
    final subtitle = _getPatientSubtitle(patient);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            if (isCritical)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 4, color: const Color(0xFFBA1A1A)),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.patientProfile,
                  arguments: patient,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isCritical ? 24 : 21,
                    20,
                    20,
                    20,
                  ),
                  child: Row(
                    children: [
                      // Avatar with Critical Badge Dot (Figma 10:430, 10:433)
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          _buildPatientAvatar(patient),
                          if (isCritical)
                            Positioned(
                              top: -2,
                              right: -2,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFBA1A1A),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFF8F9FA),
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 16),

                      // Patient Details (Figma 10:436, 10:450, 10:461)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    patient.name,
                                    style: const TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF191C1D),
                                    ),
                                    maxLines: 2,
                                  ),
                                ),
                                if (isCritical) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFDAD6),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'CRITICAL',
                                      style: TextStyle(
                                        fontFamily: 'Plus Jakarta Sans',
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.5,
                                        color: Color(0xFFBA1A1A),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                height: 1.35,
                                color: Color(0xFF494552),
                              ),
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Start Button (Figma 10:444 & 10:455)
                      GestureDetector(
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.patientProfile,
                          arguments: patient,
                        ),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            gradient: isCritical
                                ? const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0xFFA44CFF),
                                      Color(0xFF5B14B8),
                                    ],
                                  )
                                : null,
                            color: isCritical ? null : const Color(0xFFEDEEEF),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Start',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: isCritical
                                  ? Colors.white
                                  : const Color(0xFF28006D),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Section 5: Pending Tasks (Figma Node 10:469) ---
  Widget _buildPendingTasksSection(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFE7E8E9),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Checkmark icon + "Pending Tasks"
          const Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                size: 20,
                color: Color(0xFF191C1D),
              ),
              SizedBox(width: 8),
              Text(
                'Pending Tasks',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF191C1D),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Task 1: Review Lab Report (Figma 10:475)
          _buildPendingTaskItem(
            context: context,
            title: 'Review Lab Report',
            count: _pendingLabReportsCount > 0 ? '$_pendingLabReportsCount' : '2',
            icon: Icons.biotech_rounded,
            iconBg: const Color(0xFFE8DDFF),
            iconColor: const Color(0xFF28006D),
            onTap: () => Navigator.pushNamed(context, AppRoutes.uploadCenter),
          ),
          const SizedBox(height: 8),

          // Task 2: Sign Prescriptions (Figma 10:484)
          _buildPendingTaskItem(
            context: context,
            title: 'Sign Prescriptions',
            count: _pendingPrescriptionsCount > 0 ? '$_pendingPrescriptionsCount' : '4',
            icon: Icons.description_outlined,
            iconBg: const Color(0xFF87F3FF),
            iconColor: const Color(0xFF006971),
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.prescriptionHistory),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingTaskItem({
    required BuildContext context,
    required String title,
    required String count,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                // 40x40 Icon container
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(child: Icon(icon, color: iconColor, size: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.1,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                ),
                // 24x24 Circle Count Badge (Figma 10:482, 10:491)
                Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: Color(0xFF3F1D8B),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    count,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFAB8EFD),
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

  // --- Section 6: Recently Viewed (Figma Node 10:493) ---
  Widget _buildRecentlyViewedSection(BuildContext context) {
    final recentList = _recentPatients;
    if (recentList.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isVeterinarian ? 'Pet Patients' : 'Recently Viewed',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
            ),
            alignment: Alignment.center,
            child: Text(
              _isVeterinarian
                  ? 'No pet patients assigned yet'
                  : 'No recently viewed patients in this session',
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF494552),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            _isVeterinarian ? 'Pet Patients' : 'Recently Viewed',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: recentList.length,
            separatorBuilder: (context, index) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final patient = recentList[index];
              final isHighlight = index == 0;
              final name = patient.name;
              final id = patient.careId;
              final bg = _getPatientAvatarBg(name);
              final textColor = _getPatientAvatarTextColor(name);

              return GestureDetector(
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    _isVeterinarian
                        ? AppRoutes.petRecords
                        : AppRoutes.patientProfile,
                    arguments: _isVeterinarian
                        ? {'petId': patient.id, 'patient': patient}
                        : patient,
                  );
                },
                child: SizedBox(
                  width: 72,
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isHighlight
                                ? const Color(0xFF28006D)
                                : const Color(0xFFCBC4D4),
                            width: 2,
                          ),
                          color: bg,
                        ),
                        child: ClipOval(
                          child: PatientAvatarHelper.buildAvatar(
                            name: name,
                            photoUrl: patient.avatarUrl,
                            radius: 30,
                            backgroundColor: bg,
                            textColor: textColor,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        name,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF191C1D),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        id,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 10,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF494552),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // --- Bottom Navigation Shell (Figma Node 10:323, 10:324) ---
  Widget _buildBottomNavShell(BuildContext context) {
    return AppBottomNav(
      currentIndex: 0,
      isVeterinarian: _isVeterinarian,
    );
  }
}
