import 'dart:convert';
import 'dart:typed_data';

/// Synthetic patient identity used exclusively for opaque-box E2E tests.
class SyntheticPatient {
  final String key;
  final String phone;
  final String firstName;
  final String lastName;
  final String dateOfBirth;
  final String gender;
  final String bloodGroup;
  final String address;
  final String email;

  const SyntheticPatient({
    required this.key,
    required this.phone,
    required this.firstName,
    required this.lastName,
    required this.dateOfBirth,
    required this.gender,
    required this.bloodGroup,
    required this.address,
    required this.email,
  });

  String get fullName => '$firstName $lastName';

  Map<String, dynamic> toDemographicsPayload() => <String, dynamic>{
        'firstName': firstName,
        'lastName': lastName,
        'dateOfBirth': dateOfBirth,
        'gender': gender,
        'bloodGroup': bloodGroup,
        'address': address,
      };
}

/// Synthetic insurance policy fixture specification.
class SyntheticPolicySpec {
  final String providerName;
  final String policyNumber;
  final String insuranceType; // Health | Dental | Vision | Other
  final String expiryDate; // YYYY-MM-DD
  final String startDate; // YYYY-MM-DD
  final bool? isPrimary;
  final String status;
  final String? groupNumber;
  final String? coverageDetails;

  const SyntheticPolicySpec({
    required this.providerName,
    required this.policyNumber,
    required this.insuranceType,
    required this.expiryDate,
    this.startDate = '2026-01-01',
    this.isPrimary,
    this.status = 'ACTIVE',
    this.groupNumber,
    this.coverageDetails,
  });

  Map<String, dynamic> toBackendPayload({
    String? attachmentId,
    String? documentUrl,
    String? documentName,
    String? documentMimeType,
    String? backAttachmentId,
    String? backDocumentUrl,
    String? backDocumentName,
    String? backDocumentMimeType,
  }) {
    return <String, dynamic>{
      'providerName': providerName,
      'policyNumber': policyNumber,
      'insuranceType': insuranceType,
      'expiryDate': expiryDate,
      'startDate': startDate,
      'isPrimary': ?isPrimary,
      'status': status,
      'groupNumber': ?groupNumber,
      'coverageDetails': ?coverageDetails,
      'attachmentId': ?attachmentId,
      'documentUrl': ?documentUrl,
      'documentName': ?documentName,
      'documentMimeType': ?documentMimeType,
      'backAttachmentId': ?backAttachmentId,
      'backDocumentUrl': ?backDocumentUrl,
      'backDocumentName': ?backDocumentName,
      'backDocumentMimeType': ?backDocumentMimeType,
    };
  }
}

/// Deterministic, zero-PII synthetic test data and binary document generators.
///
/// Strictly excludes all hardcoded demo strings (`Cigna`, `CIG-112233`,
/// `Blue Shield`, `Sarah Jenkins`, `Aura Health`) and any real patient data.
class SyntheticData {
  SyntheticData._();

  static final RegExp syntheticPhonePattern = RegExp(r'^\+1\d{3}555\d{4}$');

  static const SyntheticPatient patientA = SyntheticPatient(
    key: 'patient_a',
    phone: '+16505559101',
    firstName: 'Alex',
    lastName: 'Rivera',
    dateOfBirth: '1991-04-15',
    gender: 'Male',
    bloodGroup: 'O_POSITIVE',
    address: '100 Synthetic Way, Austin, TX',
    email: 'alex.rivera.e2e@example.invalid',
  );

  static const SyntheticPatient patientB = SyntheticPatient(
    key: 'patient_b',
    phone: '+16505559102',
    firstName: 'Jordan',
    lastName: 'Chen',
    dateOfBirth: '1988-09-22',
    gender: 'Female',
    bloodGroup: 'A_POSITIVE',
    address: '200 Testcase Blvd, Denver, CO',
    email: 'jordan.chen.e2e@example.invalid',
  );

  /// Generates a unique synthetic E.164 phone matching `/^\+1\d{3}555\d{4}$/`.
  static int _phoneCounter = 0;

