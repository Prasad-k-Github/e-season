import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/models/passenger_profile.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/profile_avatar.dart';

// A 1x1 transparent PNG.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

TicketApi _api(int status) => TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient((r) async {
        expect(r.url.path, '/api/me/photo');
        expect(r.headers['Authorization'], 'Bearer t');
        return http.Response.bytes(status == 200 ? _png : <int>[], status);
      }),
    );

void main() {
  test('profile reads hasPhoto', () {
    expect(PassengerProfile.fromJson({'fullName': 'A', 'hasPhoto': true}).hasPhoto, true);
    expect(PassengerProfile.fromJson({'fullName': 'A'}).hasPhoto, false);
  });

  testWidgets('shows the photo once it loads', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: ProfileAvatar(initial: 'K', hasPhoto: true, api: _api(200)))));
    expect(find.text('K'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('K'), findsNothing);
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundImage, isA<MemoryImage>());
  });

  testWidgets('keeps the letter when there is no photo', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: ProfileAvatar(initial: 'K', hasPhoto: true, api: _api(404)))));
    await tester.pumpAndSettle();
    expect(find.text('K'), findsOneWidget);
  });

  testWidgets('loads the photo when the profile arrives after the avatar was drawn', (tester) async {
    final api = _api(200);
    Widget app(bool has) => MaterialApp(
        home: Scaffold(body: ProfileAvatar(initial: 'K', hasPhoto: has, api: api)));
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(find.text('K'), findsOneWidget);
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    expect(find.text('K'), findsNothing);
    expect(tester.widget<CircleAvatar>(find.byType(CircleAvatar)).backgroundImage, isA<MemoryImage>());
  });
}
