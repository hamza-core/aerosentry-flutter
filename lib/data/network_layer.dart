import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import 'token_store.dart';

// DATA - the ONLY place that builds and sends HTTP requests (the same job as NetworkLayer.swift in the iOS app).
//   - adds the login token to every request:   Authorization: Bearer <token>
//   - turns an error reply (ProblemDetails JSON) into one readable message
//   - announces a 401 on a request that carried a token, so the app can return to the sign-in screen

class ApiException implements Exception {
  ApiException.noConnection()
      : status = null,
        message = 'Could not reach the server. Check that the backend is running and you are on the same network.';
  ApiException.http(this.status, this.message);

  final int? status;
  final String message;

  bool get isNoConnection => status == null;

  @override
  String toString() => message;
}

class UploadFile {
  const UploadFile(this.field, this.filename, this.mimeType, this.bytes);
  final String field;
  final String filename;
  final String mimeType;
  final Uint8List bytes;
}

class NetworkLayer {
  NetworkLayer._();
  static final NetworkLayer instance = NetworkLayer._();

  final http.Client _client = http.Client();
  final StreamController<void> _expired = StreamController<void>.broadcast();

  // Fires when the server refuses our token (it expired, or the account was suspended).
  Stream<void> get sessionExpired => _expired.stream;
  void announceSessionExpired() => _expired.add(null);

  // The server address without /api/v1. It starts as the built-in default and can be changed in the app
  // (Server address on the sign-in screen); the choice is remembered on this phone.
  String _serverUrl = apiBase;
  String get serverUrl => _serverUrl;

  Future<void> loadServerUrl() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString('serverUrl');
      if (saved != null && saved.isNotEmpty) _serverUrl = saved;
    } catch (_) {}
  }

  // Returns null when the address is fine, otherwise what is wrong with it.
  static String? checkServerUrl(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) {
      return 'Enter an address like http://192.168.0.20:5078';
    }
    return null;
  }

  Future<void> setServerUrl(String text) async {
    _serverUrl = text.trim().replaceFirst(RegExp(r'/+$'), '');
    try {
      await (await SharedPreferences.getInstance()).setString('serverUrl', _serverUrl);
    } catch (_) {}
  }

  Uri _uri(String path, Map<String, String>? query) {
    final uri = Uri.parse('$_serverUrl$apiPrefix$path');
    return (query == null || query.isEmpty) ? uri : uri.replace(queryParameters: query);
  }

  // GET, decoded JSON (a Map or a List).
  Future<dynamic> get(String path, {Map<String, String>? query}) async =>
      _decode(await _perform(http.Request('GET', _uri(path, query))));

  // POST / PUT / PATCH with a JSON body, decoded reply.
  Future<dynamic> send(String path, String method, {Map<String, String>? query, Object? body}) async =>
      _decode(await _perform(_json(method, path, query, body)));

  // The same, when the reply does not matter (204 No Content, or a reply we ignore).
  Future<void> command(String path, String method, {Map<String, String>? query, Object? body}) async {
    await _perform(_json(method, path, query, body));
  }

  Future<void> delete(String path, {Map<String, String>? query}) async {
    await _perform(http.Request('DELETE', _uri(path, query)));
  }

  // GET a picture; its size comes back in the headers X-Frame-Width / X-Frame-Height.
  Future<({Uint8List bytes, int width, int height})> getImage(String path, {Map<String, String>? query}) async {
    final response = await _perform(http.Request('GET', _uri(path, query)));
    return (
      bytes: response.bodyBytes,
      width: int.tryParse(response.headers['x-frame-width'] ?? '') ?? 0,
      height: int.tryParse(response.headers['x-frame-height'] ?? '') ?? 0,
    );
  }

  // POST a form with files (multipart/form-data), for example enrolling a person with photos.
  Future<dynamic> upload(String path,
      {Map<String, String>? query, required Map<String, String> fields, required List<UploadFile> files}) async {
    final request = http.MultipartRequest('POST', _uri(path, query))..fields.addAll(fields);
    for (final f in files) {
      request.files.add(http.MultipartFile.fromBytes(f.field, f.bytes, filename: f.filename, contentType: MediaType.parse(f.mimeType)));
    }
    return _decode(await _perform(request, timeout: const Duration(seconds: 90)));
  }

  http.Request _json(String method, String path, Map<String, String>? query, Object? body) {
    final request = http.Request(method, _uri(path, query));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return request;
  }

  Future<http.Response> _perform(http.BaseRequest request, {Duration timeout = const Duration(seconds: 20)}) async {
    final token = TokenStore.token;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';

    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException.noConnection();
    } on SocketException {
      throw ApiException.noConnection();
    } on http.ClientException {
      throw ApiException.noConnection();
    }

    if (response.statusCode == 401 && token != null) _expired.add(null);
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw ApiException.http(response.statusCode, _message(response));
    }
    return response;
  }

  dynamic _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  // The error JSON (ProblemDetails) -> one readable sentence.
  String _message(http.Response response) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map) {
        final errors = data['errors'];
        if (errors is Map && errors.isNotEmpty) {
          final first = errors.values.first;
          if (first is List && first.isNotEmpty) return '${first.first}';
        }
        final detail = data['detail'];
        if (detail is String && detail.isNotEmpty) return detail;
        final title = data['title'];
        if (title is String && title.isNotEmpty) return title;
      }
    } catch (_) {}
    return 'Server error (${response.statusCode})';
  }
}
