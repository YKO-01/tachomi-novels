// Replacement for the OkHttp / GETDocument / RequestDocument helpers that
// kotlin-lib exposes to Lua scripts.

import 'dart:async';
import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

/// Thrown when a request does not return a 2xx status.
class SourceHttpException implements Exception {
  SourceHttpException(this.statusCode, this.url);
  final int statusCode;
  final Uri url;

  @override
  String toString() => 'SourceHttpException($statusCode, $url)';
}

/// Thrown when the response is a Cloudflare challenge. Open [url] in a
/// WebView, let the challenge pass, then feed the cookies back through
/// [SourceHttp.cookieProvider] and use the same User-Agent as the WebView.
class CloudflareException extends SourceHttpException {
  CloudflareException(super.statusCode, super.url);

  @override
  String toString() => 'CloudflareException($statusCode, $url)';
}

/// Shared HTTP client used by every source.
///
/// Configure it once at app startup, e.g.:
/// ```dart
/// SourceHttp.instance
///   ..userAgent = myWebViewUserAgent
///   ..cookieProvider = (uri) async => await cookiesFromWebView(uri);
/// ```
class SourceHttp {
  SourceHttp({http.Client? client}) : _client = client ?? http.Client();

  /// Global instance used by the built-in sources.
  static SourceHttp instance = SourceHttp();

  http.Client _client;

  /// Replace the underlying client (e.g. `CupertinoClient` from the
  /// `cupertino_http` package for native iOS networking).
  set client(http.Client c) => _client = c;

  /// Sent with every request (Shosetsu's `DEFAULT_HEADERS`).
  String userAgent =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 '
      'Mobile/15E148 Safari/604.1';

  /// Extra headers sent with every request.
  final Map<String, String> defaultHeaders = {};

  /// Returns the `Cookie` header value for [uri] (or null). Hook this up to
  /// your WebView cookie store to get past Cloudflare.
  FutureOr<String?> Function(Uri uri)? cookieProvider;

  /// How long GET responses are cached (Shosetsu uses 10 minutes).
  /// Set to [Duration.zero] to disable.
  Duration cacheDuration = const Duration(minutes: 10);
  final Map<String, (DateTime, String)> _cache = {};

  /// Request timeout.
  Duration timeout = const Duration(seconds: 30);

  Future<Map<String, String>> _headers(Uri uri, Map<String, String>? extra) async {
    final h = <String, String>{
      'User-Agent': userAgent,
      ...defaultHeaders,
      ...?extra,
    };
    final cookie = await cookieProvider?.call(uri);
    if (cookie != null && cookie.isNotEmpty) h['Cookie'] = cookie;
    return h;
  }

  String _check(http.Response res) {
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    final isCf = (res.statusCode == 403 || res.statusCode == 503) &&
        (res.headers['server']?.toLowerCase().contains('cloudflare') == true ||
            body.contains('cf-chl') ||
            body.contains('Just a moment'));
    final url = res.request?.url ?? Uri();
    if (isCf) throw CloudflareException(res.statusCode, url);
    throw SourceHttpException(res.statusCode, url);
  }

  /// GET [url] and return the body as text.
  Future<String> get(String url, {Map<String, String>? headers}) async {
    final key = url;
    final cached = _cache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < cacheDuration) {
      return cached.$2;
    }
    final uri = Uri.parse(url);
    final res = await _client
        .get(uri, headers: await _headers(uri, headers))
        .timeout(timeout);
    final body = _check(res);
    if (cacheDuration > Duration.zero) _cache[key] = (DateTime.now(), body);
    return body;
  }

  /// POST [url] with an optional form body and return the body as text.
  Future<String> post(
    String url, {
    Map<String, String>? form,
    String? body,
    Map<String, String>? headers,
  }) async {
    final uri = Uri.parse(url);
    final h = await _headers(uri, headers);
    final res = await _client
        .post(uri, headers: h, body: form ?? body ?? <String, String>{})
        .timeout(timeout);
    return _check(res);
  }

  /// Equivalent of Lua `GETDocument(url)`.
  Future<Document> getDocument(String url, {Map<String, String>? headers}) async =>
      html_parser.parse(await get(url, headers: headers));

  /// Equivalent of Lua `RequestDocument(POST(url, headers, body))`.
  Future<Document> postDocument(
    String url, {
    Map<String, String>? form,
    Map<String, String>? headers,
  }) async =>
      html_parser.parse(await post(url, form: form, headers: headers));

  /// Drops cached GET responses.
  void clearCache() => _cache.clear();
}
