import 'package:care_id_patient_app/core/network/api_constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Patient App ApiConstants', () {
    test('defaults to local backend URL in debug/test mode', () {
      expect(ApiConstants.isUsingLocalBackend, isTrue);
      expect(ApiConstants.baseUrl, 'http://127.0.0.1:3001/api/v1');
    });
  });
}