  static String uniqueSyntheticPhone({int? seed}) {
    final value = seed ?? ((DateTime.now().microsecondsSinceEpoch + (_phoneCounter++)) % 9000 + 1000);
    final suffix = (value.abs() % 9000 + 1000).toString().padLeft(4, '0');
    final phone = '+1650555$suffix';
    assert(syntheticPhonePattern.hasMatch(phone));
    return phone;
  }

  static bool isValidSyntheticPhone(String phone) =>
      syntheticPhonePattern.hasMatch(phone);

  static const List<String> allowedInsuranceTypes = <String>[
    'Health',
    'Dental',
    'Vision',
    'Other',
  ];

  /// Synthetic provider names (zero Cigna / Blue Shield / Aura Health).
  static const String healthProvider = 'Apex Mutual Health';
  static const String dentalProvider = 'Veridian Dental Care';
  static const String visionProvider = 'ClearSight Vision';
  static const String otherProvider = 'Harbor General Plan';

  /// Synthetic policy numbers (zero CIG-112233).
  static const String healthPolicyNumber = 'APX-2026-00419';
  static const String dentalPolicyNumber = 'MRD-2026-00822';
  static const String visionPolicyNumber = 'NSV-2026-00193';
  static const String otherPolicyNumber = 'HBR-2026-00774';

  static const SyntheticPolicySpec healthPolicy = SyntheticPolicySpec(
    providerName: healthProvider,
    policyNumber: healthPolicyNumber,
    insuranceType: 'Health',
    expiryDate: '2028-12-31',
    isPrimary: true,
    groupNumber: 'GRP-APX-901',
    coverageDetails: 'Comprehensive Synthetic Health Plan',
  );

  static const SyntheticPolicySpec dentalPolicy = SyntheticPolicySpec(
    providerName: dentalProvider,
    policyNumber: dentalPolicyNumber,
    insuranceType: 'Dental',
    expiryDate: '2029-06-30',
    isPrimary: false,
    groupNumber: 'GRP-VRD-402',
    coverageDetails: 'Preventive & Restorative Synthetic Dental',
  );

  static const SyntheticPolicySpec visionPolicy = SyntheticPolicySpec(
    providerName: visionProvider,
    policyNumber: visionPolicyNumber,
    insuranceType: 'Vision',
    expiryDate: '2028-09-15',
    isPrimary: false,
    groupNumber: 'GRP-CSV-118',
    coverageDetails: 'Annual Eye Exam & Corrective Lenses',
  );

  static const SyntheticPolicySpec otherPolicy = SyntheticPolicySpec(
    providerName: otherProvider,
    policyNumber: otherPolicyNumber,
    insuranceType: 'Other',
    expiryDate: '2030-01-31',
    isPrimary: false,
    groupNumber: 'GRP-HBR-774',
    coverageDetails: 'Supplemental Hospital Indemnity',
  );

  static const List<SyntheticPolicySpec> allTypePolicies = <SyntheticPolicySpec>[
    healthPolicy,
    dentalPolicy,
    visionPolicy,
    otherPolicy,
  ];

  static const String futureExpiryIso = '2028-12-31';
  static const String pastExpiryIso = '2020-01-15';

  /// Demo / forbidden strings that must NEVER appear in synthetic fixtures or UI
  /// outputs unless explicitly returned by a real backend record for the user.
  static const List<String> forbiddenDemoStrings = <String>[
    'Cigna',
    'CIG-112233',
    'Blue Shield',
    'Sarah Jenkins',
    'Aura Health',
  ];

  static List<String> findForbiddenDemoStrings(String text) {
    final lower = text.toLowerCase();
    return forbiddenDemoStrings
        .where((forbidden) => lower.contains(forbidden.toLowerCase()))
        .toList();
  }

