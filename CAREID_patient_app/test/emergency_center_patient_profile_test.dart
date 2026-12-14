import 'package:care_id_patient_app/core/widgets/care_id_avatar_image.dart';
import 'package:care_id_patient_app/features/emergency/data/emergency_contacts_service.dart';
import 'package:care_id_patient_app/features/emergency/presentation/pages/emergency_center_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyContactsService extends EmergencyContactsService {
  @override
  Future<List<EmergencyContactItem>> listContacts() async => const [];
}

class _FakeProfileStore extends ChangeNotifier implements DemoPatientProfileStore {
  _FakeProfileStore({
    PatientProfile? profile,
    List<String> knownAllergies = const [],
    List<String> chronicConditions = const [],
    String? lastError,
  })  : _profile = profile ??
            const PatientProfile(
              fullName: '',
              dateOfBirth: '',
              gender: '',
              bloodGroup: '',
              mobile: '',
              email: '',
              address: '',
            ),
        _allergies = knownAllergies,
        _conditions = chronicConditions,
        _error = lastError;

  PatientProfile _profile;
  List<String> _allergies;
  List<String> _conditions;
  String? _error;

  @override
  bool isTestMode = true;

  @override
  PatientProfile get currentProfile => _profile;

  @override
  String get fullName => _profile.fullName;

  @override
  String get dateOfBirth => _profile.dateOfBirth;

  @override
  String get bloodGroup => _profile.bloodGroup;

  @override
  String get avatarAsset => _profile.avatarAsset;

  @override
  List<String> get knownAllergies => List.unmodifiable(_allergies);

  @override
  List<String> get chronicConditions => List.unmodifiable(_conditions);

  @override
  String? get lastError => _error;

  @override
  Future<bool> loadFromBackend() async => _error == null;

  void updateFake({
    PatientProfile? profile,
    List<String>? knownAllergies,
    List<String>? chronicConditions,
    String? lastError,
  }) {
    if (profile != null) _profile = profile;
    if (knownAllergies != null) _allergies = knownAllergies;
    if (chronicConditions != null) _conditions = chronicConditions;
    _error = lastError;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildPage(DemoPatientProfileStore store, {Size size = const Size(393, 852)}) {
    return MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        home: EmergencyCenterPage(
          contactsService: _EmptyContactsService(),
          profileStore: store,
        ),
      ),
    );
  }

  testWidgets('renders Not recorded for missing details and no hardcoded values', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = _FakeProfileStore(
      profile: const PatientProfile(
        fullName: 'Asha Example',
        dateOfBirth: '',
        gender: '',
        bloodGroup: '',
        mobile: '',
        email: '',
        address: '',
        avatarAsset: '',
      ),
    );

    await tester.pumpWidget(buildPage(store));
    await tester.pumpAndSettle();

    expect(find.text('Asha Example'), findsOneWidget);
    expect(find.text('DOB: Not recorded'), findsOneWidget);
    expect(find.text('Blood: Not recorded'), findsOneWidget);
    expect(find.text('No profile photo uploaded'), findsOneWidget);
    expect(find.textContaining('Allergies'), findsNothing);
    expect(find.textContaining('Organ Donor'), findsNothing);
    expect(find.textContaining('Condition'), findsNothing);
    expect(find.text('Penicillin'), findsNothing);
    expect(find.text('Peanuts'), findsNothing);
    expect(find.text('Type 1 Diabetes'), findsNothing);
    expect(find.textContaining('No known allergies'), findsNothing);
    expect(find.textContaining('None recorded'), findsNothing);
    expect(find.byType(CareIDAvatarImage), findsNWidgets(2));
  });

  testWidgets('renders dynamic patient details and updates reactively on store change', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = _FakeProfileStore(
      profile: const PatientProfile(
        fullName: 'Kiran Sample',
        dateOfBirth: '15/08/1992',
        gender: 'Female',
        bloodGroup: 'A+',
        mobile: '+16505550111',
        email: '',
        address: '',
        avatarAsset: '/api/v1/patients/me/photo/file/kiran-v1.png',
      ),
      knownAllergies: const ['Dust'],
      chronicConditions: const ['Asthma'],
    );

    await tester.pumpWidget(buildPage(store));
    await tester.pumpAndSettle();

    expect(find.text('Kiran Sample'), findsOneWidget);
    expect(find.text('DOB: 15/08/1992'), findsOneWidget);
    expect(find.text('Blood: A+'), findsOneWidget);
    expect(find.textContaining('Allergies'), findsNothing);
    expect(find.textContaining('Organ Donor'), findsNothing);
    expect(find.textContaining('Condition'), findsNothing);
    expect(find.text('Dust'), findsNothing);
    expect(find.textContaining('Asthma'), findsNothing);
    expect(
      find.byKey(const ValueKey('ec_card_photo_/api/v1/patients/me/photo/file/kiran-v1.png')),
      findsOneWidget,
    );

    // Simulate profile photo and name refresh from Profile screen
    store.updateFake(
      profile: const PatientProfile(
        fullName: 'Kiran Sample Updated',
        dateOfBirth: '15/08/1992',
        gender: 'Female',
        bloodGroup: 'A+',
        mobile: '+16505550111',
        email: '',
        address: '',
        avatarAsset: '/api/v1/patients/me/photo/file/kiran-v2.png',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kiran Sample Updated'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('ec_card_photo_/api/v1/patients/me/photo/file/kiran-v2.png')),
      findsOneWidget,
    );
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('renders without overflow at ${width.toInt()}dp width', (tester) async {
      tester.view.physicalSize = Size(width, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _FakeProfileStore(
        profile: const PatientProfile(
          fullName: 'PhaseThreeA Synthetic54928981',
          dateOfBirth: '01/01/1990',
          gender: 'Male',
          bloodGroup: 'O+',
          mobile: '+16505557863',
          email: '',
          address: '',
          avatarAsset: '',
        ),
        knownAllergies: const ['Shellfish', 'Latex'],
        chronicConditions: const ['Hypertension'],
      );

      await tester.pumpWidget(buildPage(store, size: Size(width, 852)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
