import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/screens/timetable_screen.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/widgets/registration_widgets.dart';

TicketApi _api(Map<String, http.Response Function(http.Request)> routes) => TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async => routes['${r.method} ${r.url.path}']!(r)),
    );

http.Response _json(Object o) =>
    http.Response(jsonEncode(o), 200, headers: {'content-type': 'application/json'});

void main() {
  testWidgets('search shows trains and the sample-data notice', (tester) async {
    Uri? asked;
    final api = _api({
      'GET /api/stations': (_) => _json([
            {'id': 'a', 'name': 'Colombo Fort'},
            {'id': 'b', 'name': 'Galle'},
          ]),
      'GET /api/timetable': (r) {
        asked = r.url;
        return _json({
          'date': '2030-01-07',
          'isSample': true,
          'items': [
            {'trainNo': 'SC01D', 'name': 'Sample Coastal 1', 'type': 'Express', 'departs': '06:00', 'arrives': '08:05', 'durationMinutes': 125, 'source': 'sample'},
          ],
        });
      },
    });
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: TimetableScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(RegSearchPicker).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Colombo Fort').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(RegSearchPicker).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galle').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show trains'));
    await tester.pumpAndSettle();
    expect(asked!.queryParameters['from'], 'a');
    expect(asked!.queryParameters['to'], 'b');
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('08:05'), findsOneWidget);
    expect(find.text('2 h 5 min'), findsOneWidget);
    expect(find.textContaining('Sample data'), findsOneWidget);
  });

  testWidgets('searching without stations asks to choose them', (tester) async {
    final api = _api({'GET /api/stations': (_) => _json([{'id': 'a', 'name': 'Colombo Fort'}])});
    await tester.pumpWidget(MaterialApp(home: TimetableScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show trains'));
    await tester.pump();
    expect(find.textContaining('Choose where'), findsOneWidget);
  });
}
