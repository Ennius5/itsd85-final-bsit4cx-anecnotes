import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets('an admin browses the audit log and sees old and new values', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3);
    await tester.pumpWidget(server.app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Audit log'));
    await tester.pumpAndSettle();

    expect(find.text('sf2 exported · section 5'), findsOneWidget);
    expect(find.textContaining('Maria Santos'), findsOneWidget);

    await tester.tap(find.text('attendance edited · attendancesession rc-1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"107": "absent"'), findsOneWidget);
    expect(find.textContaining('"107": "late"'), findsOneWidget);
  });

  testWidgets('teachers do not see the audit log', (tester) async {
    await tester.pumpWidget(FakeServer().app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Audit log'), findsNothing);
  });
}
