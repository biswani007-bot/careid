import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';

void main() {
  test('rejects non-original and external attachment references', () async {
    for (final path in ['https://example.invalid/file.pdf', '/records/export/pdf', '/api/v1/attachments/file/att-x-../file.pdf', '/api/v1/attachments/file/att-x.pdf?token=invalid']) {
      final result = await HealthRecordsService.instance.downloadAttachmentBytes(path);
      expect(result.statusCode, 400);
      expect(result.isSuccess, isFalse);
    }
  });
}
