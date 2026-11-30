import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Future<void> openSeatPlan(WidgetTester tester, FakeServer server) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(server.app(signedIn: true));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('section-5')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Seat plan'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows seated students on the grid and the rest below', (tester) async {
    final server = FakeServer(adviser: true);
    server.enrollments[0]
      ..['seat_row'] = 1
      ..['seat_col'] = 2; // Juan
    await openSeatPlan(tester, server);

    expect(find.text('Front of the classroom'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('seat-1-2')), matching: find.text('Dela Cruz\nJuan')), findsOneWidget);
    expect(find.text('Not seated (1)'), findsOneWidget);
    expect(find.byKey(const Key('unseated-108')), findsOneWidget); // Ana
    expect(find.textContaining('Abad'), findsNothing); // transferred students are not placed
  });

  testWidgets('the adviser places a student by tapping them, then a seat', (tester) async {
    final server = FakeServer(adviser: true);
    await openSeatPlan(tester, server);

    await tester.tap(find.byKey(const Key('arrange-seats')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unseated-108')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('seat-2-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-seats')));
    await tester.pumpAndSettle();

    expect(server.savedSeatPlans.single, {
      'seat_rows': 6,
      'seat_cols': 7,
      'seats': [
        {'enrollment_id': 108, 'seat_row': 2, 'seat_col': 3},
      ],
    });
    expect(find.text('Seat plan saved.'), findsOneWidget);
  });

  testWidgets('tapping a taken seat swaps the two students', (tester) async {
    final server = FakeServer(adviser: true);
    server.enrollments[0]
      ..['seat_row'] = 1
      ..['seat_col'] = 1;
    server.enrollments[1]
      ..['seat_row'] = 1
      ..['seat_col'] = 2;
    await openSeatPlan(tester, server);

    await tester.tap(find.byKey(const Key('arrange-seats')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('seat-1-1')));
    await tester.tap(find.byKey(const Key('seat-1-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-seats')));
    await tester.pumpAndSettle();

    final seats = {for (final s in server.savedSeatPlans.single['seats'] as List) s['enrollment_id']: [s['seat_row'], s['seat_col']]};
    expect(seats, {107: [1, 2], 108: [1, 1]});
  });

  testWidgets('fill in order seats everyone row by row, in a smaller grid', (tester) async {
    final server = FakeServer(adviser: true);
    await openSeatPlan(tester, server);

    await tester.tap(find.byKey(const Key('arrange-seats')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('Fewer columns'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fill-seats')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-seats')));
    await tester.pumpAndSettle();

    final plan = server.savedSeatPlans.single;
    expect(plan['seat_cols'], 1);
    expect(plan['seats'], [
      {'enrollment_id': 107, 'seat_row': 1, 'seat_col': 1},
      {'enrollment_id': 108, 'seat_row': 2, 'seat_col': 1},
    ]);
  });

  testWidgets('guidance can view the seat plan but not arrange it', (tester) async {
    final server = FakeServer(role: 'guidance', userId: 3);
    await openSeatPlan(tester, server);

    expect(find.text('Front of the classroom'), findsOneWidget);
    expect(find.byKey(const Key('arrange-seats')), findsNothing);
  });
}
