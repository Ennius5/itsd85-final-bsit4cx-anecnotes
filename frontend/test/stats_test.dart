import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets('guidance opens the statistics dashboard', (tester) async {
    await tester.pumpWidget(FakeServer(role: 'guidance').app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();

    expect(find.text('2026-11 · Grade 8 - Rizal'), findsOneWidget);
    expect(find.text('90%  (4 absent)'), findsOneWidget);
    expect(find.text('2026-11 · attendance tardiness'), findsOneWidget);
    expect(find.text('2 (1 confirmed, 1 dismissed)'), findsOneWidget);
  });

  testWidgets('a teacher who advises nothing has no statistics item', (tester) async {
    await tester.pumpWidget(FakeServer().app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Statistics'), findsNothing);
  });
}
