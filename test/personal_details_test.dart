import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/models/passenger_profile.dart';
import 'package:e_season/screens/personal_details_screen.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';

http.Response _json(Object o, [int status = 200]) =>
    http.Response(jsonEncode(o), status, headers: {'content-type': 'application/json'});

const _profile = PassengerProfile(
  fullName: 'Kasun Perera',
  verificationStatus: 'verified',
  phone: '+94711111111',
  email: 'ka***@example.com',
  address: '1 Old Road',
);

void main() {
  testWidgets('saving asks for the e-mailed code, then closes with true', (tester) async {
    final bodies = <String, Map<String, dynamic>>{};
    final api = TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async {
        bodies[r.url.path] = jsonDecode(r.body) as Map<String, dynamic>;
        if (r.url.path.endsWith('/request')) {
          return _json({'changeToken': 'tok', 'sentTo': 'ka***@example.com', 'changed': ['address']});
        }
        return _json({'address': 'new'});
      }),
    );
    bool? popped;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () async => popped = await Navigator.push<bool>(
                        ctx,
                        MaterialPageRoute(
                            builder: (_) => PersonalDetailsScreen(profile: _profile, api: api))),
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // nothing changed yet: Save is disabled
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Save changes')).onPressed, isNull);

    await tester.enterText(find.widgetWithText(TextField, 'Address'), '12 Galle Road, Colombo');
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the code'), findsOneWidget);
    expect(find.textContaining('ka***@example.com'), findsOneWidget);
    // only the changed field was sent
    expect(bodies['/api/me/details/request'], {'address': '12 Galle Road, Colombo'});

    await tester.enterText(find.widgetWithText(TextField, '6-digit code'), '123456');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(bodies['/api/me/details/confirm'], {'changeToken': 'tok', 'code': '123456'});
    expect(popped, true);
  });

  testWidgets('a server message (for example no verified e-mail) is shown on the page', (tester) async {
    final api = TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async => _json({
            'error': {'code': 'email_not_verified', 'message': 'Add and verify your e-mail address first.'}
          }, 409)),
    );
    await tester.pumpWidget(MaterialApp(home: PersonalDetailsScreen(profile: _profile, api: api)));
    await tester.enterText(find.widgetWithText(TextField, 'Full name'), 'Kasun Perera Silva');
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Add and verify your e-mail address first.'), findsOneWidget);
    expect(find.text('Enter the code'), findsNothing);
  });
}
