import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/network/api_client.dart';
import '../../insurance/data/insurance_service.dart';
import '../../insurance/data/mock_insurance_repository.dart';
import '../../profile/data/demo_patient_profile_store.dart';
import '../../records/data/health_records_service.dart';

class PatientExportResult {
  final bool isSuccess;
  final String? filePath;
  final String? fileName;
  final int fileSizeBytes;
  final String? errorMessage;

  const PatientExportResult({
    required this.isSuccess,
    this.filePath,
    this.fileName,
    this.fileSizeBytes = 0,
    this.errorMessage,
  });
}

class PatientExportService {
  PatientExportService._();
  static final PatientExportService instance = PatientExportService._();

  /// Generates a comprehensive, patient-authorized data export ZIP package
  /// containing manifest.json, profile.json, insurance.json, health_records.json,
  /// and original attached documents.
  Future<PatientExportResult> generatePatientDataExportZip() async {
    try {
      final archive = Archive();
      final now = DateTime.now();
      final dateStr = DateFormat('yyyyMMdd_HHmmss').format(now);
      final manifestEntries = <String, dynamic>{
        'careIdExportVersion': '1.0.0',
        'generatedAt': now.toIso8601String(),
        'platform': 'CareID Patient Mobile',
        'files': <String>[],
      };

      // 1. Patient Profile
      await DemoPatientProfileStore.instance.loadFromBackend();
      final store = DemoPatientProfileStore.instance;
      final profile = store.currentProfile;
      final profileMap = {
        'fullName': profile.fullName,
        'email': profile.email,
        'mobile': profile.mobile,
        'dateOfBirth': profile.dateOfBirth,
        'gender': profile.gender,
        'bloodGroup': profile.bloodGroup,
        'address': profile.address,
        'patientId': profile.patientId,
        'ciNumber': profile.ciNumber,
        'allergies': store.knownAllergies,
        'chronicConditions': store.chronicConditions,
        'emergencyContactName': store.emergencyContactName,
        'emergencyContactPhone': store.emergencyContactPhone,
        'emergencyContactRelationship': store.emergencyContactRelationship,
        'profileVisibility': store.profileVisibility,
      };
      final profileBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(profileMap));
      archive.addFile(ArchiveFile('patient_profile.json', profileBytes.length, profileBytes));
      (manifestEntries['files'] as List).add('patient_profile.json');

      // 2. Insurance Policies
      await MockInsuranceRepository.instance.syncWithBackend();
      final policies = MockInsuranceRepository.instance.allPolicies;
      final policiesList = policies.map((p) => {
        'id': p.id,
        'providerName': p.providerName,
        'policyNumber': p.policyNumber,
        'groupNumber': p.groupNumber,
        'memberName': p.memberName,
        'insuranceType': p.insuranceType,
        'status': p.status,
        'verificationStatus': p.verificationStatus,
        'expiryDate': p.expiryDate,
        'coverageDetails': p.coverageDetails,
        'attachmentId': p.attachmentId,
      }).toList();
      final insuranceBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(policiesList));
      archive.addFile(ArchiveFile('insurance_policies.json', insuranceBytes.length, insuranceBytes));
      (manifestEntries['files'] as List).add('insurance_policies.json');

      // Download insurance card images if available
      for (final pol in policies) {
        final docKey = pol.attachmentId ?? pol.documentUrl ?? pol.id;
        if (docKey.isNotEmpty) {
          final bytes = await MockInsuranceRepository.instance.fetchAttachmentBytes(docKey);
          if (bytes != null && bytes.isNotEmpty) {
            final fileName = 'attachments/insurance_${pol.id.substring(0, 8)}.png';
            archive.addFile(ArchiveFile(fileName, bytes.length, bytes));
            (manifestEntries['files'] as List).add(fileName);
          }
        }
      }

      // 3. Clinical & Health Records
      final recordsRes = await HealthRecordsService.instance.getRecords();
      if (recordsRes.isSuccess && recordsRes.data != null) {
        final recordsList = recordsRes.data!.map((r) => {
          'id': r.id,
          'title': r.title,
          'category': r.category,
          'recordType': r.recordType,
          'providerName': r.providerName,
          'providerClinic': r.providerClinic,
          'serviceDate': r.serviceDate,
          'primaryDiagnosis': r.primaryDiagnosis,
          'doctorObservations': r.doctorObservations,
          'verificationId': r.verificationId,
          'attachmentsCount': r.attachments.length,
          'attachmentNames': r.attachments.map((a) => a.name).toList(),
        }).toList();
        final recBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(recordsList));
        archive.addFile(ArchiveFile('health_records.json', recBytes.length, recBytes));
        (manifestEntries['files'] as List).add('health_records.json');
      }

      // 4. Manifest
      final manifestBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(manifestEntries));
      archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

      // 5. Encode Zip
      final zipEncoder = ZipEncoder();
      final zipBytes = zipEncoder.encode(archive);
      if (zipBytes == null) {
        return const PatientExportResult(
          isSuccess: false,
          errorMessage: 'Failed to compress patient export package',
        );
      }

      final docsDir = await getApplicationDocumentsDirectory();
      final outFileName = 'CareID_Patient_Data_Export_$dateStr.zip';
      final outFile = File('${docsDir.path}${Platform.pathSeparator}$outFileName');
      await outFile.writeAsBytes(zipBytes, flush: true);

      return PatientExportResult(
        isSuccess: true,
        filePath: outFile.path,
        fileName: outFileName,
        fileSizeBytes: zipBytes.length,
      );
    } catch (e) {
      return PatientExportResult(
        isSuccess: false,
        errorMessage: 'Export generation failed: $e',
      );
    }
  }
}
