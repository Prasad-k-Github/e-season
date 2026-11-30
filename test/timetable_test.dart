import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:e_season/screens/timetable_screen.dart';

void main() {
  testWidgets('tapping a source opens its page in the browser', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(MaterialApp(
      home: TimetableScreen(opener: (u) async {
        opened.add(u);
        return true;
      }),
    ));
    await tester.tap(find.text('SLR train schedule'));
    await tester.pump();
    expect(opened.single.toString(), 'https://slr.malindaprasad.com/');
  });

  testWidgets('a page that cannot be opened shows a message', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: TimetableScreen(opener: (_) async => false),
    ));
    await tester.tap(find.text('Dumriya'));
    await tester.pump();
    expect(find.textContaining('Could not open'), findsOneWidget);
  });
}
