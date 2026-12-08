import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/data/services/careid_api_services.dart';
import 'package:careid_doctor/features/prescriptions/drug_interaction_review_screen.dart';
import 'package:careid_doctor/features/prescriptions/prescription_builder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'careid_doctor_access_token':'test-token'}));
  tearDown(() => ApiClient.testHttpClient = null);

  test('legacy or missing screening status is never an all-clear', () {
    final result = DrugInteractionCheckResponse.fromJson({'hasConflict':false,'severity':'NONE'});
    expect(result.isComplete, false);
    expect(result.severity, 'UNKNOWN');
  });

  test('verified response matches only selected subject', () {
    final result = DrugInteractionCheckResponse.fromJson({'screeningStatus':'COMPLETE','missingData':[], 'hasConflict':false,'severity':'NONE','interactions':[],'allergyAlerts':[],'duplicateTherapyAlerts':[], 'patientProfileId':'guardian','recipientType':'FAMILY_MEMBER','familyMemberId':'A','clinicalSubjectId':'A'});
    expect(result.isComplete, true);
    expect(result.matchesSubject('guardian','FAMILY_MEMBER','A'), true);
    expect(result.matchesSubject('guardian','SELF',null), false);
    expect(result.matchesSubject('guardian','FAMILY_MEMBER','B'), false);
  });

  test('family app request carries all context; incomplete response remains incomplete', () async {
    Map<String,dynamic>? body;
    ApiClient.testHttpClient = MockClient((request) async {
      body = jsonDecode(request.body) as Map<String,dynamic>;
      return http.Response(jsonEncode({'success':true,'statusCode':200,'data':{
        'screeningStatus':'INCOMPLETE','missingData':['ALLERGY_HISTORY_NOT_DOCUMENTED'], 'severity':'UNKNOWN','hasConflict':false,
        'patientProfileId':'guardian','recipientType':'FAMILY_MEMBER','familyMemberId':'A','clinicalSubjectId':'A',
      }}),200);
    });
    final result = await InteractionService().checkInteractions(patientProfileId:'guardian',familyMemberId:'A',recipientType:'FAMILY_MEMBER',clinicalSubjectId:'A',appointmentId:'appointment',encounterId:'encounter',medications:[{'drugName':'Synthetic'}]);
    expect(body, containsPair('bookingAccountId','guardian'));
    expect(body, containsPair('familyMemberId','A'));
    expect(body, containsPair('recipientType','FAMILY_MEMBER'));
    expect(body, containsPair('clinicalSubjectType','FAMILY_MEMBER'));
    expect(body, containsPair('clinicalSubjectId','A'));
    expect(body, containsPair('appointmentId','appointment'));
    expect(body, containsPair('encounterId','encounter'));
    expect(result.isComplete,false);
    expect(result.missingData,['ALLERGY_HISTORY_NOT_DOCUMENTED']);
  });

  test('wrong-subject success response is rejected, not cached as clear', () async {
    ApiClient.testHttpClient = MockClient((_) async => http.Response(jsonEncode({'success':true,'statusCode':200,'data':{
      'screeningStatus':'COMPLETE','missingData':[],'hasConflict':false,'severity':'NONE','patientProfileId':'guardian','recipientType':'SELF','familyMemberId':null,'clinicalSubjectId':'guardian',
    }}),200));
    await expectLater(InteractionService().checkInteractions(patientProfileId:'guardian',familyMemberId:'A',recipientType:'FAMILY_MEMBER',clinicalSubjectId:'A',medications:[{'drugName':'Synthetic'}]),throwsA(isA<ApiException>()));
  });

  testWidgets('incomplete review displays warning and disables submission', (tester) async {
    await tester.binding.setSurfaceSize(const Size(680, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final result = DrugInteractionCheckResponse(hasConflict:false,severity:'UNKNOWN',
      screeningStatus:'INCOMPLETE',missingData:['ALLERGY_HISTORY_NOT_DOCUMENTED'],
      patientProfileId:'guardian',recipientType:'FAMILY_MEMBER',familyMemberId:'A',clinicalSubjectId:'A');
    await tester.pumpWidget(MaterialApp(home:DrugInteractionReviewScreen(
      routeArgsOverride:{'bookingAccountId':'guardian','clinicalSubjectType':'FAMILY_MEMBER',
        'clinicalSubjectId':'A','familyMemberId':'A','interactionResult':result,
        'items':[const PrescriptionItem(id:'test',medicineName:'Synthetic',dosage:'TEST',frequency:'TEST',duration:'1 Day',route:'Oral (PO)',instructions:'TEST')]})));
    await tester.pumpAndSettle();
    expect(find.textContaining('Safety screening incomplete'),findsWidgets);
    expect(find.text('No Drug Interactions or Allergy Conflicts Detected'),findsNothing);
    final button = tester.widget<InkWell>(find.byKey(const Key('interaction_review_submit_button')));
    expect(button.onTap,isNull);
  });
}
