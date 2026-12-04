import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class RecordedHttpCall {
  final String method;
  final Uri uri;
  final Map<String, List<String>> headers;
  final List<int> bodyBytes;

  const RecordedHttpCall({
    required this.method,
    required this.uri,
    required this.headers,
    required this.bodyBytes,
  });

  String? header(String name) {
    final lower = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower && entry.value.isNotEmpty) {
        return entry.value.first;
      }
    }
    return null;
  }

  String get bodyUtf8 => utf8.decode(bodyBytes, allowMalformed: true);
  String get bodyLatin1 => latin1.decode(bodyBytes, allowInvalid: true);
}

class StubHttpResponse {
  final int statusCode;
  final List<int> bodyBytes;
  final Map<String, String> headers;

  const StubHttpResponse({
    required this.statusCode,
    required this.bodyBytes,
    this.headers = const {},
  });

  factory StubHttpResponse.json(
    int statusCode,
    Object? body, {
    Map<String, String> headers = const {},
  }) {
    return StubHttpResponse(
      statusCode: statusCode,
      bodyBytes: utf8.encode(jsonEncode(body)),
      headers: {
        HttpHeaders.contentTypeHeader: 'application/json',
        ...headers,
      },
    );
  }

  factory StubHttpResponse.bytes(
    int statusCode,
    List<int> bytes, {
    Map<String, String> headers = const {},
  }) {
    return StubHttpResponse(
      statusCode: statusCode,
      bodyBytes: bytes,
      headers: headers,
    );
  }
}

typedef FakeHttpHandler = FutureOr<StubHttpResponse> Function(
  RecordedHttpCall call,
);

class FakeHttpClient implements HttpClient {
  final FakeHttpHandler handler;
  final List<RecordedHttpCall> calls = [];
  bool closed = false;

  FakeHttpClient(this.handler);

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  int? maxConnectionsPerHost;

  @override
  bool autoUncompress = true;

  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    return _FakeHttpClientRequest(method.toUpperCase(), url, this);
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);

  @override
  void close({bool force = false}) {
    closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> values = {};

  @override
  List<String>? operator [](String name) {
    final lower = name.toLowerCase();
    for (final entry in values.entries) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return null;
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    final key = preserveHeaderCase ? name : name.toLowerCase();
    values.removeWhere((k, _) => k.toLowerCase() == key.toLowerCase());
    values[key] = [value.toString()];
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    final key = preserveHeaderCase ? name : name.toLowerCase();
    final existing = this[key];
    if (existing != null) {
      existing.add(value.toString());
    } else {
      values[key] = [value.toString()];
    }
  }

  @override
  String? value(String name) {
    final list = this[name];
    if (list == null || list.isEmpty) return null;
    return list.first;
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    values.forEach(action);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  @override
  final String method;

  @override
  final Uri uri;

  final FakeHttpClient _client;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();
  final List<int> _bodyBytes = [];

  _FakeHttpClientRequest(this.method, this.uri, this._client);

  @override
  int contentLength = -1;

  @override
  Encoding encoding = utf8;

  @override
  HttpHeaders get headers => _headers;

  @override
  void add(List<int> data) {
    _bodyBytes.addAll(data);
  }

  @override
  void write(Object? object) {
    if (object != null) {
      _bodyBytes.addAll(encoding.encode(object.toString()));
    }
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      _bodyBytes.addAll(chunk);
    }
  }

  @override
  Future<HttpClientResponse> close() async {
    final call = RecordedHttpCall(
      method: method,
      uri: uri,
      headers: _headers.values.map(
        (k, v) => MapEntry(k, List<String>.from(v)),
      ),
      bodyBytes: Uint8List.fromList(_bodyBytes),
    );
    _client.calls.add(call);
    final stub = await _client.handler(call);
    return _FakeHttpClientResponse(stub);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  final StubHttpResponse _stub;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();

  _FakeHttpClientResponse(this._stub) {
    _stub.headers.forEach((k, v) => _headers.set(k, v));
  }

  @override
  int get statusCode => _stub.statusCode;

  @override
  int get contentLength => _stub.bodyBytes.length;

  @override
  HttpHeaders get headers => _headers;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => '';

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  List<Cookie> get cookies => const [];

  @override
  X509Certificate? get certificate => null;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final stream = _stub.bodyBytes.isEmpty
        ? const Stream<List<int>>.empty()
        : Stream<List<int>>.value(_stub.bodyBytes);
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
