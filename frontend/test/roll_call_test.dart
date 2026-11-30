import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Future<void> openRollCall(WidgetTester tester, FakeServer server) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(server.app(signedIn: true));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('section-5')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('open-attendance')));
  await tester.pumpAndSettle();
}

String statusOf(WidgetTester tester, int enrollmentId) {
  final texts = tester.widgetList<Text>(
    find.descendant(of: find.byKey(Key('mark-$enrollmentId')), matching: find.byType(Text)),
  );
  return texts.map((t) => t.data).join(' ');
}

void main() {
  testWidgets('everyone starts present; taps cycle the mark; saving sends every student', (tester) async {
    final server = FakeServer(adviser: true);
    server.enrollments[0]
      ..['seat_row'] = 1
      ..['seat_col'] = 1; // Juan seated; Ana unseated
    await openRollCall(tester, server);

    expect(find.text('Not taken yet.'), findsOneWidget);
    expect(find.text('Present 2'), findsOneWidget);
    expect(statusOf(tester, 107), contains('Present'));

    await tester.tap(find.byKey(const Key('mark-107')));
    await tester.pump();
    expect(statusOf(tester, 107), contains('Absent'));
    await tester.tap(find.byKey(const Key('mark-107')));
    await tester.pump();
    expect(statusOf(tester, 107), contains('Late'));
    await tester.tap(find.byKey(const Key('mark-108'))); // unseated, from the list
    await tester.pump();
    expect(find.text('Absent 1'), findsOneWidget);
    expect(find.text('Late 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('save-attendance')));
    await tester.pumpAndSettle();

    final post = server.attendancePosts.single;
    expect(post['section_id'], 5);
    expect(post['period'], 'whole_day');
    expect(post['device_time'], endsWith('Z'));
    expect({for (final r in post['records'] as List) r['enrollment_id']: r['status']}, {107: 'late', 108: 'absent'});
    expect(find.textContaining('Corrections allowed until'), findsOneWidget);
  });

  testWidgets('a saved roll call loads and is corrected under the same id', (tester) async {
    final server = FakeServer(adviser: true)
      ..rollCalls.add(FakeServer.rollCall(id: 'rc-1', statuses: {107: 'absent', 108: 'present'}));
    await openRollCall(tester, server);

    expect(find.text('Absent 1'), findsOneWidget);
    expect(find.textContaining('Corrections allowed until'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mark-107')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-attendance')));
    await tester.pumpAndSettle();

    expect(server.attendancePosts.single['id'], 'rc-1');
  });

  testWidgets('after the window the adviser can only look', (tester) async {
    final server = FakeServer(adviser: true)
      ..rollCalls.add(
        FakeServer.rollCall(statuses: {107: 'absent', 108: 'present'}, windowLeft: const Duration(minutes: -5)),
      );
    await openRollCall(tester, server);

    expect(find.textContaining('Only an admin can change it now.'), findsOneWidget);
    expect(find.byKey(const Key('save-attendance')), findsNothing);
    await tester.tap(find.byKey(const Key('mark-107')));
    await tester.pump();
    expect(find.text('Absent 1'), findsOneWidget); // unchanged
  });

  testWidgets('an admin changes a closed roll call with a reason', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3)
      ..rollCalls.add(
        FakeServer.rollCall(statuses: {107: 'absent', 108: 'present'}, windowLeft: const Duration(minutes: -5)),
      );
    await openRollCall(tester, server);

    expect(find.textContaining('As an admin you can still change it'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('mark-107'))); // absent -> late -> excused -> present
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('mark-107')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-attendance')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('attendance-reason')), 'Medical certificate shown.');
    await tester.tap(find.byKey(const Key('reason-ok')));
    await tester.pumpAndSettle();

    final post = server.attendancePosts.single;
    expect(post['reason'], 'Medical certificate shown.');
    expect({for (final r in post['records'] as List) r['enrollment_id']: r['status']}[107], 'absent');
  });

  testWidgets('guidance can view attendance but not take it', (tester) async {
    final server = FakeServer(role: 'guidance', userId: 3)
      ..rollCalls.add(FakeServer.rollCall(statuses: {107: 'late', 108: 'present'}));
    await openRollCall(tester, server);

    expect(find.text('View attendance'), findsNothing); // already on the attendance screen
    expect(find.text('Late 1'), findsOneWidget);
    expect(find.byKey(const Key('save-attendance')), findsNothing);
  });

  testWidgets('switching period shows that period\'s roll call', (tester) async {
    final server = FakeServer(adviser: true)
      ..rollCalls.add(FakeServer.rollCall(period: 'am', statuses: {107: 'absent', 108: 'absent'}));
    await openRollCall(tester, server);

    expect(find.text('Not taken yet.'), findsOneWidget); // whole day
    await tester.tap(find.text('Morning'));
    await tester.pumpAndSettle();
    expect(find.text('Absent 2'), findsOneWidget);
  });
}
