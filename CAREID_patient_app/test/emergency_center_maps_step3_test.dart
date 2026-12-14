import 'package:care_id_patient_app/features/emergency/data/emergency_contacts_service.dart';
import 'package:care_id_patient_app/features/emergency/data/nearby_hospitals_service.dart';
import 'package:care_id_patient_app/features/emergency/presentation/pages/emergency_center_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyContactsService extends EmergencyContactsService {
  @override
  Future<List<EmergencyContactItem>> listContacts() async => const [];
}

class _FakeProfileStore extends ChangeNotifier implements DemoPatientProfileStore {
  @override
  bool isTestMode = true;
  @override
  PatientProfile get currentProfile => const PatientProfile(
        fullName: 'Test Patient',
        dateOfBirth: '01/01/1990',
        gender: '',
        bloodGroup: 'O+',
        mobile: '',
        email: '',
        address: '',
      );
  @override
  String get fullName => 'Test Patient';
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

class _FakeNearbyHospitalsService extends NearbyHospitalsService {
  _FakeNearbyHospitalsService({this.result = const []});

  final List<NearbyHospital> result;

  @override
  Future<List<NearbyHospital>> fetchNearbyHospitals({
    required double latitude,
    required double longitude,
    int radiusMeters = 5000,
  }) async {
    return result;
  }
}

void main() {
  Widget buildPage({
    NearbyHospitalsService? hospitalsService,
    Future<DeviceCoordinates> Function()? locationProvider,
    Future<bool> Function(Uri uri)? directionsLauncher,
    Size size = const Size(393, 852),
  }) {
    return MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        home: EmergencyCenterPage(
          contactsService: _EmptyContactsService(),
          profileStore: _FakeProfileStore(),
          nearbyHospitalsService: hospitalsService,
          locationProvider: locationProvider,
          directionsLauncher: directionsLauncher,
        ),
      ),
    );
  }

  testWidgets('removes Share Emergency QR and all hardcoded hospital strings', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();

    expect(find.text('Share Emergency QR'), findsNothing);
    expect(find.textContaining('Grants instant, temporary access'), findsNothing);
    expect(find.text('City General Hospital'), findsNothing);
    expect(find.textContaining('0.8 miles away'), findsNothing);
    expect(find.textContaining('Open 24/7'), findsNothing);
    expect(find.textContaining('ER Waiting: 12 min'), findsNothing);
  });

  testWidgets('handles location permission denied cleanly', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildPage(
        locationProvider: () async {
          throw const NearbyHospitalsException(
            'Location permission is required to show nearby hospitals.',
            kind: NearbyHospitalsFailureKind.permissionDenied,
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Location permission is required to show nearby hospitals.'),
      findsWidgets,
    );
    expect(find.byKey(const Key('nearby_hospitals_retry_button')), findsOneWidget);
  });

  testWidgets('handles GPS disabled cleanly', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildPage(
        locationProvider: () async {
          throw const NearbyHospitalsException(
            'Turn on location services to find nearby hospitals.',
            kind: NearbyHospitalsFailureKind.gpsDisabled,
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Turn on location services to find nearby hospitals.'),
      findsWidgets,
    );
  });

  testWidgets('handles empty Places result cleanly', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildPage(
        hospitalsService: _FakeNearbyHospitalsService(result: const []),
        locationProvider: () async =>
            const DeviceCoordinates(latitude: 12.9716, longitude: 77.5946),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Nearby hospitals could not be found. Try again.'),
      findsWidgets,
    );
  });

  testWidgets('displays dynamic nearby hospitals and launches Google Maps directions', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    Uri? launchedUri;
    await tester.pumpWidget(
      buildPage(
        hospitalsService: _FakeNearbyHospitalsService(
          result: const [
            NearbyHospital(
              placeId: 'p-1',
              name: 'Apollo Mock Hospital',
              latitude: 12.975,
              longitude: 77.600,
              openNow: true,
              distanceKm: 0.7,
            ),
            NearbyHospital(
              placeId: 'p-2',
              name: 'Manipal Mock Clinic',
              latitude: 12.990,
              longitude: 77.610,
              openNow: null,
              distanceKm: 2.6,
            ),
          ],
        ),
        locationProvider: () async =>
            const DeviceCoordinates(latitude: 12.9716, longitude: 77.5946),
        directionsLauncher: (uri) async {
          launchedUri = uri;
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Apollo Mock Hospital'), findsWidgets);
    expect(
      find.text('Approximately 0.7 km away (straight-line)'),
      findsOneWidget,
    );
    expect(
      find.text('Reported open now (verify emergency hours)'),
      findsOneWidget,
    );

    final directionsBtn = find.byKey(const Key('get_directions_button'));
    await tester.ensureVisible(directionsBtn);
    await tester.pumpAndSettle();
    await tester.tap(directionsBtn);
    await tester.pumpAndSettle();

    expect(launchedUri, isNotNull);
    expect(launchedUri!.host, 'www.google.com');
    expect(launchedUri!.path, '/maps/dir/');
    expect(launchedUri!.queryParameters['travelmode'], 'driving');
    expect(launchedUri!.queryParameters['destination_place_id'], 'p-1');
    expect(launchedUri!.queryParameters['origin'], '12.9716,77.5946');
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('renders without overflow at ${width.toInt()}dp width', (tester) async {
      tester.view.physicalSize = Size(width, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildPage(
          hospitalsService: _FakeNearbyHospitalsService(
            result: const [
              NearbyHospital(
                placeId: 'p-1',
                name: 'Very Long Nearby Medical Center Name',
                latitude: 12.975,
                longitude: 77.600,
                openNow: true,
                distanceKm: 1.2,
              ),
            ],
          ),
          locationProvider: () async =>
              const DeviceCoordinates(latitude: 12.9716, longitude: 77.5946),
          size: Size(width, 852),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
