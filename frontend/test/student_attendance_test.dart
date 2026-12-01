import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'sections_test.dart' show openRizal;

void main() {
  testWidgets('guidance sees a student\'s attendance history', (tester) async {
    final server = FakeServer(role: 'guidance', userId: 7);
    await openRizal(tester, server);
    await tester.tap(find.text('Dela Cruz, Juan'));
    await tester.pumpAndSettle();

    expect(find.text('93% attended · 3 absent · 2 late · 0 excused'), findsOneWidget);
    await tester.tap(find.text('Attendance (last 90 days)'));
    await tester.pumpAndSettle();
    expect(find.text('Wed, Nov 25 · Absent'), findsOneWidget);
  });

  testWidgets('the attendance card warns about absences in a row', (tester) async {
    final server = FakeServer(role: 'guidance', userId: 7)..absenceStreak = 3;
    await openRizal(tester, server);
    await tester.tap(find.text('Dela Cruz, Juan'));
    await tester.pumpAndSettle();
    expect(find.text('Absent 3 school days in a row'), findsOneWidget);
  });
}
