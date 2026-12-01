import 'package:flutter/material.dart';

import 'package:e_season/services/google_auth.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/utils/app_strings.dart';

/// "Continue with Google" for both the login and the sign-up screens.
///
/// * existing account -> signed in, then the dashboard opens
/// * no account yet   -> [onNewAccount] (the sign-up form starts with the Google name and a verified e-mail)
Future<void> continueWithGoogle(
  BuildContext context, {
  required GoogleTokenSource source,
  required GoogleAuthApi api,
  required SessionStore session,
  required void Function(GoogleOutcome profile) onNewAccount,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));

  String? idToken;
  try {
    idToken = await source.idToken();
  } on GoogleSetupException catch (e) {
    say(e.message);
    return;
  } catch (_) {
    say('Google sign-in failed. Try again.');
    return;
  }
  if (idToken == null) return; // closed the chooser

  final outcome = await api.signIn(idToken);
  if (!context.mounted) return;
  if (!outcome.success) {
    say(outcome.errorMessage ?? AppStrings.loginFailed);
    return;
  }
  if (outcome.needsRegistration) {
    onNewAccount(outcome);
    return;
  }
  try {
    await session.saveToken(outcome.token!);
  } catch (_) {
    // signed in for this session even if the token could not be kept
  }
  if (outcome.awaitingVerification) say(AppStrings.loginAwaitingVerification);
  navigator.pushNamedAndRemoveUntil('/dashboard', (r) => false);
}
