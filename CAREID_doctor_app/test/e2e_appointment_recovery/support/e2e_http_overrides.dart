import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/painting.dart';

/// 1x1 transparent PNG bytes valid for Flutter's image codec.
final List<int> kE2eValid1x1PngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class RecordedImageRequest {
  final Uri uri;
  final Map<String, String> headers;
  final int statusCodeServed;

  RecordedImageRequest({
    required this.uri,
    required this.headers,
    required this.statusCodeServed,
  });
}

class E2eImageHttpOverrides extends HttpOverrides {
  final Set<String> forbiddenUrls;
  final Set<String> notFoundUrls;
  final String? expectedBearerToken;
  final List<RecordedImageRequest> requests = [];

  E2eImageHttpOverrides({
    this.forbiddenUrls = const {},
    this.notFoundUrls = const {},
    this.expectedBearerToken,
  });

  Future<T> runWithMockImages<T>(Future<T> Function() body) async {
    HttpOverrides.global = this;
    debugNetworkImageHttpClientProvider = () => createHttpClient(null);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    try {
      return await body();
    } finally {
      debugNetworkImageHttpClientProvider = null;
      HttpOverrides.global = null;
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
  }

  void install() {
    HttpOverrides.global = this;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  void dispose() {
    debugNetworkImageHttpClientProvider = null;
    HttpOverrides.global = null;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _MockImageHttpClient(this);
  }
}

class _MockImageHttpClient implements HttpClient {
  final E2eImageHttpOverrides owner;

  _MockImageHttpClient(this.owner);

  @override
  bool autoUncompress = true;
  @override
  Duration? connectionTimeout;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  int? maxConnectionsPerHost;
  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    return _MockHttpClientRequest(url, owner);
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    return _MockHttpClientRequest(url, owner);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _map = {};

  Map<String, String> toFlatMap() => {
        for (final e in _map.entries) e.key: e.value.join(','),
      };

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    final k = name.toLowerCase();
    _map.putIfAbsent(k, () => []).add(value.toString());
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name.toLowerCase()] = [value.toString()];
  }

  @override
  String? value(String name) => _map[name.toLowerCase()]?.firstOrNull;

  @override
  List<String>? operator [](String name) => _map[name.toLowerCase()];

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _map.forEach(action);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  final Uri uri;
  final E2eImageHttpOverrides owner;
  @override
  final _MockHttpHeaders headers = _MockHttpHeaders();

  _MockHttpClientRequest(this.uri, this.owner);

  @override
  Future<HttpClientResponse> close() async {
    final flat = headers.toFlatMap();
    final urlStr = uri.toString();

    int status = 200;
    if (owner.notFoundUrls.any((u) => urlStr.contains(u))) {
      status = 404;
    } else if (owner.forbiddenUrls.any((u) => urlStr.contains(u))) {
      status = 403;
    } else if (owner.expectedBearerToken != null) {
      final auth = flat['authorization'] ?? '';
      if (auth != 'Bearer ${owner.expectedBearerToken}') {
        status = 401;
      }
    }

    owner.requests.add(
      RecordedImageRequest(
        uri: uri,
        headers: flat,
        statusCodeServed: status,
      ),
    );

    final bytes = status == 200 ? kE2eValid1x1PngBytes : <int>[];
    return _MockHttpClientResponse(status, bytes);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _bytes;
  @override
  final _MockHttpHeaders headers = _MockHttpHeaders();

  _MockHttpClientResponse(this.statusCode, this._bytes) {
    headers.set('content-type', statusCode == 200 ? 'image/png' : 'application/json');
  }

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
