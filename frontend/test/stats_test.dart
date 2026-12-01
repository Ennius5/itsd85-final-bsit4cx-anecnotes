import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  sectionFilterTests();
  testWidgets('guidance opens the statistics dashboard', (tester) async {
    await tester.pumpWidget(FakeServer(role: 'guidance').app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();

    expect(find.text('2026-11 · Grade 8 - Rizal'), findsOneWidget);
    expect(find.text('90%  (4 absent)'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('2026-11 · attendance tardiness'), 200);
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

void sectionFilterTests() {
  testWidgets('guidance narrows the statistics to one section', (tester) async {
    await tester.pumpWidget(FakeServer(role: 'guidance').app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();
    expect(find.text('attendance tardiness'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stats-section')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade 9 - Bonifacio').last);
    await tester.pumpAndSettle();
    expect(find.text('aggression bullying'), findsOneWidget);
  });

  testWidgets('statistics default to pie charts and switch to bar and line', (tester) async {
    await tester.pumpWidget(FakeServer(role: 'guidance').app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();

    expect(find.byType(PieChart), findsWidgets);
    expect(find.text('attendance tardiness  3'), findsOneWidget); // legend: name and value

    await tester.tap(find.text('Bar'));
    await tester.pumpAndSettle();
    expect(find.byType(BarChart), findsWidgets);
    await tester.scrollUntilVisible(find.text('Grade 8 - Rizal  90%'), 200);
    expect(find.text('Grade 8 - Rizal  90%'), findsOneWidget); // attendance rate per section

    await tester.drag(find.byType(ListView), const Offset(0, 3000)); // back to the top, where the switch is
    await tester.pumpAndSettle();
    await tester.tap(find.text('Line'));
    await tester.pumpAndSettle();
    expect(find.byType(LineChart), findsWidgets);
  });
}
