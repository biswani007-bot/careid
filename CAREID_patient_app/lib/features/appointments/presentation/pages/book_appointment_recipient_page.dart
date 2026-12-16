import 'package:flutter/material.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../data/appointments_repository.dart';
import '../../domain/models/appointment_models.dart';

class BookAppointmentRecipientPage extends StatefulWidget {
  final Doctor? doctor;
  final Map<String, dynamic>? pet;

  const BookAppointmentRecipientPage({super.key, this.doctor, this.pet});

  @override
  State<BookAppointmentRecipientPage> createState() =>
      _BookAppointmentRecipientPageState();
}

class _BookAppointmentRecipientPageState
    extends State<BookAppointmentRecipientPage> {
  String _recipientType = 'SELF';
  List<Map<String, dynamic>> _familyMembers = [];
  Map<String, dynamic>? _selectedMember;
  bool _loadingMembers = false;
  String? _loadError;

  List<Map<String, dynamic>> _pets = [];
  Map<String, dynamic>? _selectedPet;
  bool _loadingPets = false;
  String? _petsLoadError;

  bool get _isVeterinary => widget.doctor?.isVeterinary == true;

  @override
  void initState() {
    super.initState();
    _selectedPet = widget.pet;
    if (_isVeterinary) {
      _fetchPets();
    }
  }

  Future<void> _fetchPets() async {
    setState(() {
      _loadingPets = true;
      _petsLoadError = null;
    });
    try {
      final res = await ApiClient().get('/pets');
      final raw = res.data;
      final list = raw is List
          ? raw.whereType<Map<String, dynamic>>().toList()
          : (raw is Map && raw['data'] is List)
              ? (raw['data'] as List).whereType<Map<String, dynamic>>().toList()
              : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _pets = list;
        if (_selectedPet == null && list.length == 1) {
          _selectedPet = list.first;
        }
        _loadingPets = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingPets = false;
        _petsLoadError = e.toString();
      });
    }
  }

  Future<void> _fetchFamilyMembers() async {
    setState(() {
      _loadingMembers = true;
      _loadError = null;
    });
    try {
      final res = await ApiClient().get('/family/members');
      final raw = res.data;
      final list = raw is List
          ? raw.whereType<Map<String, dynamic>>().toList()
          : (raw is Map && raw['data'] is List)
              ? (raw['data'] as List).whereType<Map<String, dynamic>>().toList()
              : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _familyMembers = list;
        _loadingMembers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMembers = false;
        _loadError = e.toString();
      });
    }
  }

  void _onContinue() {
    if (_isVeterinary) {
      if (_selectedPet == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a pet')),
        );
        return;
      }
      Navigator.pushNamed(
        context,
        AppRoutes.bookAppointmentType,
        arguments: {
          if (widget.doctor != null) 'doctor': widget.doctor,
          if (widget.doctor != null) 'doctorId': widget.doctor!.id,
          'pet': _selectedPet,
          if (_selectedPet!['id'] != null)
            'petId': _selectedPet!['id'].toString(),
          'recipientType': 'PET',
          'stepNumber': 2,
        },
      );
      return;
    }

    if (_recipientType == 'FAMILY_MEMBER' && _selectedMember == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a family member')),
      );
      return;
    }

    final familyMemberId = _recipientType == 'FAMILY_MEMBER'
        ? (_selectedMember?['id']?.toString() ??
            _selectedMember?['patientProfileId']?.toString())
        : null;
    final patientName = _recipientType == 'FAMILY_MEMBER'
        ? (_selectedMember?['fullName']?.toString() ??
            _selectedMember?['name']?.toString() ??
            'Family Member')
        : null;
    final relationship = _recipientType == 'FAMILY_MEMBER'
        ? (_selectedMember?['relationship']?.toString() ?? '')
        : null;

    AppointmentsRepository.instance.pendingRecipientType = _recipientType;
    AppointmentsRepository.instance.pendingFamilyMemberId = familyMemberId;
    AppointmentsRepository.instance.pendingPatientName = patientName;
    AppointmentsRepository.instance.pendingRelationship = relationship;

    Navigator.pushNamed(
      context,
      AppRoutes.bookAppointmentType,
      arguments: {
        if (widget.doctor != null) 'doctor': widget.doctor,
        if (widget.pet != null) 'pet': widget.pet,
        'recipientType': _recipientType,
        'stepNumber': 2,
        if (familyMemberId != null) 'familyMemberId': familyMemberId,
        if (patientName != null) 'patientName': patientName,
        if (relationship != null && relationship.isNotEmpty)
          'relationship': relationship,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isVeterinary) {
      return Scaffold(
        appBar: AppBar(title: const Text('Select Pet for Appointment')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loadingPets)
              const Center(child: CircularProgressIndicator())
            else if (_petsLoadError != null)
              Column(
                children: [
                  Text('Failed to load pets: $_petsLoadError'),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _fetchPets,
                    child: const Text('Retry'),
                  ),
                ],
              )
            else if (_pets.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Text(
                        'No registered pets found. Register a pet to continue.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, AppRoutes.addPet),
                        child: const Text('Register Pet'),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._pets.map((p) {
                final id = p['id']?.toString();
                final selectedId = _selectedPet?['id']?.toString();
                final isSelected = id != null && id == selectedId;
                final name = p['name']?.toString() ?? 'Pet';
                final species = p['species']?.toString() ?? 'PET';
                final breed = p['breed']?.toString() ?? '';
                return Card(
                  color: isSelected ? const Color(0xFFEDE7F6) : null,
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.pets, color: Color(0xFF28006D)),
                    ),
                    title: Text(name),
                    subtitle: Text(
                      '$species${breed.isNotEmpty ? ' • $breed' : ''}',
                    ),
                    trailing: isSelected
                        ? const Icon(Icons.check_circle, color: Color(0xFF28006D))
                        : null,
                    onTap: () => setState(() => _selectedPet = p),
                  ),
                );
              }),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                key: const Key('recipient_continue_button'),
                onPressed: _onContinue,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF28006D),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Continue'),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Who is this appointment for?')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _optionCard(
            key: const Key('recipient_self_card'),
            title: 'Myself',
            subtitle: 'Book an appointment for yourself.',
            icon: Icons.person_outline,
            selected: _recipientType == 'SELF',
            onTap: () => setState(() {
              _recipientType = 'SELF';
              _selectedMember = null;
            }),
          ),
          const SizedBox(height: 12),
          _optionCard(
            key: const Key('recipient_family_card'),
            title: 'Family Member',
            subtitle: 'Book an appointment for someone in your family.',
            icon: Icons.family_restroom_outlined,
            selected: _recipientType == 'FAMILY_MEMBER',
            onTap: () {
              setState(() => _recipientType = 'FAMILY_MEMBER');
              if (_familyMembers.isEmpty && !_loadingMembers) {
                _fetchFamilyMembers();
              }
            },
          ),
          if (_recipientType == 'FAMILY_MEMBER') ...[
            const SizedBox(height: 16),
            if (_loadingMembers)
              const Center(child: CircularProgressIndicator())
            else if (_loadError != null)
              Column(
                children: [
                  Text('Failed to load family members: $_loadError'),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _fetchFamilyMembers,
                    child: const Text('Retry'),
                  ),
                ],
              )
            else if (_familyMembers.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Text(
                        'No family members found. Add a family member to continue.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => Navigator.pushNamed(context, '/family'),
                        child: const Text('Go to Family Management'),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._familyMembers.map((m) {
                final id = m['id']?.toString() ?? m['patientProfileId']?.toString();
                final selectedId =
                    _selectedMember?['id']?.toString() ??
                    _selectedMember?['patientProfileId']?.toString();
                final isSelected = id != null && id == selectedId;
                final name =
                    m['fullName']?.toString() ?? m['name']?.toString() ?? 'Member';
                final rel = m['relationship']?.toString() ?? 'Family Member';
                return Card(
                  color: isSelected ? const Color(0xFFEDE7F6) : null,
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'F'),
                    ),
                    title: Text(name),
                    subtitle: Text(rel),
                    trailing: isSelected
                        ? const Icon(Icons.check_circle, color: Color(0xFF28006D))
                        : null,
                    onTap: () => setState(() => _selectedMember = m),
                  ),
                );
              }),
          ],
          const SizedBox(height: 24),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              key: const Key('recipient_continue_button'),
              onPressed: _onContinue,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
              ),
              child: const Text('Continue'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _optionCard({
    Key? key,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Card(
      key: key,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? const Color(0xFF28006D) : Colors.grey.shade300,
          width: selected ? 2 : 1,
        ),
      ),
      child: ListTile(
        leading: Icon(icon, color: const Color(0xFF28006D)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: selected
            ? const Icon(Icons.radio_button_checked, color: Color(0xFF28006D))
            : const Icon(Icons.radio_button_off),
        onTap: onTap,
      ),
    );
  }
}
