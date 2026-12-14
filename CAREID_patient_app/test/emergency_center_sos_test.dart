import 'package:care_id_patient_app/features/emergency/data/emergency_contacts_service.dart';
import 'package:care_id_patient_app/features/emergency/presentation/pages/emergency_center_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSosContactsService extends EmergencyContactsService {
  _FakeSosContactsService({this.contacts = const [], this.error});

  List<EmergencyContactItem> contacts;
  Exception? error;
  int listCallCount = 0;

  @override
  Future<List<EmergencyContactItem>> listContacts() async {
    listCallCount++;
    if (error != null) throw error!;
    return List<EmergencyContactItem>.from(contacts);
  }
}

class _FakeProfileStore extends ChangeNotifier implements DemoPatientProfileStore {
  @override
  bool isTestMode = true;
  @override
  PatientProfile get currentProfile => const PatientProfile(
        fullName: 'SOS Test Patient',
        dateOfBirth: '01/01/1990',
        gender: '',
        bloodGroup: 'O+',
        mobile: '+16505550000',
        email: '',
        address: '',
      );
  @override
  String get fullName => 'SOS Test Patient';
  @override
  String get dateOfBirth => '01/01/1990';
  @override
  String get bloodGroup => 'O+';
  @override
  String get avatarAsset => '';
  @override
  List<String> get knownAllergies => const [];
  @override
  List<String> get chronicConditions => const [];
  @override
  String? get lastError => null;
  @override
  Future<bool> loadFromBackend() async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildPage({
    required _FakeSosContactsService contactsService,
    Future<bool> Function(Uri telUri)? dialerLauncher,
    Size size = const Size(393, 852),
  }) {
    return MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        home: EmergencyCenterPage(
          contactsService: contactsService,
          profileStore: _FakeProfileStore(),
          sosDialerLauncher: dialerLauncher,
        ),
      ),
    );
  }

  testWidgets('countdown ticks 3 -> 2 -> 1 and launches dialer exactly once', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final launched = <Uri>[];
    final service = _FakeSosContactsService(
      contacts: const [
        EmergencyContactItem(
          id: 'c1',
          name: 'Secondary Person',
          phone: '+16505550111',
          relationship: 'Friend',
          isPrimary: false,
        ),
        EmergencyContactItem(
          id: 'c2',
          name: 'Rahul Test',
          phone: '+919876543210',
          relationship: 'Spouse',
          isPrimary: true,
        ),
      ],
    );

    await tester.pumpWidget(
      buildPage(
        contactsService: service,
        dialerLauncher: (uri) async {
          launched.add(uri);
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();

    final sosBtn = find.byKey(const Key('emergency_sos_button'));
    await tester.tap(sosBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Emergency SOS'), findsOneWidget);
    expect(find.text('Contact: Rahul Test'), findsOneWidget);
    expect(find.text('Number: +919876543210'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(launched, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2'), findsOneWidget);
    expect(launched, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1'), findsOneWidget);
    expect(launched, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(launched, hasLength(1));
    expect(launched.first.scheme, 'tel');
    expect(launched.first.path, '+919876543210');
    expect(
      find.text('Dialer opened. Tap Call on your phone to connect.'),
      findsOneWidget,
    );
  });

  testWidgets('CANCEL stops countdown immediately and prevents dialer launch', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var launchCount = 0;
    final service = _FakeSosContactsService(
      contacts: const [
        EmergencyContactItem(
          id: 'p1',
          name: 'Priya Primary',
          phone: '+919876543210',
          relationship: 'Parent',
          isPrimary: true,
        ),
      ],
    );

    await tester.pumpWidget(
      buildPage(
        contactsService: service,
        dialerLauncher: (_) async {
          launchCount++;
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('emergency_sos_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sos_cancel_button')));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 5));
    expect(launchCount, 0);
    expect(find.text('Emergency SOS'), findsNothing);
  });

  testWidgets('missing primary contact does not start countdown', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeSosContactsService(
      contacts: const [
        EmergencyContactItem(
          id: 's1',
          name: 'Not Primary',
          phone: '+16505550122',
          relationship: 'Friend',
          isPrimary: false,
        ),
      ],
    );

    await tester.pumpWidget(buildPage(contactsService: service));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('emergency_sos_button')));
    await tester.pumpAndSettle();

    expect(find.text('Emergency SOS'), findsNothing);
    expect(
      find.textContaining('No primary emergency contact is configured'),
      findsOneWidget,
    );
  });

  testWidgets('invalid phone number is rejected without countdown', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeSosContactsService(
      contacts: const [
        EmergencyContactItem(
          id: 'bad',
          name: 'Bad Number',
          phone: '123',
          relationship: 'Spouse',
          isPrimary: true,
        ),
      ],
    );

    await tester.pumpWidget(buildPage(contactsService: service));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('emergency_sos_button')));
    await tester.pumpAndSettle();

    expect(find.text('Emergency SOS'), findsNothing);
    expect(
      find.text('Your primary emergency contact has an invalid phone number.'),
      findsOneWidget,
    );
  });

  testWidgets('dialer failure shows error and Retry succeeds', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var attempts = 0;
    final service = _FakeSosContactsService(
      contacts: const [
        EmergencyContactItem(
          id: 'p1',
          name: 'Retry Contact',
          phone: '+447911123456',
          relationship: 'Guardian',
          isPrimary: true,
        ),
      ],
    );

    await tester.pumpWidget(
      buildPage(
        contactsService: service,
        dialerLauncher: (_) async {
          attempts++;
          return attempts > 1;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('emergency_sos_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(attempts, 1);
    expect(find.textContaining('Unable to open phone dialer'), findsOneWidget);
    expect(find.text('Number: +447911123456'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sos_retry_button')));
    await tester.pump();

    expect(attempts, 2);
    expect(
      find.text('Dialer opened. Tap Call on your phone to connect.'),
      findsOneWidget,
    );
  });

  testWidgets('app backgrounding cancels countdown without launching dialer', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var launchCount = 0;
    final service = _FakeSosContactsService(
      contacts: const [
        EmergencyContactItem(
          id: 'p1',
          name: 'Background Test',
          phone: '+16505550199',
          relationship: 'Spouse',
          isPrimary: true,
        ),
      ],
    );

    await tester.pumpWidget(
      buildPage(
        contactsService: service,
        dialerLauncher: (_) async {
          launchCount++;
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('emergency_sos_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));

    expect(launchCount, 0);
    expect(find.text('Emergency SOS'), findsNothing);
  });

  testWidgets('backend failure is handled without opening countdown', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeSosContactsService(
      error: const EmergencyContactsException('Server error'),
    );

    await tester.pumpWidget(buildPage(contactsService: service));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('emergency_sos_button')));
    await tester.pumpAndSettle();

    expect(find.text('Emergency SOS'), findsNothing);
    expect(find.text('Server error'), findsWidgets);
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('SOS sheet renders without overflow at ${width.toInt()}dp width', (tester) async {
      tester.view.physicalSize = Size(width, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final service = _FakeSosContactsService(
        contacts: const [
          EmergencyContactItem(
            id: 'p1',
            name: 'Very Long Primary Emergency Contact Name',
            phone: '+919876543210',
            relationship: 'Spouse',
            isPrimary: true,
          ),
        ],
      );

      await tester.pumpWidget(buildPage(contactsService: service, size: Size(width, 852)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('emergency_sos_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('sos_cancel_button')));
      await tester.pumpAndSettle();
    });
  }
}
