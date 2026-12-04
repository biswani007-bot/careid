import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('appointments_overview_screen strictly filters by selected date without fallback', () {
    final source = File('lib/features/appointments/appointments_overview_screen.dart')
        .readAsStringSync();

    expect(
      source.contains('dateFiltered.isNotEmpty ? dateFiltered : items.toList()'),
      isFalse,
      reason: 'Empty date must not fall back to showing all appointments',
    );
    expect(source.contains('final baseList = dateFiltered;'), isTrue);
    expect(
      source.contains('No appointments scheduled for this date.'),
      isTrue,
    );
  });
}
