import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_review_page.dart';
import 'features/insurance/_fake_http_client.dart';

void main() {
  setUpAll(() { GoogleFonts.config.allowRuntimeFetching = false; });
  for (final hasId in [true, false]) {
    testWidgets('supporting document only uploads after exact family ID is returned ($hasId)', (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
      final client = FakeHttpClient((call) {
        if (call.uri.path.endsWith('/family/members')) return StubHttpResponse.json(201, {'data': hasId ? {'id': 'synthetic-family-a'} : {}});
        return StubHttpResponse.json(201, {'data': {'id': 'synthetic-record'}});
      });
      ApiClient.instance.configureHttpClientForTesting(client: client);
      await tester.pumpWidget(MaterialApp(onGenerateInitialRoutes: (_) => [MaterialPageRoute(settings: RouteSettings(arguments: {'name': 'Synthetic Family', 'phone': '+16505550123', 'relationship': 'Child / Minor', 'document': 'synthetic.pdf', 'documentBytes': Uint8List.fromList([1, 2, 3]), 'documentMime': 'application/pdf'}), builder: (_) => const AddFamilyMemberReviewPage())], routes: {AppRoutes.familyMemberList: (_) => const Scaffold(body: Text('Family list'))}));
      await tester.pumpAndSettle();
      final submit = find.widgetWithText(ElevatedButton, 'Add Family Member');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final posts = client.calls.where((call) => call.method == 'POST').toList();
      expect(posts.first.uri.path.endsWith('/family/members'), isTrue);
      final uploads = posts.where((call) => call.uri.path.endsWith('/records/upload')).toList();
      expect(uploads.length, hasId ? 1 : 0);
      if (hasId) {
        expect(uploads.single.bodyUtf8, contains('synthetic-family-a'));
        expect(uploads.single.bodyUtf8, contains('FAMILY_MEMBER'));
      }
    });
  }
}
