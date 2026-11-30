import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/screens/apply_ticket_screen.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/registration_widgets.dart';

http.Response _json(Object o) =>
    http.Response(jsonEncode(o), 200, headers: {'content-type': 'application/json'});

void main() {
  testWidgets('choose route, class and type, then the fare appears', (tester) async {
    Uri? quoted;
    final api = TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async {
        if (r.url.path == '/api/stations') {
          return _json([
            {'id': 'a', 'name': 'Colombo Fort'},
            {'id': 'b', 'name': 'Galle'},
          ]);
        }
        quoted = r.url;
        return _json({'fareLkr': 1500});
      }),
    );
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: ApplyTicketScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Apply for Season'), findsOneWidget);

    await tester.tap(find.byType(RegSearchPicker).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Colombo Fort').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(RegSearchPicker).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galle').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second class'));
    await tester.tap(find.text('Monthly'));
    await tester.pump();

    // The start date is chosen in the date picker.
    await tester.tap(find.text('Choose a date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Get fare'));
    await tester.pumpAndSettle();
    expect(quoted!.path, '/api/fares/quote');
    expect(find.text('LKR 1500'), findsOneWidget);
    expect(find.text('Submit application'), findsOneWidget);
    // The fare is its own page: the route form is gone, and "Change details" returns to it.
    expect(find.text('Where are you travelling?'), findsNothing);
    expect(find.text('Check your details'), findsOneWidget);
    await tester.tap(find.text('Change details'));
    await tester.pumpAndSettle();
    expect(find.text('Where are you travelling?'), findsOneWidget);
    expect(find.text('Get fare'), findsOneWidget);
  });
}
