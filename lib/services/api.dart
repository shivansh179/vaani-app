import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Server address. The Android emulator reaches this Mac at 10.0.2.2; the iOS simulator at 127.0.0.1.
/// For a real phone or the hosted server: `flutter run --dart-define=VAANI_API=https://...`
const _apiOverride = String.fromEnvironment('VAANI_API');
final String apiBaseUrl = _apiOverride.isNotEmpty
    ? _apiOverride
    : (Platform.isIOS ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000');

/// A failure with a message that can be shown to the user as-is.
class ApiException implements Exception {
  final String message;
  final int? status;
  const ApiException(this.message, [this.status]);

  bool get isAuth => status == 401;
  bool get isOffline => status == null;

  @override
  String toString() => message;
}

class Api {
  final String baseUrl;
  final http.Client _http;
  String? token;

  Api({String? baseUrl, http.Client? client, this.token}) : baseUrl = baseUrl ?? apiBaseUrl, _http = client ?? http.Client();

  Map<String, String> get _headers => {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'};

  Uri _u(String path) => Uri.parse('$baseUrl$path');

  Future<dynamic> get(String path) => _send(() => _http.get(_u(path), headers: _headers));
  Future<dynamic> post(String path, [Object? body]) =>
      _send(() => _http.post(_u(path), headers: _headers, body: jsonEncode(body ?? {})));
  Future<dynamic> patch(String path, Object body) =>
      _send(() => _http.patch(_u(path), headers: _headers, body: jsonEncode(body)));
  Future<dynamic> delete(String path) => _send(() => _http.delete(_u(path), headers: _headers));

  /// Uploads a recording: JSON details + one file per recorded segment.
  Future<dynamic> upload(String path, Map<String, dynamic> meta, List<String> files) {
    return _send(() async {
      final req = http.MultipartRequest('POST', _u(path))
        ..headers.addAll({if (token != null) 'Authorization': 'Bearer $token'})
        ..fields['meta'] = jsonEncode(meta);
      for (final f in files) {
        req.files.add(await http.MultipartFile.fromPath('audio', f, filename: f.split('/').last));
      }
      return http.Response.fromStream(await _http.send(req).timeout(const Duration(minutes: 10)));
    }, timeout: const Duration(minutes: 10));
  }

  Future<dynamic> _send(Future<http.Response> Function() call, {Duration timeout = const Duration(seconds: 60)}) async {
    final http.Response r;
    try {
      r = await call().timeout(timeout);
    } on TimeoutException {
      throw const ApiException('The server is taking too long. Try again.');
    } on SocketException {
      throw const ApiException('Can\'t reach the Vaani server. Check your internet connection.');
    } on http.ClientException {
      throw const ApiException('Can\'t reach the Vaani server. Check your internet connection.');
    } on PathNotFoundException {
      throw const ApiException('The recording file is missing on this phone.', 0);
    }
    final body = r.body.isEmpty ? null : _decode(r);
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    final detail = body is Map ? body['detail'] : null;
    throw ApiException(detail is String ? detail : 'Something went wrong (${r.statusCode}). Try again.', r.statusCode);
  }

  dynamic _decode(http.Response r) {
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      return null;
    }
  }
}
