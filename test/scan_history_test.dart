import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/screens/scan_history_screen.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';

const _ticket = SeasonTicket(
    id: 't1',
    fromStation: 'Colombo Fort',
    toStation: 'Galle',
    ticketClass: 'second',
    validFrom: '2026-12-01',
    validTo: '2026-12-31',
    status: 'active',
    qrToken: 'q');

TicketApi _api(Object body, {int status = 200, List<String>? paths}) => TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async {
        paths?.add(r.url.path);
        return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
      }),
    );

Future<void> _pump(WidgetTester tester, TicketApi api) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  await tester.pumpWidget(MaterialApp(home: ScanHistoryScreen(ticket: _ticket, api: api)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists each check with its result, time and station', (tester) async {
    final paths = <String>[];
    await _pump(
        tester,
        _api({
          'items': [
            {'id': 's1', 'result': 'valid', 'scannedAt': '2026-12-01 05:00:00', 'station': 'Galle'},
            {'id': 's2', 'result': 'expired', 'scannedAt': '2026-12-01 04:00:00', 'station': null},
            {'id': 's3', 'result': 'revoked', 'scannedAt': '2026-12-01 03:00:00', 'station': null},
          ]
        }, paths: paths));
    expect(paths, ['/api/tickets/t1/scans']);
    expect(find.text('Colombo Fort → Galle'), findsOneWidget);
    expect(find.text('Checked: valid'), findsOneWidget);
    expect(find.text('Checked: expired'), findsOneWidget);
    expect(find.text('Checked: cancelled ticket'), findsOneWidget);
    expect(find.text('Galle'), findsOneWidget);
    expect(find.text('No checks yet'), findsNothing);
  });

  testWidgets('says so when the ticket was never checked', (tester) async {
    await _pump(tester, _api({'items': []}));
    expect(find.text('No checks yet'), findsOneWidget);
  });

  testWidgets('shows the server message with a retry when loading fails', (tester) async {
    await _pump(
        tester,
        _api({'error': {'code': 'not_found', 'message': 'Ticket not found'}}, status: 404));
    expect(find.text('Ticket not found'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
