// lib/services/password_api.dart
//
// Passenger password calls of the e_season backend:
//   POST /api/auth/password/forgot  { identifier }                      -> { sent, devCode? }   (e-mails a 6-digit code)
//   POST /api/auth/password/reset   { identifier, code, newPassword }   -> { reset: true }
//   PUT  /api/me/password           { currentPassword, newPassword }    -> { changed: true }    (signed in)

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:e_season/services/api_support.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/utils/app_strings.dart';

class PasswordApiException implements Exception {
  final String message;
  final String? code;
  final bool unauthorized;
  const PasswordApiException(this.message, {this.code, this.unauthorized = false});
  @override
  String toString() => message;
}

class ForgotResult {
  /// Only set when the server runs with the demo e-mail provider.
  final String? devCode;
  const ForgotResult({this.devCode});
}

class PasswordApi {
  // The server may take a while to hand the e-mail to Gmail.
  static const _timeout = Duration(seconds: 45);

  final String baseUrl;
  final SessionStore _session;
  final http.Client _client;

  PasswordApi({required this.baseUrl, SessionStore? session, http.Client? client})
      : _session = session ?? SecureSessionStore(),
        _client = client ?? http.Client();

  factory PasswordApi.fromEnv({SessionStore? session}) =>
      PasswordApi(baseUrl: apiBaseUrlFromEnv(), session: session);

  Future<Object?> _send(String method, String path, Map<String, dynamic> body,
      {bool signedIn = false}) async {
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (signedIn) {
      final token = await _session.readToken();
      if (token == null) {
        throw const PasswordApiException('Please sign in again.', unauthorized: true);
      }
      headers['Authorization'] = 'Bearer $token';
    }
    final uri = Uri.parse('$baseUrl/api$path');
    try {
      final http.Response r = method == 'PUT'
          ? await _client.put(uri, headers: headers, body: jsonEncode(body)).timeout(_timeout)
          : await _client.post(uri, headers: headers, body: jsonEncode(body)).timeout(_timeout);
      final json = decodeJson(r.body);
      if (r.statusCode >= 200 && r.statusCode < 300) return json;
      final err = readApiError(json);
      throw PasswordApiException(err.message,
          code: err.code, unauthorized: signedIn && r.statusCode == 401);
    } on SocketException {
      throw PasswordApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    } on TimeoutException {
      throw PasswordApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    } on http.ClientException {
      throw PasswordApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    }
  }

  /// Asks the server to e-mail a code. The answer is the same whether or not
  /// the account exists.
  Future<ForgotResult> forgot(String identifier) async {
    final json = await _send('POST', '/auth/password/forgot', {'identifier': identifier.trim()});
    final dev = json is Map<String, dynamic> ? json['devCode'] : null;
    return ForgotResult(devCode: dev is String ? dev : null);
  }

  Future<void> reset({
    required String identifier,
    required String code,
    required String newPassword,
  }) async {
    await _send('POST', '/auth/password/reset', {
      'identifier': identifier.trim(),
      'code': code.trim(),
      'newPassword': newPassword,
    });
  }

  Future<void> change({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _send('PUT', '/me/password',
        {'currentPassword': currentPassword, 'newPassword': newPassword},
        signedIn: true);
  }
}
