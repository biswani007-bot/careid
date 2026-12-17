import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../../profile/data/patient_profile_service.dart';

/// Page 5: Health_info (Figma node 20:30900)
///
/// Onboarding Step 3 of 6: Personal & Clinical Profile
/// Provides a comprehensive clinical intake screen for blood group, height/weight,
/// medical history, allergies, current medications, surgical procedures,
/// and family history with pixel-level fidelity to the Figma canvas.
class HealthInfoPage extends StatefulWidget {
  const HealthInfoPage({super.key});

  @override
  State<HealthInfoPage> createState() => _HealthInfoPageState();
}

class _HealthInfoPageState extends State<HealthInfoPage> {
  // Top Header State
  String _selectedLanguage = 'EN';

  // Section 1: Basic Health Information
  String _selectedBloodGroup = '';
  String _heightUnit = 'cm'; // 'cm' or 'ft & in'
  String _weightUnit = 'kg'; // 'kg' or 'lb'
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;

  // Section 2: Medical History (multi-select)
  final Set<String> _selectedMedicalHistory = {'None of these'};
  bool _medicalHistoryTouched = false;

  // Section 3: Allergies
  String _activeAllergyCategory = 'No known allergies';
  final List<String> _recordedAllergies = [];
  bool _allergiesTouched = false;

  // Section 4: Current Medications
  bool _noMedications = false;
  final List<Map<String, String>> _medications = [];

  // Section 5: Previous Surgeries
  bool _noSurgeries = false;
  final List<Map<String, String>> _surgeries = [];

