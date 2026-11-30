import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/news_section.dart';

TicketApi _api(http.Response Function() reply) => TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async {
        expect(r.url.path, '/api/news');
        return reply();
      }),
    );

http.Response _json(Object o) =>
    http.Response(jsonEncode(o), 200, headers: {'content-type': 'application/json'});

void main() {
  test('timeAgo', () {
    final now = DateTime(2026, 12, 1, 12);
    expect(timeAgo(now.subtract(const Duration(seconds: 20)), now), 'Just now');
    expect(timeAgo(now.subtract(const Duration(minutes: 5)), now), '5 min ago');
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now), '3 h ago');
    expect(timeAgo(now.subtract(const Duration(days: 1)), now), '1 day ago');
    expect(timeAgo(DateTime(2026, 11, 1), now), '2026-11-01');
  });

  testWidgets('shows headlines and opens one', (tester) async {
    final opened = <Uri>[];
    final api = _api(() => _json({
          'items': [
            {'title': 'Coastal line resumes', 'link': 'https://example.com/a', 'source': 'Daily Example', 'image': 'https://img.example.com/a.jpg', 'publishedAt': DateTime.now().toIso8601String()},
            {'title': 'Unsafe', 'link': 'javascript:alert(1)'},
          ],
        }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NewsSection(api: api, opener: (u) async {
      opened.add(u);
      return true;
    }))));
    await tester.pumpAndSettle();
    expect(find.text('Train news'), findsOneWidget);
    expect(find.text('Coastal line resumes'), findsOneWidget);
    expect(find.text('Unsafe'), findsNothing);
    await tester.tap(find.text('Coastal line resumes'));
    expect(opened.single.toString(), 'https://example.com/a');
  });

  testWidgets('says so when there is no news or loading fails', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: NewsSection(api: _api(() => _json({'items': []}))))));
    await tester.pumpAndSettle();
    expect(find.text('No train news right now.'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: NewsSection(key: UniqueKey(), api: _api(() => http.Response('boom', 500))))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not load the news'), findsOneWidget);
  });
}
