import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import 'package:e_season/services/api_support.dart';
import 'package:e_season/utils/app_strings.dart';

/// Gets a Google ID token from the phone's Google account chooser. Replaced in tests.
abstract class GoogleTokenSource {
  /// The ID token, or null when the person closed the chooser.
  /// Throws [GoogleSetupException] when Google sign-in is not set up on this build.
  Future<String?> idToken();
}

class GoogleSetupException implements Exception {
  final String message;
  const GoogleSetupException(this.message);
}

class PluginGoogleTokenSource implements GoogleTokenSource {
  @override
  Future<String?> idToken() async {
    String? serverClientId;
    try {
      serverClientId = dotenv.maybeGet('GOOGLE_WEB_CLIENT_ID')?.trim();
    } catch (_) {
      serverClientId = null;
    }
    if (serverClientId == null || serverClientId.isEmpty) {
      throw const GoogleSetupException(
          'Google sign-in is not set up yet (GOOGLE_WEB_CLIENT_ID is missing in .env).');
    }
    final google = GoogleSignIn(scopes: const ['email'], serverClientId: serverClientId);
    try {
      await google.signOut(); // always show the account chooser
    } catch (_) {}
    try {
      final account = await google.signIn();
      if (account == null) return null;
      final auth = await account.authentication;
      return auth.idToken;
    } on Exception catch (e) {
      throw GoogleSetupException(
          'Google sign-in failed. Check the SHA-1 and client ID settings in Firebase. ($e)');
    }
  }
}

/// What the server decided about a Google account.
class GoogleOutcome {
  final bool success;
  final String? errorMessage;

  /// Existing account: signed in.
  final String? token;
  final String? verificationStatus;

  /// No account yet: the Google e-mail is proven, registration can start with it.
  final bool needsRegistration;
  final String? email, name, registrationToken;

  const GoogleOutcome.signedIn(this.token, this.verificationStatus)
      : success = true, errorMessage = null, needsRegistration = false,
        email = null, name = null, registrationToken = null;

  const GoogleOutcome.register(this.email, this.name, this.registrationToken)
      : success = true, errorMessage = null, needsRegistration = true,
        token = null, verificationStatus = null;

  const GoogleOutcome.failure(this.errorMessage)
      : success = false, needsRegistration = false, token = null,
        verificationStatus = null, email = null, name = null, registrationToken = null;

  bool get awaitingVerification =>
      token != null && verificationStatus != null && verificationStatus != 'verified';
}

/// `POST /api/auth/google { idToken }`
class GoogleAuthApi {
  static const _timeout = Duration(seconds: 15);
  final String baseUrl;
  final http.Client _client;

  GoogleAuthApi({required this.baseUrl, http.Client? client}) : _client = client ?? http.Client();
  factory GoogleAuthApi.fromEnv() => GoogleAuthApi(baseUrl: apiBaseUrlFromEnv());

  Future<GoogleOutcome> signIn(String idToken) async {
    try {
      final r = await _client
          .post(Uri.parse('$baseUrl/api/auth/google'),
              headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
              body: jsonEncode({'idToken': idToken}))
          .timeout(_timeout);
      final json = decodeJson(r.body);
      if (r.statusCode >= 200 && r.statusCode < 300 && json is Map<String, dynamic>) {
        if (json['registered'] == true && json['token'] is String) {
          return GoogleOutcome.signedIn(
              json['token'] as String, json['verificationStatus'] as String?);
        }
        if (json['registered'] == false && json['registrationToken'] is String) {
          return GoogleOutcome.register('${json['email']}'.toLowerCase(),
              '${json['name'] ?? ''}', json['registrationToken'] as String);
        }
        return const GoogleOutcome.failure(AppStrings.loginFailed);
      }
      return GoogleOutcome.failure(readApiError(json).message);
    } on SocketException {
      return const GoogleOutcome.failure(AppStrings.serverUnreachable);
    } on TimeoutException {
      return const GoogleOutcome.failure(AppStrings.serverUnreachable);
    } on http.ClientException {
      return const GoogleOutcome.failure(AppStrings.serverUnreachable);
    }
  }
}
