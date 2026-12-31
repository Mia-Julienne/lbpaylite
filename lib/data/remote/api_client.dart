import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

class ApiException implements Exception {
  const ApiException(
    this.statusCode,
    this.code,
    this.message, {
    this.retryable = false,
  });

  final int statusCode;
  final String code;
  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required this._secureStorage,
    http.Client? client,
    this._onlineCheck,
  }) : _client = client ?? http.Client();

  final FlutterSecureStorage _secureStorage;
  final http.Client _client;
  final Future<bool> Function()? _onlineCheck;

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, Object?> body, {
    String? idempotencyKey,
  }) => _send('POST', path, body: body, idempotencyKey: idempotencyKey);

  Future<Map<String, dynamic>> patch(String path, Map<String, Object?> body) =>
      _send('PATCH', path, body: body);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? idempotencyKey,
  }) async {
    final online = await (_onlineCheck ?? _checkOnline)();
    if (!online) {
      throw const ApiException(
        0,
        'OFFLINE',
        'You need internet to move money',
        retryable: true,
      );
    }
    if (apiBaseUrl.isEmpty) {
      throw const ApiException(
        0,
        'API_NOT_CONFIGURED',
        'The API address is not configured.',
      );
    }
    final token = await _secureStorage.read(key: 'auth_token');
    if (token == null || token.isEmpty) {
      throw const ApiException(401, 'AUTH_REQUIRED', 'Sign in to continue.');
    }
    final uri = Uri.parse(apiBaseUrl).resolve(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
      ...?idempotencyKey == null ? null : {'Idempotency-Key': idempotencyKey},
    };
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 35));
      final response = await http.Response.fromStream(streamed);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      // Some money routes return a final transaction alongside a non-2xx error.
      if (decoded['status'] is String ||
          decoded['transaction'] is Map<String, dynamic>) {
        return decoded;
      }
      final error = decoded['error'] as Map<String, dynamic>?;
      final code = error?['code'] as String? ?? 'API_ERROR';
      final message =
          error?['message'] as String? ?? 'The request could not be completed.';
      throw ApiException(
        response.statusCode,
        code,
        message,
        retryable:
            response.statusCode == 408 ||
            response.statusCode == 429 ||
            response.statusCode >= 500,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      // Keep transport details and request contents, especially PINs, out of UI/logs.
      throw const ApiException(
        0,
        'NETWORK_ERROR',
        'Could not reach the server. Try again.',
        retryable: true,
      );
    }
  }

  void close() => _client.close();

  Future<bool> _checkOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((result) => result != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }
}
