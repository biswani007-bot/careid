import 'package:care_id_patient_app/features/emergency/data/emergency_contacts_service.dart';
import 'package:care_id_patient_app/features/emergency/presentation/pages/emergency_center_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeEmergencyContactsService extends EmergencyContactsService {
  _FakeEmergencyContactsService([List<EmergencyContactItem>? initial])
      : _items = List<EmergencyContactItem>.from(initial ?? const []);

  final List<EmergencyContactItem> _items;
  int _seq = 1;
  String? nextCreateError;

  @override
  Future<List<EmergencyContactItem>> listContacts() async {
    final copy = List<EmergencyContactItem>.from(_items);
    copy.sort((a, b) {
      if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
      return a.id.compareTo(b.id);
    });
    return copy;
  }

  @override
  Future<EmergencyContactItem> createContact({
    required String name,
    required String phone,
    required String relationship,
    bool isPrimary = false,
  }) async {
    if (nextCreateError != null) {
      final msg = nextCreateError!;
      nextCreateError = null;
      throw EmergencyContactsException(msg, statusCode: 409);
    }
    final shouldBePrimary = isPrimary || _items.isEmpty;
    if (shouldBePrimary) {
      for (var i = 0; i < _items.length; i++) {
        _items[i] = EmergencyContactItem(
          id: _items[i].id,
          name: _items[i].name,
          phone: _items[i].phone,
          relationship: _items[i].relationship,
          isPrimary: false,
        );
      }
    }
    final item = EmergencyContactItem(
      id: 'ec-${_seq++}',
      name: name,
      phone: phone,
      relationship: relationship,
      isPrimary: shouldBePrimary,
    );
    _items.add(item);
    return item;
  }

  @override
  Future<EmergencyContactItem> updateContact({
    required String id,
    String? name,
    String? phone,
    String? relationship,
    bool? isPrimary,
  }) async {
    final idx = _items.indexWhere((e) => e.id == id);
    final current = _items[idx];
    final nextPrimary = isPrimary ?? current.isPrimary;
    if (nextPrimary) {
      for (var i = 0; i < _items.length; i++) {
        if (_items[i].id != id) {
          _items[i] = EmergencyContactItem(
            id: _items[i].id,
            name: _items[i].name,
            phone: _items[i].phone,
            relationship: _items[i].relationship,
            isPrimary: false,
          );
        }
      }
    }
    final updated = EmergencyContactItem(
      id: current.id,
      name: name ?? current.name,
      phone: phone ?? current.phone,
      relationship: relationship ?? current.relationship,
      isPrimary: nextPrimary,
    );
    _items[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteContact(String id) async {
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final removed = _items.removeAt(idx);
    if (removed.isPrimary && _items.isNotEmpty) {
      final first = _items[0];
      _items[0] = EmergencyContactItem(
        id: first.id,
        name: first.name,
        phone: first.phone,
        relationship: first.relationship,
        isPrimary: true,
      );
    }
  }
}

void main() {
  setUp(() {
    DemoPatientProfileStore.instance.isTestMode = true;
  });

  Widget buildPage(EmergencyContactsService service, {Size size = const Size(393, 852)}) {
    return MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        home: EmergencyCenterPage(contactsService: service),
      ),
    );
  }

  testWidgets('shows empty state with no hardcoded contacts', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeEmergencyContactsService();
    await tester.pumpWidget(buildPage(service));
    await tester.pumpAndSettle();

    expect(find.text('No emergency contacts added yet.'), findsOneWidget);
    expect(find.text('Sarah Jenkins'), findsNothing);
    expect(find.text('Arthur Thompson'), findsNothing);
    expect(find.text('+1 (555) 234-5678'), findsNothing);
    expect(find.text('+1 (555) 876-5432'), findsNothing);
  });

  testWidgets('renders multiple contacts with PRIMARY badge on primary only', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeEmergencyContactsService([
      const EmergencyContactItem(
        id: 'c1',
        name: 'Aarav Test',
        phone: '+919876543210',
        relationship: 'Spouse',
        isPrimary: true,
      ),
      const EmergencyContactItem(
        id: 'c2',
        name: 'Meera Test',
        phone: '+16505550199',
        relationship: 'Parent',
        isPrimary: false,
      ),
    ]);

    await tester.pumpWidget(buildPage(service));
    await tester.pumpAndSettle();

    expect(find.text('Aarav Test'), findsOneWidget);
    expect(find.text('+919876543210'), findsOneWidget);
    expect(find.text('Meera Test'), findsOneWidget);
    expect(find.text('+16505550199'), findsOneWidget);
    expect(find.text('PRIMARY'), findsOneWidget);
    expect(find.text('Sarah Jenkins'), findsNothing);
  });

  testWidgets('add contact validates inputs and saves new contact', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeEmergencyContactsService();
    await tester.pumpWidget(buildPage(service));
    await tester.pumpAndSettle();

    final addBtn = find.byKey(const Key('add_emergency_contact_button'));
    await tester.ensureVisible(addBtn);
    await tester.scrollUntilVisible(addBtn, 100);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 120));
    await tester.pumpAndSettle();
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    // Try saving empty form
    await tester.tap(find.byKey(const Key('ec_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('Contact name is required.'), findsOneWidget);
    expect(find.text('Mobile number is required'), findsOneWidget);

    // Fill valid contact (country selector + national number)
    expect(find.byKey(const Key('ec_country_code_selector')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ec_name_field')), 'Rohan Test');
    await tester.enterText(find.byKey(const Key('ec_phone_field')), '6505550142');
    await tester.tap(find.byKey(const Key('ec_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('Rohan Test'), findsOneWidget);
    expect(find.text('+16505550142'), findsOneWidget);
    expect(find.text('PRIMARY'), findsOneWidget);
  });

  testWidgets('country code selector searches India +91 and submits E.164 without duplicating code', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeEmergencyContactsService();
    await tester.pumpWidget(buildPage(service));
    await tester.pumpAndSettle();

    final addBtn = find.byKey(const Key('add_emergency_contact_button'));
    await tester.ensureVisible(addBtn);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 120));
    await tester.pumpAndSettle();
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    // Open searchable country picker and select India (+91)
    await tester.tap(find.byKey(const Key('ec_country_code_selector')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'India');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'India').first);
    await tester.pumpAndSettle();

    expect(find.text('+91'), findsOneWidget);

    // Enter national number and save
    await tester.enterText(find.byKey(const Key('ec_name_field')), 'Priya Test');
    await tester.enterText(find.byKey(const Key('ec_phone_field')), '9876543210');
    await tester.tap(find.byKey(const Key('ec_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('Priya Test'), findsOneWidget);
    expect(find.text('+919876543210'), findsOneWidget);
  });

  testWidgets('edit form parses saved UK +44 number and preserves it when saved unchanged', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeEmergencyContactsService([
      const EmergencyContactItem(
        id: 'uk1',
        name: 'Oliver Test',
        phone: '+447911123456',
        relationship: 'Friend',
        isPrimary: true,
      ),
    ]);

    await tester.pumpWidget(buildPage(service));
    await tester.pumpAndSettle();

    final editBtn = find.byKey(const Key('edit_contact_uk1'));
    await tester.ensureVisible(editBtn);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 180));
    await tester.pumpAndSettle();
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    expect(find.text('+44'), findsOneWidget);
    expect(find.text('7911123456'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ec_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('+447911123456'), findsOneWidget);
  });

  testWidgets('pasting full international number does not duplicate country code', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeEmergencyContactsService();
    await tester.pumpWidget(buildPage(service));
    await tester.pumpAndSettle();

    final addBtn = find.byKey(const Key('add_emergency_contact_button'));
    await tester.ensureVisible(addBtn);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 120));
    await tester.pumpAndSettle();
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('ec_name_field')), 'Global Test');
    await tester.enterText(find.byKey(const Key('ec_phone_field')), '+447911123456');
    await tester.tap(find.byKey(const Key('ec_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('+447911123456'), findsOneWidget);
  });

  testWidgets('delete shows confirmation dialog and removes contact on confirm', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeEmergencyContactsService([
      const EmergencyContactItem(
        id: 'c1',
        name: 'Kiran Test',
        phone: '+16505550155',
        relationship: 'Sibling',
        isPrimary: true,
      ),
    ]);

    await tester.pumpWidget(buildPage(service));
    await tester.pumpAndSettle();

    final deleteBtn = find.byKey(const Key('delete_contact_c1'));
    await tester.ensureVisible(deleteBtn);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 120));
    await tester.pumpAndSettle();
    await tester.tap(deleteBtn);
    await tester.pumpAndSettle();

    expect(find.text('Remove Emergency Contact?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Kiran Test'), findsOneWidget);

    await tester.tap(deleteBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(find.text('Kiran Test'), findsNothing);
    expect(find.text('No emergency contacts added yet.'), findsOneWidget);
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('renders without overflow at ${width.toInt()}dp width', (tester) async {
      tester.view.physicalSize = Size(width, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final service = _FakeEmergencyContactsService([
        const EmergencyContactItem(
          id: 'c1',
          name: 'Dr Very Long Emergency Contact Name',
          phone: '+919876543210',
          relationship: 'Guardian',
          isPrimary: true,
        ),
      ]);

      await tester.pumpWidget(buildPage(service, size: Size(width, 852)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
