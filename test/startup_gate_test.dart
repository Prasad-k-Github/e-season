import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:e_season/screens/startup_gate.dart';
import 'package:e_season/services/session_store.dart';

class _BrokenStore implements SessionStore {
  @override
  Future<String?> readToken() async => throw Exception('storage unavailable');
  @override
  Future<void> saveToken(String token) async {}
  @override
  Future<void> clear() async {}
}

Widget _app(SessionStore store) => MaterialApp(
      home: StartupGate(
        session: store,
        home: (_) => const Scaffold(body: Text('WELCOME')),
        dashboard: (_) => const Scaffold(body: Text('DASHBOARD')),
      ),
    );

void main() {
  testWidgets('a saved token goes straight to the dashboard', (tester) async {
    await tester.pumpWidget(_app(MemorySessionStore()..token = 'saved'));
    await tester.pumpAndSettle();
    expect(find.text('DASHBOARD'), findsOneWidget);
    expect(find.text('WELCOME'), findsNothing);
  });

  testWidgets('no saved token shows the welcome screen', (tester) async {
    await tester.pumpWidget(_app(MemorySessionStore()));
    await tester.pumpAndSettle();
    expect(find.text('WELCOME'), findsOneWidget);
  });

  testWidgets('unreadable storage falls back to the welcome screen', (tester) async {
    await tester.pumpWidget(_app(_BrokenStore()));
    await tester.pumpAndSettle();
    expect(find.text('WELCOME'), findsOneWidget);
  });
}
