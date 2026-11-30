import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/season_countdown.dart';

SeasonTicket _t(String from, String to) => SeasonTicket(
    id: 't',
    fromStation: 'A',
    toStation: 'B',
    ticketClass: 'second',
    validFrom: from,
    validTo: to,
    status: 'active',
    qrToken: 'q');

void main() {
  test('countdownParts', () {
    final p = countdownParts(const Duration(days: 3, hours: 4, minutes: 5, seconds: 6));
    expect([p.days, p.hours, p.minutes, p.seconds], [3, 4, 5, 6]);
    expect(countdownParts(const Duration(seconds: -5)).seconds, 0);
  });

  test('season ends at the end of the last day', () {
    final t = _t('2026-12-01', '2026-12-31');
    expect(seasonEnd(t), DateTime(2027, 1, 1));
    expect(seasonProgress(t, DateTime(2026, 12, 1)), 0);
    expect(seasonProgress(t, DateTime(2027, 1, 5)), 1);
    expect(seasonProgress(t, DateTime(2026, 12, 16, 12)), closeTo(0.5, 0.01));
  });

  testWidgets('counts down to the end of the last day', (tester) async {
    final now = DateTime(2026, 12, 29, 20, 30, 15);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SeasonCountdown(ticket: _t('2026-12-01', '2026-12-31'), clock: () => now))));
    expect(find.text('Season ends in'), findsOneWidget);
    // 2 days 3 h 29 m 45 s left
    expect(find.text('02'), findsOneWidget); // days
    expect(find.text('03'), findsOneWidget); // hours
    expect(find.text('29'), findsOneWidget); // minutes
    expect(find.text('45'), findsOneWidget); // seconds
    await tester.pumpWidget(const SizedBox()); // stop the timer
  });

  testWidgets('before the start and after the end', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SeasonCountdown(
                ticket: _t('2026-12-10', '2027-01-09'), clock: () => DateTime(2026, 12, 8)))));
    expect(find.text('Season starts in'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SeasonCountdown(
                ticket: _t('2026-11-01', '2026-11-30'), clock: () => DateTime(2026, 12, 2)))));
    expect(find.text('This season has ended'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('mini countdown text', () {
    expect(SeasonCountdownMini.format(const Duration(days: 12, hours: 5, minutes: 30)), '12 d 05 h 30 m');
    expect(SeasonCountdownMini.format(const Duration(hours: 5, minutes: 3, seconds: 9)), '05 h 03 m 09 s');
  });

  testWidgets('mini countdown shows the route and opens My Pass on tap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SeasonCountdownMini(
                ticket: _t('2026-12-01', '2026-12-31'),
                clock: () => DateTime(2026, 12, 29, 20, 30, 15),
                onTap: () => tapped = true))));
    expect(find.text('A → B'), findsOneWidget);
    expect(find.text('2 d 03 h 29 m'), findsOneWidget);
    await tester.tap(find.text('A → B'));
    expect(tapped, true);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('can be drawn on a dark card', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SeasonCountdown(
                ticket: _t('2026-12-01', '2026-12-31'),
                onDark: true,
                clock: () => DateTime(2026, 12, 29, 20, 30, 15)))));
    expect(find.text('Season ends in'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
