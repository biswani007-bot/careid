import 'dart:convert';

/// A draft retry reuses its key, but issuing the prescription or saving edited
/// draft content is a distinct creation request.
class PrescriptionDraftKey {
  String? _signature;
  String? _key;

  String forPayload(
    Map<String, dynamic> payload,
    String issuanceKey,
    String Function() newKey,
  ) {
    final signature = jsonEncode(payload);
    if (_signature != signature) {
      _key = _signature == null ? '${issuanceKey}_draft' : '${newKey()}_draft';
      _signature = signature;
    }
    return _key!;
  }
}
