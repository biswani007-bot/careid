import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Saved unverified insurance policy is not marked Verified/Active by default', () {
    final policy = InsurancePolicy.fromJson({
      'id': 'pol-1',
      'providerName': 'Blue Cross',
      'policyNumber': 'POL-9988',
      'status': 'DRAFT',
      'verificationStatus': 'PENDING',
    });

    expect(policy.isVerified, isFalse);
    expect(policy.policyVerificationLabel, 'Pending');
  });
}
