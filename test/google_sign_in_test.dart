import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/models/registration_data.dart';
import 'package:e_season/screens/login_screen.dart';
import 'package:e_season/screens/register_screen.dart';
import 'package:e_season/services/draft_store.dart';
import 'package:e_season/services/google_auth.dart';
import 'package:e_season/services/mock_registration_repository.dart';
import 'package:e_season/services/session_store.dart';

class _Source implements GoogleTokenSource {
  final String? token;
  final Object? error;
  _Source({this.token = 'google-id-token', this.error});
  @override
  Future<String?> idToken() async {
    if (error != null) throw error!;
    return token;
  }
}

http.Response _json(int code, Object body) =>
    http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json'});

GoogleAuthApi _api(http.Response Function(http.Request) answer) => GoogleAuthApi(
    baseUrl: 'http://x', client: MockClient((r) async => answer(r)));

Future<MemorySessionStore> _pumpLogin(WidgetTester tester, GoogleTokenSource source, GoogleAuthApi api) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  await tester.binding.setSurfaceSize(const Size(420, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final session = MemorySessionStore();
  await tester.pumpWidget(MaterialApp(
    home: LoginScreen(session: session, googleSource: source, googleApi: api),
    routes: {'/dashboard': (_) => const Scaffold(body: Text('DASHBOARD'))},
  ));
  await tester.pump();
  return session;
}

void main() {
  group('GoogleAuthApi', () {
    test('sends the ID token and reads a signed-in answer', () async {
      http.Request? seen;
      final out = await _api((r) {
        seen = r;
        return _json(200, {'registered': true, 'token': 'jwt', 'verificationStatus': 'verified'});
      }).signIn('abc');
      expect(seen!.url.toString(), 'http://x/api/auth/google');
      expect(jsonDecode(seen!.body), {'idToken': 'abc'});
      expect(out.success, isTrue);
      expect(out.token, 'jwt');
      expect(out.needsRegistration, isFalse);
      expect(out.awaitingVerification, isFalse);
    });

    test('reads "no account yet" with the e-mail proof', () async {
      final out = await _api((r) => _json(200, {
            'registered': false, 'email': 'Kasun@Example.com', 'name': 'Kasun', 'registrationToken': 'reg-1'
          })).signIn('abc');
      expect(out.needsRegistration, isTrue);
      expect(out.email, 'kasun@example.com');
      expect(out.name, 'Kasun');
      expect(out.registrationToken, 'reg-1');
    });

    test('shows the server message when Google is refused', () async {
      final out = await _api((r) => _json(400,
          {'error': {'code': 'google_invalid', 'message': 'Google sign-in could not be verified. Try again.'}})).signIn('abc');
      expect(out.success, isFalse);
      expect(out.errorMessage, contains('could not be verified'));
    });
  });

  group('Continue with Google on the login screen', () {
    testWidgets('an existing account is signed in', (tester) async {
      final session = await _pumpLogin(tester, _Source(),
          _api((r) => _json(200, {'registered': true, 'token': 'jwt-1', 'verificationStatus': 'verified'})));
      await tester.tap(find.text('Continue with Google').first);
      await tester.pumpAndSettle();
      expect(session.token, 'jwt-1');
      expect(find.text('DASHBOARD'), findsOneWidget);
    });

    testWidgets('closing the Google chooser does nothing', (tester) async {
      await _pumpLogin(tester, _Source(token: null), _api((r) => fail('must not call the server')));
      await tester.tap(find.text('Continue with Google').first);
      await tester.pumpAndSettle();
      expect(find.text('DASHBOARD'), findsNothing);
    });

    testWidgets('a missing Google setup is explained', (tester) async {
      await _pumpLogin(tester, _Source(error: const GoogleSetupException('Google sign-in is not set up yet.')),
          _api((r) => fail('must not call the server')));
      await tester.tap(find.text('Continue with Google').first);
      await tester.pumpAndSettle();
      expect(find.text('Google sign-in is not set up yet.'), findsOneWidget);
    });

    testWidgets('an e-mail without an account offers to create one', (tester) async {
      await _pumpLogin(tester, _Source(),
          _api((r) => _json(200, {'registered': false, 'email': 'new@example.com', 'name': 'New Person', 'registrationToken': 'reg'})));
      await tester.tap(find.text('Continue with Google').first);
      await tester.pumpAndSettle();
      expect(find.text('No account yet'), findsOneWidget);
      expect(find.textContaining('new@example.com'), findsOneWidget);
      expect(find.text('DASHBOARD'), findsNothing);
    });
  });

  testWidgets('sign-up from a Google account starts with the name and a locked, verified e-mail', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: RegisterScreen(
        repository: const MockRegistrationRepository(delay: Duration.zero),
        store: MemoryDraftStore(),
        google: const GoogleOutcome.register('new@example.com', 'New Person', 'reg-token'),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('New Person'), findsOneWidget);
    expect(find.text('new@example.com'), findsOneWidget);
    final email = tester.widget<TextField>(find.widgetWithText(TextField, 'new@example.com'));
    expect(email.readOnly, isTrue);
  });
}
