import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

enum ApiErrorCode {
  accountAlreadyExists,
  amountInvalid,
  amountMismatch,
  authInvalid,
  authRequired,
  bodyTooLarge,
  campayFailed,
  collectFailed,
  cursorInvalid,
  dailyOutLimitReached,
  depositExpired,
  emailNotVerified,
  emailUnavailable,
  fakeDeclined,
  fakeNotFound,
  handleUnavailable,
  idempotencyKeyConflict,
  idempotencyKeyInvalid,
  idempotencyKeyRequired,
  insufficientFunds,
  internalError,
  invalidJson,
  loginFailed,
  networkMismatch,
  networkUnsupported,
  notFound,
  onlineOnly,
  opNotSupported,
  otpInvalid,
  payerNetworkMismatch,
  payerPhoneRequired,
  phoneInvalid,
  pinNotSet,
  pinVerificationFailed,
  potClosed,
  potEmpty,
  potGoalNotReached,
  potGoalReached,
  potNotActive,
  potNotFound,
  payoutFailed,
  railFailed,
  railPending,
  railUnavailable,
  rateLimited,
  recipientInvalid,
  recipientNotFound,
  selfTransfer,
  signupTokenRequired,
  syncOpConflict,
  syncOpIdInvalid,
  syncOpInvalid,
  transactionNotFound,
  unbalancedEntries,
  userNotFound,
  validationError,
  walletNotFound,
  webhookInvalid,
  httpsRequired,
  accountNotFound,
  offline,
  networkError,
  apiNotConfigured,
  responseInvalid,
  attemptNotFound,
  unknown;

  static ApiErrorCode parse(String wireCode) => _wireCodes[wireCode] ?? unknown;

  static const _wireCodes = <String, ApiErrorCode>{
    'ACCOUNT_ALREADY_EXISTS': accountAlreadyExists,
    'AMOUNT_INVALID': amountInvalid,
    'AMOUNT_MISMATCH': amountMismatch,
    'AUTH_INVALID': authInvalid,
    'AUTH_REQUIRED': authRequired,
    'BODY_TOO_LARGE': bodyTooLarge,
    'CAMPAY_FAILED': campayFailed,
    'COLLECT_FAILED': collectFailed,
    'CURSOR_INVALID': cursorInvalid,
    'DAILY_OUT_LIMIT_REACHED': dailyOutLimitReached,
    'DEPOSIT_EXPIRED': depositExpired,
    'EMAIL_NOT_VERIFIED': emailNotVerified,
    'EMAIL_UNAVAILABLE': emailUnavailable,
    'FAKE_DECLINED': fakeDeclined,
    'FAKE_NOT_FOUND': fakeNotFound,
    'HANDLE_UNAVAILABLE': handleUnavailable,
    'IDEMPOTENCY_KEY_CONFLICT': idempotencyKeyConflict,
    'IDEMPOTENCY_KEY_INVALID': idempotencyKeyInvalid,
    'IDEMPOTENCY_KEY_REQUIRED': idempotencyKeyRequired,
    'INSUFFICIENT_FUNDS': insufficientFunds,
    'INTERNAL_ERROR': internalError,
    'INVALID_JSON': invalidJson,
    'LOGIN_FAILED': loginFailed,
    'NETWORK_MISMATCH': networkMismatch,
    'NETWORK_UNSUPPORTED': networkUnsupported,
    'NOT_FOUND': notFound,
    'ONLINE_ONLY': onlineOnly,
    'OP_NOT_SUPPORTED': opNotSupported,
    'OTP_INVALID': otpInvalid,
    'PAYER_NETWORK_MISMATCH': payerNetworkMismatch,
    'PAYER_PHONE_REQUIRED': payerPhoneRequired,
    'PHONE_INVALID': phoneInvalid,
    'PIN_NOT_SET': pinNotSet,
    'PIN_VERIFICATION_FAILED': pinVerificationFailed,
    'POT_CLOSED': potClosed,
    'POT_EMPTY': potEmpty,
    'POT_GOAL_NOT_REACHED': potGoalNotReached,
    'POT_GOAL_REACHED': potGoalReached,
    'POT_NOT_ACTIVE': potNotActive,
    'POT_NOT_FOUND': potNotFound,
    'PAYOUT_FAILED': payoutFailed,
    'RAIL_FAILED': railFailed,
    'RAIL_PENDING': railPending,
    'RAIL_UNAVAILABLE': railUnavailable,
    'RATE_LIMITED': rateLimited,
    'RECIPIENT_INVALID': recipientInvalid,
    'RECIPIENT_NOT_FOUND': recipientNotFound,
    'SELF_TRANSFER': selfTransfer,
    'SIGNUP_TOKEN_REQUIRED': signupTokenRequired,
    'SYNC_OP_CONFLICT': syncOpConflict,
    'SYNC_OP_ID_INVALID': syncOpIdInvalid,
    'SYNC_OP_INVALID': syncOpInvalid,
    'TRANSACTION_NOT_FOUND': transactionNotFound,
    'UNBALANCED_ENTRIES': unbalancedEntries,
    'USER_NOT_FOUND': userNotFound,
    'VALIDATION_ERROR': validationError,
    'WALLET_NOT_FOUND': walletNotFound,
    'WEBHOOK_INVALID': webhookInvalid,
    'HTTPS_REQUIRED': httpsRequired,
    'ACCOUNT_NOT_FOUND': accountNotFound,
    'OFFLINE': offline,
    'NETWORK_ERROR': networkError,
    'API_NOT_CONFIGURED': apiNotConfigured,
    'RESPONSE_INVALID': responseInvalid,
    'ATTEMPT_NOT_FOUND': attemptNotFound,
  };
}