  /// Generates a valid, decodable 1x1 RGBA PNG image.
  static Uint8List validPngBytes({
    int r = 0x28,
    int g = 0x00,
    int b = 0x6D,
    int a = 0xFF,
  }) {
    final builder = BytesBuilder(copy: false);
    // PNG file signature
    builder.add(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

    // IHDR: 1x1, 8-bit RGBA (color type 6)
    final ihdr = Uint8List.fromList(<int>[
      0x00, 0x00, 0x00, 0x01, // width = 1
      0x00, 0x00, 0x00, 0x01, // height = 1
      0x08, // bit depth = 8
      0x06, // color type = RGBA
      0x00, // compression = deflate
      0x00, // filter = adaptive
      0x00, // interlace = none
    ]);
    _writePngChunk(builder, 'IHDR', ihdr);

    // Raw scanline: filter=0 + RGBA
    final rawScanline = Uint8List.fromList(<int>[0x00, r & 0xFF, g & 0xFF, b & 0xFF, a & 0xFF]);
    final adler = _adler32(rawScanline);
    // Zlib stream with stored (uncompressed) deflate block of length 5
    final idat = Uint8List.fromList(<int>[
      0x78, 0x01, // zlib CMF/FLG
      0x01, // BFINAL=1, BTYPE=00 (no compression)
      0x05, 0x00, // LEN = 5 (little-endian)
      0xFA, 0xFF, // NLEN = ~5 (little-endian)
      ...rawScanline,
      (adler >> 24) & 0xFF,
      (adler >> 16) & 0xFF,
      (adler >> 8) & 0xFF,
      adler & 0xFF,
    ]);
    _writePngChunk(builder, 'IDAT', idat);

    // IEND
    _writePngChunk(builder, 'IEND', Uint8List(0));
    return builder.takeBytes();
  }

  /// Minimal valid 1x1 grayscale JPEG (SOI + APP0 + DQT + SOF0 + DHT + SOS + EOI).
  static Uint8List validJpegBytes() {
    return Uint8List.fromList(const <int>[
      0xFF, 0xD8, // SOI
      0xFF, 0xE0, 0x00, 0x10, // APP0
      0x4A, 0x46, 0x49, 0x46, 0x00, // "JFIF\0"
      0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
      0xFF, 0xDB, 0x00, 0x43, 0x00, // DQT
      0x08, 0x06, 0x06, 0x07, 0x06, 0x05, 0x08, 0x07,
      0x07, 0x07, 0x09, 0x09, 0x08, 0x0A, 0x0C, 0x14,
      0x0D, 0x0C, 0x0B, 0x0B, 0x0C, 0x19, 0x12, 0x13,
      0x0F, 0x14, 0x1D, 0x1A, 0x1F, 0x1E, 0x1D, 0x1A,
      0x1C, 0x1C, 0x20, 0x24, 0x2E, 0x27, 0x20, 0x22,
      0x2C, 0x23, 0x1C, 0x1C, 0x28, 0x37, 0x29, 0x2C,
      0x30, 0x31, 0x34, 0x34, 0x34, 0x1F, 0x27, 0x39,
      0x3D, 0x38, 0x32, 0x3C, 0x2E, 0x33, 0x34, 0x32,
      0xFF, 0xC0, 0x00, 0x0B, 0x08, 0x00, 0x01, 0x00, 0x01, 0x01, 0x01, 0x11, 0x00, // SOF0 1x1
      0xFF, 0xC4, 0x00, 0x14, 0x00, // DHT DC
      0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      0x08,
      0xFF, 0xC4, 0x00, 0x14, 0x10, // DHT AC
      0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      0x00,
      0xFF, 0xDA, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3F, 0x00, // SOS
      0x40, 0x3F, // encoded 1x1 data (DC cat 8 + value 128 + AC EOB + padding)
      0xFF, 0xD9, // EOI
    ]);
  }

  /// Minimal valid `%PDF-1.4` document with valid xref offsets and `%%EOF`.
  static Uint8List validPdfBytes({String label = 'Synthetic Insurance Card'}) {
    final safeLabel = label.replaceAll(RegExp(r'[()\\]'), '');
    final streamContent = 'BT /F1 12 Tf 72 720 Td ($safeLabel) Tj ET\n';
    final streamContentByteLength = utf8.encode(streamContent).length;
    final objects = <String>[
      '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
      '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
      '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n',
      '4 0 obj\n<< /Length $streamContentByteLength >>\nstream\n$streamContent'
          'endstream\nendobj\n',
      '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
    ];

    final builder = BytesBuilder(copy: false);
    builder.add(utf8.encode('%PDF-1.4\n'));
    final offsets = <int>[0];
    for (final obj in objects) {
      offsets.add(builder.length);
      builder.add(utf8.encode(obj));
    }
    final xrefOffset = builder.length;
    builder.add(utf8.encode('xref\n0 ${objects.length + 1}\n'));
    builder.add(utf8.encode('0000000000 65535 f \n'));
    for (var i = 1; i <= objects.length; i++) {
      builder.add(
        utf8.encode('${offsets[i].toString().padLeft(10, '0')} 00000 n \n'),
      );
    }
    builder.add(
      utf8.encode('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'),
    );
    builder.add(utf8.encode('startxref\n$xrefOffset\n%%EOF\n'));
    return builder.takeBytes();
  }

  /// Generates >10MB payload (default 10MB + 1KB) with optional valid PNG header.
  static Uint8List oversized11MbBytes({bool withPngHeader = true}) =>
      oversizedBytes(10 * 1024 * 1024 + 1024, withPngHeader: withPngHeader);

  /// Generates >15MB payload (default 15MB + 1KB) with optional valid PDF header.
  static Uint8List oversized16MbBytes({bool withPdfHeader = true}) {
    final bytes = Uint8List(15 * 1024 * 1024 + 1024);
    if (withPdfHeader) {
      final pdf = validPdfBytes();
      bytes.setRange(0, pdf.length, pdf);
    }
    return bytes;
  }

  static Uint8List oversizedBytes(int sizeBytes, {bool withPngHeader = true}) {
    final bytes = Uint8List(sizeBytes);
    if (withPngHeader) {
      final png = validPngBytes();
      final copyLen = png.length < sizeBytes ? png.length : sizeBytes;
      bytes.setRange(0, copyLen, png);
    }
    return bytes;
  }

  /// Invalid magic bytes: Windows PE `MZ` executable header masquerading as media/PDF.
  static Uint8List invalidExecutableBytes() {
    return Uint8List.fromList(const <int>[
      0x4D, 0x5A, 0x90, 0x00, 0x03, 0x00, 0x00, 0x00,
      0x04, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0x00, 0x00,
    ]);
  }

  /// Plaintext masquerading as PNG or PDF for magic-byte rejection tests.
  static Uint8List invalidTextPayloadBytes() =>
      Uint8List.fromList(utf8.encode('NOT_A_VALID_BINARY_DOCUMENT_PAYLOAD'));

  static Uint8List emptyBytes() => Uint8List(0);

  static void _writePngChunk(BytesBuilder builder, String type, Uint8List data) {
    final len = data.length;
    builder.add(<int>[
      (len >> 24) & 0xFF,
      (len >> 16) & 0xFF,
      (len >> 8) & 0xFF,
      len & 0xFF,
    ]);
    final typeBytes = ascii.encode(type);
    builder.add(typeBytes);
    builder.add(data);

    final crcInput = Uint8List(typeBytes.length + data.length)
      ..setRange(0, typeBytes.length, typeBytes)
      ..setRange(typeBytes.length, typeBytes.length + data.length, data);
    final crc = _crc32(crcInput);
    builder.add(<int>[
      (crc >> 24) & 0xFF,
      (crc >> 16) & 0xFF,
      (crc >> 8) & 0xFF,
      crc & 0xFF,
    ]);
  }

  static int _crc32(Uint8List data) {
    var crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        if ((crc & 1) != 0) {
          crc = (crc >>> 1) ^ 0xEDB88320;
        } else {
          crc = crc >>> 1;
        }
      }
    }
    return crc ^ 0xFFFFFFFF;
  }

  static int _adler32(Uint8List data) {
    const int modAdler = 65521;
    var a = 1;
    var b = 0;
    for (final byte in data) {
      a = (a + byte) % modAdler;
      b = (b + a) % modAdler;
    }
    return (b << 16) | a;
  }
}
