import 'dart:async';
import 'dart:convert';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/session/session_cleanup.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/insurance/data/insurance_share_service.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '_fake_http_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secureStorageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  const sharedPrefsChannel =
      MethodChannel('plugins.flutter.io/shared_preferences');

  final Map<String, String> secureStore = {};
  final List<MethodCall> sharedPrefsCalls = [];

  setUp(() async {
    secureStore.clear();
    sharedPrefsCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
      switch (call.method) {
        case 'read':
          return secureStore[args['key']];
        case 'write':
          secureStore[args['key'].toString()] = args['value'].toString();
          return null;
        case 'delete':
          secureStore.remove(args['key']);
          return null;
        case 'deleteAll':
          secureStore.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(secureStore);
        default:
          return null;
      }
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sharedPrefsChannel, (call) async {
      sharedPrefsCalls.add(call);
      return null;
    });
    MockInsuranceRepository.instance.reset();
    await SessionManager.instance.clearSession();
    await SessionManager.instance.setSession(
      accessToken: 'token-patient-a',
      refreshToken: 'refresh-patient-a',
      phone: '+16505559101',
      patientId: 'pat-a',
      userId: 'usr-a',
    );
  });

  tearDown(() async {
    ApiClient.instance.resetHttpClientForTesting();
    MockInsuranceRepository.instance.reset();
    await SessionManager.instance.clearSession();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sharedPrefsChannel, null);
  });

  group('InsurancePolicy model', () {
    test('constructor has zero fake demo or false-verification defaults', () {
      const policy = InsurancePolicy(
        id: 'pol-1',
        providerName: 'Apex Mutual Health',
        policyNumber: 'APX-12345678',
      );

      expect(policy.isVerified, isFalse);
      expect(policy.verificationStatus, equals('PENDING'));
      expect(policy.insuranceType, equals(''));
      expect(policy.isPrimary, isNull);
      expect(policy.isDesignatedPrimary, isFalse);
      expect(policy.status, equals(''));
      expect(policy.deductibleAnnual, equals(''));
      expect(policy.inpatientCoveragePercent, equals(0));
      expect(policy.prescriptionCoveragePercent, equals(0));
      expect(policy.emergencyPhone, equals(''));
      expect(policy.totalBenefitsUsed, equals(0.0));
      expect(policy.totalBenefitsMax, equals(0.0));
      expect(policy.maskedPolicyNumber, equals('•••• 5678'));
      expect(policy.policyNumber, equals('APX-12345678'));
    });

    test('maskedPolicyNumber handles short and empty policy numbers safely', () {
      const shortPol = InsurancePolicy(
        id: 'p1',
        providerName: 'Test',
        policyNumber: '1234',
      );
      const emptyPol = InsurancePolicy(
        id: 'p2',
        providerName: 'Test',
        policyNumber: '',
      );
      expect(shortPol.maskedPolicyNumber, equals('••••'));
      expect(emptyPol.maskedPolicyNumber, equals(''));
    });

    test('maskedPolicyNumber is rune-safe on astral Unicode without unpaired surrogates', () {
      const fourRunesWithEmoji = InsurancePolicy(
        id: 'p-emoji-4',
        providerName: 'Test',
        policyNumber: 'A🔑B🔑',
      );
      const threeEmojiRunes = InsurancePolicy(
        id: 'p-emoji-3',
        providerName: 'Test',
        policyNumber: '🔑🔑🔑',
      );
      const sixRunesWithEmoji = InsurancePolicy(
        id: 'p-emoji-6',
        providerName: 'Test',
        policyNumber: 'X🔑A🔑B🔑',
      );

      expect(fourRunesWithEmoji.maskedPolicyNumber, equals('••••'));
      expect(threeEmojiRunes.maskedPolicyNumber, equals('••••'));
      expect(sixRunesWithEmoji.maskedPolicyNumber, equals('•••• A🔑B🔑'));
      expect(
        InsuranceShareService.maskPolicyNumberValue('A🔑B🔑'),
        equals('••••'),
      );
      expect(
        InsuranceShareService.maskPolicyNumberValue('X🔑A🔑B🔑'),
        equals('•••• A🔑B🔑'),
      );

      for (final masked in [
        fourRunesWithEmoji.maskedPolicyNumber,
        threeEmojiRunes.maskedPolicyNumber,
        sixRunesWithEmoji.maskedPolicyNumber,
      ]) {
        // Verify valid UTF-16 encoding (no unpaired surrogates)
        expect(() => utf8.encode(masked), returnsNormally);
        expect(String.fromCharCodes(masked.runes), equals(masked));
        final units = masked.codeUnits;
        for (int i = 0; i < units.length; i++) {
          final cu = units[i];
          if (cu >= 0xD800 && cu <= 0xDBFF) {
            expect(i + 1, lessThan(units.length));
            expect(units[i + 1], inInclusiveRange(0xDC00, 0xDFFF));
            i++;
          } else {
            expect(cu < 0xDC00 || cu > 0xDFFF, isTrue);
          }
        }
      }
    });

    test(
      'fromJson parses M0 fields strictly and derives isVerified solely from verificationStatus',
      () {
        final pendingWithFakeFlag = InsurancePolicy.fromJson({
          'id': 'pol-pending',
          'patientProfileId': 'pat-a',
          'providerId': 'prov-1',
          'planId': 'plan-1',
          'providerName': 'Veridian Dental Care',
          'policyNumber': 'VRD-998877',
          'groupNumber': 'GRP-402',
          'insuranceType': 'Dental',
          'isPrimary': null,
          'status': 'ACTIVE',
          'verificationStatus': 'PENDING',
          'isVerified': true, // Must be ignored!
          'startDate': '2026-01-01',
          'expiryDate': '2029-06-30',
          'coverageDetails': 'Preventive Dental',
          'copayAmount': 25,
          'deductibleAmount': 500,
          'maxLimit': 2000,
          'preAuthRequired': true,
          'secondaryProvider': 'Secondary Plan',
          'secondaryPolicyNumber': 'SEC-01',
          'secondaryCoverage': 'Orthodontics',
          'attachmentId': 'att-front',
          'documentUrl': '/api/v1/attachments/file/front.png',
          'documentName': 'front.png',
          'documentMimeType': 'image/png',
          'backAttachmentId': 'att-back',
          'backDocumentUrl': '/api/v1/attachments/file/back.png',
          'backDocumentName': 'back.png',
          'backDocumentMimeType': 'image/png',
          'isDeleted': false,
          'qrToken': 'secret-qr-token',
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-02T00:00:00Z',
        });

        expect(pendingWithFakeFlag.isVerified, isFalse);
        expect(pendingWithFakeFlag.verificationStatus, equals('PENDING'));
        expect(pendingWithFakeFlag.isPrimary, isNull);
        expect(pendingWithFakeFlag.isDesignatedPrimary, isFalse);
        expect(pendingWithFakeFlag.insuranceType, equals('Dental'));
        expect(pendingWithFakeFlag.copayAmount, equals(25.0));
        expect(pendingWithFakeFlag.deductibleAmount, equals(500.0));
        expect(pendingWithFakeFlag.maxLimit, equals(2000.0));
        expect(pendingWithFakeFlag.preAuthRequired, isTrue);
        expect(pendingWithFakeFlag.hasFrontDocument, isTrue);
        expect(pendingWithFakeFlag.hasBackDocument, isTrue);
        expect(pendingWithFakeFlag.backDocumentName, equals('back.png'));
        expect(pendingWithFakeFlag.qrToken, equals('secret-qr-token'));

        final verified = InsurancePolicy.fromJson({
          'id': 'pol-verified',
          'providerName': 'Apex Mutual Health',
          'policyNumber': 'APX-1111',
          'verificationStatus': 'VERIFIED',
          'verifiedBy': 'admin-1',
          'verifiedAt': '2026-02-01T10:00:00Z',
        });
        expect(verified.isVerified, isTrue);
        expect(verified.verifiedBy, equals('admin-1'));
      },
    );

    test('toCreatePayload and toUpdatePayload emit only whitelisted M0 keys', () {
      const policy = InsurancePolicy(
        id: 'pol-1',
        providerName: 'Apex Mutual Health',
        policyNumber: 'APX-2026-00419',
        insuranceType: 'Health',
        isPrimary: true,
        status: 'ACTIVE',
        expiryDate: '2028-12-31',
        groupNumber: 'GRP-1',
        planType: 'LegacyPlanTypeShouldNotSend',
        emergencyPhone: 'LegacyPhoneShouldNotSend',
        verificationStatus: 'VERIFIED',
      );

      final create = policy.toCreatePayload();
      expect(create['providerName'], equals('Apex Mutual Health'));
      expect(create['policyNumber'], equals('APX-2026-00419'));
      expect(create['insuranceType'], equals('Health'));
      expect(create['isPrimary'], isTrue);
      expect(create.containsKey('planType'), isFalse);
      expect(create.containsKey('emergencyPhone'), isFalse);
      expect(create.containsKey('verificationStatus'), isFalse);
      expect(create.containsKey('isVerified'), isFalse);

      final update = policy.toUpdatePayload(
        clearFields: {
          'groupNumber',
          'isPrimary',
          'nonExistentEvilKey',
          'preAuthRequired',
          'providerName',
          'policyNumber',
          'status',
          'verificationStatus',
        },
      );
      expect(update.containsKey('groupNumber'), isTrue);
      expect(update['groupNumber'], isNull);
      expect(update.containsKey('isPrimary'), isTrue);
      expect(update['isPrimary'], isNull);
      expect(update.containsKey('nonExistentEvilKey'), isFalse);
      expect(update.containsKey('verificationStatus'), isFalse);
      expect(update['providerName'], equals('Apex Mutual Health'));
      expect(update['policyNumber'], equals('APX-2026-00419'));
      expect(update['status'], equals('ACTIVE'));
      expect(update['preAuthRequired'], isFalse);

      final preAuthTrue = policy.copyWith(preAuthRequired: true);
      expect(preAuthTrue.toUpdatePayload()['preAuthRequired'], isTrue);
      final preAuthUnset = preAuthTrue.copyWith(preAuthRequired: false);
      expect(preAuthUnset.toUpdatePayload()['preAuthRequired'], isFalse);
      expect(
        preAuthUnset
            .toUpdatePayload(includePreAuthRequired: false)
            .containsKey('preAuthRequired'),
        isFalse,
      );
    });
  });

  group('MockInsuranceRepository multi-card & privacy', () {
    test(
      'designatedPrimaryPolicy never defaults to index 0 when isPrimary is null or false',
      () async {
        final fakeClient = FakeHttpClient((call) {
          if (call.uri.path.endsWith('/insurance/policies')) {
            return StubHttpResponse.json(200, {
              'success': true,
              'data': [
                {
                  'id': 'pol-null-primary',
                  'providerName': 'Harbor General Plan',
                  'policyNumber': 'HBR-001',
                  'insuranceType': 'Other',
                  'isPrimary': null,
                  'status': 'ACTIVE',
                  'verificationStatus': 'PENDING',
                },
                {
                  'id': 'pol-false-primary',
                  'providerName': 'ClearSight Vision',
                  'policyNumber': 'CSV-002',
                  'insuranceType': 'Vision',
                  'isPrimary': false,
                  'status': 'ACTIVE',
                  'verificationStatus': 'PENDING',
                },
              ],
            });
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        await MockInsuranceRepository.instance.syncWithBackend();

        expect(MockInsuranceRepository.instance.allPolicies, hasLength(2));
        expect(MockInsuranceRepository.instance.designatedPrimaryPolicy, isNull);
        expect(MockInsuranceRepository.instance.primaryPolicy, isNull);
        expect(MockInsuranceRepository.instance.activities, isEmpty);
        expect(sharedPrefsCalls, isEmpty);
      },
    );

    test(
      'createPolicy uploads front/back attachments as INSURANCE_DOCUMENT, updates, deletes, and caches bytes per session',
      () async {
        final backendPolicies = <Map<String, dynamic>>[];
        final uploadedCategories = <String>[];
        var nextAttIdx = 1;

        final fakeClient = FakeHttpClient((call) {
          if (call.uri.path.endsWith('/attachments') && call.method == 'POST') {
            final bodyStr = call.bodyLatin1;
            if (bodyStr.contains('INSURANCE_DOCUMENT')) {
              uploadedCategories.add('INSURANCE_DOCUMENT');
            }
            final id = 'att-${nextAttIdx++}';
            return StubHttpResponse.json(201, {
              'success': true,
              'data': {
                'id': id,
                'storageUrl': '/api/v1/attachments/file/$id.png',
                'originalName': '$id.png',
                'mimeType': 'image/png',
                'category': 'INSURANCE_DOCUMENT',
              },
            });
          }

          if (call.uri.path.endsWith('/insurance/policies') &&
              call.method == 'POST') {
            final body = jsonDecode(call.bodyUtf8) as Map<String, dynamic>;
            final created = {
              'id': 'pol-created-1',
              ...body,
              'verificationStatus': 'PENDING',
            };
            backendPolicies.add(created);
            return StubHttpResponse.json(201, {
              'success': true,
              'data': created,
            });
          }

          if (call.uri.path.endsWith('/insurance/policies') &&
              call.method == 'GET') {
            return StubHttpResponse.json(200, {
              'success': true,
              'data': List<Map<String, dynamic>>.from(backendPolicies),
            });
          }

          if (call.uri.path.endsWith('/insurance/policies/pol-created-1') &&
              call.method == 'PUT') {
            final body = jsonDecode(call.bodyUtf8) as Map<String, dynamic>;
            backendPolicies[0] = {
              ...backendPolicies[0],
              ...body,
            };
            return StubHttpResponse.json(200, {
              'success': true,
              'data': backendPolicies[0],
            });
          }

          if (call.uri.path.endsWith('/insurance/policies/pol-created-1') &&
              call.method == 'GET') {
            return StubHttpResponse.json(200, {
              'success': true,
              'data': backendPolicies[0],
            });
          }

          if (call.uri.path.endsWith('/insurance/policies/pol-created-1') &&
              call.method == 'DELETE') {
            backendPolicies.clear();
            return StubHttpResponse.json(200, {'success': true});
          }

          if (call.uri.path.endsWith('/attachments/file/att-1.png')) {
            return StubHttpResponse.bytes(200, [10, 20, 30, 40]);
          }

          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        final createRes = await MockInsuranceRepository.instance.createPolicy(
          {
            'providerName': 'Apex Mutual Health',
            'policyNumber': 'APX-2026-00419',
            'insuranceType': 'Health',
            'isPrimary': false,
            'expiryDate': '2028-12-31',
          },
          frontFileBytes: const [1, 2, 3],
          frontFilename: 'front.png',
          frontMimeType: 'image/png',
          backFileBytes: const [4, 5, 6],
          backFilename: 'back.png',
          backMimeType: 'image/png',
        );

        expect(createRes.isSuccess, isTrue);
        expect(createRes.data?.id, equals('pol-created-1'));
        expect(createRes.data?.isVerified, isFalse);
        expect(createRes.data?.attachmentId, equals('att-1'));
        expect(createRes.data?.backAttachmentId, equals('att-2'));
        expect(uploadedCategories, ['INSURANCE_DOCUMENT', 'INSURANCE_DOCUMENT']);
        expect(MockInsuranceRepository.instance.allPolicies, hasLength(1));

        // Update
        final updateRes = await MockInsuranceRepository.instance.updatePolicy(
          'pol-created-1',
          {'providerName': 'Apex Mutual Updated', 'isPrimary': true},
        );
        expect(updateRes.isSuccess, isTrue);
        expect(updateRes.data?.providerName, equals('Apex Mutual Updated'));
        expect(
          MockInsuranceRepository.instance.designatedPrimaryPolicy?.id,
          equals('pol-created-1'),
        );

        // Fetch by id & cache attachment bytes
        final fetched = await MockInsuranceRepository.instance
            .getPolicyById('pol-created-1', forceRefresh: true);
        expect(fetched?.providerName, equals('Apex Mutual Updated'));

        final bytes1 = await MockInsuranceRepository.instance
            .fetchAttachmentBytes('/api/v1/attachments/file/att-1.png');
        final bytes2 = await MockInsuranceRepository.instance
            .fetchAttachmentBytes('/api/v1/attachments/file/att-1.png');
        expect(bytes1, equals(Uint8List.fromList([10, 20, 30, 40])));
        expect(bytes2, equals(bytes1));
        expect(
          fakeClient.calls
              .where((c) => c.uri.path.endsWith('/attachments/file/att-1.png'))
              .length,
          equals(1),
        );

        // Delete
        final delRes = await MockInsuranceRepository.instance
            .deletePolicy('pol-created-1');
        expect(delRes.isSuccess, isTrue);
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
      },
    );

    test(
      'SessionCleanup and account switch clear all policies, selection, errors, and byte cache',
      () async {
        final fakeClient = FakeHttpClient((call) {
          final auth = call.header('authorization');
          if (call.uri.path.endsWith('/insurance/policies')) {
            if (auth == 'Bearer token-patient-a') {
              return StubHttpResponse.json(200, {
                'success': true,
                'data': [
                  {
                    'id': 'pol-a',
                    'providerName': 'Patient A Health',
                    'policyNumber': 'PAT-A-111',
                    'insuranceType': 'Health',
                    'isPrimary': true,
                  }
                ],
              });
            }
            return StubHttpResponse.json(200, {'success': true, 'data': []});
          }
          if (call.uri.path.endsWith('/attachments/file/a.png')) {
            return StubHttpResponse.bytes(200, [99, 98, 97]);
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        await MockInsuranceRepository.instance.syncWithBackend();
        MockInsuranceRepository.instance.selectPolicy('pol-a');
        await MockInsuranceRepository.instance
            .fetchAttachmentBytes('/api/v1/attachments/file/a.png');

        expect(MockInsuranceRepository.instance.allPolicies, hasLength(1));
        expect(MockInsuranceRepository.instance.selectedPolicyId, equals('pol-a'));

        // Switch account -> SessionManager.setSession calls SessionCleanup.clearAllUserCaches()
        await SessionManager.instance.setSession(
          accessToken: 'token-patient-b',
          refreshToken: 'refresh-patient-b',
          phone: '+16505559102',
          patientId: 'pat-b',
          userId: 'usr-b',
        );

        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
        expect(MockInsuranceRepository.instance.primaryPolicy, isNull);
        expect(MockInsuranceRepository.instance.selectedPolicyId, isNull);
        expect(MockInsuranceRepository.instance.hasPolicyFromBackend, isFalse);

        // Subsequent fetch hits backend again (byte cache was cleared)
        await MockInsuranceRepository.instance
            .fetchAttachmentBytes('/api/v1/attachments/file/a.png');
        expect(
          fakeClient.calls
              .where((c) => c.uri.path.endsWith('/attachments/file/a.png'))
              .length,
          equals(2),
        );

        // Direct SessionCleanup check
        MockInsuranceRepository.instance.isTestMode = true;
        SessionCleanup.clearAllUserCaches();
        expect(MockInsuranceRepository.instance.isTestMode, isFalse);
      },
    );

    test(
      'in-flight syncWithBackend for Patient A never leaks policies into Patient B after clearSession/setSession',
      () async {
        final patientAGetCompleter = Completer<StubHttpResponse>();
        final fakeClient = FakeHttpClient((call) async {
          if (call.uri.path.endsWith('/insurance/policies') &&
              call.header('authorization') == 'Bearer token-patient-a') {
            return patientAGetCompleter.future;
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        final inFlightSync = MockInsuranceRepository.instance.syncWithBackend();
        await Future<void>.delayed(const Duration(milliseconds: 15));

        await SessionManager.instance.clearSession();
        await SessionManager.instance.setSession(
          accessToken: 'token-patient-b',
          refreshToken: 'refresh-patient-b',
          phone: '+16505559102',
          patientId: 'pat-b',
          userId: 'usr-b',
        );

        patientAGetCompleter.complete(
          StubHttpResponse.json(200, {
            'success': true,
            'data': [
              {
                'id': 'pol-leaked-a',
                'providerName': 'Patient A Secret Insurance',
                'policyNumber': 'PAT-A-SECRET',
                'insuranceType': 'Health',
              }
            ],
          }),
        );
        await inFlightSync;

        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
        expect(MockInsuranceRepository.instance.hasPolicyFromBackend, isFalse);
        expect(MockInsuranceRepository.instance.isLoading, isFalse);
      },
    );

    test(
      'in-flight fetchAttachmentBytes for Patient A never poisons Patient B cache after clearSession/setSession',
      () async {
        final patientABytesCompleter = Completer<StubHttpResponse>();
        final fakeClient = FakeHttpClient((call) async {
          if (call.uri.path.endsWith('/attachments/file/shared_name.png')) {
            if (call.header('authorization') == 'Bearer token-patient-a') {
              return patientABytesCompleter.future;
            }
            return StubHttpResponse.bytes(200, [7, 7, 7]);
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        final inFlightFetch = MockInsuranceRepository.instance
            .fetchAttachmentBytes('/api/v1/attachments/file/shared_name.png');
        await Future<void>.delayed(const Duration(milliseconds: 15));

        await SessionManager.instance.clearSession();
        await SessionManager.instance.setSession(
          accessToken: 'token-patient-b',
          refreshToken: 'refresh-patient-b',
          phone: '+16505559102',
          patientId: 'pat-b',
          userId: 'usr-b',
        );

        patientABytesCompleter.complete(
          StubHttpResponse.bytes(200, [1, 2, 3, 99]),
        );
        final staleResult = await inFlightFetch;
        expect(staleResult, isNull);

        final patientBBytes = await MockInsuranceRepository.instance
            .fetchAttachmentBytes('/api/v1/attachments/file/shared_name.png');
        expect(patientBBytes, equals(Uint8List.fromList([7, 7, 7])));
      },
    );

    test(
      'in-flight createPolicy, updatePolicy, deletePolicy, and getPolicyById abort safely on session reset',
      () async {
        final createCompleter = Completer<StubHttpResponse>();
        final updateCompleter = Completer<StubHttpResponse>();
        final deleteCompleter = Completer<StubHttpResponse>();
        final getByIdCompleter = Completer<StubHttpResponse>();

        final fakeClient = FakeHttpClient((call) async {
          if (call.uri.path.endsWith('/insurance/policies') &&
              call.method == 'POST') {
            return createCompleter.future;
          }
          if (call.uri.path.endsWith('/insurance/policies/pol-1') &&
              call.method == 'PUT') {
            return updateCompleter.future;
          }
          if (call.uri.path.endsWith('/insurance/policies/pol-1') &&
              call.method == 'DELETE') {
            return deleteCompleter.future;
          }
          if (call.uri.path.endsWith('/insurance/policies/pol-1') &&
              call.method == 'GET') {
            return getByIdCompleter.future;
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        final createFut = MockInsuranceRepository.instance.createPolicy({
          'providerName': 'Stale Create',
          'policyNumber': 'SC-1',
        });
        final updateFut = MockInsuranceRepository.instance.updatePolicy(
          'pol-1',
          {'providerName': 'Stale Update', 'policyNumber': 'SU-1'},
        );
        final deleteFut =
            MockInsuranceRepository.instance.deletePolicy('pol-1');
        final getByIdFut = MockInsuranceRepository.instance
            .getPolicyById('pol-1', forceRefresh: true);
        await Future<void>.delayed(const Duration(milliseconds: 15));

        MockInsuranceRepository.instance.reset();

        createCompleter.complete(StubHttpResponse.json(201, {
          'success': true,
          'data': {'id': 'pol-stale-c', 'providerName': 'Stale Create', 'policyNumber': 'SC-1'},
        }));
        updateCompleter.complete(StubHttpResponse.json(200, {
          'success': true,
          'data': {'id': 'pol-1', 'providerName': 'Stale Update', 'policyNumber': 'SU-1'},
        }));
        deleteCompleter.complete(StubHttpResponse.json(200, {'success': true}));
        getByIdCompleter.complete(StubHttpResponse.json(200, {
          'success': true,
          'data': {'id': 'pol-1', 'providerName': 'Stale Get', 'policyNumber': 'SG-1'},
        }));

        final createRes = await createFut;
        final updateRes = await updateFut;
        final deleteRes = await deleteFut;
        final getByIdRes = await getByIdFut;

        expect(createRes.isSuccess, isFalse);
        expect(updateRes.isSuccess, isFalse);
        expect(deleteRes.isSuccess, isFalse);
        expect(getByIdRes, isNull);
        expect(MockInsuranceRepository.instance.allPolicies, isEmpty);
      },
    );

    test(
      'syncWithBackend skips redundant getInsuranceCards fallback when getPolicies returns 401',
      () async {
        final fakeClient = FakeHttpClient((call) {
          if (call.uri.path.endsWith('/auth/token/refresh')) {
            return StubHttpResponse.json(401, {'message': 'Revoked'});
          }
          if (call.uri.path.endsWith('/insurance/policies')) {
            return StubHttpResponse.json(401, {'message': 'Unauthorized'});
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        await MockInsuranceRepository.instance.syncWithBackend();

        expect(
          fakeClient.calls
              .where((c) => c.uri.path.contains('/insurance-cards'))
              .length,
          equals(0),
        );
      },
    );

    test(
      'deletePolicy preserves remaining local policies when post-delete syncWithBackend fails with 500',
      () async {
        var deletedPol1 = false;
        var failNextSync = false;

        final fakeClient = FakeHttpClient((call) {
          if (call.uri.path.endsWith('/insurance/policies') &&
              call.method == 'GET') {
            if (failNextSync) {
              return StubHttpResponse.json(500, {'message': 'Transient DB error'});
            }
            return StubHttpResponse.json(200, {
              'success': true,
              'data': [
                if (!deletedPol1)
                  {
                    'id': 'pol-1',
                    'providerName': 'First Plan',
                    'policyNumber': 'FP-001',
                  },
                {
                  'id': 'pol-2',
                  'providerName': 'Second Plan',
                  'policyNumber': 'SP-002',
                },
              ],
            });
          }
          if (call.uri.path.endsWith('/patients/pat-a/insurance-cards') &&
              call.method == 'GET') {
            return StubHttpResponse.json(500, {'message': 'Transient DB error'});
          }
          if (call.uri.path.endsWith('/insurance/policies/pol-1') &&
              call.method == 'DELETE') {
            deletedPol1 = true;
            failNextSync = true;
            return StubHttpResponse.json(200, {'success': true});
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        await MockInsuranceRepository.instance.syncWithBackend();
        MockInsuranceRepository.instance.selectPolicy('pol-1');
        expect(
          MockInsuranceRepository.instance.allPolicies.map((p) => p.id),
          ['pol-1', 'pol-2'],
        );

        final delRes =
            await MockInsuranceRepository.instance.deletePolicy('pol-1');
        expect(delRes.isSuccess, isTrue);
        expect(
          MockInsuranceRepository.instance.allPolicies.map((p) => p.id),
          ['pol-2'],
        );
        expect(MockInsuranceRepository.instance.selectedPolicyId, isNull);
        expect(MockInsuranceRepository.instance.hasPolicyFromBackend, isTrue);
      },
    );

    test(
      'createPolicy and updatePolicy retain local policy list cleanly when post-mutation syncWithBackend fails with 500',
      () async {
        var failSync = false;
        final fakeClient = FakeHttpClient((call) {
          if (call.uri.path.endsWith('/insurance/policies') &&
              call.method == 'GET') {
            if (failSync) {
              return StubHttpResponse.json(500, {'message': 'Sync down'});
            }
            return StubHttpResponse.json(200, {
              'success': true,
              'data': [
                {
                  'id': 'pol-existing',
                  'providerName': 'Existing Plan',
                  'policyNumber': 'EX-100',
                  'isPrimary': true,
                },
              ],
            });
          }
          if (call.uri.path.endsWith('/patients/pat-a/insurance-cards') &&
              call.method == 'GET') {
            return StubHttpResponse.json(500, {'message': 'Sync down'});
          }
          if (call.uri.path.endsWith('/insurance/policies') &&
              call.method == 'POST') {
            failSync = true;
            return StubHttpResponse.json(201, {
              'success': true,
              'data': {
                'id': 'pol-new',
                'providerName': 'New Primary Plan',
                'policyNumber': 'NP-200',
                'isPrimary': true,
              },
            });
          }
          if (call.uri.path.endsWith('/insurance/policies/pol-new') &&
              call.method == 'PUT') {
            failSync = true;
            return StubHttpResponse.json(200, {
              'success': true,
              'data': {
                'id': 'pol-new',
                'providerName': 'New Primary Updated',
                'policyNumber': 'NP-200',
                'isPrimary': false,
              },
            });
          }
          return StubHttpResponse.json(200, {'success': true, 'data': []});
        });
        ApiClient.instance.configureHttpClientForTesting(client: fakeClient);

        await MockInsuranceRepository.instance.syncWithBackend();
        expect(MockInsuranceRepository.instance.allPolicies, hasLength(1));

        final createRes = await MockInsuranceRepository.instance.createPolicy({
          'providerName': 'New Primary Plan',
          'policyNumber': 'NP-200',
          'isPrimary': true,
        });
        expect(createRes.isSuccess, isTrue);
        expect(
          MockInsuranceRepository.instance.allPolicies.map((p) => p.id),
          containsAll(['pol-new', 'pol-existing']),
        );
        expect(
          MockInsuranceRepository.instance.designatedPrimaryPolicy?.id,
          equals('pol-new'),
        );

        final updateRes = await MockInsuranceRepository.instance.updatePolicy(
          'pol-new',
          {'providerName': 'New Primary Updated', 'isPrimary': false},
        );
        expect(updateRes.isSuccess, isTrue);
        final updatedLocal = MockInsuranceRepository.instance.allPolicies
            .firstWhere((p) => p.id == 'pol-new');
        expect(updatedLocal.providerName, equals('New Primary Updated'));
        expect(updatedLocal.isPrimary, isFalse);
        expect(
          MockInsuranceRepository.instance.allPolicies.map((p) => p.id),
          containsAll(['pol-new', 'pol-existing']),
        );
      },
    );
  });
}
