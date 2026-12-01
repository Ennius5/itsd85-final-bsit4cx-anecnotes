import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Future<void> openFlag(WidgetTester tester, FakeServer server) async {
  await tester.pumpWidget(server.app(signedIn: true));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('tab-flags')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('flag-12')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('guidance sees the flag, its AI summary with sources, and confirms with a note', (tester) async {
    final server = FakeServer(role: 'guidance', userId: 3);
    await openFlag(tester, server);

    expect(find.text('AI-generated, verify against the records'), findsOneWidget);
    expect(find.text('Juan arrived late twice in one week.  [1, 2]'), findsOneWidget);
    expect(find.text('Arrived at 7:52 AM.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-flag')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('review-ok'))); // empty note: stays open
    await tester.pumpAndSettle();
    expect(server.flagReviews, isEmpty);
    await tester.enterText(find.byKey(const Key('review-note')), 'Talked with the student and parent.');
    await tester.tap(find.byKey(const Key('review-ok')));
    await tester.pumpAndSettle();

    expect(server.flagReviews.single, {'status': 'confirmed', 'review_note': 'Talked with the student and parent.'});
    expect(find.text('Flag confirmed.'), findsOneWidget);
    expect(find.byKey(const Key('confirm-flag')), findsNothing);
  });

  testWidgets('teachers have no Flags tab', (tester) async {
    await tester.pumpWidget(FakeServer().app(signedIn: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-flags')), findsNothing);
  });

  testWidgets('a consecutive-absence flag says how many school days, not anecdotes', (tester) async {
    final server = FakeServer(role: 'guidance', userId: 3);
    server.flags.first
      ..['trigger'] = 'consecutive_absence'
      ..['category'] = 'attendance_absence';
    await openFlag(tester, server);
    expect(find.textContaining('Attendance · Consecutive absences'), findsOneWidget);
    expect(find.textContaining('Absent 3 school days in a row'), findsOneWidget);
  });
}