class ApiException implements Exception {
  const ApiException(
    this.statusCode,
    this.code,
    this.message, {
    this.retryable = false,
    this.details = const {},
  });

  final int statusCode;
  final String code;
  ApiErrorCode get typedCode => ApiErrorCode.parse(code);
  final String message;
  final bool retryable;
  final Map<String, dynamic> details;

  @override
  String toString() => '$code: $message';
}

class ApiClient {
  ApiClient({
    required this.secureStorage,
    http.Client? client,
    Future<bool> Function()? onlineCheck,
    this.onAuthExpired,
  }) : _client = client ?? http.Client(),
       _onlineCheck = onlineCheck;

  final FlutterSecureStorage secureStorage;
  final http.Client _client;
  final Future<bool> Function()? _onlineCheck;
  final Future<void> Function()? onAuthExpired;

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, Object?> body, {
    String? idempotencyKey,
  }) => _send('POST', path, body: body, idempotencyKey: idempotencyKey);

  Future<Map<String, dynamic>> postPublic(
    String path,
    Map<String, Object?> body,
  ) => _send('POST', path, body: body, authenticated: false);

  Future<Map<String, dynamic>> postWithBearerToken(
    String path,
    Map<String, Object?> body, {
    required String bearerToken,
  }) => _send(
    'POST',
    path,
    body: body,
    authenticated: false,
    bearerToken: bearerToken,
  );

  Future<Map<String, dynamic>> patch(String path, Map<String, Object?> body) =>
      _send('PATCH', path, body: body);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? idempotencyKey,
    bool authenticated = true,
    String? bearerToken,
  }) async {
    if (!await (_onlineCheck ?? _checkOnline)()) {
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
    String? token;
    if (authenticated) {
      token = await secureStorage.read(key: 'auth_token');
      if (token == null || token.isEmpty) {
        throw const ApiException(401, 'AUTH_REQUIRED', 'Sign in to continue.');
      }
    } else {
      token = bearerToken;
    }

    final uri = Uri.parse(apiBaseUrl).resolve(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
      ...?idempotencyKey == null ? null : {'Idempotency-Key': idempotencyKey},
    };
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      final error = decoded['error'] as Map<String, dynamic>?;
      final code = error?['code'] as String? ?? 'INTERNAL_ERROR';
      final message =
          error?['message'] as String? ?? 'The request could not be completed.';
      final details = error?['details'] is Map<String, dynamic>
          ? error!['details'] as Map<String, dynamic>
          : const <String, dynamic>{};
      if (authenticated &&
          response.statusCode == 401 &&
          (code == 'AUTH_INVALID' || code == 'AUTH_REQUIRED')) {
        try {
          await secureStorage.delete(key: 'auth_token');
        } catch (_) {
          // Keep the server's typed auth error even if the storage plugin fails.
        }
        try {
          await onAuthExpired?.call();
        } catch (_) {
          // Authentication failure still reaches the caller.
        }
      }
      throw ApiException(
        response.statusCode,
        code,
        message,
        details: details,
        retryable:
            response.statusCode == 408 ||
            response.statusCode == 429 ||
            response.statusCode >= 500,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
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
