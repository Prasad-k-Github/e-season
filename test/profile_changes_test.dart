import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:e_season/models/passenger_profile.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/change_email_dialog.dart';

http.Response _json(Object o, [int status = 200]) =>
    http.Response(jsonEncode(o), status, headers: {'content-type': 'application/json'});

TicketApi _api(Future<http.Response> Function(http.BaseRequest) handler) => TicketApi(
      baseUrl: 'http://x',
      session: MemorySessionStore()..token = 't',
      client: MockClient.streaming((request, body) async {
        final r = await handler(request);
        return http.StreamedResponse(Stream.value(r.bodyBytes), r.statusCode, headers: r.headers);
      }),
    );

void main() {
  test('profile reads pendingPhoto', () {
    expect(PassengerProfile.fromJson({'fullName': 'A', 'pendingPhoto': true}).pendingPhoto, true);
    expect(PassengerProfile.fromJson({'fullName': 'A'}).pendingPhoto, false);
  });

  test('requestPhotoChange sends the picture as "photo" with the token', () async {
    final dir = await Directory.systemTemp.createTemp('photo');
    final file = File('${dir.path}/me.jpg')..writeAsBytesSync([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
    http.BaseRequest? seen;
    final api = _api((r) async {
      seen = r;
      return _json({'status': 'pending'}, 201);
    });
    await api.requestPhotoChange(file.path);
    expect(seen!.url.path, '/api/me/photo');
    expect(seen!.headers['Authorization'], 'Bearer t');
    expect(seen!.headers['content-type'], startsWith('multipart/form-data'));
    await dir.delete(recursive: true);
  });

  test('requestPhotoChange shows the server message', () async {
    final dir = await Directory.systemTemp.createTemp('photo');
    final file = File('${dir.path}/me.jpg')..writeAsBytesSync([1, 2, 3]);
    final api = _api((r) async => _json({'error': {'code': 'bad_image', 'message': 'The photo is not a valid JPEG or PNG image'}}, 400));
    await expectLater(api.requestPhotoChange(file.path),
        throwsA(isA<TicketApiException>().having((e) => e.message, 'message', contains('not a valid'))));
    await dir.delete(recursive: true);
  });

  testWidgets('change e-mail: address first, then the code', (tester) async {
    final calls = <String>[];
    Map<String, dynamic>? confirmBody;
    final api = _api((r) async {
      calls.add(r.url.path);
      if (r is http.Request && r.url.path.endsWith('/confirm')) {
        confirmBody = jsonDecode(r.body) as Map<String, dynamic>;
      }
      return _json({'ok': true});
    });
    bool? result;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    onPressed: () async =>
                        result = await showDialog<bool>(context: ctx, builder: (_) => ChangeEmailDialog(api: api)),
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    expect(find.text('Enter a valid e-mail address.'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.enterText(find.byType(TextField), 'new@example.com');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the code'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '12ab');
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(find.text('The code has 6 digits.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(result, true);
    expect(calls, ['/api/me/email/request', '/api/me/email/confirm']);
    expect(confirmBody, {'email': 'new@example.com', 'code': '123456'});
  });
}
