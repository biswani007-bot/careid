import 'dart:convert';
import 'dart:io';

import 'package:care_id_patient_app/features/insurance/data/insurance_share_service.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory scratchTempDir;
  late Directory scratchDocsDir;

  const samplePolicy = InsurancePolicy(
    id: 'pol-internal-id-999',
    patientProfileId: 'pat-profile-secret-888',
    providerName: 'Apex Mutual Health',
    memberName: 'Alex Rivera',
    policyNumber: 'APX-2026-00419',
    groupNumber: 'GRP-APX-901',
    insuranceType: 'Health',
    status: 'ACTIVE',
    verificationStatus: 'PENDING',
    expiryDate: '2028-12-31',
    coverageDetails: 'Outpatient & Preventive Care',
    attachmentId: 'att-secret-777',
    documentUrl: '/api/v1/attachments/file/private_doc.png',
    backAttachmentId: 'att-back-secret-666',
    backDocumentUrl: '/api/v1/attachments/file/private_back.png',
    qrToken: 'qr-secret-token-555',
  );

  setUp(() {
    scratchTempDir =
        Directory.systemTemp.createTempSync('careid_ins_share_tmp_');
    scratchDocsDir =
        Directory.systemTemp.createTempSync('careid_ins_share_docs_');
    InsuranceShareService.instance.resetTestHooks();
    InsuranceShareService.instance.temporaryDirectoryProvider =
        () async => scratchTempDir;
    InsuranceShareService.instance.documentsDirectoryProvider =
        () async => scratchDocsDir;
    InsuranceShareService.instance.nowProvider =
        () => DateTime(2026, 11, 28, 12, 30, 0);
  });

  tearDown(() {
    InsuranceShareService.instance.resetTestHooks();
    if (scratchTempDir.existsSync()) {
      scratchTempDir.deleteSync(recursive: true);
    }
    if (scratchDocsDir.existsSync()) {
      scratchDocsDir.deleteSync(recursive: true);
    }
  });

  group('InsuranceShareSelection opt-in & privacy', () {
    test('default selection masks policy number and omits optional fields', () {
      const selection = InsuranceShareSelection();
      final fields = Map.fromEntries(selection.buildDisclosedFields(samplePolicy));

      expect(fields['Provider'], equals('Apex Mutual Health'));
      expect(fields['Policy Number'], equals('•••• 0419'));
      expect(fields['Insurance Type'], equals('Health'));
      expect(fields['Valid Up To'], equals('2028-12-31'));
      expect(fields['Status'], equals('ACTIVE'));
      expect(fields.containsKey('Group Number'), isFalse);
      expect(fields.containsKey('Coverage Details'), isFalse);
    });

    test('unmasked policy number and selective toggles exclude unchecked fields', () {
      const selection = InsuranceShareSelection(
        includeProviderName: true,
        includePolicyNumber: false,
        includeInsuranceType: true,
        includeExpiryDate: false,
        includeStatus: false,
        includeGroupNumber: false,
        includeCoverageDetails: true,
      );

      final summary = InsuranceShareService.instance.buildShareTextSummary(
        policy: samplePolicy,
        selection: selection,
      );

      expect(summary, contains('Apex Mutual Health'));
      expect(summary, contains('Health'));
      expect(summary, contains('Outpatient & Preventive Care'));
      expect(summary, contains('Self-Reported Card'));
      expect(summary, isNot(contains('Verified Policy')));
      expect(summary, isNot(contains('APX-2026-00419')));
      expect(summary, isNot(contains('0419')));
      expect(summary, isNot(contains('GRP-APX-901')));
      expect(summary, isNot(contains('2028-12-31')));
      expect(summary, isNot(contains('pol-internal-id-999')));
      expect(summary, isNot(contains('pat-profile-secret-888')));
      expect(summary, isNot(contains('att-secret-777')));
      expect(summary, isNot(contains('private_doc.png')));
      expect(summary, isNot(contains('qr-secret-token-555')));
      expect(summary, isNot(contains('Alex Rivera')));
    });

    test('all-off selection is rejected cleanly', () async {
      const none = InsuranceShareSelection(
        includeProviderName: false,
        includePolicyNumber: false,
        includeInsuranceType: false,
        includeExpiryDate: false,
        includeStatus: false,
        includeGroupNumber: false,
        includeCoverageDetails: false,
      );

      expect(none.hasAnyFieldSelected, isFalse);
      expect(
        () => InsuranceShareService.instance.buildShareTextSummary(
          policy: samplePolicy,
          selection: none,
        ),
        throwsArgumentError,
      );

      final res = await InsuranceShareService.instance.shareInsuranceCard(
        policy: samplePolicy,
        selection: none,
        format: InsuranceShareFormat.png,
      );
      expect(res.completed, isFalse);
      expect(res.cancelled, isFalse);
    });
  });

  group('PDF and PNG virtual insurance card generation', () {
    test(
      'uncompressed PDF contains only selected fields, handles Unicode, and leaks zero internal IDs or URLs',
      () async {
        const unicodePolicy = InsurancePolicy(
          id: 'pol-unicode-internal',
          patientProfileId: 'pat-unicode-secret',
          providerName: 'Apex & Care (Plus) — Santé',
          policyNumber: 'APX-(2026)/&0099',
          groupNumber: 'GRP-HIDDEN-777',
          insuranceType: 'Other',
          status: 'ACTIVE',
          verificationStatus: 'PENDING',
          expiryDate: '2030-01-31',
          attachmentId: 'att-hidden-1',
          documentUrl: '/api/v1/attachments/file/hidden.pdf',
          qrToken: 'qr-hidden-token',
        );
        const selection = InsuranceShareSelection(
          includeProviderName: true,
          includePolicyNumber: true,
          maskPolicyNumber: true,
          includeInsuranceType: true,
          includeExpiryDate: true,
          includeStatus: true,
          includeGroupNumber: false,
          includeCoverageDetails: false,
        );

        final pdfBytes =
            await InsuranceShareService.instance.buildInsuranceCardPdfBytes(
          policy: unicodePolicy,
          selection: selection,
          compress: false,
        );

        final header = ascii.decode(pdfBytes.sublist(0, 7), allowInvalid: true);
        final tail = ascii
            .decode(pdfBytes.sublist(pdfBytes.length - 16), allowInvalid: true)
            .trim();
        expect(header, equals('%PDF-1.'));
        expect(tail, endsWith('%%EOF'));

        final pdfText = latin1.decode(pdfBytes, allowInvalid: true);
        expect(pdfText, contains('(CareID)'));
        expect(pdfText, contains('(Insurance)'));
        expect(pdfText, contains('(SELF-REPORTED)'));
        expect(pdfText, contains('(CARD)'));
        expect(pdfText, isNot(contains('(VERIFIED)')));
        expect(pdfText, contains('(0099)'));
        expect(pdfText, isNot(contains('APX-(2026)/&0099')));
        expect(pdfText, isNot(contains('GRP-HIDDEN-777')));
        expect(pdfText, isNot(contains('pol-unicode-internal')));
        expect(pdfText, isNot(contains('pat-unicode-secret')));
        expect(pdfText, isNot(contains('att-hidden-1')));
        expect(pdfText, isNot(contains('/api/v1/')));
        expect(pdfText, isNot(contains('qr-hidden-token')));
      },
    );

    test('verified policy PDF reflects VERIFIED POLICY badge', () async {
      final verified = samplePolicy.copyWith(verificationStatus: 'VERIFIED');
      final pdfBytes =
          await InsuranceShareService.instance.buildInsuranceCardPdfBytes(
        policy: verified,
        selection: const InsuranceShareSelection(),
        compress: false,
      );
      final pdfText = latin1.decode(pdfBytes, allowInvalid: true);
      expect(pdfText, contains('(VERIFIED)'));
      expect(pdfText, contains('(POLICY)'));
    });

    test('PNG generation produces valid PNG magic bytes headless without GoogleFonts', () async {
      final pngBytes =
          await InsuranceShareService.instance.buildInsuranceCardPngBytes(
        policy: samplePolicy,
        selection: const InsuranceShareSelection(
          includeGroupNumber: true,
          includeCoverageDetails: true,
        ),
      );

      expect(pngBytes.length, greaterThan(1000));
      expect(
        pngBytes.sublist(0, 8),
        equals([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      );
    });

    test('PNG renders long Coverage Details full-width cleanly even when Group Number is also enabled', () async {
      final longCoveragePolicy = samplePolicy.copyWith(
        coverageDetails:
            'Comprehensive Inpatient, Outpatient, Diagnostics, Dental & Emergency Evacuation Coverage Up To \$500,000 Annually',
      );
      final pngBytes =
          await InsuranceShareService.instance.buildInsuranceCardPngBytes(
        policy: longCoveragePolicy,
        selection: const InsuranceShareSelection(
          includeProviderName: true,
          includePolicyNumber: true,
          includeInsuranceType: true,
          includeExpiryDate: true,
          includeStatus: true,
          includeGroupNumber: true,
          includeCoverageDetails: true,
        ),
      );

      expect(pngBytes.length, greaterThan(1000));
      expect(
        pngBytes.sublist(0, 8),
        equals([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      );
      expect(
        InsuranceShareService.toPdfSafeText('28 Nov 2026 — 12:30\u202FPM'),
        equals('28 Nov 2026 - 12:30 PM'),
      );
    });
  });

  group('shareInsuranceCard & downloadInsuranceCardPdf', () {
    test('shares PNG and PDF via injectable shareHandler with clean filenames and MIME types', () async {
      final capturedParams = <ShareParams>[];
      InsuranceShareService.instance.shareHandler = (params) async {
        capturedParams.add(params);
        return const ShareResult('shared', ShareResultStatus.success);
      };

      final pngRes = await InsuranceShareService.instance.shareInsuranceCard(
        policy: samplePolicy,
        selection: const InsuranceShareSelection(),
        format: InsuranceShareFormat.png,
      );
      expect(pngRes.completed, isTrue);
      expect(pngRes.cancelled, isFalse);
      expect(pngRes.filePath, endsWith('.png'));
      expect(File(pngRes.filePath!).existsSync(), isTrue);

      final pdfRes = await InsuranceShareService.instance.shareInsuranceCard(
        policy: samplePolicy,
        selection: const InsuranceShareSelection(includeProviderName: false),
        format: InsuranceShareFormat.pdf,
      );
      expect(pdfRes.completed, isTrue);
      expect(pdfRes.filePath, endsWith('.pdf'));
      expect(File(pdfRes.filePath!).existsSync(), isTrue);

      expect(capturedParams, hasLength(2));
      expect(capturedParams[0].files?.single.mimeType, equals('image/png'));
      expect(
        capturedParams[0].subject,
        equals('CareID Insurance Card — Apex Mutual Health'),
      );
      expect(capturedParams[1].files?.single.mimeType, equals('application/pdf'));
      expect(
        capturedParams[1].subject,
        equals('CareID Virtual Insurance Card'),
      );
      // Never put policy number or internal IDs in filenames or text
      expect(capturedParams[0].files?.single.path, isNot(contains('0419')));
      expect(capturedParams[1].files?.single.path, isNot(contains('Apex')));
      expect(capturedParams[0].text, isNull);
    });

    test('handles ShareResultStatus.dismissed, unavailable, and MissingPluginException cleanly', () async {
      InsuranceShareService.instance.shareHandler = (_) async =>
          const ShareResult('', ShareResultStatus.dismissed);

      final dismissedRes =
          await InsuranceShareService.instance.shareInsuranceCard(
        policy: samplePolicy,
        selection: const InsuranceShareSelection(),
        format: InsuranceShareFormat.png,
      );
      expect(dismissedRes.completed, isFalse);
      expect(dismissedRes.cancelled, isTrue);

      InsuranceShareService.instance.shareHandler = (_) async =>
          const ShareResult('', ShareResultStatus.unavailable);

      final unavailableRes =
          await InsuranceShareService.instance.shareInsuranceCard(
        policy: samplePolicy,
        selection: const InsuranceShareSelection(),
        format: InsuranceShareFormat.pdf,
      );
      expect(unavailableRes.completed, isFalse);
      expect(unavailableRes.cancelled, isFalse);

      InsuranceShareService.instance.shareHandler = (_) async {
        throw MissingPluginException('No share plugin');
      };

      final missingPluginRes =
          await InsuranceShareService.instance.shareInsuranceCard(
        policy: samplePolicy,
        selection: const InsuranceShareSelection(),
        format: InsuranceShareFormat.png,
      );
      expect(missingPluginRes.completed, isFalse);
      expect(missingPluginRes.cancelled, isFalse);
      expect(missingPluginRes.message, contains('unavailable'));
    });

    test('downloadInsuranceCardPdf saves valid PDF to documents directory', () async {
      final downloaded =
          await InsuranceShareService.instance.downloadInsuranceCardPdf(
        policy: samplePolicy,
        selection: const InsuranceShareSelection(),
      );

      expect(File(downloaded.filePath).existsSync(), isTrue);
      expect(downloaded.fileName, endsWith('.pdf'));
      expect(
        ascii.decode(downloaded.pdfBytes.sublist(0, 7)),
        equals('%PDF-1.'),
      );
    });
  });
}
