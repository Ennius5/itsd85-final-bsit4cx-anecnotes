import 'dart:convert';

import 'package:anecnotes/screens/section_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'fakes.dart';

Future<void> openRizal(WidgetTester tester, FakeServer server) async {
  await tester.pumpWidget(server.app(signedIn: true));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('section-5')));
  await tester.pumpAndSettle();
}

void main() {
  sf2Tests();
  testWidgets('an adviser starts on their sections and sees the roster, males first', (tester) async {
    final server = FakeServer(adviser: true);
    await tester.pumpWidget(server.app(signedIn: true));
    await tester.pumpAndSettle();

    expect(find.text('Sections · 2026-2027'), findsOneWidget);
    expect(find.text('Rizal'), findsOneWidget);
    expect(find.textContaining('2 students · Adviser: Maria Santos (you)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('section-5')));
    await tester.pumpAndSettle();

    expect(find.text('Grade 8 – Rizal'), findsOneWidget);
    expect(find.text('Male (1)'), findsOneWidget);
    expect(find.text('Female (1)'), findsOneWidget);
    expect(find.text('No longer in this section (1)'), findsOneWidget);
    final juan = tester.getTopLeft(find.text('Dela Cruz, Juan')).dy;
    final ana = tester.getTopLeft(find.text('Reyes, Ana')).dy;
    expect(juan, lessThan(ana));
    expect(find.byKey(const Key('section-menu')), findsNothing); // admins only
  });

  testWidgets('searching the roster filters by name or LRN', (tester) async {
    final server = FakeServer(adviser: true);
    await openRizal(tester, server);

    await tester.enterText(find.byKey(const Key('roster-search')), 'reyes');
    await tester.pumpAndSettle();

    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('Dela Cruz, Juan'), findsNothing);
  });

  testWidgets('a student page lists their anecdotes and starts a new one for them', (tester) async {
    final server = FakeServer(adviser: true)..anecdotes.add(FakeServer.anecdote());
    await openRizal(tester, server);

    await tester.tap(find.text('Dela Cruz, Juan'));
    await tester.pumpAndSettle();

    expect(find.text('LRN 999900000007'), findsOneWidget);
    expect(find.text('Anecdotes (1)'), findsOneWidget);
    expect(find.textContaining('Pushed a classmate'), findsOneWidget);
    final listCall = server.requests.lastWhere((r) => r.url.path.endsWith('/anecdotes'));
    expect(listCall.url.queryParameters['student_id'], '7');

    await tester.tap(find.byKey(const Key('student-new-anecdote')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dela Cruz, Juan  (8-Rizal)'), findsOneWidget); // student already chosen
  });

  testWidgets('a subject teacher starts on anecdotes and is told they advise no section', (tester) async {
    final server = FakeServer(userId: 2);
    await tester.pumpWidget(server.app(signedIn: true));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Anecdotes'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab-sections')));
    await tester.pumpAndSettle();
    expect(find.textContaining('You are not the adviser of any section'), findsOneWidget);
  });

  testWidgets('an admin creates a section with an adviser', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3);
    await tester.pumpWidget(server.app(signedIn: true));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('new-section')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('section-grade')), '9');
    await tester.enterText(find.byKey(const Key('section-name')), 'Rosal');
    await tester.tap(find.byKey(const Key('section-adviser')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jose Rizal').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-section')));
    await tester.pumpAndSettle();

    expect(server.savedSections.single, {'grade_level': 9, 'name': 'Rosal', 'adviser_id': 4});
    expect(find.text('Rosal'), findsOneWidget);
  });

  testWidgets('an admin adds a student to the section', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3);
    await openRizal(tester, server);

    await tester.tap(find.byKey(const Key('section-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add student'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('student-lrn')), '999900000777');
    await tester.enterText(find.byKey(const Key('student-last')), 'Go');
    await tester.enterText(find.byKey(const Key('student-first')), 'Liza');
    await tester.tap(find.text('Female'));
    await tester.tap(find.byKey(const Key('save-student')));
    await tester.pumpAndSettle();

    final saved = server.savedStudents.single;
    expect(saved['method'], 'POST');
    expect(saved['lrn'], '999900000777');
    expect(saved['sex'], 'F');
    expect(saved['section_id'], 5);
    expect(find.text('Student added.'), findsOneWidget);
  });

  testWidgets('an admin marks a student transferred after confirming', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3);
    await openRizal(tester, server);

    await tester.tap(find.text('Dela Cruz, Juan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('student-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark transferred out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();

    final patch = server.requests.lastWhere((r) => r.method == 'PATCH');
    expect(patch.url.path, endsWith('/students/7'));
    expect(jsonDecode(patch.body), {'enrollment_status': 'transferred'});
    expect(find.text('Marked transferred.'), findsOneWidget);
  });
}

void sf2Tests() {
  testWidgets('the adviser exports SF2 for a month; the signed link opens in the browser', (tester) async {
    final opened = <Uri>[];
    openExternalUrl = (url) async {
      opened.add(url);
      return true;
    };
    final server = FakeServer(adviser: true);
    await openRizal(tester, server);

    await tester.tap(find.byKey(const Key('export-sf2')));
    await tester.pumpAndSettle();
    final month = DateFormat('yyyy-MM').format(DateTime.now());
    await tester.tap(find.byKey(Key('sf2-$month')));
    await tester.pumpAndSettle();

    expect(opened.single.toString(), 'http://test/api/v1/sf2-download/5?month=$month&signature=abc');
  });

  testWidgets('guidance does not see the SF2 export', (tester) async {
    await openRizal(tester, FakeServer(role: 'guidance', userId: 3));
    expect(find.byKey(const Key('export-sf2')), findsNothing);
  });
}
