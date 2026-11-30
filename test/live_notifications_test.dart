import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/screens/dashboard_screen.dart';
import 'package:e_season/services/profile_repository.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';

TicketApi _api(StreamController<List<int>> live, {int status = 200, List<String>? paths}) => TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient.streaming((req, body) async {
        paths?.add(req.url.path);
        if (req.url.path == '/api/me/stream') {
          expect(req.headers['Authorization'], 'Bearer t');
          return http.StreamedResponse(live.stream, status);
        }
        return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode({'unread': 0, 'items': []}))), 200,
            headers: {'content-type': 'application/json'});
      }),
    );

List<int> _event(Map<String, Object> data) =>
    utf8.encode('event: notification\ndata: ${jsonEncode(data)}\n\n');

void main() {
  test('notificationStream turns server events into notifications and ignores pings', () async {
    final live = StreamController<List<int>>();
    final got = <AppNotification>[];
    final sub = _api(live).notificationStream().listen(got.add);
    live.add(utf8.encode('retry: 5000\n: connected\n\n'));
    live.add(utf8.encode(': ping\n\n'));
    live.add(_event({'id': '1', 'title': 'Ticket approved', 'body': 'Enjoy', 'createdAt': '2026-12-01'}));
    // an event cut in half by the network arrives whole
    live.add(utf8.encode('event: notification\ndata: {"id":"2","title":"Sec'));
    live.add(utf8.encode('ond","body":""}\n\n'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(got.map((n) => n.title), ['Ticket approved', 'Second']);
    expect(got.first.read, false);
    unawaited(sub.cancel()); // an async* generator only finishes cancelling once its pending read returns
    unawaited(live.close());
  });

  test('notificationStream fails clearly when the server refuses', () async {
    final live = StreamController<List<int>>();
    await expectLater(_api(live, status: 401).notificationStream().toList(),
        throwsA(isA<TicketApiException>().having((e) => e.unauthorized, 'unauthorized', true)));
    await expectLater(_api(live, status: 500).notificationStream().toList(),
        throwsA(isA<TicketApiException>()));
    unawaited(live.close());
  });

  testWidgets('the dashboard shows a banner and a bell badge when a notification arrives', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final live = StreamController<List<int>>();
    await tester.pumpWidget(MaterialApp(
      home: DashboardScreen(
        repo: const MockProfileRepository(),
        session: MemorySessionStore()..token = 't',
        liveApi: _api(live),
        timetableApi: _api(StreamController<List<int>>()),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsNothing);

    live.add(_event({'id': '9', 'title': 'Your season ticket was approved', 'body': 'x', 'createdAt': ''}));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Your season ticket was approved'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // bell badge

    // leave the screen so the reconnect timer is cancelled
    await tester.pumpWidget(const SizedBox());
    unawaited(live.close());
  });

  test('device registration sends the push token and removes it on sign-out', () async {
    final seen = <String, Object?>{};
    final api = TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async {
        seen[r.url.path] = jsonDecode(r.body);
        expect(r.headers['Authorization'], 'Bearer t');
        return http.Response('{"ok":true}', 200, headers: {'content-type': 'application/json'});
      }),
    );
    await api.registerDevice('tok-123');
    await api.unregisterDevice('tok-123');
    expect(seen['/api/me/devices'], {'token': 'tok-123', 'platform': 'android'});
    expect(seen['/api/me/devices/remove'], {'token': 'tok-123'});
  });
}
