import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';

Map<String, dynamic> _ticket({String validTo = '2026-12-10', String status = 'active'}) => {
      'id': 't1',
      'fromStationId': 'a',
      'toStationId': 'b',
      'fromStation': 'Fort',
      'toStation': 'Galle',
      'ticketClass': 'second',
      'period': 'monthly',
      'validFrom': '2026-11-10',
      'validTo': validTo,
      'status': status,
      'qrToken': 'x' * 30,
    };

void main() {
  test('a ticket can be renewed in its last 7 days and after it ends', () {
    final now = DateTime(2026, 12, 5);
    expect(SeasonTicket.fromJson(_ticket(validTo: '2026-12-10')).canRenew(now), true); // 6 days left
    expect(SeasonTicket.fromJson(_ticket(validTo: '2026-12-20')).canRenew(now), false);
    expect(SeasonTicket.fromJson(_ticket(validTo: '2026-12-01', status: 'expired')).canRenew(now), true);
    expect(SeasonTicket.fromJson(_ticket(status: 'revoked')).canRenew(now), false);
    expect(SeasonTicket.fromJson(_ticket(validTo: '2026-12-05')).daysLeft(now), 1);
  });

  test('a renewal starts the day after the ticket ends, or today if it already ended', () {
    final now = DateTime(2026, 12, 5);
    expect(SeasonTicket.fromJson(_ticket(validTo: '2026-12-10')).renewalStart(now), DateTime(2026, 12, 11));
    expect(SeasonTicket.fromJson(_ticket(validTo: '2026-11-01')).renewalStart(now), DateTime(2026, 12, 5));
  });

  test('payments are read from GET /api/payments with the Bearer token', () async {
    String? seenAuth;
    final client = MockClient((http.Request r) async {
      expect(r.url.path, '/api/payments');
      seenAuth = r.headers['Authorization'];
      return http.Response(
          jsonEncode([
            {
              'id': 'p1', 'amountLkr': 400, 'status': 'refunded', 'receiptNo': 'SBX-1',
              'paidAt': '2026-11-02T00:00:00Z', 'createdAt': '2026-11-02T00:00:00Z',
              'fromStation': 'Fort', 'toStation': 'Galle', 'ticketClass': 'second', 'period': 'weekly',
            }
          ]),
          200,
          headers: {'content-type': 'application/json'});
    });
    final api = TicketApi(
        baseUrl: 'http://x', session: MemorySessionStore()..token = 'tok', client: client);
    final list = await api.payments();
    expect(seenAuth, 'Bearer tok');
    expect(list.single.statusLabel, 'Refunded');
    expect(list.single.receiptNo, 'SBX-1');
  });

  test('a switched-off account counts as signed out', () async {
    final client = MockClient((_) async => http.Response(
        jsonEncode({'error': {'code': 'account_disabled', 'message': 'This account was switched off. Fake'}}), 403,
        headers: {'content-type': 'application/json'}));
    final api = TicketApi(baseUrl: 'http://x', session: MemorySessionStore()..token = 't', client: client);
    try {
      await api.tickets();
      fail('should throw');
    } on TicketApiException catch (e) {
      expect(e.unauthorized, true);
      expect(e.message, contains('switched off'));
    }
  });

  test('notifications are read from the items list', () async {
    final client = MockClient((_) async => http.Response(
        jsonEncode({'unread': 1, 'items': [{'id': 'n1', 'title': 'Your identity is verified', 'body': 'Apply now', 'read': false, 'createdAt': '2026-11-02T00:00:00Z'}]}),
        200, headers: {'content-type': 'application/json'}));
    final api = TicketApi(baseUrl: 'http://x', session: MemorySessionStore()..token = 't', client: client);
    final list = await api.notifications();
    expect(list.single.title, 'Your identity is verified');
    expect(list.single.read, false);
  });
}
