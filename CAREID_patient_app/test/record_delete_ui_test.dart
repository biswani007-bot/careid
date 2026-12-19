import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/record_delete_helper.dart';

void main() {
  testWidgets('Cancel in Delete Record? dialog preserves record and skips API call', (tester) async {
    bool called = false;
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => RecordCardDeleteButton(
              onPressed: () async {
                result = await confirmAndDeleteRecord(
                  context: context,
                  onConfirmDelete: () async {
                    called = true;
                    return ApiResponse.success(200, const {'message': 'ok'});
                  },
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Delete Record?'), findsOneWidget);
    expect(
      find.text('Are you sure you want to delete this record? This action cannot be undone.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(called, isFalse);
    expect(result, isFalse);
  });

  testWidgets('Confirm invokes delete API, shows loading, and returns true on success', (tester) async {
    final completer = Completer<ApiResponse<dynamic>>();
    int callCount = 0;
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => RecordCardDeleteButton(
              onPressed: () async {
                result = await confirmAndDeleteRecord(
                  context: context,
                  onConfirmDelete: () {
                    callCount++;
                    return completer.future;
                  },
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(callCount, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Tapping Delete again while in-flight must not trigger duplicate call
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    expect(callCount, 1);

    completer.complete(ApiResponse.success(200, const {'message': 'Deleted'}));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(find.text('Record deleted successfully.'), findsOneWidget);
  });

  testWidgets('Failed deletion returns false and displays error message', (tester) async {
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => RecordCardDeleteButton(
              onPressed: () async {
                result = await confirmAndDeleteRecord(
                  context: context,
                  onConfirmDelete: () async => ApiResponse.error(
                    403,
                    'Doctor-authored or clinically verified records cannot be deleted.',
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(
      find.text('Doctor-authored or clinically verified records cannot be deleted.'),
      findsOneWidget,
    );
  });

  testWidgets('Top-right record header row with delete button has no overflow at 360/393/412dp', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final width in const [360.0, 393.0, 412.0]) {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(label: Text('MEDICAL')),
                        Chip(label: Text('Patient Uploaded')),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text('17 Dec 2026'),
                  const SizedBox(width: 6),
                  RecordCardDeleteButton(onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
