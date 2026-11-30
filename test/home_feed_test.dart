import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/home_feed.dart';

SeasonTicket _ticket(String validTo, {String status = 'active'}) => SeasonTicket(
    id: 't',
    fromStation: 'Colombo Fort',
    toStation: 'Galle',
    ticketClass: 'second',
    validFrom: '2026-11-01',
    validTo: validTo,
    status: status,
    qrToken: 'q');

SeasonApplicationInfo _app(String status) => SeasonApplicationInfo(
    id: 'a',
    fromStation: 'Colombo Fort',
    toStation: 'Galle',
    ticketClass: 'second',
    period: 'monthly',
    startDate: '2026-12-01',
    endDate: '2026-12-31',
    fareLkr: 1500,
    status: status);

void main() {
  group('applicationWindow', () {
    test('opens on the 25th for the next month', () {
      final w = applicationWindow(DateTime(2026, 11, 25));
      expect(w.open, true);
      expect(w.forMonth, DateTime(2026, 12, 1));
      expect(w.date, DateTime(2026, 12, 5));
      expect(w.days, 10);
    });
    test('crosses the year end', () {
      final w = applicationWindow(DateTime(2026, 12, 28));
      expect(w.forMonth, DateTime(2027, 1, 1));
      expect(w.date, DateTime(2027, 1, 5));
    });
    test('is still open until the 5th of the month', () {
      final w = applicationWindow(DateTime(2026, 12, 4));
      expect(w.open, true);
      expect(w.forMonth, DateTime(2026, 12, 1));
      expect(w.days, 1);
      expect(applicationWindow(DateTime(2026, 12, 5)).days, 0);
    });
    test('is closed between the 6th and the 24th', () {
      final w = applicationWindow(DateTime(2026, 12, 10));
      expect(w.open, false);
      expect(w.date, DateTime(2026, 12, 25));
      expect(w.days, 15);
      expect(w.forMonth, DateTime(2027, 1, 1));
    });
  });

  group('personalCards', () {
    final now = DateTime(2026, 12, 10);
    test('payment waiting comes first', () {
      final c = personalCards(tickets: [_ticket('2026-12-12')], applications: [_app('approved_awaiting_payment')], now: now);
      expect(c.first.title, 'Payment waiting');
      expect(c[1].title, 'Your ticket ends in 3 days');
      expect(c.length, 3);
    });
    test('a ticket ending soon asks to renew; one with plenty left does not', () {
      expect(personalCards(tickets: [_ticket('2026-12-10')], applications: [], now: now).first.title, 'Your ticket ends today');
      final far = personalCards(tickets: [_ticket('2026-12-30')], applications: [], now: now);
      expect(far.map((c) => c.title), ['Next application window']);
    });
    test('no ticket suggests applying, unless an application is already moving', () {
      expect(personalCards(tickets: [], applications: [], now: now).first.action, HomeAction.apply);
      expect(personalCards(tickets: [], applications: [_app('pending_institution_approval')], now: now).first.title,
          'Next application window');
    });
    test('window card wording', () {
      final open = personalCards(tickets: [_ticket('2026-12-30')], applications: [], now: DateTime(2026, 11, 28));
      expect(open.last.title, 'Applications for December are open');
      expect(open.last.message, 'Open until 5 December (in 7 days).');
      final closed = personalCards(tickets: [_ticket('2026-12-30')], applications: [], now: now);
      expect(closed.last.message, 'Tickets for January can be bought from 25 December (in 15 days).');
    });
  });

  testWidgets('shows announcements, pinned styling, and sends actions', (tester) async {
    final api = TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async {
        Object body;
        switch (r.url.path) {
          case '/api/announcements':
            body = {
              'items': [
                {'id': '1', 'title': 'Poson special trains', 'body': 'Extra trains to Anuradhapura.', 'pinned': true},
              ]
            };
            break;
          default:
            body = [];
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    HomeAction? got;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: HomeFeed(api: api, now: DateTime(2026, 12, 10), onAction: (a) => got = a)))));
    await tester.pumpAndSettle();
    expect(find.text('Announcements'), findsOneWidget);
    expect(find.text('Poson special trains'), findsOneWidget);
    expect(find.text('No active season ticket'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    expect(got, HomeAction.apply);
  });
}
