import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/constants/api_constants.dart';
import 'package:careid_doctor/features/profile_settings/schedule_slots_screen.dart';

void main() {
  test('Schedule manual slot API constants match backend contract', () {
    expect(ApiConstants.schedulesMeSlots, '/schedules/me/slots');
    expect(ApiConstants.scheduleMeSlotById('slot-1'), '/schedules/me/slots/slot-1');
  });

  testWidgets('ScheduleSlotsScreen renders Create Manual Slot action', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ScheduleSlotsScreen()));
    await tester.pump();

    expect(find.text('Schedule & Manual Slots'), findsOneWidget);
    expect(find.text('Create Manual Slot'), findsOneWidget);
  });
}