  // Section 6: Family Health History (multi-select)
  final Set<String> _selectedFamilyHistory = {};

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _heightController = TextEditingController();
    _weightController = TextEditingController();
    _loadExistingHealthInfo();
  }

  Future<void> _loadExistingHealthInfo() async {
    try {
      final res = await PatientProfileService.instance.getFullProfile();
      if (!res.isSuccess || res.data == null || !mounted) return;
      var map = res.data!;
      if (map['data'] is Map) {
        map = Map<String, dynamic>.from(map['data'] as Map);
      }

      String bg = map['bloodGroup']?.toString() ?? '';
      bg = switch (bg) {
        'O_POSITIVE' => 'O+',
        'O_NEGATIVE' => 'O-',
        'A_POSITIVE' => 'A+',
        'A_NEGATIVE' => 'A-',
        'B_POSITIVE' => 'B+',
        'B_NEGATIVE' => 'B-',
        'AB_POSITIVE' => 'AB+',
        'AB_NEGATIVE' => 'AB-',
        _ => bg,
      };

      setState(() {
        if (bg.isNotEmpty) _selectedBloodGroup = bg;

        final h = map['heightCm'];
        if (h is num && h > 0) {
          _heightUnit = 'cm';
          _heightController.text = h == h.roundToDouble() ? h.toInt().toString() : h.toStringAsFixed(1);
        }

        final w = map['weightKg'];
        if (w is num && w > 0) {
          _weightUnit = 'kg';
          _weightController.text = w == w.roundToDouble() ? w.toInt().toString() : w.toStringAsFixed(1);
        }

        if (map['chronicConditions'] is List) {
          final loadedConditions = (map['chronicConditions'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (loadedConditions.isNotEmpty) {
            _selectedMedicalHistory
              ..clear()
              ..addAll(loadedConditions);
            _medicalHistoryTouched = true;
          }
        }

        if (map['knownAllergies'] is List) {
          final loadedAllergies = (map['knownAllergies'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (loadedAllergies.isNotEmpty) {
            _recordedAllergies
              ..clear()
              ..addAll(loadedAllergies);
            _activeAllergyCategory = 'Medication';
            _allergiesTouched = true;
          }
        }

        if (map['currentMedications'] is List) {
          _medications.clear();
          for (final raw in map['currentMedications'] as List) {
            if (raw is Map) {
              final m = Map<String, dynamic>.from(raw);
              final name = (m['name'] ?? '').toString().trim();
              if (name.isEmpty) continue;
              final strength = (m['strength'] ?? '').toString().trim();
              final dosage = (m['dosage'] ?? '').toString().trim();
              final frequency = (m['frequency'] ?? '').toString().trim();
              final timing = (m['timing'] ?? '').toString().trim();
              final schedule = (m['schedule'] ?? '').toString().trim().isNotEmpty
                  ? (m['schedule'] ?? '').toString().trim()
                  : [dosage, frequency, timing].where((s) => s.isNotEmpty).join(' • ');
              _medications.add({
                'name': strength.isNotEmpty && !name.contains(strength) ? '$name $strength' : name,
                'strength': strength,
                'dosage': dosage,
                'frequency': frequency,
                'timing': timing,
                'schedule': schedule,
              });
            }
          }
        }

        if (map['previousSurgeries'] is List) {
          _surgeries.clear();
          for (final raw in map['previousSurgeries'] as List) {
            if (raw is String && raw.trim().isNotEmpty) {
              _surgeries.add({'name': raw.trim(), 'year': '', 'month': ''});
            } else if (raw is Map) {
              final m = Map<String, dynamic>.from(raw);
              final name = (m['name'] ?? '').toString().trim();
              final year = (m['year'] ?? '').toString().trim();
              final month = (m['month'] ?? '').toString().trim();
              if (name.isNotEmpty) {
                _surgeries.add({'name': name, 'year': year, 'month': month});
              }
            }
          }
        }

        if (map['familyHealthHistory'] is List) {
          _selectedFamilyHistory
            ..clear()
            ..addAll((map['familyHealthHistory'] as List)
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty));
        }
      });
    } catch (_) {
      // Leave form empty if initial fetch fails.
    }
  }

  double? _parseHeightCm() {
    final raw = _heightController.text.trim();
    if (raw.isEmpty) return null;
    if (_heightUnit == 'cm') {
      final v = double.tryParse(raw);
      return (v != null && v >= 30 && v <= 280) ? v : null;
    }
    // Support formats like 5'10, 5 10, or decimal feet 5.8
    final ftIn = RegExp(r"^(\d+)[\s'’ft]+(\d+)?").firstMatch(raw);
    if (ftIn != null) {
      final ft = double.tryParse(ftIn.group(1) ?? '') ?? 0;
      final inch = double.tryParse(ftIn.group(2) ?? '') ?? 0;
      final cm = (ft * 12 + inch) * 2.54;
      return (cm >= 30 && cm <= 280) ? double.parse(cm.toStringAsFixed(1)) : null;
    }
    final ftDec = double.tryParse(raw);
    if (ftDec != null) {
      final cm = ftDec * 30.48;
      return (cm >= 30 && cm <= 280) ? double.parse(cm.toStringAsFixed(1)) : null;
    }
    return null;
  }

  double? _parseWeightKg() {
    final raw = _weightController.text.trim();
    if (raw.isEmpty) return null;
    final v = double.tryParse(raw);
    if (v == null || v <= 0) return null;
    final kg = _weightUnit == 'kg' ? v : v * 0.45359237;
    return (kg >= 1 && kg <= 500) ? double.parse(kg.toStringAsFixed(1)) : null;
  }

  Future<void> _showCustomConditionDialog({
    required String title,
    required String hint,
    required Set<String> targetSet,
    required String clearNoneLabel,
    VoidCallback? onSaved,
  }) async {
    final ctrl = TextEditingController();
    String? errorText;
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: hint,
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final val = ctrl.text.trim();
                if (val.isEmpty) {
                  setDlgState(() => errorText = 'Please enter a condition');
                  return;
                }
                Navigator.pop(ctx, val);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 350), ctrl.dispose);
    if (saved != null && mounted) {
      setState(() {
        targetSet.remove(clearNoneLabel);
        targetSet.remove('Other');
        targetSet.add(saved);
        onSaved?.call();
      });
    }
  }

  Future<bool> _confirmClear(String title, String message) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _showAllergyDialog({int? editIndex, String? forcedCategory}) async {
    final existing = editIndex != null ? _recordedAllergies[editIndex] : null;
    String initialAllergen = existing ?? '';
    String initialReaction = '';
    if (existing != null && existing.contains('(') && existing.endsWith(')')) {
      final idx = existing.lastIndexOf('(');
      initialAllergen = existing.substring(0, idx).trim();
      initialReaction = existing.substring(idx + 1, existing.length - 1).trim();
    }
    final allergenCtrl = TextEditingController(text: initialAllergen);
    final reactionCtrl = TextEditingController(text: initialReaction);
    String category = forcedCategory ??
        (_activeAllergyCategory == 'No known allergies' ? 'Medication' : _activeAllergyCategory);
    String? errorText;
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing == null ? 'Add Allergy' : 'Edit Allergy'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const ['Medication', 'Food', 'Environmental', 'Other']
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) category = v;
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: allergenCtrl,
                decoration: InputDecoration(
                  labelText: 'Allergen *',
                  errorText: errorText,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reactionCtrl,
                decoration: const InputDecoration(labelText: 'Reaction (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final allergen = allergenCtrl.text.trim();
                if (allergen.isEmpty) {
                  setDlgState(() => errorText = 'Please enter an allergen or trigger');
                  return;
                }
                final reaction = reactionCtrl.text.trim();
                final label = reaction.isNotEmpty ? '$allergen ($reaction)' : allergen;
                Navigator.pop(ctx, label);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 350), () {
      allergenCtrl.dispose();
      reactionCtrl.dispose();
    });
    if (saved != null && mounted) {
      setState(() {
        _activeAllergyCategory = category;
        _allergiesTouched = true;
        _recordedAllergies.remove('No known allergies');
        if (editIndex != null) {
          _recordedAllergies[editIndex] = saved;
        } else if (!_recordedAllergies.contains(saved)) {
          _recordedAllergies.add(saved);
        }
      });
    }
  }

  Future<void> _showMedicationDialog({int? editIndex}) async {
    final existing = editIndex != null ? _medications[editIndex] : null;
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final strengthCtrl = TextEditingController(text: existing?['strength'] ?? '');
    final dosageCtrl = TextEditingController(text: existing?['dosage'] ?? '');
    final freqCtrl = TextEditingController(text: existing?['frequency'] ?? '');
    final timingCtrl = TextEditingController(text: existing?['timing'] ?? '');

    final saved = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Medication' : 'Edit Medication'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Medication Name *'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: strengthCtrl,
                decoration: const InputDecoration(labelText: 'Strength (e.g. 20mg)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: dosageCtrl,
                decoration: const InputDecoration(labelText: 'Dosage (e.g. 1 tablet)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: freqCtrl,
                decoration: const InputDecoration(labelText: 'Frequency (e.g. daily)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: timingCtrl,
                decoration: const InputDecoration(labelText: 'Timing (e.g. Evening)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final strength = strengthCtrl.text.trim();
              final dosage = dosageCtrl.text.trim();
              final frequency = freqCtrl.text.trim();
              final timing = timingCtrl.text.trim();
              final display = strength.isNotEmpty && !name.contains(strength) ? '$name $strength' : name;
              final schedule = [dosage, frequency, timing].where((s) => s.isNotEmpty).join(' • ');
              Navigator.pop(ctx, {
                'name': display,
                'strength': strength,
                'dosage': dosage,
                'frequency': frequency,
                'timing': timing,
                'schedule': schedule,
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 350), () {
      nameCtrl.dispose();
      strengthCtrl.dispose();
      dosageCtrl.dispose();
      freqCtrl.dispose();
      timingCtrl.dispose();
    });

    if (saved != null && mounted) {
      setState(() {
        _noMedications = false;
        if (editIndex != null) {
          _medications[editIndex] = saved;
        } else {
          _medications.add(saved);
        }
      });
    }
  }

  static const List<String> _monthOptions = [
    'Unknown',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  String _formatSurgeryLabel(Map<String, String> surg) {
    final name = (surg['name'] ?? '').trim();
    final month = (surg['month'] ?? '').trim();
    final year = (surg['year'] ?? '').trim();
    if (month.isNotEmpty && month != 'Unknown' && year.isNotEmpty) {
      return '$name ($month $year)';
    }
    if (year.isNotEmpty) return '$name ($year)';
    if (month.isNotEmpty && month != 'Unknown') return '$name ($month)';
    return name;
  }

  Future<void> _showSurgeryDialog({int? editIndex}) async {
    final existing = editIndex != null ? _surgeries[editIndex] : null;
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final yearCtrl = TextEditingController(text: existing?['year'] ?? '');
    String selectedMonth = (existing?['month'] ?? '').isNotEmpty ? existing!['month']! : 'Unknown';
    String? errorText;

    final saved = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing == null ? 'Add Procedure' : 'Edit Procedure'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Procedure Name *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: yearCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Year * (e.g. 2021)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _monthOptions.contains(selectedMonth) ? selectedMonth : 'Unknown',
                  decoration: const InputDecoration(labelText: 'Month'),
                  items: _monthOptions
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) selectedMonth = v;
                  },
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(errorText!, style: const TextStyle(color: Color(0xFFBA1A1A), fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final yearStr = yearCtrl.text.trim();
                if (name.isEmpty) {
                  setDlgState(() => errorText = 'Procedure name is required');
                  return;
                }
                final now = DateTime.now();
                final parsedYear = int.tryParse(yearStr);
                if (parsedYear == null || parsedYear < 1900 || parsedYear > now.year) {
                  setDlgState(() => errorText = 'Enter a valid year (1900–${now.year})');
                  return;
                }
                final monthIdx = _monthOptions.indexOf(selectedMonth);
                if (parsedYear == now.year && monthIdx > 0 && monthIdx > now.month) {
                  setDlgState(() => errorText = 'Procedure date cannot be in the future');
                  return;
                }
                Navigator.pop(ctx, {
                  'name': name,
                  'year': parsedYear.toString(),
                  'month': selectedMonth == 'Unknown' ? '' : selectedMonth,
                });
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 350), () {
      nameCtrl.dispose();
      yearCtrl.dispose();
    });
    if (saved != null && mounted) {
      setState(() {
        _noSurgeries = false;
        if (editIndex != null) {
          _surgeries[editIndex] = saved;
        } else {
          _surgeries.add(saved);
        }
      });
    }
  }

  @override
  void dispose() {
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  void _onSaveAndContinue() async {
    if (_isSaving) return;
    String bg = _selectedBloodGroup;
    if (bg == 'Unknown / Not sure') bg = '';
    if (bg == 'O+') bg = 'O_POSITIVE';
    if (bg == 'O-') bg = 'O_NEGATIVE';
    if (bg == 'A+') bg = 'A_POSITIVE';
    if (bg == 'A-') bg = 'A_NEGATIVE';
    if (bg == 'B+') bg = 'B_POSITIVE';
    if (bg == 'B-') bg = 'B_NEGATIVE';
    if (bg == 'AB+') bg = 'AB_POSITIVE';
    if (bg == 'AB-') bg = 'AB_NEGATIVE';

    final heightCm = _parseHeightCm();
    final weightKg = _parseWeightKg();

    final chronicToPersist = (!_medicalHistoryTouched &&
            _selectedMedicalHistory.length == 1 &&
            _selectedMedicalHistory.contains('None of these'))
        ? <String>[]
        : _selectedMedicalHistory.where((e) => e != 'Other').toList();

    final body = <String, dynamic>{
      if (bg.isNotEmpty) 'bloodGroup': bg,
      if (_allergiesTouched || _recordedAllergies.isNotEmpty)
        'knownAllergies': _recordedAllergies,
      'chronicConditions': chronicToPersist,
      'heightCm': ?heightCm,
      'weightKg': ?weightKg,
      'currentMedications': _noMedications ? <Map<String, String>>[] : _medications,
      'previousSurgeries': _noSurgeries
          ? <Map<String, String>>[]
          : _surgeries
              .map((s) => {
                    'name': s['name'] ?? '',
                    if ((s['year'] ?? '').isNotEmpty) 'year': s['year']!,
                    if ((s['month'] ?? '').isNotEmpty) 'month': s['month']!,
                  })
              .toList(),
      'familyHealthHistory': _selectedFamilyHistory.where((e) => e != 'Other').toList(),
    };

    setState(() => _isSaving = true);
    try {
      final res = await ApiClient.instance.patch('/patients/me/medical-summary', body: body);
      if (!res.isSuccess) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.errorMessage ?? 'Unable to save health information.'),
            backgroundColor: const Color(0xFFBA1A1A),
          ),
        );
        return;
      }
      if (bg.isNotEmpty) {
        await ApiClient.instance.patch('/patients/me/basic', body: {
          'bloodGroup': bg,
        });
      }
      await DemoPatientProfileStore.instance.loadFromBackend();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to save health information. Please try again.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isSaving = false);
    Navigator.of(context).pushNamed(AppRoutes.addInsurance);
  }

  void _onSkipForNow() {
    Navigator.of(context).pushNamed(AppRoutes.addInsurance);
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
              // 1. Top App Bar Header (Figma frame 20:31157)
              _buildTopHeader(),

              const SizedBox(height: 16),

              // 2. Step Progress Indicator ("VERIFICATION STEP" + "Step 3 of 6")
              _buildStepProgressIndicator(),

              const SizedBox(height: 20),

              // 3. Heading & Subtitle
              _buildHeaderSection(),

              const SizedBox(height: 24),

              // 4. Section 1: Basic Health Information
              _buildBasicHealthSection(),

              const SizedBox(height: 24),

              // 5. Section 2: Medical History
              _buildMedicalHistorySection(),

              const SizedBox(height: 24),

              // 6. Section 3: Allergies
              _buildAllergiesSection(),

              const SizedBox(height: 24),

              // 7. Section 4: Current Medications
              _buildCurrentMedicationsSection(),

              const SizedBox(height: 24),

              // 8. Section 5: Previous Surgeries or Major Procedures
              _buildSurgeriesSection(),

              const SizedBox(height: 24),

              // 9. Section 6: Family Health History
              _buildFamilyHistorySection(),

              const SizedBox(height: 24),

              // 10. Section 7: Optional Document Notice Card
              _buildDocumentNoticeCard(),

              const SizedBox(height: 28),

              // 11. Actions & Navigation Buttons
              _buildActionsSection(),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. TOP HEADER (Dead centered logo & right aligned EN/ESP pill)
  // ===========================================================================
  Widget _buildTopHeader() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Dead Center: CareID Logo (CareIDlogo 1, node 20:31158)
          Center(
            child: Image.asset(
              'assets/images/card_id_badge.png',
              height: 24,
              fit: BoxFit.contain,
            ),
          ),

          // Right Aligned: Language Selector Pill (node 20:31159)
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

  // ===========================================================================
  // 2. STEP PROGRESS INDICATOR (Figma frame 20:30904)
  // ===========================================================================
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
                color: const Color(0xFF00696B),
                letterSpacing: 0.6,
              ),
            ),
            Text(
              'Step 3 of 6',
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
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.50, // Step 3 of 6 = 50%
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF28006D),
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 3. HEADER SECTION (Figma frame 20:30913)
  // ===========================================================================
  Widget _buildHeaderSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tell us about your health',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
            letterSpacing: -0.7,
            height: 1.28,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your health history helps Care ID organize your information and provide a more complete health profile.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF494552),
            height: 1.625,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 4. SECTION 1: BASIC HEALTH INFORMATION (Figma frame 20:30919)
  // ===========================================================================
  Widget _buildBasicHealthSection() {
    final bloodGroups = [
      'A+',
      'A-',
      'B+',
      'B-',
      'AB+',
      'AB-',
      'O+',
      'O-',
      'Unknown / Not sure',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title
          Row(
            children: [
              SvgPicture.asset(
                'assets/icons/pulse_health.svg',
                width: 20,
                height: 15,
              ),
              const SizedBox(width: 8),
              Text(
                'Basic Health Information',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Blood Group Label
          Text(
            'Blood Group',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF0B1C30),
            ),
          ),

          const SizedBox(height: 10),

          // Blood Group Chips Wrap
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: bloodGroups.map((group) {
              final isSelected = _selectedBloodGroup == group;
              return GestureDetector(
                onTap: () => setState(() => _selectedBloodGroup = group),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected ? null : const Color(0xFFEFF4FF),
                    gradient: isSelected
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    group,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                      color: isSelected ? Colors.white : const Color(0xFF494552),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 16),

          // Height Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Height',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    _buildUnitToggle(
                      options: const ['cm', 'ft & in'],
                      selected: _heightUnit,
                      onSelect: (val) => setState(() => _heightUnit = val),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: TextField(
                          controller: _heightController,
                          keyboardType: TextInputType.number,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFF0B1C30),
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _heightUnit == 'cm' ? 'cm' : 'ft',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Weight Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Weight',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    _buildUnitToggle(
                      options: const ['kg', 'lb'],
                      selected: _weightUnit,
                      onSelect: (val) => setState(() => _weightUnit = val),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: TextField(
                          controller: _weightController,
                          keyboardType: TextInputType.number,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFF0B1C30),
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _weightUnit,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnitToggle({
    required List<String> options,
    required String selected,
    required ValueChanged<String> onSelect,
  }) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFDCE9FF),
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.map((opt) {
          final isSelected = selected == opt;
          return GestureDetector(
            onTap: () => onSelect(opt),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                opt,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? const Color(0xFF0B1C30) : const Color(0xFF494552),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ===========================================================================
  // 5. SECTION 2: MEDICAL HISTORY (Figma frame 20:30988)
  // ===========================================================================
  Widget _buildMedicalHistorySection() {
    final conditions = [
      'Diabetes',
      'High Blood Pressure',
      'Heart Condition',
      'Asthma',
      'Kidney Condition',
      'Liver Condition',
      'Thyroid Condition',
      'Cancer',
      'High Cholesterol',
      'None of these',
      'Other',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'assets/icons/medical_history.svg',
                width: 18,
                height: 15,
              ),
              const SizedBox(width: 8),
              Text(
                'Medical History',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Select anything that applies to you.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...conditions,
              ..._selectedMedicalHistory.where((c) => !conditions.contains(c)),
            ].map((item) {
              final isSelected = _selectedMedicalHistory.contains(item);
              final isOther = item == 'Other';

              return GestureDetector(
                onTap: () {
                  if (isOther) {
                    _showCustomConditionDialog(
                      title: 'Other Medical Condition',
                      hint: 'Specify medical condition',
                      targetSet: _selectedMedicalHistory,
                      clearNoneLabel: 'None of these',
                      onSaved: () => _medicalHistoryTouched = true,
                    );
                    return;
                  }
                  setState(() {
                    _medicalHistoryTouched = true;
                    if (item == 'None of these') {
                      _selectedMedicalHistory.clear();
                      _selectedMedicalHistory.add('None of these');
                    } else {
                      _selectedMedicalHistory.remove('None of these');
                      if (isSelected) {
                        _selectedMedicalHistory.remove(item);
                      } else {
                        _selectedMedicalHistory.add(item);
                      }
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF00696B) : const Color(0xFFEFF4FF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected ? Colors.white : const Color(0xFF494552),
                        ),
                      ),
                      if (isOther) ...[
                        const SizedBox(width: 4),
                        SvgPicture.asset(
                          'assets/icons/plus_small.svg',
                          width: 9,
                          height: 9,
                          colorFilter: ColorFilter.mode(
                            isSelected ? Colors.white : const Color(0xFF494552),
                            BlendMode.srcIn,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 6. SECTION 3: ALLERGIES (Figma frame 20:31022)
  // ===========================================================================
  Widget _buildAllergiesSection() {
    final categories = [
      'No known allergies',
      'Medication',
      'Food',
      'Environmental',
      'Other',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  SvgPicture.asset(
                    'assets/icons/allergies_alert.svg',
                    width: 20,
                    height: 17,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Allergies',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFD3E4FE),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  '${_recordedAllergies.length} Recorded',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF00696B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Include food, medication, or environmental triggers.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: categories.map((cat) {
              final isActive = _activeAllergyCategory == cat;
              return GestureDetector(
                onTap: () async {
                  if (cat == 'No known allergies') {
                    if (_recordedAllergies.isNotEmpty) {
                      final confirmed = await _confirmClear(
                        'Clear Recorded Allergies?',
                        'Selecting "No known allergies" will clear your recorded allergies.',
                      );
                      if (!confirmed || !mounted) return;
                    }
                    setState(() {
                      _activeAllergyCategory = cat;
                      _allergiesTouched = true;
                      _recordedAllergies.clear();
                    });
                    return;
                  }
                  setState(() {
                    _activeAllergyCategory = cat;
                    _allergiesTouched = true;
                  });
                  if (cat == 'Other') {
                    await _showAllergyDialog(forcedCategory: 'Other');
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: isActive ? const Color(0xFFE8DDFF) : const Color(0xFFEFF4FF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    cat,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                      color: isActive ? const Color(0xFF21005D) : const Color(0xFF494552),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          // Added Allergy Tags
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _recordedAllergies.asMap().entries.map((entry) {
              final idx = entry.key;
              final allergy = entry.value;
              return GestureDetector(
                onTap: () => _showAllergyDialog(editIndex: idx),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFDAD6),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SvgPicture.asset(
                        'assets/icons/allergy_pill.svg',
                        width: 9,
                        height: 12,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        allergy,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF93000A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () async {
                          final confirmed = await _confirmClear(
                            'Remove Allergy?',
                            'Remove "$allergy" from your allergy list?',
                          );
                          if (confirmed && mounted) {
                            setState(() => _recordedAllergies.removeAt(idx));
                          }
                        },
                        behavior: HitTestBehavior.opaque,
                        child: SvgPicture.asset(
                          'assets/icons/remove_tag_x.svg',
                          width: 9,
                          height: 9,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          // Add another allergy button
          GestureDetector(
            onTap: _showAllergyDialog,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFDCE9FF),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.asset(
                    'assets/icons/plus_teal.svg',
                    width: 9,
                    height: 9,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Add another allergy',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF00696B),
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

  // ===========================================================================
  // 7. SECTION 4: CURRENT MEDICATIONS (Figma frame 20:31057)
  // ===========================================================================
  Widget _buildCurrentMedicationsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'assets/icons/medication_section.svg',
                width: 17,
                height: 17,
              ),
              const SizedBox(width: 8),
              Text(
                'Current Medications',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Add medicines you currently take, if any.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 12),
          if (!_noMedications) ...[
            ..._medications.map((med) {
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: Color(0xFF5AF8FB),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SvgPicture.asset(
                        'assets/icons/capsule_cyan.svg',
                        width: 17,
                        height: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            med['name'] ?? '',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            med['schedule'] ?? '',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showMedicationDialog(editIndex: _medications.indexOf(med)),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        child: SvgPicture.asset(
                          'assets/icons/edit_medication.svg',
                          width: 14,
                          height: 14,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _medications.remove(med)),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        child: SvgPicture.asset(
                          'assets/icons/delete_medication.svg',
                          width: 12,
                          height: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            GestureDetector(
              onTap: () => _showMedicationDialog(),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCE9FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      'assets/icons/add_medication_plus.svg',
                      width: 15,
                      height: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Add Medication',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF3F1D8B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          // Checkbox: "I don't currently take any medication"
          GestureDetector(
            onTap: () async {
              final next = !_noMedications;
              if (next && _medications.isNotEmpty) {
                final confirmed = await _confirmClear(
                  'Clear Current Medications?',
                  'Selecting "I don\'t currently take any medication" will clear your entered medications.',
                );
                if (!confirmed || !mounted) return;
              }
              setState(() {
                _noMedications = next;
                if (_noMedications) _medications.clear();
              });
            },
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: _noMedications ? const Color(0xFF28006D) : Colors.white,
                    borderRadius: BorderRadius.circular(2.5),
                    border: Border.all(
                      color: _noMedications ? const Color(0xFF28006D) : const Color(0xFF767676),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _noMedications
                      ? const Icon(Icons.check, size: 12, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "I don't currently take any medication",
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 8. SECTION 5: PREVIOUS SURGERIES (Figma frame 20:31091)
  // ===========================================================================
  Widget _buildSurgeriesSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'assets/icons/surgeries_procedures.svg',
                width: 18,
                height: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Previous Surgeries or Major Procedures',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Document previous operations to keep surgical history intact.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 12),
          if (!_noSurgeries) ...[
            ..._surgeries.asMap().entries.map((entry) {
              final idx = entry.key;
              final surg = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _showSurgeryDialog(editIndex: idx),
                        child: Text(
                          _formatSurgeryLabel(surg),
                          style: GoogleFonts.plusJakartaSans(fontSize: 14),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => _showSurgeryDialog(editIndex: idx),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => setState(() => _surgeries.removeAt(idx)),
                      child: const Icon(Icons.close, size: 16),
                    ),
                  ],
                ),
              );
            }),
          ],
          GestureDetector(
            onTap: () => _showSurgeryDialog(),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SvgPicture.asset(
                    'assets/icons/plus_procedure.svg',
                    width: 11,
                    height: 11,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Add Procedure',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () async {
              final next = !_noSurgeries;
              if (next && _surgeries.isNotEmpty) {
                final confirmed = await _confirmClear(
                  'Clear Recorded Procedures?',
                  'Selecting "I have no previous surgeries or major procedures" will clear your entered procedures.',
                );
                if (!confirmed || !mounted) return;
              }
              setState(() {
                _noSurgeries = next;
                if (_noSurgeries) _surgeries.clear();
              });
            },
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: _noSurgeries ? const Color(0xFF28006D) : Colors.white,
                    borderRadius: BorderRadius.circular(2.5),
                    border: Border.all(
                      color: _noSurgeries ? const Color(0xFF28006D) : const Color(0xFF767676),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _noSurgeries
                      ? const Icon(Icons.check, size: 12, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'I have no previous surgeries or major procedures',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 9. SECTION 6: FAMILY HEALTH HISTORY (Figma frame 20:31108)
  // ===========================================================================
  Widget _buildFamilyHistorySection() {
    final familyConditions = [
      'Heart Disease',
      'Diabetes',
      'High Blood Pressure',
      'Cancer',
      'Stroke',
      'Other',
      'None known',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'assets/icons/family_health.svg',
                width: 22,
                height: 17,
              ),
              const SizedBox(width: 8),
              Text(
                'Family Health History',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Select conditions present in your direct family lines.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...familyConditions,
              ..._selectedFamilyHistory.where((c) => !familyConditions.contains(c)),
            ].map((item) {
              final isSelected = _selectedFamilyHistory.contains(item);

              return GestureDetector(
                onTap: () {
                  if (item == 'Other') {
                    _showCustomConditionDialog(
                      title: 'Other Family History',
                      hint: 'Specify family medical condition',
                      targetSet: _selectedFamilyHistory,
                      clearNoneLabel: 'None known',
                    );
                    return;
                  }
                  setState(() {
                    if (item == 'None known') {
                      _selectedFamilyHistory.clear();
                      _selectedFamilyHistory.add('None known');
                    } else {
                      _selectedFamilyHistory.remove('None known');
                      if (isSelected) {
                        _selectedFamilyHistory.remove(item);
                      } else {
                        _selectedFamilyHistory.add(item);
                      }
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF3F1D8B) : const Color(0xFFEFF4FF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    item,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                      color: isSelected ? Colors.white : const Color(0xFF494552),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 10. SECTION 7: OPTIONAL DOCUMENT NOTICE CARD (Figma frame 20:31131)
  // ===========================================================================
  Widget _buildDocumentNoticeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Color(0xFF56F5F8),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SvgPicture.asset(
              'assets/icons/document_folder.svg',
              width: 17,
              height: 13,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Already have health documents?',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Add past medical documents later directly from CareID. Document upload is not required right now.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF494552),
                    height: 1.625,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 11. ACTIONS & NAVIGATION SECTION (Figma frame 20:31140)
  // ===========================================================================
  Widget _buildActionsSection() {
    return Column(
      children: [
        // Primary Gradient CTA: "Save & Continue →"
        GestureDetector(
          onTap: _onSaveAndContinue,
          child: Container(
            width: double.infinity,
            height: 52,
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
                  color: Color(0x1A000000),
                  blurRadius: 6,
                  offset: Offset(0, 4),
                ),
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Save & Continue',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                SvgPicture.asset(
                  'assets/icons/arrow_right_white.svg',
                  width: 14,
                  height: 14,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Secondary Text Button: "Skip for now"
        GestureDetector(
          onTap: _onSkipForNow,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            child: Text(
              'Skip for now',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF494552),
              ),
            ),
          ),
        ),

        const SizedBox(height: 4),

        // Helper Copy
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Text(
            'You can complete or revise your health history later from CareID.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
              height: 1.33,
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Bottom Security Trust Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFE5EEFF),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                'assets/icons/lock_vault_blue.svg',
                width: 11,
                height: 14,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Your health information is securely stored in CareID.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF494552),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
