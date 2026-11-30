import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:e_season/widgets/registration_widgets.dart';

void main() {
  testWidgets('the picker filters a long list and returns the chosen name', (tester) async {
    String? chosen;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Form(
          child: RegSearchPicker(
            label: 'Institution',
            hint: 'Choose',
            icon: Icons.account_balance_outlined,
            value: null,
            items: [for (var i = 0; i < 150; i++) 'Department $i', 'Ministry of Education'],
            onChanged: (v) => chosen = v,
            validator: (v) => v == null ? 'Required' : null,
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Institution'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'educ');
    await tester.pumpAndSettle();
    expect(find.text('Department 7'), findsNothing);
    await tester.tap(find.text('Ministry of Education'));
    await tester.pumpAndSettle();
    expect(chosen, 'Ministry of Education');
    expect(find.text('Ministry of Education'), findsOneWidget);
  });
}
