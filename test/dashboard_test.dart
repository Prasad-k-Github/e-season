import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/screens/dashboard_screen.dart';
import 'package:e_season/services/profile_repository.dart';
import 'package:e_season/services/session_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_strings.dart';

Future<void> _pump(WidgetTester tester, ProfileRepository repo,
    {String? token = 't'}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  await tester.pumpWidget(MaterialApp(
    routes: {
      '/login': (_) => const Scaffold(body: Text('LOGIN PAGE')),
      '/apply-season': (_) => const Scaffold(body: Text('APPLY PAGE')),
    },
    home: DashboardScreen(
      live: false,
      repo: repo,
      session: MemorySessionStore()..token = token,
      timetableApi: TicketApi(
        baseUrl: 'http://x',
        session: MemorySessionStore()..token = 't',
        client: MockClient((_) async => http.Response('[]', 200, headers: {'content-type': 'application/json'})),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

class _DisabledRepo implements ProfileRepository {
  const _DisabledRepo();
  @override
  Future<ProfileResult> fetch(String token) async => const ProfileResult.failure(
      'This account was switched off. Fake documents',
      sessionExpired: true);
}

void main() {
  testWidgets('verified passenger sees their name and the apply action', (tester) async {
    await _pump(tester, const MockProfileRepository());
    expect(find.text('Kasun Perera'), findsOneWidget);
    expect(find.text(AppStrings.applySeasonCta), findsOneWidget);
    expect(find.text(AppStrings.dashPendingTitle), findsNothing);
  });

  testWidgets('unverified passenger sees the waiting message on every tab', (tester) async {
    await _pump(tester, const MockProfileRepository(status: 'pending_verification'));
    expect(find.text(AppStrings.dashPendingTitle), findsOneWidget);
    expect(find.text(AppStrings.applySeasonCta), findsNothing);

    await tester.tap(find.text('My Pass'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.dashPendingTitle), findsOneWidget);

    // Train times are public: the Schedule tab works before verification.
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.dashPendingTitle), findsNothing);
    expect(find.text('Show trains'), findsOneWidget);
  });

  testWidgets('the centre Apply button opens the application when verified', (tester) async {
    await _pump(tester, const MockProfileRepository());
    await tester.tap(find.byKey(const Key('nav-apply')));
    await tester.pumpAndSettle();
    expect(find.text('APPLY PAGE'), findsOneWidget);
  });

  testWidgets('the centre Apply button explains when the account is not verified', (tester) async {
    await _pump(tester, const MockProfileRepository(status: 'pending_verification'));
    await tester.tap(find.byKey(const Key('nav-apply')));
    await tester.pump();
    expect(find.text('You can apply once your account is verified.'), findsOneWidget);
    expect(find.text('APPLY PAGE'), findsNothing);
  });

  testWidgets('government accounts show the institution message', (tester) async {
    await _pump(tester, const MockProfileRepository(status: 'pending_institution_approval'));
    expect(find.text(AppStrings.dashInstitutionTitle), findsOneWidget);
  });

  testWidgets('no session goes back to login', (tester) async {
    await _pump(tester, const MockProfileRepository(), token: null);
    expect(find.text('LOGIN PAGE'), findsOneWidget);
  });

  testWidgets('a switched-off account goes to login and shows the reason', (tester) async {
    await _pump(tester, const _DisabledRepo());
    expect(find.text('LOGIN PAGE'), findsOneWidget);
    expect(find.text('This account was switched off. Fake documents'), findsOneWidget);
  });

  testWidgets('the profile tab links to help with the common questions', (tester) async {
    await _pump(tester, const MockProfileRepository());
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Help'), 200);
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    expect(find.text('How do I get a season ticket?'), findsOneWidget);
  });
}
