import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/screens/change_password_screen.dart';
import 'package:e_season/screens/forgot_password_screen.dart';
import 'package:e_season/services/password_api.dart';
import 'package:e_season/services/session_store.dart';

const _base = 'http://test.local';
const _strong = 'NewPassw0rd#2026';

http.Response _json(int status, Object body) => http.Response(jsonEncode(body), status,
    headers: {'content-type': 'application/json'});

PasswordApi _api(MockClient c, {String? token = 'tok'}) =>
    PasswordApi(baseUrl: _base, session: MemorySessionStore()..token = token, client: c);

/// Opens [screen] from a button and records what it popped.
Future<ValueGetter<Object?>> _open(WidgetTester tester, Widget screen) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Object? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async =>
              result = await Navigator.push<Object>(context, MaterialPageRoute(builder: (_) => screen)),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () => result;
}

void main() {
  group('PasswordApi', () {
    test('forgot posts the identifier and passes on the demo code', () async {
      final api = _api(MockClient((req) async {
        expect(req.url.path, '/api/auth/password/forgot');
        expect(jsonDecode(req.body), {'identifier': 'a@b.lk'});
        return _json(200, {'sent': true, 'devCode': '123456'});
      }));
      expect((await api.forgot(' a@b.lk ')).devCode, '123456');
    });

    test('reset posts the code and the new password', () async {
      final api = _api(MockClient((req) async {
        expect(req.url.path, '/api/auth/password/reset');
        expect(jsonDecode(req.body), {'identifier': 'a@b.lk', 'code': '123456', 'newPassword': _strong});
        return _json(200, {'reset': true});
      }));
      await api.reset(identifier: 'a@b.lk', code: ' 123456 ', newPassword: _strong);
    });

    test('a wrong code keeps the server message', () async {
      final api = _api(MockClient((_) async => _json(400, {
            'error': {'code': 'reset_code_invalid', 'message': 'That code is incorrect or has expired. Ask for a new one'}
          })));
      await expectLater(
          api.reset(identifier: 'a@b.lk', code: '000000', newPassword: _strong),
          throwsA(isA<PasswordApiException>()
              .having((e) => e.code, 'code', 'reset_code_invalid')
              .having((e) => e.unauthorized, 'unauthorized', isFalse)));
    });

    test('change sends the token with PUT and flags an expired session', () async {
      final ok = _api(MockClient((req) async {
        expect(req.method, 'PUT');
        expect(req.url.path, '/api/me/password');
        expect(req.headers['Authorization'], 'Bearer tok');
        return _json(200, {'changed': true});
      }));
      await ok.change(currentPassword: 'old', newPassword: _strong);

      final expired = _api(MockClient((_) async => _json(401, {
            'error': {'code': 'unauthorized', 'message': 'Invalid or expired token'}
          })));
      await expectLater(expired.change(currentPassword: 'old', newPassword: _strong),
          throwsA(isA<PasswordApiException>().having((e) => e.unauthorized, 'unauthorized', isTrue)));

      final noToken = _api(MockClient((_) async => _json(200, {})), token: null);
      await expectLater(noToken.change(currentPassword: 'old', newPassword: _strong),
          throwsA(isA<PasswordApiException>().having((e) => e.unauthorized, 'unauthorized', isTrue)));
    });
  });

  group('ForgotPasswordScreen', () {
    testWidgets('asks for a code, then sets the new password and closes with true', (tester) async {
      final seen = <String>[];
      final api = _api(MockClient((req) async {
        seen.add(req.url.path);
        if (req.url.path.endsWith('/forgot')) return _json(200, {'sent': true, 'devCode': '654321'});
        expect(jsonDecode(req.body), {'identifier': 'kasun@example.com', 'code': '654321', 'newPassword': _strong});
        return _json(200, {'reset': true});
      }));
      final result = await _open(tester, ForgotPasswordScreen(api: api, initialIdentifier: 'kasun@example.com'));

      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Demo mode: your code is 654321'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '654321');
      await tester.enterText(fields.at(1), _strong);
      await tester.enterText(fields.at(2), _strong);
      await tester.tap(find.text('Change password'));
      await tester.pumpAndSettle();
      expect(seen, ['/api/auth/password/forgot', '/api/auth/password/reset']);
      expect(result(), true);
    });

    testWidgets('does not call the server without an e-mail or number', (tester) async {
      var calls = 0;
      final api = _api(MockClient((_) async {
        calls++;
        return _json(200, {});
      }));
      await _open(tester, ForgotPasswordScreen(api: api));
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your e-mail or mobile number'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('a wrong code shows the server message and stays open', (tester) async {
      final api = _api(MockClient((req) async => req.url.path.endsWith('/forgot')
          ? _json(200, {'sent': true})
          : _json(400, {'error': {'code': 'reset_code_invalid', 'message': 'That code is incorrect or has expired. Ask for a new one'}})));
      await _open(tester, ForgotPasswordScreen(api: api, initialIdentifier: 'a@b.lk'));
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '000000');
      await tester.enterText(fields.at(1), _strong);
      await tester.enterText(fields.at(2), _strong);
      await tester.tap(find.text('Change password'));
      await tester.pumpAndSettle();
      expect(find.textContaining('incorrect or has expired'), findsOneWidget);
    });
  });

  group('ChangePasswordScreen', () {
    testWidgets('checks that the two new passwords match', (tester) async {
      var calls = 0;
      final api = _api(MockClient((_) async {
        calls++;
        return _json(200, {'changed': true});
      }));
      await _open(tester, ChangePasswordScreen(api: api));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'OldPassw0rd#1');
      await tester.enterText(fields.at(1), _strong);
      await tester.enterText(fields.at(2), '${_strong}x');
      await tester.tap(find.text('Change password').last);
      await tester.pumpAndSettle();
      expect(calls, 0);
    });

    testWidgets('success closes with true; a wrong current password stays open', (tester) async {
      var ok = false;
      final api = _api(MockClient((req) async => ok
          ? _json(200, {'changed': true})
          : _json(400, {'error': {'code': 'wrong_password', 'message': 'Current password is incorrect'}})));
      final result = await _open(tester, ChangePasswordScreen(api: api));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'OldPassw0rd#1');
      await tester.enterText(fields.at(1), _strong);
      await tester.enterText(fields.at(2), _strong);
      await tester.tap(find.text('Change password').last);
      await tester.pumpAndSettle();
      expect(find.text('Current password is incorrect'), findsOneWidget);
      expect(result(), isNull);

      ok = true;
      await tester.tap(find.text('Change password').last);
      await tester.pumpAndSettle();
      expect(result(), true);
    });
  });
}
