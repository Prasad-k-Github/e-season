import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/models/passenger_profile.dart';
import 'package:e_season/screens/employment_screen.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';

const _base = 'http://test.local';

http.Response _json(int status, Object body) => http.Response(jsonEncode(body), status,
    headers: {'content-type': 'application/json'});

Map<String, dynamic> _employment({
  String status = 'active',
  Map<String, dynamic>? pending,
  Map<String, dynamic>? last,
  String? removedReason,
}) =>
    {
      'institutionId': 'inst-edu',
      'institution': 'Ministry of Education',
      'employeeNo': 'E-1001',
      'designation': 'Teacher',
      'employmentStatus': status,
      'removedReason': removedReason,
      'pendingChange': pending,
      'lastDecision': last,
    };

TicketApi _api(MockClient client) => TicketApi(
    baseUrl: _base, session: MemorySessionStore()..token = 'tok', client: client);

void main() {
  group('TicketApi employment calls', () {
    test('employment() reads the details and the open request', () async {
      final api = _api(MockClient((req) async {
        expect(req.url.path, '/api/me/employment');
        expect(req.headers['Authorization'], 'Bearer tok');
        return _json(200, _employment(pending: {
          'id': 'c1', 'kind': 'transfer', 'status': 'pending',
          'fromInstitution': 'Ministry of Education', 'toInstitution': 'Ministry of Health',
          'newDesignation': 'Nurse Trainer', 'newEmployeeNo': null,
        }));
      }));
      final info = await api.employment();
      expect(info.institution, 'Ministry of Education');
      expect(info.isRemoved, isFalse);
      expect(info.pendingChange!.kind, 'transfer');
      expect(info.pendingChange!.kindLabel, 'Move to Ministry of Health');
      expect(info.pendingChange!.newDesignation, 'Nurse Trainer');
    });

    test('a change sends only the fields that were filled in', () async {
      Map<String, dynamic>? sent;
      final api = _api(MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/api/me/employment-change');
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return _json(201, _employment());
      }));
      await api.requestEmploymentChange(designation: '  Principal ', employeeNo: '', institutionId: null);
      expect(sent, {'designation': 'Principal'});
    });

    test('server errors keep their message', () async {
      final api = _api(MockClient((_) async => _json(409, {
            'error': {'code': 'change_pending', 'message': 'You already have a change waiting'}
          })));
      await expectLater(
        api.requestEmploymentChange(designation: 'x'),
        throwsA(isA<TicketApiException>()
            .having((e) => e.code, 'code', 'change_pending')
            .having((e) => e.message, 'message', contains('already have'))),
      );
    });
  });

  test('PassengerProfile reads the employment fields', () {
    final p = PassengerProfile.fromJson({
      'fullName': 'Nimali Silva',
      'verificationStatus': 'verified',
      'passengerType': 'government',
      'institution': 'Ministry of Education',
      'designation': 'Teacher',
      'employeeNo': 'E-1001',
      'employmentStatus': 'removed',
    });
    expect(p.isGovernment, isTrue);
    expect(p.employmentRemoved, isTrue);
    expect(p.institution, 'Ministry of Education');
  });

  group('EmploymentScreen', () {
    Future<void> pump(WidgetTester tester, MockClient client) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      tester.view.physicalSize = const Size(800, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: EmploymentScreen(api: _api(client))));
      await tester.pumpAndSettle();
    }

    final institutions = [
      {'id': 'inst-edu', 'name': 'Ministry of Education'},
      {'id': 'inst-health', 'name': 'Ministry of Health'},
    ];

    testWidgets('shows the confirmed details and the form', (tester) async {
      await pump(tester, MockClient((req) async =>
          req.url.path == '/api/institutions' ? _json(200, institutions) : _json(200, _employment())));
      expect(find.text('Ministry of Education'), findsWidgets);
      expect(find.text('Teacher'), findsWidgets);
      expect(find.text('Send for confirmation'), findsOneWidget);
    });

    testWidgets('asks for at least one change before sending', (tester) async {
      var posts = 0;
      await pump(tester, MockClient((req) async {
        if (req.method == 'POST') posts++;
        return req.url.path == '/api/institutions' ? _json(200, institutions) : _json(200, _employment());
      }));
      await tester.tap(find.text('Send for confirmation'));
      await tester.pumpAndSettle();
      expect(find.text('Change at least one detail first.'), findsOneWidget);
      expect(posts, 0);
    });

    testWidgets('sending a new designation shows the waiting card, which can be cancelled', (tester) async {
      var pending = false;
      await pump(tester, MockClient((req) async {
        if (req.url.path == '/api/institutions') return _json(200, institutions);
        if (req.url.path == '/api/me/employment-change') {
          expect(jsonDecode(req.body), {'designation': 'Senior Teacher'});
          pending = true;
        }
        if (req.url.path == '/api/me/employment-change/cancel') pending = false;
        return _json(200, _employment(
          pending: pending
              ? {'id': 'c1', 'kind': 'details', 'status': 'pending', 'newDesignation': 'Senior Teacher'}
              : null,
        ));
      }));
      await tester.enterText(find.byType(TextField).first, 'Senior Teacher');
      await tester.tap(find.text('Send for confirmation'));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for confirmation'), findsOneWidget);
      expect(find.text('Senior Teacher'), findsOneWidget);
      expect(find.text('Send for confirmation'), findsNothing);

      await tester.tap(find.text('Cancel request'));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for confirmation'), findsNothing);
      expect(find.text('Send for confirmation'), findsOneWidget);
    });

    testWidgets('a removed employee sees why and can ask to rejoin', (tester) async {
      await pump(tester, MockClient((req) async => req.url.path == '/api/institutions'
          ? _json(200, institutions)
          : _json(200, _employment(status: 'removed', removedReason: 'Resigned in March'))));
      expect(find.textContaining('Resigned in March'), findsOneWidget);
      expect(find.text('Ask to rejoin'), findsOneWidget);
    });

    testWidgets('a server error is shown on the screen', (tester) async {
      await pump(tester, MockClient((_) async => _json(403, {
            'error': {'code': 'not_government', 'message': 'Only government employees have employment details'}
          })));
      expect(find.textContaining('Only government employees'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
